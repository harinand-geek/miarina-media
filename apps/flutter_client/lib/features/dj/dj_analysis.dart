import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

/// Analysis version: part of the cache fingerprint, so a change here
/// analyses the library again, once.
const djAnalysisVersion = 4;

/// Loudness the decks are brought down to (EBU R128 integrated, LUFS):
/// louder tracks are attenuated, quieter ones are left as they are (the
/// engine cannot amplify).
const djTargetLufs = -14.0;

/// Versioned, bounded result. No invented bars: the analyser estimates a
/// tempo, where its beats fall and how steady they are, from the attacks of
/// three frequency bands, not musical downbeats or phrases.
class DjAnalysis {
  const DjAnalysis({
    this.bpm,
    required this.confidence,
    required this.energy,
    required this.waveform,
    required this.seconds,
    this.beatOffset,
    this.stability,
    this.lufs,
    this.truePeak,
    this.startAt,
    this.endAt,
    this.outroAt,
  });
  final double? bpm;

  /// 0–1: how much of the attacks fall on the beat grid and how steady the
  /// beats are; 0.5 and above counts as reliable (scale measured on real
  /// tracks and noise, not a probability).
  final double confidence;

  /// 0–1: musical intensity (loudness, density of attacks, bass share).
  final double energy;

  /// Overview of the whole track (at most 512 bars, 0–1).
  final List<double> waveform;
  final double seconds;

  /// Seconds to the first estimated beat (less than one beat from the
  /// start), with [bpm]; null without a tempo.
  final double? beatOffset;

  /// 0–1: share of the tracked beats that keep the tempo (±5 %). Low for
  /// live or rubato music.
  final double? stability;

  /// Integrated loudness (LUFS) and true peak (dBTP), from FFmpeg.
  final double? lufs, truePeak;

  /// First and last sound (seconds): silences around them are skipped.
  final double? startAt, endAt;

  /// Where the music gives way to its ending (fade or quiet outro).
  final double? outroAt;

  /// Amplitude factor bringing this track to [djTargetLufs] (≤ 1).
  double get loudnessGain {
    final l = lufs;
    if (l == null || !l.isFinite || l < -60) return 1;
    final db = (djTargetLufs - l).clamp(-12.0, 0.0);
    return math.pow(10, db / 20).toDouble();
  }

  Map<String, Object?> toJson() => {
    'bpm': bpm,
    'confidence': confidence,
    'energy': energy,
    'waveform': waveform,
    'seconds': seconds,
    'beatOffset': beatOffset,
    'stability': stability,
    'lufs': lufs,
    'truePeak': truePeak,
    'startAt': startAt,
    'endAt': endAt,
    'outroAt': outroAt,
  };
  factory DjAnalysis.fromJson(Map raw) {
    double? n(String key) => (raw[key] as num?)?.toDouble();
    return DjAnalysis(
      bpm: n('bpm'),
      beatOffset: n('beatOffset'),
      confidence: (raw['confidence'] as num).toDouble(),
      energy: (raw['energy'] as num).toDouble(),
      waveform: (raw['waveform'] as List)
          .cast<num>()
          .map((e) => e.toDouble())
          .toList(),
      seconds: (raw['seconds'] as num).toDouble(),
      stability: n('stability'),
      lufs: n('lufs'),
      truePeak: n('truePeak'),
      startAt: n('startAt'),
      endAt: n('endAt'),
      outroAt: n('outroAt'),
    );
  }
}

/// RMS per 10 ms of the whole signal and of three bands: bass (< 150 Hz,
/// kick and bass line), mids (around 800 Hz) and highs (> 2.5 kHz, hats
/// and snares).
class DjBands {
  const DjBands({
    required this.full,
    required this.low,
    required this.mid,
    required this.high,
  });

  /// The same envelope for every band (tests, single-band input).
  DjBands.single(List<double> envelope)
    : full = envelope,
      low = envelope,
      mid = envelope,
      high = envelope;

  final List<double> full, low, mid, high;
  int get length => full.length;
}

/// Attack strength per 10 ms: the rises of each band's log energy, bass
/// first. A kick, a snare and a hat each count, even under a loud pad.
List<double> onsetStrength(DjBands b) {
  final n = b.length;
  final out = List<double>.filled(n, 0);
  double log1(double v) => math.log(1 + 100 * v);
  const weights = [1.0, .7, .5];
  final bands = [b.low, b.mid, b.high];
  for (var k = 0; k < 3; k++) {
    final x = bands[k];
    var previous = n > 0 ? log1(x[0]) : 0.0;
    for (var i = 1; i < n; i++) {
      final v = log1(x[i]);
      final rise = v - previous;
      if (rise > 0) out[i] += weights[k] * rise;
      previous = v;
    }
  }
  return out;
}

/// The attacks made comparable over a track: lightly smoothed, minus their
/// 1-second local average (only rises above the surrounding texture stay).
List<double> prepareOnset(List<double> onset) {
  final n = onset.length;
  final smooth = Float64List(n);
  for (var i = 0; i < n; i++) {
    final a = i > 0 ? onset[i - 1] : onset[i];
    final c = i < n - 1 ? onset[i + 1] : onset[i];
    smooth[i] = .25 * a + .5 * onset[i] + .25 * c;
  }
  final out = List<double>.filled(n, 0);
  const half = 50;
  var acc = 0.0;
  for (var i = 0; i < n + half; i++) {
    if (i < n) acc += smooth[i];
    if (i - 2 * half - 1 >= 0) acc -= smooth[i - 2 * half - 1];
    final c = i - half;
    if (c >= 0 && c < n) {
      final width = math.min(i, n - 1) - math.max(0, i - 2 * half) + 1;
      out[c] = math.max(0, smooth[c] - acc / width);
    }
  }
  return out;
}

/// Tempo lag (10 ms frames) of [onset] (prepared attacks): the
/// autocorrelation between 50 and 220 BPM, reinforced by its double period
/// and weighted by a prior centred on 120 BPM (one octave wide) to settle
/// half and double tempos. Null when nothing repeats at all.
int? estimateTempo(List<double> onset) {
  final n = onset.length;
  if (n < 300) return null;
  var mean = 0.0;
  for (final v in onset) {
    mean += v;
  }
  mean /= n;
  final x = Float64List(n);
  var energy = 0.0;
  for (var i = 0; i < n; i++) {
    x[i] = onset[i] - mean;
    energy += x[i] * x[i];
  }
  if (energy <= 1e-12) return null;
  const maxLag = 240;
  final ac = Float64List(maxLag + 1);
  for (var lag = 13; lag <= maxLag && lag < n ~/ 2; lag++) {
    var dot = 0.0;
    for (var i = lag; i < n; i++) {
      dot += x[i] * x[i - lag];
    }
    ac[lag] = dot / energy;
  }
  var best = 0.0, bestLag = 0;
  for (var lag = 27; lag <= 120; lag++) {
    final twice = lag * 2 <= maxLag ? ac[lag * 2] : 0.0;
    final h = ac[lag] + .5 * math.max(0.0, twice);
    if (h <= 0) continue;
    final octaves = math.log(6000 / lag / 120) / math.ln2;
    final weighted = h * math.exp(-.5 * octaves * octaves);
    if (weighted > best) {
      best = weighted;
      bestLag = lag;
    }
  }
  return bestLag == 0 ? null : bestLag;
}

/// The beat period (in 10 ms frames, fractional) near [lag] and its phase
/// (frames to the first beat). Folds the onsets over each candidate period:
/// the right one stacks them in a narrow phase, a wrong one smears them.
({double period, double phase, double score}) refineBeat(
  List<double> onset,
  int lag,
) {
  const bins = 64;
  var bestScore = -1.0, bestPeriod = lag.toDouble(), bestPhase = 0.0;
  final histogram = List<double>.filled(bins, 0);
  for (var step = -50; step <= 50; step++) {
    final period = lag + step * 0.02;
    histogram.fillRange(0, bins, 0);
    var total = 0.0;
    for (var i = 0; i < onset.length; i++) {
      final v = onset[i];
      if (v <= 0) continue;
      histogram[((i % period) / period * bins).floor() % bins] += v;
      total += v;
    }
    if (total <= 0) break;
    // A three-bin window: an onset on a bin edge still counts once.
    var top = 0.0, at = 0;
    for (var b = 0; b < bins; b++) {
      final w =
          histogram[(b + bins - 1) % bins] +
          histogram[b] +
          histogram[(b + 1) % bins];
      if (w > top) {
        top = w;
        at = b;
      }
    }
    final score = top / total;
    if (score > bestScore + 1e-9) {
      bestScore = score;
      bestPeriod = period;
      // Weighted centre of the window, around the circle.
      var x = 0.0, y = 0.0;
      for (final b in [at - 1, at, at + 1]) {
        final angle = 2 * math.pi * (b + .5) / bins;
        final w = histogram[(b + bins) % bins];
        x += w * math.cos(angle);
        y += w * math.sin(angle);
      }
      final angle = (math.atan2(y, x) + 2 * math.pi) % (2 * math.pi);
      bestPhase = angle / (2 * math.pi) * period;
    }
  }
  return (period: bestPeriod, phase: bestPhase, score: bestScore);
}

/// Beats (frame indices) of the whole track by dynamic programming (Ellis,
/// 2007): each beat lands on a strong attack and about one [period] after
/// the previous one; [tightness] sets how much the spacing may vary. Follows
/// a slowly drifting tempo, unlike a fixed grid.
List<int> trackBeats(
  List<double> onset,
  double period, {
  double tightness = 100,
}) {
  final n = onset.length;
  if (period < 2 || n < period * 4) return const [];
  var mean = 0.0, sq = 0.0;
  for (final v in onset) {
    mean += v;
    sq += v * v;
  }
  mean /= n;
  final std = math.sqrt(math.max(1e-12, sq / n - mean * mean));
  final lo = math.max(1, (period / 2).round());
  final hi = math.max(lo + 1, (period * 2).round());
  final penalty = Float64List(hi + 1);
  for (var d = lo; d <= hi; d++) {
    final l = math.log(d / period);
    penalty[d] = tightness * l * l;
  }
  final score = Float64List(n);
  final back = Int32List(n)..fillRange(0, n, -1);
  for (var i = 0; i < n; i++) {
    final local = onset[i] / std;
    var best = double.negativeInfinity, from = -1;
    for (var d = lo; d <= hi && i - d >= 0; d++) {
      final v = score[i - d] - penalty[d];
      if (v > best) {
        best = v;
        from = i - d;
      }
    }
    if (from >= 0 && best > 0) {
      score[i] = local + best;
      back[i] = from;
    } else {
      score[i] = local;
    }
  }
  // The last beat: the best score within the last two periods.
  var end = n - 1;
  for (var i = math.max(0, n - hi); i < n; i++) {
    if (score[i] > score[end]) end = i;
  }
  final beats = <int>[];
  for (var i = end; i >= 0; i = back[i]) {
    beats.add(i);
    if (back[i] < 0) break;
  }
  return beats.reversed.toList();
}

/// First and last sound and the start of the ending, in 10 ms frames: sound
/// is less than 40 dB under the loudest frame (and above −60 dBFS) in three
/// frames of 100 ms; the
/// ending starts when the 2-second average falls under half the track's
/// median for good.
({int start, int end, int outro}) findBounds(List<double> full) {
  final n = full.length;
  var top = 0.0;
  for (final v in full) {
    top = math.max(top, v);
  }
  final floor = math.max(top * .01, .001);
  // Sound: this frame and at least two more of the next ten (an isolated
  // click is not the start of the music).
  bool sound(int i) {
    if (i >= n || full[i] < floor) return false;
    var count = 0;
    for (var k = 0; k < 10 && i + k < n; k++) {
      if (full[i + k] >= floor) count++;
    }
    return count >= 3;
  }

  var start = 0;
  while (start < n && !sound(start)) {
    start++;
  }
  if (start >= n) return (start: 0, end: n, outro: n);
  var end = n - 1;
  while (end > start && full[end] < floor) {
    end--;
  }
  end = math.min(n, end + 1);
  // 2-second moving average over the sounding part.
  final span = end - start;
  final avg = Float64List(span);
  var acc = 0.0;
  const half = 100;
  for (var i = 0; i < span + half; i++) {
    if (i < span) acc += full[start + i];
    if (i - 2 * half - 1 >= 0) acc -= full[start + i - 2 * half - 1];
    final c = i - half;
    if (c >= 0 && c < span) {
      final width = math.min(i, span - 1) - math.max(0, i - 2 * half) + 1;
      avg[c] = acc / width;
    }
  }
  final sorted = Float64List.fromList(avg)..sort();
  final median = sorted.isEmpty ? 0.0 : sorted[sorted.length ~/ 2];
  var outro = end;
  for (var i = span - 1; i >= 0; i--) {
    if (avg[i] >= median * .5) {
      outro = start + i;
      break;
    }
  }
  return (start: start, end: end, outro: math.max(start, outro));
}

/// Integrated loudness and true peak from FFmpeg's ebur128 summary.
({double? lufs, double? truePeak}) parseLoudness(String log) {
  final summary = log.lastIndexOf('Summary:');
  final text = summary < 0 ? log : log.substring(summary);
  double? value(RegExp r) {
    final m = r.firstMatch(text);
    if (m == null) return null;
    return double.tryParse(m.group(1)!);
  }

  return (
    lufs: value(RegExp(r'^\s*I:\s*(-?[\d.]+)\s*LUFS', multiLine: true)),
    truePeak: value(RegExp(r'^\s*Peak:\s*(-?[\d.]+)\s*dBFS', multiLine: true)),
  );
}

/// The whole analysis of one decoded track. Pure, for corpus tests.
({DjAnalysis analysis, DjWave wave}) analyseBands(
  DjBands bands, {
  double? lufs,
  double? truePeak,
}) {
  final n = bands.length;
  if (n == 0) throw const FormatException('Audio vide');
  final bounds = findBounds(bands.full);
  final onset = onsetStrength(bands);

  // Tempo from up to six minutes of the sounding part.
  final prepared = prepareOnset(onset);
  final from = bounds.start;
  final to = math.min(bounds.end, from + 36000);
  final window = prepared.sublist(from, math.max(from, to));
  final lag = estimateTempo(window);
  var fold = lag == null ? null : refineBeat(window, lag);

  var beats = const <int>[];
  double? stability;
  var confidence = 0.0;
  if (fold != null) {
    beats = trackBeats(
      prepared,
      fold.period,
    ).where((b) => b >= bounds.start - 5 && b <= bounds.end).toList();
    if (beats.length > 4) {
      var steady = 0;
      for (var i = 1; i < beats.length; i++) {
        final ratio = (beats[i] - beats[i - 1]) / fold.period;
        if ((ratio - 1).abs() <= .05) steady++;
      }
      stability = steady / (beats.length - 1);
    }
    // Reliability: beats that land on the attacks, and keep the tempo.
    // Reliability, measured on 40 real tracks and on noise: the share of
    // the attacks on the regular grid (chance ≈ 0.07, clean beats 0.25+)
    // and the steadiness of the tracked beats (noise ≈ 0.5).
    final grid = ((fold.score - .07) / .18).clamp(0.0, 1.0);
    final steady = (((stability ?? .5) - .5) / .4).clamp(0.0, 1.0);
    confidence = grid * (.5 + .5 * steady);
    if (confidence < .02) {
      fold = null;
      beats = const [];
      stability = null;
    }
  }

  // Overview bars.
  final bars = <double>[];
  final step = math.max(1, (n / 512).ceil());
  var peak = 0.0, sumFull = 0.0, sumLow = 0.0;
  for (var i = 0; i < n; i++) {
    peak = math.max(peak, bands.full[i]);
    sumFull += bands.full[i];
    sumLow += bands.low[i];
  }
  for (var i = 0; i < n; i += step) {
    var value = 0.0;
    for (var j = i; j < math.min(i + step, n); j++) {
      value = math.max(value, bands.full[j]);
    }
    bars.add(peak == 0 ? 0 : value / peak);
  }

  // Intensity: loudness, attacks per second, bass share.
  final sounding = math.max(1, bounds.end - bounds.start);
  var onsetMean = 0.0, onsetSq = 0.0;
  for (var i = bounds.start; i < bounds.end; i++) {
    onsetMean += onset[i];
    onsetSq += onset[i] * onset[i];
  }
  onsetMean /= sounding;
  final onsetStd = math.sqrt(
    math.max(0, onsetSq / sounding - onsetMean * onsetMean),
  );
  var attacks = 0;
  for (var i = math.max(1, bounds.start); i < bounds.end - 1; i++) {
    final v = onset[i];
    if (v > onsetMean + 2 * onsetStd && v >= onset[i - 1] && v > onset[i + 1]) {
      attacks++;
    }
  }
  final perSecond = attacks / (sounding / 100);
  final meanRms = sumFull / n;
  final loud = lufs != null && lufs.isFinite
      ? ((lufs + 30) / 24).clamp(0.0, 1.0)
      : meanRms <= 0
      ? 0.0
      : ((20 * math.log(meanRms) / math.ln10 + 40) / 34).clamp(0.0, 1.0);
  final bass = sumFull <= 0 ? 0.0 : (sumLow / sumFull).clamp(0.0, 1.0);
  final energy = (.5 * loud + .3 * (perSecond / 6).clamp(0.0, 1.0) + .2 * bass)
      .clamp(0.0, 1.0);

  final analysis = DjAnalysis(
    bpm: fold == null ? null : 6000 / fold.period,
    confidence: confidence,
    energy: energy,
    waveform: List.unmodifiable(bars),
    seconds: n / 100,
    beatOffset: fold == null ? null : ((from + fold.phase) % fold.period) / 100,
    stability: stability,
    lufs: lufs,
    truePeak: truePeak,
    startAt: bounds.start / 100,
    endAt: bounds.end / 100,
    outroAt: bounds.outro / 100,
  );
  final wave = buildWave(
    bands.full,
    bands.high,
    beatsMs: [for (final b in beats) b * 10],
  );
  return (analysis: analysis, wave: wave);
}

/// Tempo, beats and overview of a single envelope (one RMS value per
/// 10 ms), every band alike. For tests and single-band input.
DjAnalysis analyseEnvelope(List<double> envelope) =>
    analyseBands(DjBands.single(envelope)).analysis;

/// The scrolling waveform: [fps] frames per second, each with a [level]
/// (0–255, the frame's loudness against the loudest frame) and a [core]
/// (0–255, its bright part: the high, percussive content), never above the
/// level; and the tracked [beats] (milliseconds). Bounded (30 minutes at
/// most), kept in a cache file and loaded only for the tracks on the decks.
class DjWave {
  DjWave({
    required this.fps,
    required this.level,
    required this.core,
    Uint32List? beats,
  }) : beats = beats ?? Uint32List(0),
       assert(level.length == core.length);

  static const _magic = 0x57444D4D; // "MMDW", little endian.
  static const formatVersion = 2;
  static const fpsDefault = 50;
  static const maxFrames = 1800 * fpsDefault;
  static const maxBeats = 1800 * 5;
  static const _header = 15;

  final int fps;
  final Uint8List level, core;

  /// Tracked beats in milliseconds, ascending.
  final Uint32List beats;
  int get length => level.length;
  double get seconds => length / fps;

  Uint8List encode() {
    final header = ByteData(_header)
      ..setUint32(0, _magic, Endian.little)
      ..setUint8(4, formatVersion)
      ..setUint16(5, fps, Endian.little)
      ..setUint32(7, length, Endian.little)
      ..setUint32(11, beats.length, Endian.little);
    final out = Uint8List(_header + length * 2 + beats.length * 4)
      ..setRange(0, _header, header.buffer.asUint8List())
      ..setRange(_header, _header + length, level)
      ..setRange(_header + length, _header + length * 2, core);
    final view = ByteData.sublistView(out);
    for (var i = 0; i < beats.length; i++) {
      view.setUint32(_header + length * 2 + i * 4, beats[i], Endian.little);
    }
    return out;
  }

  /// Null for a damaged, foreign or older file (the track is analysed
  /// again).
  static DjWave? decode(Uint8List bytes) {
    if (bytes.length < _header) return null;
    final view = ByteData.sublistView(bytes);
    if (view.getUint32(0, Endian.little) != _magic ||
        view.getUint8(4) != formatVersion) {
      return null;
    }
    final fps = view.getUint16(5, Endian.little);
    final count = view.getUint32(7, Endian.little);
    final beatCount = view.getUint32(11, Endian.little);
    if (fps == 0 ||
        count > maxFrames ||
        beatCount > maxBeats ||
        bytes.length != _header + count * 2 + beatCount * 4) {
      return null;
    }
    final beats = Uint32List(beatCount);
    for (var i = 0; i < beatCount; i++) {
      beats[i] = view.getUint32(_header + count * 2 + i * 4, Endian.little);
    }
    return DjWave(
      fps: fps,
      level: Uint8List.fromList(bytes.sublist(_header, _header + count)),
      core: Uint8List.fromList(
        bytes.sublist(_header + count, _header + count * 2),
      ),
      beats: beats,
    );
  }
}

/// [rms] and [highs] have one value per 10 ms (the highs: the high band,
/// hats, snares and attacks). Pairs of frames make the 50 fps wave; a gentle
/// curve keeps quiet passages visible.
DjWave buildWave(
  List<double> rms,
  List<double> highs, {
  List<int> beatsMs = const [],
}) {
  final count = math.min(
    math.min(rms.length, highs.length) ~/ 2,
    DjWave.maxFrames,
  );
  final level = Uint8List(count), core = Uint8List(count);
  var topLevel = 0.0, topHigh = 0.0;
  for (var i = 0; i < count * 2; i++) {
    topLevel = math.max(topLevel, rms[i]);
    topHigh = math.max(topHigh, highs[i]);
  }
  for (var f = 0; f < count; f++) {
    final l = math.max(rms[f * 2], rms[f * 2 + 1]);
    final h = math.max(highs[f * 2], highs[f * 2 + 1]);
    final lv = topLevel <= 0 ? 0.0 : math.pow(l / topLevel, .7).toDouble();
    final hv = topHigh <= 0 ? 0.0 : math.pow(h / topHigh, .8).toDouble();
    level[f] = (lv * 255).round().clamp(0, 255);
    core[f] = (math.min(lv, hv * lv * 1.6) * 255).round().clamp(0, 255);
  }
  final limit = count * 1000 ~/ DjWave.fpsDefault;
  final beats = Uint32List.fromList(
    [
      for (final b in beatsMs)
        if (b >= 0 && b <= limit) b,
    ].take(DjWave.maxBeats).toList(),
  );
  return DjWave(fps: DjWave.fpsDefault, level: level, core: core, beats: beats);
}

/// Writes the wave beside its final name, then renames it: a reader never
/// sees half a file.
Future<void> writeWaveFile(String path, DjWave wave) async {
  final temp = File('$path.tmp');
  await temp.parent.create(recursive: true);
  await temp.writeAsBytes(wave.encode(), flush: true);
  await temp.rename(path);
}

Future<DjWave?> readWaveFile(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  return DjWave.decode(await file.readAsBytes());
}

/// Keeps the wave cache under [maxBytes]: the least recently written waves
/// go first. Only the `.mmdw` files of this folder, nothing else.
Future<void> trimWaveCache(String dir, int maxBytes) async {
  final root = Directory(dir);
  if (!await root.exists()) return;
  final files = <(File, int, DateTime)>[];
  var total = 0;
  await for (final e in root.list(followLinks: false)) {
    if (e is! File || !e.path.endsWith('.mmdw')) continue;
    final stat = await e.stat();
    files.add((e, stat.size, stat.modified));
    total += stat.size;
  }
  if (total <= maxBytes) return;
  files.sort((a, b) => a.$3.compareTo(b.$3));
  for (final (file, size, _) in files) {
    if (total <= maxBytes) break;
    try {
      await file.delete();
      total -= size;
    } on FileSystemException {
      // In use or already gone: the next trim tries again.
    }
  }
}

/// FFmpeg graph of one pass: the original measured by ebur128 (loudness,
/// true peak), and a mono 8 kHz copy split in four channels (whole, bass,
/// mids, highs) for the attacks and the wave.
const djAnalysisGraph =
    '[0:a:0]asplit=2[m][p];'
    '[m]ebur128=peak=true:framelog=quiet,anullsink;'
    '[p]aformat=channel_layouts=mono,aresample=8000,asplit=4[f][l][d][h];'
    '[l]lowpass=f=150[lo];'
    '[d]bandpass=f=800:width_type=o:w=2[mi];'
    '[h]highpass=f=2500[hi];'
    '[f][lo][mi][hi]join=inputs=4:channel_layout=4.0[out]';

/// FFmpeg is already distributed with Miarina on Windows. The worker reads
/// PCM incrementally; at most 30 minutes of envelopes (not PCM) are kept.
/// The process timeout bounds a stuck decoder; [cancel] kills it at once
/// (the worker stops at its next block of samples).
Future<({DjAnalysis analysis, DjWave wave})> analyseFile(
  String executable,
  String path, {
  Future<void>? cancel,
}) async {
  final port = ReceivePort();
  final result = Completer<({DjAnalysis analysis, DjWave wave})>();
  SendPort? control;
  var cancelled = false;
  port.listen((message) {
    if (message is SendPort) {
      control = message;
      if (cancelled) message.send(true);
    } else if (message is ({DjAnalysis analysis, DjWave wave})) {
      if (!result.isCompleted) result.complete(message);
    } else if (!result.isCompleted) {
      // An error text, an uncaught error or the worker's exit (null).
      result.completeError(
        FormatException(
          message is String
              ? message
              : cancelled
              ? 'Analyse annulée'
              : 'Analyse interrompue',
        ),
      );
    }
  });
  unawaited(
    cancel?.then((_) {
      cancelled = true;
      control?.send(true);
    }),
  );
  try {
    await Isolate.spawn(
      _worker,
      (port.sendPort, executable, path),
      onError: port.sendPort,
      onExit: port.sendPort,
    );
    return await result.future;
  } finally {
    port.close();
  }
}

Future<void> _worker((SendPort, String, String) args) async {
  final (out, executable, path) = args;
  final control = ReceivePort();
  var cancelled = false;
  control.listen((_) => cancelled = true);
  out.send(control.sendPort);
  try {
    out.send(await _decode(executable, path, () => cancelled));
  } catch (e) {
    out.send(e is FormatException ? e.message : 'Fichier non décodable');
  } finally {
    control.close();
  }
}

Future<({DjAnalysis analysis, DjWave wave})> _decode(
  String executable,
  String path,
  bool Function() cancelled,
) async {
  final process = await Process.start(executable, [
    '-nostdin',
    '-hide_banner',
    '-nostats',
    '-loglevel',
    'info',
    // One thread: the analysis stays in the background of the music.
    '-threads',
    '1',
    '-filter_threads',
    '1',
    '-i',
    path,
    '-t',
    '1800',
    '-vn',
    '-filter_complex',
    djAnalysisGraph,
    '-map',
    '[out]',
    '-f',
    's16le',
    'pipe:1',
  ], runInShell: false);
  var timedOut = false;
  final timeout = Timer(const Duration(minutes: 3), () {
    timedOut = true;
    process.kill();
  });
  // A decoder silent for a while (a slow drive) is stopped too: a cancel
  // does not wait for its next block.
  final watch = Timer.periodic(const Duration(milliseconds: 100), (_) {
    if (cancelled()) process.kill();
  });
  // The log only matters for its final summary: keep its last 16 KB.
  final log = StringBuffer();
  final errors = process.stderr
      .transform(const Utf8Decoder(allowMalformed: true))
      .forEach((text) {
        log.write(text);
        if (log.length > 32768) {
          final keep = log.toString().substring(log.length - 16384);
          log
            ..clear()
            ..write(keep);
        }
      });
  final env = [<double>[], <double>[], <double>[], <double>[]];
  final sums = Float64List(4);
  var samples = 0;
  var carry = Uint8List(0);
  try {
    await for (final chunk in process.stdout) {
      if (cancelled()) {
        process.kill();
        throw const FormatException('Analyse annulée');
      }
      final bytes = carry.isEmpty
          ? Uint8List.fromList(chunk)
          : (Uint8List(carry.length + chunk.length)
              ..setRange(0, carry.length, carry)
              ..setRange(carry.length, carry.length + chunk.length, chunk));
      final whole = bytes.length - bytes.length % 8;
      final view = ByteData.sublistView(bytes, 0, whole);
      for (var o = 0; o < whole; o += 8) {
        for (var c = 0; c < 4; c++) {
          final s = view.getInt16(o + c * 2, Endian.little) / 32768;
          sums[c] += s * s;
        }
        if (++samples == 80) {
          for (var c = 0; c < 4; c++) {
            env[c].add(math.sqrt(sums[c] / 80));
            sums[c] = 0;
          }
          samples = 0;
        }
      }
      carry = Uint8List.fromList(bytes.sublist(whole));
    }
    final code = await process.exitCode;
    await errors;
    if (cancelled()) throw const FormatException('Analyse annulée');
    if (timedOut) throw const FormatException('Analyse trop longue');
    if (code != 0) throw const FormatException('Fichier non décodable');
    final loudness = parseLoudness(log.toString());
    return analyseBands(
      DjBands(full: env[0], low: env[1], mid: env[2], high: env[3]),
      lufs: loudness.lufs,
      truePeak: loudness.truePeak,
    );
  } finally {
    timeout.cancel();
    watch.cancel();
    process.kill();
  }
}

/// No PATH lookup in production and no VirtualDJ binary dependency.
Future<String?> findDjDecoder(String? tools) async {
  if (tools == null) return null;
  final root = Directory('$tools${Platform.pathSeparator}ffmpeg');
  if (!await root.exists()) return null;
  final candidates = <String>[];
  await for (final entity in root.list(recursive: true, followLinks: false)) {
    if (entity is File && entity.uri.pathSegments.last == 'ffmpeg.exe') {
      candidates.add(entity.path);
    }
  }
  candidates.sort();
  return candidates.isEmpty ? null : candidates.last;
}

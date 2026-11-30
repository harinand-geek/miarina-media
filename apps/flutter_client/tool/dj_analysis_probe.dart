// Local decoder integration probe. Creates synthetic audio, never uses a
// person's music. Run: dart tool/dj_analysis_probe.dart <ffmpeg.exe>
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:miarina_media/features/dj/dj_analysis.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) throw ArgumentError('Provide the FFmpeg executable');
  final directory = Directory('build/dj-analysis-probe');
  await directory.create(recursive: true);
  // 123 BPM (a period that is not a whole number of 10 ms frames), the
  // first beat at 0.21 s: a decaying tone plus a short noise click.
  const rate = 8000, seconds = 30, samples = rate * seconds;
  const bpm = 123.0, offset = 0.21;
  final random = math.Random(7);
  final bytes = ByteData(44 + samples * 2);
  void tag(int at, String value) {
    for (var i = 0; i < value.length; i++) {
      bytes.setUint8(at + i, value.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  bytes.setUint32(4, 36 + samples * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, rate, Endian.little);
  bytes.setUint32(28, rate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  bytes.setUint32(40, samples * 2, Endian.little);
  const period = 60 / bpm;
  for (var i = 0; i < samples; i++) {
    final t = i / rate;
    final since = t < offset ? -1.0 : (t - offset) % period;
    var value = 0.0;
    if (since >= 0 && since < .04) {
      value = math.sin(2 * math.pi * 440 * t) * .6 * (1 - since / .04);
      if (since < .006) value += (random.nextDouble() * 2 - 1) * .3;
    }
    bytes.setInt16(44 + i * 2, (value * 32767).round(), Endian.little);
  }
  final wav = File('${directory.path}/pulse-123.wav');
  await wav.writeAsBytes(bytes.buffer.asUint8List());
  final (:analysis, :wave) = await analyseFile(args.single, wav.absolute.path);
  final failures = [
    if (analysis.bpm == null || (analysis.bpm! - bpm).abs() > .3) 'bpm',
    if (analysis.confidence < .8) 'confidence',
    if (analysis.beatOffset == null ||
        (analysis.beatOffset! - offset).abs() > .02)
      'beatOffset',
    if (analysis.startAt == null || (analysis.startAt! - offset).abs() > .02)
      'startAt',
    if (analysis.stability == null || analysis.stability! < .9) 'stability',
    if (analysis.lufs == null || analysis.truePeak == null) 'loudness',
    if (wave.beats.length < 55) 'beats',
    if (wave.fps != 50 || (wave.length - seconds * 50).abs() > 2) 'wave size',
    // Loud and bright on a beat, silent between beats.
    if (wave.level[(offset * 50).floor()] < 150) 'wave level',
    if (wave.core[(offset * 50).floor()] == 0) 'wave core',
    if (wave.level[((offset + period / 2) * 50).floor()] != 0) 'wave silence',
  ];
  if (failures.isNotEmpty) {
    throw StateError(
      'Integration probe failed ($failures): ${analysis.toJson()..remove('waveform')}',
    );
  }
  stdout.writeln(
    jsonEncode({
      'bpm': analysis.bpm,
      'confidence': analysis.confidence,
      'beatOffset': analysis.beatOffset,
      'duration': analysis.seconds,
      'overviewBars': analysis.waveform.length,
      'waveFrames': wave.length,
      'waveBytes': wave.encode().length,
      'stability': analysis.stability,
      'lufs': analysis.lufs,
      'truePeak': analysis.truePeak,
      'startAt': analysis.startAt,
      'endAt': analysis.endAt,
      'beats': wave.beats.length,
    }),
  );
}

import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'dj_analysis.dart';
import 'dj_controller.dart';
import 'dj_model.dart';
import 'dj_style.dart';

/// Playing positions between two engine reports: each deck's last reported
/// position runs on at its speed, so the waveform and the jogs move every
/// frame. Display only; nothing audio depends on it. Still frames when
/// animations are reduced.
class DjPlayheads extends ChangeNotifier {
  DjPlayheads(TickerProvider vsync) {
    _ticker = vsync.createTicker((_) => notifyListeners());
  }

  late final Ticker _ticker;
  final _clock = Stopwatch()..start();
  final _anchor = List<double>.filled(2, 0);
  final _at = List<int>.filled(2, 0);
  final _speed = List<double>.filled(2, 1);
  final _playing = List<bool>.filled(2, false);
  final _duration = List<double>.filled(2, 0);
  final _reported = List<Duration?>.filled(2, null);

  /// From the latest decks, at each rebuild.
  void update(List<DjDeck> decks, {required bool animate}) {
    for (var i = 0; i < 2; i++) {
      final s = decks[i].snapshot;
      final moved = s.position != _reported[i];
      if (moved ||
          s.isPlaying != _playing[i] ||
          s.speed != _speed[i] ||
          decks[i].track == null) {
        // Keep the shown position when a report lags slightly behind it.
        final shown = seconds(i);
        final reported = s.position.inMilliseconds / 1000;
        _anchor[i] =
            s.isPlaying &&
                !moved &&
                _playing[i] &&
                (shown - reported).abs() < .25
            ? shown
            : reported;
        _at[i] = _clock.elapsedMilliseconds;
      }
      _reported[i] = s.position;
      _playing[i] = s.isPlaying;
      _speed[i] = s.speed;
      _duration[i] = s.duration.inMilliseconds / 1000;
    }
    final run = animate && _playing.any((p) => p);
    if (run && !_ticker.isActive) _ticker.start();
    if (!run && _ticker.isActive) _ticker.stop();
  }

  /// Position of deck [i] in seconds of the track.
  double seconds(int i) {
    if (!_playing[i]) return _anchor[i];
    // At most one second past the last report: a silent engine is not
    // extrapolated forever.
    final elapsed = math.min(1.0, (_clock.elapsedMilliseconds - _at[i]) / 1000);
    final t = _anchor[i] + elapsed * _speed[i];
    return _duration[i] > 0 ? math.min(t, _duration[i]) : t;
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// Wave level (0–1) of [wave] at [t] seconds, for the meters.
double djWaveLevelAt(DjWave? wave, double t) {
  if (wave == null || wave.length == 0 || t < 0) return 0;
  final f = (t * wave.fps).floor();
  if (f >= wave.length) return 0;
  return wave.level[f] / 255;
}

/// One lane of the band: what is drawn for a deck.
class _Lane {
  const _Lane({
    required this.index,
    required this.title,
    this.wave,
    this.overview = const [],
    this.seconds = 0,
    this.bpm,
    this.beatOffset,
    this.loaded = false,
    this.analysed = false,
  });
  final int index;
  final String title;
  final DjWave? wave;
  final List<double> overview;
  final double seconds;
  final double? bpm, beatOffset;
  final bool loaded, analysed;
}

/// The band of 128 px: A then B, scrolling under a fixed central cursor
/// (±12 s), an envelope and its bright core, and the estimated beats below
/// each lane (long every four). No beat is aligned between decks: the band
/// says « SYNC OFF ».
class DjWaveStrip extends ConsumerWidget {
  const DjWaveStrip({super.key, required this.playheads, this.titles = true});
  final DjPlayheads playheads;

  /// Each lane names its title (desktop); the phone shows its letter only
  /// (mobile mockup).
  final bool titles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decks = ref.watch(djProvider.select((s) => s.decks));
    final analyses = ref.watch(djProvider.select((s) => s.analyses));
    final overrides = ref.watch(djProvider.select((s) => s.bpmOverrides));
    final lanes = [
      for (var i = 0; i < 2; i++)
        () {
          final track = decks[i].track;
          final analysis = analyses[track?.id];
          final wave = track == null
              ? null
              : ref.watch(djWaveProvider(track.id)).value;
          return _Lane(
            index: i,
            title: track?.title ?? '',
            wave: wave,
            overview: analysis?.waveform ?? const [],
            seconds: analysis?.seconds ?? 0,
            bpm: overrides[track?.id] ?? analysis?.bpm,
            beatOffset: analysis?.beatOffset,
            loaded: track != null,
            analysed: analysis != null,
          );
        }(),
    ];
    final label = [
      for (final l in lanes)
        L10n.of(context).djWaveLane(
          DjPro.letter(l.index),
          [
            l.loaded ? l.title : L10n.of(context).djWaveEmpty,
            if (l.loaded && !l.analysed) L10n.of(context).djWavePending,
          ].join(', '),
        ),
    ].join('. ');
    return LayoutBuilder(
      builder: (context, box) {
        final laneHeight = box.maxHeight.isFinite ? box.maxHeight / 2 : 64.0;
        return _strip(context, lanes, label, laneHeight);
      },
    );
  }

  Widget _strip(
    BuildContext context,
    List<_Lane> lanes,
    String label,
    double laneHeight,
  ) {
    return Semantics(
      label: L10n.of(context).djWavesLabel(label),
      excludeSemantics: true,
      child: ColoredBox(
        color: DjPro.strip,
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _StripPainter(lanes: lanes, playheads: playheads),
                ),
              ),
            ),
            for (final l in lanes)
              Positioned(
                left: 0,
                top: l.index * laneHeight,
                child: titles
                    ? Container(
                        color: const Color(0xD90C0C0C),
                        padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
                        child: Text(
                          '${DjPro.letter(l.index)}  ${l.loaded ? l.title.toUpperCase() : '—'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DjPro.mono(10, c: DjPro.fg2),
                        ),
                      )
                    : Container(
                        // Mobile mockup: the letter at 4 px, 2 px down.
                        margin: const EdgeInsets.only(left: 4, top: 2),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        color: const Color(0xD90C0C0C),
                        child: Text(
                          DjPro.letter(l.index),
                          style: DjPro.mono(9.5, c: DjPro.fg2),
                        ),
                      ),
              ),
            Positioned(
              right: 6,
              bottom: 2,
              child: Text(
                'SYNC OFF',
                style: DjPro.mono(titles ? 9.5 : 9, c: DjPro.off),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter({required this.lanes, required this.playheads})
    : super(repaint: playheads);
  final List<_Lane> lanes;
  final DjPlayheads playheads;

  static const window = 12.0;
  static const ticks = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    final laneH = size.height / lanes.length;
    final pxPerSec = size.width / (window * 2);
    for (final lane in lanes) {
      final top = lane.index * laneH;
      final waveH = laneH - ticks;
      final mid = top + waveH / 2;
      final position = playheads.seconds(lane.index);
      double timeAt(double x) => position + (x - size.width / 2) / pxPerSec;
      canvas.drawRect(
        Rect.fromLTWH(0, top + waveH, size.width, ticks),
        Paint()..color = const Color(0xFF0A0A0A),
      );
      if (!lane.loaded) continue;

      // Envelope (dark) and core (bright), mirrored around the middle.
      final level = Path(), core = Path();
      final tops = <Offset>[], coreTops = <Offset>[];
      var any = false;
      for (var x = 0.0; x <= size.width; x += 1) {
        final t = timeAt(x);
        var l = 0.0, c = 0.0;
        if (t >= 0) {
          final wave = lane.wave;
          if (wave != null && wave.length > 0) {
            final f = t * wave.fps;
            final i0 = f.floor();
            if (i0 < wave.length) {
              final i1 = math.min(i0 + 1, wave.length - 1);
              final k = f - i0;
              l = (wave.level[i0] * (1 - k) + wave.level[i1] * k) / 255;
              c = (wave.core[i0] * (1 - k) + wave.core[i1] * k) / 255;
            }
          } else if (lane.overview.isNotEmpty && lane.seconds > 0) {
            // Coarse overview until the fine wave exists.
            if (t <= lane.seconds) {
              final i = (t / lane.seconds * (lane.overview.length - 1)).round();
              l = lane.overview[i.clamp(0, lane.overview.length - 1)];
              c = l * .5;
            }
          }
        }
        if (l > 0) any = true;
        final a = l * (waveH / 2 - 1);
        tops.add(Offset(x, mid - a));
        coreTops.add(Offset(x, mid - c * (waveH / 2 - 1)));
      }
      if (any) {
        void mirror(Path path, List<Offset> points) {
          path.moveTo(points.first.dx, points.first.dy);
          for (final p in points.skip(1)) {
            path.lineTo(p.dx, p.dy);
          }
          for (final p in points.reversed) {
            path.lineTo(p.dx, mid * 2 - p.dy);
          }
          path.close();
        }

        mirror(level, tops);
        mirror(core, coreTops);
        canvas.drawPath(level, Paint()..color = DjPro.dim(lane.index));
        canvas.drawPath(core, Paint()..color = DjPro.hi(lane.index));
      } else if (!lane.analysed) {
        canvas.drawRect(
          Rect.fromLTWH(0, mid - .5, size.width, 1),
          Paint()..color = DjPro.dim(lane.index).withValues(alpha: .6),
        );
      }

      // Tracked beats when the wave has them (they follow the tempo's
      // drift), long every four; else every 60/BPM from the first beat.
      final tracked = lane.wave?.beats;
      final bpm = lane.bpm;
      if (tracked != null && tracked.isNotEmpty) {
        final paint = Paint()..color = DjPro.tick;
        final fromMs = (timeAt(0) * 1000).floor();
        final toMs = (timeAt(size.width) * 1000).ceil();
        var lo = 0, hi = tracked.length;
        while (lo < hi) {
          final m = (lo + hi) >> 1;
          if (tracked[m] < fromMs) {
            lo = m + 1;
          } else {
            hi = m;
          }
        }
        for (var k = lo; k < tracked.length && tracked[k] <= toMs; k++) {
          final x = (tracked[k] / 1000 - position) * pxPerSec + size.width / 2;
          final h = k % 4 == 0 ? ticks : 3.0;
          canvas.drawRect(Rect.fromLTWH(x, top + waveH, 1, h), paint);
        }
      } else if (bpm != null && bpm > 0) {
        final beat = 60 / bpm;
        final offset = lane.beatOffset ?? 0;
        final from = timeAt(0), to = timeAt(size.width);
        var n = ((from - offset) / beat).ceil();
        final paint = Paint()..color = DjPro.tick;
        for (var t = offset + n * beat; t <= to; t = offset + ++n * beat) {
          if (t < 0) continue;
          final x = (t - position) * pxPerSec + size.width / 2;
          final h = n % 4 == 0 ? ticks : 3.0;
          canvas.drawRect(Rect.fromLTWH(x, top + waveH, 1, h), paint);
        }
      }
    }
    canvas.drawRect(
      Rect.fromLTWH(0, laneH - .5, size.width, 1),
      Paint()..color = DjPro.seam,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width / 2 - .5, 0, 1, size.height),
      Paint()..color = DjPro.white,
    );
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      !identical(old.lanes, lanes) || old.playheads != playheads;
}

/// Overview of the whole track in the deck header (150 bars): the played
/// part at 45 %, a white cursor, the cue as an amber triangle. A click or a
/// drag moves the position.
class DjOverview extends StatelessWidget {
  const DjOverview({
    super.key,
    required this.index,
    required this.values,
    required this.duration,
    required this.cue,
    required this.playheads,
    this.onSeek,
    this.height = 18,
    this.bars = 150,
    this.floor = 0,
    this.gap = .6,
  });
  final int index;
  final List<double> values;
  final Duration duration, cue;
  final DjPlayheads playheads;
  final ValueChanged<Duration>? onSeek;
  final double height;

  /// Bars across, the smallest bar (share of the height) and the space
  /// between bars: the phone's mockup draws 90 joined bars of 15 % at least.
  final int bars;
  final double floor, gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      void at(Offset p) {
        if (onSeek == null || duration <= Duration.zero) return;
        final x = (p.dx / box.maxWidth).clamp(0.0, 1.0);
        onSeek!(duration * x);
      }

      return MouseRegion(
        cursor: onSeek == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          onTapDown: (d) => at(d.localPosition),
          onHorizontalDragUpdate: (d) => at(d.localPosition),
          child: CustomPaint(
            size: Size(box.maxWidth, height),
            painter: _OverviewPainter(
              index: index,
              values: values,
              duration: duration.inMilliseconds / 1000,
              cue: cue.inMilliseconds / 1000,
              playheads: playheads,
              bars: bars,
              floor: floor,
              gap: gap,
            ),
          ),
        ),
      );
    },
  );
}

class _OverviewPainter extends CustomPainter {
  _OverviewPainter({
    required this.index,
    required this.values,
    required this.duration,
    required this.cue,
    required this.playheads,
    required this.bars,
    required this.floor,
    required this.gap,
  }) : super(repaint: playheads);
  final int index;
  final List<double> values;
  final double duration, cue;
  final DjPlayheads playheads;
  final int bars;
  final double floor, gap;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = DjPro.strip);
    final progress = duration <= 0
        ? 0.0
        : (playheads.seconds(index) / duration).clamp(0.0, 1.0);
    final w = size.width / bars;
    final mid = size.height / 2;
    if (values.isEmpty) {
      canvas.drawRect(
        Rect.fromLTWH(0, mid - .5, size.width, 1),
        Paint()..color = DjPro.dim(index),
      );
    } else {
      final ahead = Paint()..color = DjPro.color(index);
      final played = Paint()..color = DjPro.color(index).withValues(alpha: .45);
      for (var k = 0; k < bars; k++) {
        final from = (k / bars * values.length).floor();
        final to = math.max(from + 1, ((k + 1) / bars * values.length).floor());
        var v = 0.0;
        for (var j = from; j < math.min(to, values.length); j++) {
          v = math.max(v, values[j]);
        }
        final h = math.max(1.0, (floor + (1 - floor) * v) * (size.height - 2));
        canvas.drawRect(
          Rect.fromLTWH(k * w, mid - h / 2, math.max(1, w - gap), h),
          (k + .5) / bars <= progress ? played : ahead,
        );
      }
    }
    if (duration > 0) {
      final x = progress * size.width;
      canvas.drawRect(
        Rect.fromLTWH(x - 1, 0, 2, size.height),
        Paint()..color = DjPro.white,
      );
      final cx = (cue / duration).clamp(0.0, 1.0) * size.width;
      canvas.drawPath(
        Path()
          ..moveTo(cx - 4, 0)
          ..lineTo(cx + 4, 0)
          ..lineTo(cx, 6)
          ..close(),
        Paint()..color = DjPro.warn,
      );
    }
  }

  @override
  bool shouldRepaint(_OverviewPainter old) =>
      old.values != values ||
      old.duration != duration ||
      old.cue != cue ||
      old.index != index ||
      old.bars != bars ||
      old.floor != floor ||
      old.gap != gap;
}

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'dj_analysis.dart';
import 'dj_controller.dart';
import 'dj_deck_view.dart' show djGain;
import 'dj_style.dart';
import 'dj_wave_view.dart';

/// The mixer between the decks (300 px): channel volumes, general volume
/// and fade length, meters, crossfader and « Enchaîner maintenant ».
class DjMixerView extends ConsumerWidget {
  const DjMixerView({super.key, required this.playheads});
  final DjPlayheads playheads;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    DjWave? wave(int i) {
      final id = s.decks[i].track?.id;
      return id == null ? null : ref.watch(djWaveProvider(id)).value;
    }

    final waves = [wave(0), wave(1)];
    return Container(
      decoration: const BoxDecoration(
        color: DjPro.mixer,
        border: Border.symmetric(vertical: BorderSide(color: DjPro.seam)),
      ),
      child: Column(
        children: [
          Container(
            height: 30,
            alignment: Alignment.center,
            color: DjPro.mixerTitle,
            child: Text(
              s.transitioning
                  ? L10n.of(context).djTransition
                  : L10n.of(context).djMixer,
              style: DjPro.cap(
                s.transitioning ? DjPro.deckAStrong : DjPro.label,
                10,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 62,
                    child: _Channel(
                      index: 0,
                      value: s.decks[0].volume,
                      onChanged: (v) => dj.volume(0, v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1C1C1C),
                        border: Border.all(color: DjPro.line),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              DjKnob(
                                label: L10n.of(context).djMaster,
                                value: s.master,
                                format: (v) => '${(v * 100).round()}',
                                onChanged: dj.master,
                              ),
                              DjKnob(
                                label: L10n.of(context).djFade,
                                value: (s.fadeSeconds - 2) / 18,
                                format: (v) => '${(2 + v * 18).round()} s',
                                step: 1 / 18,
                                onChanged: (v) =>
                                    dj.fadeLength((2 + v * 18).roundToDouble()),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: ExcludeSemantics(
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  size: const Size(40, double.infinity),
                                  painter: _MeterPainter(
                                    playheads: playheads,
                                    waves: waves,
                                    gains: [djGain(s, 0), djGain(s, 1)],
                                    playing: [
                                      s.decks[0].snapshot.isPlaying,
                                      s.decks[1].snapshot.isPlaying,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('A', style: DjPro.cap()),
                              const SizedBox(width: 14),
                              Text('B', style: DjPro.cap()),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 62,
                    child: _Channel(
                      index: 1,
                      value: s.decks[1].volume,
                      onChanged: (v) => dj.volume(1, v),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Column(
              children: [
                DjCrossfader(value: s.crossfader, onChanged: dj.crossfade),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'A ${((1 - s.crossfader) * 100).round()} %',
                      style: DjPro.mono(10, c: DjPro.label),
                    ),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          s.transitioning && s.transitionSeconds != null
                              ? (s.shortTransition
                                    ? L10n.of(context).djShortTransition(
                                        s.transitionSeconds!.round(),
                                      )
                                    : L10n.of(context).djFadeSimple(
                                        s.transitionSeconds!.round(),
                                      ))
                              : L10n.of(context)
                                    .djFadeSimple(s.fadeSeconds.round()),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: DjPro.mono(10, c: DjPro.label),
                        ),
                      ),
                    ),
                    Text(
                      'B ${(s.crossfader * 100).round()} %',
                      style: DjPro.mono(10, c: DjPro.label),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DjFlatButton(
                  label: L10n.of(context).djMixNow,
                  height: 28,
                  expand: true,
                  onTap: s.transitioning ? null : dj.next,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Channel extends StatelessWidget {
  const _Channel({
    required this.index,
    required this.value,
    required this.onChanged,
  });
  final int index;
  final double value;
  final ValueChanged<double> onChanged;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('VOL ${DjPro.letter(index)}', style: DjPro.cap()),
      const SizedBox(height: 6),
      Expanded(
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1C1C1C),
            border: Border.all(color: DjPro.line),
            borderRadius: BorderRadius.circular(2),
          ),
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DjVFader(
            value: value,
            onChanged: onChanged,
            label: L10n.of(context).djVolumeHint(DjPro.letter(index)),
            format: (v) => '${(v * 100).round()} %',
            fill: DjPro.color(index),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text('${(value * 100).round()}', style: DjPro.mono(10.5)),
    ],
  );
}

/// Meters A and B, 18 segments: the analysed level at the playing position
/// times the deck's gain (an indication from the analysis, not a
/// measurement of the output). Amber from 13, red from 16.
class _MeterPainter extends CustomPainter {
  _MeterPainter({
    required this.playheads,
    required this.waves,
    required this.gains,
    required this.playing,
  }) : super(repaint: playheads);
  final DjPlayheads playheads;
  final List<DjWave?> waves;
  final List<double> gains;
  final List<bool> playing;

  @override
  void paint(Canvas canvas, Size size) {
    const segments = 18;
    final segH = size.height / segments;
    for (var i = 0; i < 2; i++) {
      final level = playing[i]
          ? djWaveLevelAt(waves[i], playheads.seconds(i)) * gains[i]
          : 0.0;
      final lit = (level * segments).round();
      final x = size.width / 2 + (i == 0 ? -12 : 4);
      for (var k = 0; k < segments; k++) {
        final on = k < lit;
        final color = !on
            ? const Color(0xFF262626)
            : k >= 15
            ? DjPro.danger
            : k >= 12
            ? DjPro.warn
            : DjPro.color(i);
        canvas.drawRect(
          Rect.fromLTWH(x, size.height - (k + 1) * segH + 1, 8, segH - 2),
          Paint()..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MeterPainter o) => true;
}

/// Crossfader 38 px: teal and coral halves whose strength follows the
/// position, cap 20 × 26. A manual move suspends Auto DJ (DJ-12).
class DjCrossfader extends StatelessWidget {
  const DjCrossfader({
    super.key,
    required this.value,
    required this.onChanged,
    this.height = 38,
    this.capWidth = 20,
    this.capHeight = 26,
  });
  final double value;
  final ValueChanged<double> onChanged;
  final double height, capWidth, capHeight;

  @override
  Widget build(BuildContext context) => Semantics(
    slider: true,
    label: 'Crossfader',
    value: _text(value),
    increasedValue: _text((value + .05).clamp(0, 1)),
    decreasedValue: _text((value - .05).clamp(0, 1)),
    onIncrease: () => onChanged((value + .05).clamp(0, 1)),
    onDecrease: () => onChanged((value - .05).clamp(0, 1)),
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            onChanged((value - .05).clamp(0, 1)),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            onChanged((value + .05).clamp(0, 1)),
        const SingleActivator(LogicalKeyboardKey.home): () => onChanged(0),
        const SingleActivator(LogicalKeyboardKey.end): () => onChanged(1),
      },
      child: Focus(
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return LayoutBuilder(
              builder: (context, box) {
                const pad = 14.0;
                void at(Offset p) => onChanged(
                  ((p.dx - pad) / (box.maxWidth - pad * 2)).clamp(0.0, 1.0),
                );
                return MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    onTapDown: (d) => at(d.localPosition),
                    onHorizontalDragUpdate: (d) => at(d.localPosition),
                    child: CustomPaint(
                      size: Size(box.maxWidth, height),
                      painter: _CrossfaderPainter(
                        value,
                        focused,
                        capWidth,
                        capHeight,
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ),
  );
}

String _text(double v) =>
    'A ${((1 - v) * 100).round()} %, B ${(v * 100).round()} %';

class _CrossfaderPainter extends CustomPainter {
  const _CrossfaderPainter(
    this.value,
    this.focused,
    this.capWidth,
    this.capHeight,
  );
  final double value, capWidth, capHeight;
  final bool focused;
  @override
  void paint(Canvas canvas, Size size) {
    const pad = 14.0;
    final box = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(2)),
      Paint()..color = const Color(0xFF1C1C1C),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box.deflate(.5), const Radius.circular(2)),
      Paint()
        ..color = focused ? DjPro.fg2 : DjPro.line
        ..style = PaintingStyle.stroke,
    );
    final y = size.height / 2;
    final w = size.width - pad * 2;
    final x = pad + w * value;
    canvas.drawRect(
      Rect.fromLTWH(pad, y - 2, w / 2, 4),
      Paint()..color = DjPro.deckA.withValues(alpha: .25 + .75 * (1 - value)),
    );
    canvas.drawRect(
      Rect.fromLTWH(pad + w / 2, y - 2, w / 2, 4),
      Paint()..color = DjPro.deckB.withValues(alpha: .25 + .75 * value),
    );
    canvas.drawRect(
      Rect.fromLTWH(pad + w / 2 - .5, y - 7, 1, 14),
      Paint()..color = DjPro.label,
    );
    final cap = Rect.fromCenter(
      center: Offset(x, y),
      width: capWidth,
      height: capHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(cap, const Radius.circular(2)),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF4A4A4A), Color(0xFF2E2E2E)],
        ).createShader(cap),
    );
    canvas.drawRect(
      Rect.fromLTWH(x - .5, cap.top + 4, 1, cap.height - 8),
      Paint()..color = DjPro.fg,
    );
    final text = TextPainter(textDirection: TextDirection.ltr);
    for (final (label, left) in [('A', 3.0), ('B', size.width - 10)]) {
      text.text = TextSpan(
        text: label,
        style: DjPro.text(
          10,
          weight: 700,
          c: label == 'A' ? DjPro.deckA : DjPro.deckB,
        ),
      );
      text.layout();
      text.paint(canvas, Offset(left, y - text.height / 2));
    }
  }

  @override
  bool shouldRepaint(_CrossfaderPainter o) =>
      o.value != value || o.focused != focused;
}

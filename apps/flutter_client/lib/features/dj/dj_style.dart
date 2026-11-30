import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';

/// Surfaces, greys and deck colours of the DJ screen (handoff
/// `design/design_handoff_dj_familial`, README « Tokens »). Teal is deck A,
/// coral deck B, never a selection: selections are grey. Amber and red are
/// for exceptions only.
abstract final class DjPro {
  static const strip = Color(0xFF0C0C0C);
  static const jogFace = Color(0xFF0D0D0D);
  static const bar = Color(0xFF101010);
  static const bg = Color(0xFF141414);
  static const box = Color(0xFF161616);
  static const deckHead = Color(0xFF181818);
  static const row = Color(0xFF191919);
  static const mixerTitle = Color(0xFF1A1A1A);
  static const rowAlt = Color(0xFF1C1C1C);
  static const deck = Color(0xFF1E1E1E);
  static const mixer = Color(0xFF232323);
  static const tabActive = Color(0xFF262626);
  static const button = Color(0xFF2A2A2A);
  static const line = Color(0xFF2A2A2A);
  static const border = Color(0xFF333333);
  static const lineStrong = Color(0xFF3A3A3A);
  static const seam = Color(0xFF0E0E0E);
  static const slot = Color(0xFF050505);
  static const tick = Color(0xFF5A5A5A);

  // Four levels of text, plus white titles.
  static const white = Color(0xFFFFFFFF);
  static const fg = Color(0xFFE0E0E0);
  static const fg2 = Color(0xFFA8A8A8);
  static const label = Color(0xFF8C8C8C);
  static const off = Color(0xFF6E6E6E);
  static const disabled = Color(0xFF5E5E5E);

  static const deckA = Color(0xFF35C9BD), deckAStrong = Color(0xFF5FE0D5);
  static const deckASubtle = Color(0xFF1F3A3C), deckAInk = Color(0xFF062320);
  static const deckADim = Color(0xFF1D6E68), deckAHi = Color(0xFF7FEAE1);
  static const deckB = Color(0xFFFF7A45), deckBStrong = Color(0xFFFF9166);
  static const deckBSubtle = Color(0xFF3A2620), deckBInk = Color(0xFF1F0C03);
  static const deckBDim = Color(0xFF8A3F22), deckBHi = Color(0xFFFFB591);
  static const warn = Color(0xFFE8B04B), danger = Color(0xFFF07070);
  static const warnBg = Color(0xFF2B2616), warnBorder = Color(0xFF4A3F1F);
  static const destructive = Color(0xFFE05A5A);

  static Color color(int i) => i == 0 ? deckA : deckB;
  static Color strong(int i) => i == 0 ? deckAStrong : deckBStrong;
  static Color subtle(int i) => i == 0 ? deckASubtle : deckBSubtle;
  static Color ink(int i) => i == 0 ? deckAInk : deckBInk;
  static Color dim(int i) => i == 0 ? deckADim : deckBDim;
  static Color hi(int i) => i == 0 ? deckAHi : deckBHi;
  static String letter(int i) => i == 0 ? 'A' : 'B';

  /// Capitals label: 9.5 px, 700, tracking .1 em.
  static TextStyle cap([Color c = label, double size = 9.5]) =>
      MmType.overline.copyWith(
        fontSize: size,
        height: 1.2,
        letterSpacing: size * .1,
        fontWeight: FontWeight.w700,
        fontVariations: const [FontVariation.weight(700)],
        color: c,
      );

  static TextStyle text(
    double size, {
    Color c = fg,
    int weight = 500,
    double tracking = 0,
  }) => MmType.body.copyWith(
    fontSize: size,
    height: 1.25,
    fontWeight: FontWeight.values[(weight ~/ 100) - 1],
    fontVariations: [FontVariation.weight(weight.toDouble())],
    letterSpacing: tracking * size,
    color: c,
  );

  static TextStyle mono(double size, {Color c = fg, bool bold = false}) =>
      MmType.monoStyle(size: size, weight: bold ? 700 : 500, color: c);
}

/// m:ss, or m:ss.d with [tenths].
String djTime(Duration d, {bool tenths = false}) {
  final ms = d.inMilliseconds < 0 ? 0 : d.inMilliseconds;
  final s = ms ~/ 1000;
  final base = '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  return tenths ? '$base.${(ms % 1000) ~/ 100}' : base;
}

/// Hover state for the flat controls.
mixin _Hover<T extends StatefulWidget> on State<T> {
  bool hover = false;
  Widget hoverable(Widget child, {bool enabled = true}) => MouseRegion(
    cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
    onEnter: (_) => setState(() => hover = true),
    onExit: (_) => setState(() => hover = false),
    child: child,
  );
}

/// Bar button: 24 px, radius 3, border #333, #1C1C1C, hover #262626.
class DjFlatButton extends StatefulWidget {
  const DjFlatButton({
    super.key,
    required this.label,
    this.onTap,
    this.muted = false,
    this.height = 24,
    this.expand = false,
    this.fontSize = 11,
    this.semanticLabel,
    this.color,
    this.padding = 10,
  });
  final String label;
  final VoidCallback? onTap;
  final bool muted, expand;
  final double height, fontSize, padding;
  final String? semanticLabel;

  /// Text colour override (exceptions only: the destructive action).
  final Color? color;
  @override
  State<DjFlatButton> createState() => _DjFlatButtonState();
}

class _DjFlatButtonState extends State<DjFlatButton> with _Hover {
  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel ?? widget.label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: enabled,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onTap?.call(),
          ),
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return hoverable(
              enabled: enabled,
              GestureDetector(
                onTap: widget.onTap,
                child: Container(
                  height: widget.height,
                  width: widget.expand ? double.infinity : null,
                  padding: EdgeInsets.symmetric(horizontal: widget.padding),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: hover && enabled
                        ? DjPro.tabActive
                        : const Color(0xFF1C1C1C),
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(
                      color: focused ? DjPro.fg2 : DjPro.border,
                    ),
                  ),
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DjPro.text(
                      widget.fontSize,
                      weight: 700,
                      tracking: .04,
                      c: !enabled
                          ? DjPro.disabled
                          : widget.color ??
                                (widget.muted ? DjPro.fg2 : DjPro.fg),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Segmented choice (MANUEL | AUTO DJ, RESPECTER MA FILE | COMPLÉTER
/// AUTO). [activeBg]/[activeFg] per segment; grey by default.
class DjSegment extends StatelessWidget {
  const DjSegment({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.height = 24,
    this.activeBg,
    this.activeFg,
    this.expand = false,
    this.fontSize = 11,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int>? onChanged;
  final double height, fontSize;
  final List<Color>? activeBg, activeFg;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    Widget segment(int i) {
      final on = i == selected;
      final child = Semantics(
        button: true,
        selected: on,
        label: labels[i],
        excludeSemantics: true,
        child: MouseRegion(
          cursor: onChanged == null
              ? MouseCursor.defer
              : SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onChanged == null ? null : () => onChanged!(i),
            child: Container(
              height: height - 2,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              color: on
                  ? (activeBg?[i] ?? DjPro.lineStrong)
                  : const Color(0xFF1C1C1C),
              child: Text(
                labels[i],
                maxLines: 1,
                style: DjPro.text(
                  fontSize,
                  weight: 700,
                  tracking: .04,
                  c: on ? (activeFg?[i] ?? DjPro.white) : DjPro.fg2,
                ),
              ),
            ),
          ),
        ),
      );
      return expand ? Expanded(child: child) : child;
    }

    return Container(
      height: height,
      decoration: BoxDecoration(
        border: Border.all(color: DjPro.border),
        borderRadius: BorderRadius.circular(3),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            for (var i = 0; i < labels.length; i++) ...[
              if (i > 0) Container(width: 1, color: DjPro.border),
              segment(i),
            ],
          ],
        ),
      ),
    );
  }
}

/// Section title between two rules: « ——— ÉTAT ——— ».
class DjSectionTitle extends StatelessWidget {
  const DjSectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Expanded(child: Container(height: 1, color: DjPro.border)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(text, style: DjPro.cap()),
        ),
        Expanded(child: Container(height: 1, color: DjPro.border)),
      ],
    ),
  );
}

/// Keyboard steps shared by the faders and knobs: arrows ±[step], Page
/// ±4 steps, Home/End to the ends.
Map<ShortcutActivator, VoidCallback> _sliderKeys(
  double value,
  ValueChanged<double>? onChanged, {
  double step = .02,
}) {
  if (onChanged == null) return const {};
  void to(double v) => onChanged(v.clamp(0.0, 1.0));
  return {
    const SingleActivator(LogicalKeyboardKey.arrowUp): () => to(value + step),
    const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
        to(value + step),
    const SingleActivator(LogicalKeyboardKey.arrowDown): () => to(value - step),
    const SingleActivator(LogicalKeyboardKey.arrowLeft): () => to(value - step),
    const SingleActivator(LogicalKeyboardKey.pageUp): () =>
        to(value + step * 4),
    const SingleActivator(LogicalKeyboardKey.pageDown): () =>
        to(value - step * 4),
    const SingleActivator(LogicalKeyboardKey.home): () => to(0),
    const SingleActivator(LogicalKeyboardKey.end): () => to(1),
  };
}

/// Accessible, focusable frame of a fader or knob.
class _SliderFrame extends StatelessWidget {
  const _SliderFrame({
    required this.label,
    required this.format,
    required this.value,
    required this.onChanged,
    required this.child,
    this.step = .02,
  });
  final String label;
  final String Function(double value) format;
  final double value, step;
  final ValueChanged<double>? onChanged;
  final Widget Function(bool focused) child;

  @override
  Widget build(BuildContext context) => Semantics(
    slider: true,
    label: label,
    value: format(value),
    increasedValue: format((value + step).clamp(0.0, 1.0)),
    decreasedValue: format((value - step).clamp(0.0, 1.0)),
    enabled: onChanged != null,
    onIncrease: onChanged == null
        ? null
        : () => onChanged!((value + step).clamp(0, 1)),
    onDecrease: onChanged == null
        ? null
        : () => onChanged!((value - step).clamp(0, 1)),
    child: CallbackShortcuts(
      bindings: _sliderKeys(value, onChanged, step: step),
      child: Focus(
        canRequestFocus: onChanged != null,
        child: Builder(builder: (context) => child(Focus.of(context).hasFocus)),
      ),
    ),
  );
}

/// Horizontal fader (general volume): track [trackWidth] px, thumb 8 × 14.
class DjHFader extends StatelessWidget {
  const DjHFader({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    required this.format,
    this.trackWidth = 110,
  });
  final double value, trackWidth;
  final ValueChanged<double>? onChanged;
  final String label;
  final String Function(double value) format;

  @override
  Widget build(BuildContext context) => _SliderFrame(
    label: label,
    format: format,
    value: value,
    onChanged: onChanged,
    child: (focused) {
      void at(Offset local) =>
          onChanged?.call((local.dx / trackWidth).clamp(0.0, 1.0));
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTapDown: (d) => at(d.localPosition),
          onHorizontalDragUpdate: (d) => at(d.localPosition),
          child: SizedBox(
            width: trackWidth,
            height: 20,
            child: CustomPaint(painter: _HFaderPainter(value, focused)),
          ),
        ),
      );
    },
  );
}

class _HFaderPainter extends CustomPainter {
  const _HFaderPainter(this.value, this.focused);
  final double value;
  final bool focused;
  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, y - 1.5, size.width, 3),
        const Radius.circular(1.5),
      ),
      Paint()..color = DjPro.slot,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, y - 1.5, size.width * value, 3),
      Paint()..color = DjPro.label,
    );
    final x = (size.width * value).clamp(4.0, size.width - 4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y), width: 8, height: 14),
        const Radius.circular(2),
      ),
      Paint()..color = focused ? DjPro.white : DjPro.fg,
    );
  }

  @override
  bool shouldRepaint(_HFaderPainter o) =>
      o.value != value || o.focused != focused;
}

/// Vertical fader (tempo, channel volume): slot 3 px, cap 22 px; the top is
/// 1. [fill] colours the part below the cap; [centerMark] draws the 0 line.
class DjVFader extends StatelessWidget {
  const DjVFader({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    required this.format,
    this.fill,
    this.centerMark = false,
    this.width = 44,
  });
  final double value, width;
  final ValueChanged<double>? onChanged;
  final String label;
  final String Function(double value) format;
  final Color? fill;
  final bool centerMark;

  @override
  Widget build(BuildContext context) => _SliderFrame(
    label: label,
    format: format,
    value: value,
    onChanged: onChanged,
    step: centerMark ? 1 / 120 : .02,
    child: (focused) => LayoutBuilder(
      builder: (context, box) {
        void at(Offset local) {
          const pad = 11.0;
          final h = box.maxHeight - pad * 2;
          onChanged?.call((1 - (local.dy - pad) / h).clamp(0.0, 1.0));
        }

        return MouseRegion(
          cursor: onChanged == null
              ? MouseCursor.defer
              : SystemMouseCursors.click,
          child: GestureDetector(
            onTapDown: onChanged == null ? null : (d) => at(d.localPosition),
            onVerticalDragUpdate: onChanged == null
                ? null
                : (d) => at(d.localPosition),
            child: SizedBox(
              width: width,
              height: box.maxHeight,
              child: CustomPaint(
                painter: _VFaderPainter(
                  value,
                  fill,
                  centerMark,
                  focused,
                  onChanged != null,
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _VFaderPainter extends CustomPainter {
  const _VFaderPainter(
    this.value,
    this.fill,
    this.centerMark,
    this.focused,
    this.enabled,
  );
  final double value;
  final Color? fill;
  final bool centerMark, focused, enabled;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 11.0;
    final cx = size.width / 2;
    final h = size.height - pad * 2;
    // Scale marks on both sides.
    final mark = Paint()..color = const Color(0xFF3A3A3A);
    for (var i = 0; i <= 10; i++) {
      final y = pad + h * i / 10;
      final long = i == 5 || i == 0 || i == 10;
      canvas.drawRect(
        Rect.fromLTWH(cx - 12 - (long ? 4 : 2), y - .5, long ? 6 : 4, 1),
        mark,
      );
      canvas.drawRect(Rect.fromLTWH(cx + 12, y - .5, long ? 6 : 4, 1), mark);
    }
    canvas.drawRect(
      Rect.fromLTWH(cx - 1.5, pad, 3, h),
      Paint()..color = DjPro.slot,
    );
    final y = pad + h * (1 - value);
    if (fill != null && enabled) {
      canvas.drawRect(
        Rect.fromLTWH(cx - 1.5, y, 3, pad + h - y),
        Paint()..color = fill!,
      );
    }
    if (centerMark) {
      canvas.drawRect(
        Rect.fromLTWH(cx - 9, pad + h / 2 - .5, 18, 1),
        Paint()..color = DjPro.label,
      );
    }
    final cap = Rect.fromCenter(center: Offset(cx, y), width: 22, height: 14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(cap, const Radius.circular(2)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: enabled
              ? const [Color(0xFF4A4A4A), Color(0xFF2E2E2E)]
              : const [Color(0xFF2A2A2A), Color(0xFF222222)],
        ).createShader(cap),
    );
    canvas.drawRect(
      Rect.fromLTWH(cap.left + 3, y - .5, cap.width - 6, 1),
      Paint()..color = enabled ? DjPro.fg : DjPro.off,
    );
    if (focused) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(cap.inflate(2), const Radius.circular(3)),
        Paint()
          ..color = DjPro.fg2
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_VFaderPainter o) =>
      o.value != value ||
      o.fill != fill ||
      o.focused != focused ||
      o.enabled != enabled;
}

/// Knob (GÉNÉRAL, FONDU): rotation −135° → +135°, vertical drag, 160 px =
/// the whole course.
class DjKnob extends StatefulWidget {
  const DjKnob({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    required this.format,
    this.step = .02,
  });
  final double value, step;
  final ValueChanged<double> onChanged;
  final String label;
  final String Function(double value) format;
  @override
  State<DjKnob> createState() => _DjKnobState();
}

class _DjKnobState extends State<DjKnob> {
  double _start = 0, _startY = 0;
  @override
  Widget build(BuildContext context) => _SliderFrame(
    label: widget.label,
    format: widget.format,
    value: widget.value,
    onChanged: widget.onChanged,
    step: widget.step,
    child: (focused) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.resizeUpDown,
          child: GestureDetector(
            onVerticalDragStart: (d) {
              _start = widget.value;
              _startY = d.globalPosition.dy;
            },
            onVerticalDragUpdate: (d) => widget.onChanged(
              (_start + (_startY - d.globalPosition.dy) / 160).clamp(0.0, 1.0),
            ),
            child: SizedBox.square(
              dimension: 50,
              child: CustomPaint(painter: _KnobPainter(widget.value, focused)),
            ),
          ),
        ),
        const SizedBox(height: 4),
        // Long words (other languages) shrink rather than push the knob
        // out of the mixer.
        SizedBox(
          width: 66,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              widget.label.toUpperCase(),
              maxLines: 1,
              style: DjPro.cap(),
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(widget.format(widget.value), style: DjPro.mono(10.5)),
      ],
    ),
  );
}

class _KnobPainter extends CustomPainter {
  const _KnobPainter(this.value, this.focused);
  final double value;
  final bool focused;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(
      c,
      25,
      Paint()..color = focused ? DjPro.fg2 : DjPro.border,
    );
    canvas.drawCircle(c, 24, Paint()..color = DjPro.mixerTitle);
    canvas.drawCircle(
      c,
      21,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.2, -.3),
          colors: [Color(0xFF4A4A4A), Color(0xFF262626)],
        ).createShader(Rect.fromCircle(center: c, radius: 21)),
    );
    final a = (-135 + value * 270) * math.pi / 180 - math.pi / 2;
    final dir = Offset(math.cos(a), math.sin(a));
    canvas.drawLine(
      c + dir * 4,
      c + dir * 17,
      Paint()
        ..color = DjPro.fg
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_KnobPainter o) =>
      o.value != value || o.focused != focused;
}

/// Transport button 70 × 38 (CUE, SYNC). A [warningBadge] marks a disabled
/// capability with the amber « ! ».
class DjTransportButton extends StatefulWidget {
  const DjTransportButton({
    super.key,
    required this.label,
    this.onTap,
    this.warningBadge = false,
    this.semanticLabel,
    this.width = 70,
    this.height = 38,
  });
  final String label;
  final VoidCallback? onTap;
  final bool warningBadge;
  final String? semanticLabel;
  final double width, height;
  @override
  State<DjTransportButton> createState() => _DjTransportButtonState();
}

class _DjTransportButtonState extends State<DjTransportButton> with _Hover {
  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel ?? widget.label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: enabled,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onTap?.call(),
          ),
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                hoverable(
                  enabled: enabled,
                  GestureDetector(
                    onTap: widget.onTap,
                    child: Container(
                      width: widget.width,
                      height: widget.height,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: !enabled
                            ? const Color(0xFF1A1A1A)
                            : hover
                            ? DjPro.border
                            : DjPro.button,
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(
                          color: focused
                              ? DjPro.fg2
                              : enabled
                              ? DjPro.lineStrong
                              : const Color(0xFF2E2E2E),
                        ),
                      ),
                      child: Text(
                        widget.label,
                        style: DjPro.text(
                          12,
                          weight: 700,
                          tracking: .06,
                          c: enabled ? DjPro.fg : DjPro.disabled,
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.warningBadge)
                  Positioned(
                    top: -6,
                    right: -4,
                    child: Container(
                      width: 14,
                      height: 14,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: DjPro.warn,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Text(
                        '!',
                        style: DjPro.text(
                          10,
                          weight: 700,
                          c: const Color(0xFF1A1204),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Play/pause 70 × 38: filled with the deck colour while it plays.
class DjPlayButton extends StatefulWidget {
  const DjPlayButton({
    super.key,
    required this.index,
    required this.playing,
    this.onTap,
    this.width = 70,
    this.height = 38,
  });
  final int index;
  final bool playing;
  final VoidCallback? onTap;
  final double width, height;
  @override
  State<DjPlayButton> createState() => _DjPlayButtonState();
}

class _DjPlayButtonState extends State<DjPlayButton> with _Hover {
  @override
  Widget build(BuildContext context) {
    final i = widget.index;
    final enabled = widget.onTap != null;
    final label =
        '${widget.playing ? 'Pause' : 'Lecture'}, platine ${DjPro.letter(i)}';
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: enabled,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onTap?.call(),
          ),
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return hoverable(
              enabled: enabled,
              GestureDetector(
                onTap: widget.onTap,
                child: Container(
                  width: widget.width,
                  height: widget.height,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: widget.playing
                        ? DjPro.color(i)
                        : !enabled
                        ? const Color(0xFF1A1A1A)
                        : hover
                        ? DjPro.border
                        : DjPro.button,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(
                      color: focused
                          ? DjPro.white
                          : widget.playing
                          ? DjPro.color(i)
                          : DjPro.lineStrong,
                    ),
                  ),
                  child: Icon(
                    widget.playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 24,
                    color: widget.playing
                        ? DjPro.ink(i)
                        : enabled
                        ? DjPro.strong(i)
                        : DjPro.disabled,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Small square icon button of the lists (monter, retirer, +, A, B).
class DjMiniButton extends StatefulWidget {
  const DjMiniButton({
    super.key,
    this.icon,
    this.text,
    required this.tooltip,
    this.onTap,
    this.size = 22,
    this.color,
  });
  final IconData? icon;
  final String? text;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  final Color? color;
  @override
  State<DjMiniButton> createState() => _DjMiniButtonState();
}

class _DjMiniButtonState extends State<DjMiniButton> with _Hover {
  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final fg = !enabled ? DjPro.disabled : widget.color ?? DjPro.fg2;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.tooltip,
        excludeSemantics: true,
        child: FocusableActionDetector(
          enabled: enabled,
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => widget.onTap?.call(),
            ),
          },
          child: Builder(
            builder: (context) {
              final focused = Focus.of(context).hasFocus;
              return hoverable(
                enabled: enabled,
                GestureDetector(
                  onTap: widget.onTap,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: hover && enabled
                          ? DjPro.lineStrong
                          : widget.text != null
                          ? DjPro.button
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(2),
                      border: focused
                          ? Border.all(color: DjPro.fg2)
                          : widget.text != null
                          ? Border.all(color: DjPro.lineStrong)
                          : null,
                    ),
                    child: widget.icon != null
                        ? Icon(widget.icon, size: 14, color: fg)
                        : Text(
                            widget.text!,
                            style: DjPro.text(10.5, weight: 700, c: fg),
                          ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Horizontal fader for fingers (phone): 44 dp high, thumb 14 × 28, the
/// part before the thumb in [fill]; [centerMark] draws the middle (tempo 0).
class DjTouchFader extends StatelessWidget {
  const DjTouchFader({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    required this.format,
    this.fill,
    this.centerMark = false,
  });
  final double value;
  final ValueChanged<double>? onChanged;
  final String label;
  final String Function(double value) format;
  final Color? fill;
  final bool centerMark;

  @override
  Widget build(BuildContext context) => _SliderFrame(
    label: label,
    format: format,
    value: value,
    onChanged: onChanged,
    step: centerMark ? 1 / 120 : .02,
    child: (focused) => LayoutBuilder(
      builder: (context, box) {
        const pad = 10.0;
        void at(Offset p) => onChanged?.call(
          ((p.dx - pad) / (box.maxWidth - pad * 2)).clamp(0.0, 1.0),
        );
        return GestureDetector(
          onTapDown: onChanged == null ? null : (d) => at(d.localPosition),
          onHorizontalDragUpdate: onChanged == null
              ? null
              : (d) => at(d.localPosition),
          child: CustomPaint(
            size: Size(box.maxWidth, 44),
            painter: _TouchFaderPainter(
              value,
              fill,
              centerMark,
              focused,
              onChanged != null,
            ),
          ),
        );
      },
    ),
  );
}

class _TouchFaderPainter extends CustomPainter {
  const _TouchFaderPainter(
    this.value,
    this.fill,
    this.centerMark,
    this.focused,
    this.enabled,
  );
  final double value;
  final Color? fill;
  final bool centerMark, focused, enabled;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 10.0;
    final y = size.height / 2;
    final w = size.width - pad * 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pad, y - 2, w, 4),
        const Radius.circular(2),
      ),
      Paint()..color = DjPro.slot,
    );
    final x = pad + w * value;
    if (fill != null && enabled) {
      canvas.drawRect(
        Rect.fromLTWH(pad, y - 2, x - pad, 4),
        Paint()..color = fill!,
      );
    }
    if (centerMark) {
      canvas.drawRect(
        Rect.fromLTWH(pad + w / 2 - .5, y - 8, 1, 16),
        Paint()..color = DjPro.label,
      );
    }
    final cap = Rect.fromCenter(center: Offset(x, y), width: 14, height: 28);
    canvas.drawRRect(
      RRect.fromRectAndRadius(cap, const Radius.circular(2)),
      Paint()
        ..shader = LinearGradient(
          colors: enabled
              ? const [Color(0xFF4A4A4A), Color(0xFF2E2E2E)]
              : const [Color(0xFF2A2A2A), Color(0xFF222222)],
        ).createShader(cap),
    );
    canvas.drawRect(
      Rect.fromLTWH(x - .5, cap.top + 5, 1, cap.height - 10),
      Paint()..color = enabled ? DjPro.fg : DjPro.off,
    );
    if (focused) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(cap.inflate(2), const Radius.circular(3)),
        Paint()
          ..color = DjPro.fg2
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_TouchFaderPainter o) =>
      o.value != value ||
      o.fill != fill ||
      o.focused != focused ||
      o.enabled != enabled;
}

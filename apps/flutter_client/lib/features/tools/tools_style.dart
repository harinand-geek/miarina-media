import 'package:material_ui/material_ui.dart';

import '../../design/mm_icons.g.dart';
import '../../design/widgets/pressable.dart';

// Outils PC, proposition B (design/proposition-convertir-pro/maquette-b.html,
// chosen by the owner on 2026-11-30): graphite greys, one accent kept for
// the main action, the selection and progress; Windows' own type; quiet
// monochrome icons. A workspace of its own, like DJ familial.

abstract final class Tk {
  static const bg = Color(0xFF18191B);
  static const panel = Color(0xFF1E1F22);
  static const rail = Color(0xFF1A1B1D);
  static const raised = Color(0xFF242528);
  static const pop = Color(0xFF2A2B2F);
  static const popItem = Color(0xFF34363B);
  static const popHover = Color(0xFF303236);
  static const input = Color(0xFF151618);
  static const bar = Color(0xFF131416);
  static const hair = Color(0xFF2A2B2E);
  static const line = Color(0xFF333438);
  static const strong = Color(0xFF404146);
  static const popLine = Color(0xFF35363B);
  static const fg = Color(0xFFECEDEE);
  static const fg2 = Color(0xFFB4B6BB);
  static const fg3 = Color(0xFF8A8D93);
  static const fg4 = Color(0xFF62656B);
  static const accent = Color(0xFF35C9BD);
  static const accentInk = Color(0xFF062320);
  static const sel = Color(0x1735C9BD);
  static const selLine = Color(0x8C35C9BD);
  static const rowHover = Color(0xFF1C1D20);
  static const ok = Color(0xFF5BC98B);
  static const danger = Color(0xFFF07070);
  static const video = Color(0xFF35C9BD);
  static const audio = Color(0xFFFF8A5B);
  static const image = Color(0xFFE2B358);

  /// Windows' own type (Segoe UI Variable), Manrope where it is absent.
  static const family = 'Segoe UI Variable Text';
  static const fallback = ['Segoe UI', 'Manrope'];

  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color c = fg,
    double? height,
  }) => TextStyle(
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontSize: size,
    fontWeight: weight,
    color: c,
    height: height,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// A Tk button: [primary] (the accent, once per screen), plain, or
/// [quiet] (no frame until hovered).
class TkButton extends StatelessWidget {
  const TkButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.primary = false,
    this.quiet = false,
    this.height = 30,
    this.danger = false,
    this.tooltip,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool primary, quiet, danger;
  final double height;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = primary ? Tk.accentInk : (danger ? Tk.danger : Tk.fg);
    final iconColor = primary ? Tk.accentInk : (danger ? Tk.danger : Tk.fg2);
    return Pressable(
      onTap: onTap,
      tooltip: tooltip,
      semanticLabel: label,
      hoverColor: primary ? null : Tk.raised,
      borderRadius: BorderRadius.circular(5),
      child: Opacity(
        opacity: enabled ? 1 : .45,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: height >= 36 ? 18 : 12),
          decoration: BoxDecoration(
            color: primary
                ? Tk.accent
                : quiet
                ? Colors.transparent
                : Tk.raised,
            borderRadius: BorderRadius.circular(5),
            border: quiet
                ? null
                : Border.all(color: primary ? Tk.accent : Tk.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: iconColor),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tk.text(
                    height >= 36 ? 13.5 : 13,
                    weight: primary ? FontWeight.w600 : FontWeight.w500,
                    c: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A 15 px check box with its label.
class TkCheck extends StatelessWidget {
  const TkCheck({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: () => onChanged(!value),
    semanticLabel: label,
    selected: value,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 15,
          height: 15,
          decoration: BoxDecoration(
            color: value ? Tk.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: value ? Tk.accent : Tk.strong),
          ),
          child: value
              ? const Icon(PhosphorRegular.check, size: 11, color: Tk.accentInk)
              : null,
        ),
        const SizedBox(width: 8),
        Text(label, style: Tk.text(12.5, c: Tk.fg2)),
      ],
    ),
  );
}

/// A field that opens a chooser: [leading], its value, a caret.
class TkSelectBox extends StatelessWidget {
  const TkSelectBox({
    super.key,
    required this.label,
    required this.onTap,
    this.leading,
    this.sub,
    this.height = 32,
    this.width,
    this.semanticLabel,
    this.ground = Tk.input,
  });

  final String label;
  final String? sub;
  final Widget? leading;
  final VoidCallback? onTap;
  final double height;
  final double? width;
  final String? semanticLabel;
  final Color ground;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: semanticLabel ?? label,
    borderRadius: BorderRadius.circular(5),
    child: Container(
      height: height,
      width: width,
      padding: EdgeInsets.only(left: leading == null ? 10 : 6, right: 8),
      decoration: BoxDecoration(
        color: ground,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: Tk.line),
      ),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 9)],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tk.text(12.5, weight: FontWeight.w500),
                ),
                if (sub != null)
                  Text(
                    sub!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tk.text(11.5, c: Tk.fg3),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(PhosphorRegular.caretDown, size: 13, color: Tk.fg4),
        ],
      ),
    ),
  );
}

/// The kind of a format, for its icon's edge.
enum TkKind { video, audio, image }

/// A quiet document with its format in small capitals and a thin colour
/// edge (video, audio, image): Miarina's file-icon family.
class TkFormatIcon extends StatelessWidget {
  const TkFormatIcon({
    super.key,
    required this.format,
    required this.kind,
    this.large = false,
  });

  final String format;
  final TkKind kind;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final w = large ? 32.0 : 26.0, h = large ? 40.0 : 32.0;
    return SizedBox(
      width: w,
      height: h,
      child: CustomPaint(
        painter: _DocPainter(switch (kind) {
          TkKind.video => Tk.video,
          TkKind.audio => Tk.audio,
          TkKind.image => Tk.image,
        }),
        child: Padding(
          padding: EdgeInsets.only(bottom: large ? 9 : 7),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Text(
              format.toUpperCase(),
              maxLines: 1,
              style: Tk.text(
                format.length > 3 ? (large ? 7.5 : 6.5) : (large ? 8.5 : 7.5),
                weight: FontWeight.w700,
                c: const Color(0xFFD9DADD),
              ).copyWith(letterSpacing: .2),
            ),
          ),
        ),
      ),
    );
  }
}

class _DocPainter extends CustomPainter {
  const _DocPainter(this.edge);
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final fold = size.width * .3;
    final body = Path()
      ..moveTo(3, .5)
      ..lineTo(size.width - fold, .5)
      ..lineTo(size.width - .5, fold)
      ..lineTo(size.width - .5, size.height - 3)
      ..arcToPoint(
        Offset(size.width - 3, size.height - .5),
        radius: const Radius.circular(2.5),
      )
      ..lineTo(3, size.height - .5)
      ..arcToPoint(
        Offset(.5, size.height - 3),
        radius: const Radius.circular(2.5),
      )
      ..lineTo(.5, 3)
      ..arcToPoint(const Offset(3, .5), radius: const Radius.circular(2.5))
      ..close();
    canvas.drawPath(body, Paint()..color = const Color(0xFF2B2D31));
    canvas.drawPath(
      body,
      Paint()
        ..color = const Color(0xFF55585E)
        ..style = PaintingStyle.stroke,
    );
    final corner = Path()
      ..moveTo(size.width - fold, .5)
      ..lineTo(size.width - fold, fold - 2)
      ..quadraticBezierTo(size.width - fold, fold, size.width - fold + 2, fold)
      ..lineTo(size.width - .5, fold)
      ..close();
    canvas.drawPath(corner, Paint()..color = const Color(0xFF3A3C41));
    canvas.drawPath(
      corner,
      Paint()
        ..color = const Color(0xFF55585E)
        ..style = PaintingStyle.stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(4, size.height - 5, size.width - 8, 2),
        const Radius.circular(1),
      ),
      Paint()..color = edge,
    );
  }

  @override
  bool shouldRepaint(_DocPainter old) => old.edge != edge;
}

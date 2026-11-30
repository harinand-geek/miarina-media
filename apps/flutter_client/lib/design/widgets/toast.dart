import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// A short message at the bottom of the window: the app's own surface
/// (the theme's snack bars), a close cross, and gone after [duration]
/// even with an action (a snack bar with an action otherwise stays until
/// it is closed). [lift] raises it above a screen's own bottom action bar
/// so it never covers its buttons.
void showMmToast(
  BuildContext context,
  String text, {
  IconData? icon,
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 4),
  double lift = 0,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final c = MmColors.of(context);
  final inset = Theme.of(context).snackBarTheme.insetPadding;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: duration,
        persist: false,
        action: action,
        margin: lift > 0 && inset != null
            ? inset.copyWith(bottom: inset.bottom + lift)
            : null,
        content: Row(
          children: [
            if (icon != null) ...[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: c.coralSubtle,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 16, color: c.coral),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
}

/// Where the toasts of a shell land: [bottom] above its docked bars, and,
/// with a [width], in the bottom right corner (Windows) rather than across
/// the whole width (phone).
class ToastPlacement extends StatelessWidget {
  const ToastPlacement({
    super.key,
    required this.bottom,
    this.width,
    required this.child,
  });

  final double bottom;
  final double? width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final right = width == null ? 12.0 : 16.0;
    final left = width == null
        ? 12.0
        : math.max(16.0, MediaQuery.sizeOf(context).width - right - width!);
    return Theme(
      data: theme.copyWith(
        snackBarTheme: theme.snackBarTheme.copyWith(
          insetPadding: EdgeInsets.fromLTRB(left, 0, right, bottom),
        ),
      ),
      child: child,
    );
  }
}

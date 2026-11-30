import 'package:material_ui/material_ui.dart';

import '../../design/mm_icons.g.dart';
import '../../l10n/app_localizations.dart';
import '../capture/capture_settings.dart';
import 'tools_style.dart';

/// Outils PC › Capture d'écran: how to capture (the shortcuts work from
/// any application) and its settings, in the workspace.
class ScreenshotToolScreen extends StatelessWidget {
  const ScreenshotToolScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Tk.hair)),
          ),
          child: Row(
            children: [
              const Icon(PhosphorRegular.selection, size: 18, color: Tk.fg2),
              const SizedBox(width: 10),
              Text(t.capTab, style: Tk.text(14, weight: FontWeight.w600)),
              const SizedBox(width: 14),
              Flexible(
                child: Text(
                  t.capIntroBody,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tk.text(12.5, c: Tk.fg3),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: const CaptureSettingsView(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

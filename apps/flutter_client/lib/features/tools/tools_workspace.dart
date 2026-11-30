import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../app/router.dart';
import '../../design/mm_icons.g.dart';
import '../../design/theme.dart';
import '../../design/tokens.dart';
import '../../design/widgets/logo.dart';
import '../../design/widgets/pressable.dart';
import '../../l10n/app_localizations.dart';
import '../convert/convert_data.dart';
import '../convert/convert_screen.dart' show choiceLabel;
import '../shell/title_bar.dart' show WindowControls, toggleWindowMaximize;
import 'tools_style.dart';

/// The routes the Outils PC workspace takes over (whole window, like DJ
/// familial).
bool isToolsRoute(String location) =>
    location == Routes.convert ||
    location == Routes.recorder ||
    location == Routes.screenshot;

/// Outils PC, proposition B: a workspace of its own. A title bar (back to
/// Miarina Media, where one is, the queue's state, the window's buttons),
/// the tools on the left, the tool on the right; graphite throughout.
class ToolsWorkspace extends StatelessWidget {
  const ToolsWorkspace({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The screens kept from before (Enregistrer l'écran, Capture) take
    // the graphite greys through the app's own colours.
    final theme = buildMmTheme(MmColors.graphite);
    return Theme(
      data: theme,
      child: ColoredBox(
        color: Tk.bg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TitleBar(location: location),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Rail(location: location),
                  Expanded(child: ClipRect(child: child)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TitleBar extends ConsumerWidget {
  const _TitleBar({required this.location});
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final jobs = ref.watch(convertProvider.select((s) => s.jobs));
    final running = jobs.where((j) => j.state == 'converting').length;
    final waiting = jobs.where((j) => j.state == 'waiting').length;
    // The empty parts move the window; a double click maximizes it.
    Widget drag() => Expanded(
      child: DragToMoveArea(
        child: GestureDetector(
          onDoubleTap: toggleWindowMaximize,
          behavior: HitTestBehavior.translucent,
          child: const SizedBox.expand(),
        ),
      ),
    );
    return Container(
      height: 44,
      decoration: const BoxDecoration(
        color: Tk.bar,
        border: Border(bottom: BorderSide(color: Color(0xFF0C0C0D))),
      ),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Pressable(
            onTap: () => context.go(Routes.get),
            tooltip: t.tkBack,
            semanticLabel: t.tkBack,
            hoverColor: Tk.raised,
            borderRadius: BorderRadius.circular(5),
            child: const SizedBox(
              width: 36,
              height: 32,
              child: Icon(PhosphorRegular.caretLeft, size: 17, color: Tk.fg3),
            ),
          ),
          const SizedBox(width: 4),
          const MiarinaLogo(size: 18),
          const SizedBox(width: 8),
          Text('Miarina Media', style: Tk.text(13, c: Tk.fg3)),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Icon(PhosphorRegular.caretRight, size: 12, color: Tk.fg4),
          ),
          Text(t.toolsGroup, style: Tk.text(13, weight: FontWeight.w600)),
          drag(),
          if (running + waiting > 0) ...[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Tk.accent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(t.tkStatus(running, waiting), style: Tk.text(12, c: Tk.fg3)),
            const SizedBox(width: 12),
          ],
          const WindowControls(
            width: 44,
            height: 44,
            hover: Tk.raised,
            icon: Tk.fg3,
          ),
        ],
      ),
    );
  }
}

/// One line of the rail: a route, or a tool of Convertir.
class _Entry {
  const _Entry(this.label, this.icon, {this.route, this.tool});
  final String label;
  final IconData icon;
  final String? route;
  final ConvertChoice? tool;
}

class _Rail extends ConsumerWidget {
  const _Rail({required this.location});
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final tool = ref.watch(convertToolProvider);
    final count = ref.watch(convertProvider.select((s) => s.jobs.length));
    _Entry of(ConvertCategory cat, String target, IconData icon) {
      final c = ConvertChoice(cat, target, tool: true);
      return _Entry(choiceLabel(t, c), icon, tool: c);
    }

    final convert = [
      _Entry(t.navConvert, PhosphorRegular.arrowsClockwise),
      of(ConvertCategory.video, 'compress', PhosphorRegular.fileZip),
      of(ConvertCategory.video, 'cut', PhosphorRegular.scissors),
      of(ConvertCategory.video, 'crop', PhosphorRegular.crop),
      of(ConvertCategory.video, 'join', PhosphorRegular.arrowsMerge),
      of(ConvertCategory.audio, 'extract', PhosphorRegular.waveform),
      of(ConvertCategory.video, 'frames', PhosphorRegular.images),
      of(ConvertCategory.image, 'resize', PhosphorRegular.arrowsOutSimple),
    ];
    final capture = [
      _Entry(t.recNav, PhosphorRegular.record, route: Routes.recorder),
      _Entry(t.capTab, PhosphorRegular.selection, route: Routes.screenshot),
    ];
    bool on(_Entry e) {
      if (e.route != null) return location == e.route;
      if (location != Routes.convert) return false;
      // Cut and join serve video and audio: the target names the tool.
      return e.tool?.target == tool?.target;
    }

    void open(_Entry e) {
      if (e.route != null) {
        context.go(e.route!);
        return;
      }
      ref.read(convertToolProvider.notifier).set(e.tool);
      if (location != Routes.convert) context.go(Routes.convert);
    }

    Widget caption(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
      child: Text(
        text,
        style: Tk.text(11, weight: FontWeight.w600, c: Tk.fg4),
      ),
    );

    return Container(
      width: 208,
      decoration: const BoxDecoration(
        color: Tk.rail,
        border: Border(right: BorderSide(color: Tk.hair)),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 12),
        children: [
          caption(t.tkRailConvert),
          for (final e in convert)
            _RailItem(
              entry: e,
              selected: on(e),
              count: e.tool == null && e.route == null && count > 0
                  ? '$count'
                  : null,
              onTap: () => open(e),
            ),
          caption(t.tkRailCapture),
          for (final e in capture)
            _RailItem(entry: e, selected: on(e), onTap: () => open(e)),
        ],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.entry,
    required this.selected,
    required this.onTap,
    this.count,
  });

  final _Entry entry;
  final bool selected;
  final VoidCallback onTap;
  final String? count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 1),
    child: Pressable(
      onTap: onTap,
      semanticLabel: entry.label,
      selected: selected,
      hoverColor: Tk.raised,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        height: 32,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF26282B) : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Row(
          children: [
            Container(
              width: 2,
              height: 16,
              decoration: BoxDecoration(
                color: selected ? Tk.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Icon(entry.icon, size: 17, color: selected ? Tk.fg : Tk.fg3),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                entry.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Tk.text(
                  13,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                  c: selected ? Tk.fg : Tk.fg2,
                ),
              ),
            ),
            if (count != null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(count!, style: Tk.text(11, c: Tk.fg4)),
              ),
          ],
        ),
      ),
    ),
  );
}

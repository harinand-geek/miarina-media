import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../app/router.dart';
import '../../design/tokens.dart';
import '../../design/widgets/logo.dart';
import '../../design/widgets/toast.dart';
import '../../src/rust/api/library.dart';
import '../playback/audio_owner.dart';
import '../shell/title_bar.dart' show WindowControls, toggleWindowMaximize;
import '../../l10n/app_localizations.dart';
import 'dj_browser_view.dart';
import 'dj_controller.dart';
import 'dj_deck_view.dart';
import 'dj_mixer_view.dart';
import 'dj_mobile_screen.dart';
import 'dj_style.dart';
import 'dj_wave_view.dart';
import 'dj_texts.dart';

/// DJ familial, interface v2 (handoff `design/design_handoff_dj_familial`):
/// title bar, waveform band, banner, decks and mixer, browser, status bar.
/// The whole window: the session lives on when the screen is left.
/// Loads [track] on deck [index]; a playing deck is never replaced without
/// asking (§4.2, DJ-03). Both screens use it.
Future<void> djLoadTrack(
  BuildContext context,
  WidgetRef ref,
  int index,
  LibraryItem track,
) async {
  final dj = ref.read(djProvider.notifier);
  if (track.missing) {
    showMmToast(context, L10n.of(context).djMsgFileMissing);
    return;
  }
  final deck = ref.read(djProvider).decks[index];
  if (!deck.snapshot.isPlaying) {
    await dj.load(index, track);
    return;
  }
  final choice = await showDialog<String>(
    context: context,
    builder: (_) => _ReplaceDialog(index: index, deck: deck.track, next: track),
  );
  switch (choice) {
    case 'queue':
      dj.enqueue(track);
    case 'replace':
      await dj.load(index, track, replace: true);
  }
}

/// « Corriger le BPM » of a title (both screens).
Future<void> djCorrectBpm(
  BuildContext context,
  WidgetRef ref,
  LibraryItem track,
) async {
  final session = ref.read(djProvider);
  final value = await showDialog<String>(
    context: context,
    builder: (_) => _BpmDialog(
      track: track,
      initial: session.effectiveBpm(track.id)?.toStringAsFixed(1) ?? '',
    ),
  );
  if (value != null) {
    await ref
        .read(djProvider.notifier)
        .correctBpm(track.id, value == 'reset' ? null : double.parse(value));
  }
}

class DjScreen extends ConsumerStatefulWidget {
  const DjScreen({super.key});
  @override
  ConsumerState<DjScreen> createState() => _DjScreenState();
}

class _DjScreenState extends ConsumerState<DjScreen>
    with SingleTickerProviderStateMixin {
  late final DjPlayheads _playheads = DjPlayheads(this);

  /// Smallest layout of the mockup that keeps every control usable; a
  /// smaller window scrolls rather than squeezes it.
  static const _minSize = Size(1200, 720);

  @override
  void dispose() {
    _playheads.dispose();
    super.dispose();
  }

  Future<void> _load(int index, LibraryItem track) =>
      djLoadTrack(context, ref, index, track);

  Future<void> _correctBpm(LibraryItem track) =>
      djCorrectBpm(context, ref, track);

  @override
  Widget build(BuildContext context) {
    // Android: the phone screen (handoff design_handoff_dj_mobile).
    if (Platform.isAndroid && ref.watch(djSupportedProvider)) {
      return const DjMobileScreen();
    }
    if (!ref.watch(djSupportedProvider)) {
      return ColoredBox(
        color: DjPro.bg,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              L10n.of(context).djAndroidSoon,
              textAlign: TextAlign.center,
              style: TextStyle(color: DjPro.fg),
            ),
          ),
        ),
      );
    }
    final decks = ref.watch(djProvider.select((s) => s.decks));
    final message = ref.watch(djProvider.select((s) => s.message));
    final showWaves = ref.watch(djProvider.select((s) => s.showWaves));
    _playheads.update(decks, animate: !MediaQuery.disableAnimationsOf(context));
    final screen = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _TopBar(),
        if (showWaves)
          SizedBox(height: 128, child: DjWaveStrip(playheads: _playheads)),
        if (message != null)
          DjMessageBar(text: djMessageText(L10n.of(context), message)),
        Container(height: 1, color: DjPro.seam),
        SizedBox(
          height: 358,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: DjDeckView(
                  index: 0,
                  playheads: _playheads,
                  onDrop: (t) => _load(0, t),
                ),
              ),
              SizedBox(width: 300, child: DjMixerView(playheads: _playheads)),
              Expanded(
                child: DjDeckView(
                  index: 1,
                  playheads: _playheads,
                  onDrop: (t) => _load(1, t),
                ),
              ),
            ],
          ),
        ),
        Container(height: 1, color: DjPro.seam),
        Expanded(
          child: DjBrowserView(onLoad: _load, onCorrectBpm: _correctBpm),
        ),
        const _StatusBar(),
      ],
    );
    return ColoredBox(
      color: DjPro.bg,
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= _minSize.width &&
              box.maxHeight >= _minSize.height) {
            return screen;
          }
          final w = math.max(box.maxWidth, _minSize.width);
          final h = math.max(box.maxHeight, _minSize.height);
          return Scrollbar(
            child: SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(width: w, height: h, child: screen),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Title bar ─────────────────────────────────────────────────────────────

class _TopBar extends ConsumerWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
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
      height: 34,
      decoration: const BoxDecoration(
        color: DjPro.bar,
        border: Border(bottom: BorderSide(color: Colors.black)),
      ),
      // A short bar (small window, large text) drops the session name,
      // then the wordmark and the volume value, rather than overflowing.
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
          final room = box.maxWidth / scale;
          final session = room >= 1320;
          final words = room >= 1180;
          return Row(
            children: [
              const SizedBox(width: 10),
              const MiarinaLogo(size: 20),
              const SizedBox(width: 8),
              if (words)
                Text.rich(
                  TextSpan(
                    text: 'MIARINA ',
                    style: DjPro.text(12.5, weight: 700, c: DjPro.white),
                    children: [
                      TextSpan(
                        text: L10n.of(context).djTitleCaps,
                        style: DjPro.text(12.5, weight: 600, c: DjPro.label),
                      ),
                    ],
                  ),
                  semanticsLabel: L10n.of(context).djTitle,
                ),
              const SizedBox(width: 12),
              DjFlatButton(
                label: L10n.of(context).djBackToListen,
                semanticLabel: L10n.of(context).djBackToListenHint,
                onTap: () => context.go(Routes.listenHome),
              ),
              if (session) ...[
                const SizedBox(width: 16),
                Text(
                  L10n.of(context).djSessionLabel,
                  style: DjPro.cap(DjPro.label, 10),
                ),
                const SizedBox(width: 8),
                const DjSessionPicker(),
              ],
              drag(),
              DjSegment(
                labels: [L10n.of(context).djManual, 'AUTO DJ'],
                selected: s.auto ? 1 : 0,
                activeBg: const [DjPro.lineStrong, DjPro.deckA],
                activeFg: const [DjPro.white, DjPro.deckAInk],
                onChanged: s.busy ? null : (i) => dj.auto(i == 1),
              ),
              drag(),
              Icon(Icons.volume_up_rounded, size: 16, color: DjPro.label),
              const SizedBox(width: 8),
              DjHFader(
                value: s.master,
                onChanged: dj.master,
                label: L10n.of(context).djMasterVolume,
                format: (v) => '${(v * 100).round()} %',
              ),
              if (words) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 24,
                  child: Text(
                    '${(s.master * 100).round()}',
                    style: DjPro.mono(10.5, c: DjPro.fg2),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              DjFlatButton(
                label: L10n.of(context).djPauseAll,
                onTap: dj.pauseAll,
              ),
              const SizedBox(width: 6),
              DjFlatButton(
                label: L10n.of(context).djEnd,
                muted: true,
                semanticLabel: L10n.of(context).djEndHint,
                onTap: dj.release,
              ),
              const SizedBox(width: 6),
              const WindowControls(
                width: 42,
                height: 34,
                hover: DjPro.tabActive,
                icon: DjPro.fg2,
              ),
            ],
          );
        },
      ),
    );
  }
}

// ── Banner ────────────────────────────────────────────────────────────────

class DjMessageBar extends ConsumerWidget {
  const DjMessageBar({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suspended = ref.watch(djProvider.select((s) => s.autoSuspended));
    final paused = ref.watch(djProvider.select((s) => s.sessionPaused));
    final dj = ref.read(djProvider.notifier);
    return Semantics(
      liveRegion: true,
      child: Container(
        height: 28,
        padding: const EdgeInsets.only(left: 12, right: 4),
        decoration: const BoxDecoration(
          color: DjPro.warnBg,
          border: Border.symmetric(
            horizontal: BorderSide(color: DjPro.warnBorder),
          ),
        ),
        child: Row(
          children: [
            Text(
              paused
                  ? L10n.of(context).djBannerPause
                  : suspended
                  ? 'AUTO DJ'
                  : 'DJ',
              style: DjPro.cap(DjPro.warn, 10),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DjPro.text(12, c: DjPro.fg),
              ),
            ),
            if (paused) ...[
              DjFlatButton(
                label: L10n.of(context).djResumeParty,
                height: 22,
                fontSize: 10,
                onTap: dj.toggleSession,
              ),
              const SizedBox(width: 4),
            ] else if (suspended) ...[
              DjFlatButton(
                label: L10n.of(context).djResumeAuto,
                height: 22,
                fontSize: 10,
                onTap: () => dj.auto(true),
              ),
              const SizedBox(width: 4),
            ],
            DjMiniButton(
              icon: Icons.close_rounded,
              tooltip: L10n.of(context).djCloseMessage,
              onTap: dj.dismissMessage,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Status bar ────────────────────────────────────────────────────────────

class _StatusBar extends ConsumerWidget {
  const _StatusBar();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dj = ref.read(djProvider.notifier);
    final owner = ref.watch(djAudioOwnerProvider);
    final savedAt = ref.watch(djProvider.select((s) => s.savedAt));
    final ours = owner != null && identical(owner, dj);
    String two(int v) => v.toString().padLeft(2, '0');
    final segments = [
      L10n.of(context).djStatusAudio(
        ours
            ? L10n.of(context).djStatusDjSession
            : L10n.of(context).djStatusFree,
      ),
      L10n.of(context).djStatusPlayer(
        ours
            ? L10n.of(context).djStatusSuspended
            : L10n.of(context).djStatusAvailable,
      ),
      L10n.of(context).djStatusOutput,
      L10n.of(context).djStatusOffline,
    ];
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      color: DjPro.bar,
      child: Row(
        children: [
          for (var i = 0; i < segments.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 10,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                color: DjPro.line,
              ),
            Text(segments[i], style: DjPro.mono(10, c: DjPro.off)),
          ],
          const Spacer(),
          const _DisplayMenu(),
          Container(
            width: 1,
            height: 10,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: DjPro.line,
          ),
          Text(
            savedAt == null
                ? L10n.of(context).djStatusNotSaved
                : L10n.of(context).djStatusSaved(
                    '${two(savedAt.hour)}:${two(savedAt.minute)}',
                  ),
            style: DjPro.mono(10, c: DjPro.off),
          ),
        ],
      ),
    );
  }
}

/// The named sessions (DJ-15): open a saved one, start, rename or forget.
/// Changing session while music plays asks first: the decks stop.
class DjSessionPicker extends ConsumerWidget {
  const DjSessionPicker({super.key, this.child});

  /// What opens the menu (the phone's title); the 210 px box by default.
  final Widget? child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    final others = [
      for (final x in s.sessions)
        if (x.id != s.sessionId) x,
    ];

    Future<bool> stopFirst(String what) async {
      if (!s.playing) return true;
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => _DjDialog(
          title: L10n.of(context).djMusicPlaying,
          heading: what,
          body: L10n.of(context).djStopsDecks,
          actions: [
            DjFlatButton(
              label: L10n.of(context).cancel.toUpperCase(),
              height: 28,
              muted: true,
              onTap: () => Navigator.pop(context, false),
            ),
            DjFlatButton(
              label: L10n.of(context).continueLabel.toUpperCase(),
              height: 28,
              onTap: () => Navigator.pop(context, true),
            ),
          ],
        ),
      );
      return ok == true;
    }

    Future<void> chosen(String value) async {
      if (value.startsWith('open:')) {
        final id = value.substring(5);
        final name = s.sessions.firstWhere((x) => x.id == id).name;
        if (!context.mounted) return;
        if (await stopFirst(
          L10n.of(context)
              .djOpenSessionQ(djSessionName(L10n.of(context), name)),
        )) {
          await dj.switchSession(id);
        }
      } else if (value == 'new') {
        if (!context.mounted) return;
        final name = await showDialog<String>(
          context: context,
          builder: (_) => _NameDialog(
            title: L10n.of(context).djNewSessionTitle,
            heading: L10n.of(context).djSessionName,
            initial: '',
          ),
        );
        if (name == null || !context.mounted) return;
        final t = L10n.of(context);
        if (await stopFirst(t.djStartSessionQ(djSessionName(t, name)))) {
          await dj.newSession(name);
        }
      } else if (value == 'rename') {
        if (!context.mounted) return;
        final name = await showDialog<String>(
          context: context,
          builder: (_) => _NameDialog(
            title: L10n.of(context).rename.toUpperCase(),
            heading: L10n.of(context).djSessionName,
            initial: s.sessionName,
          ),
        );
        if (name != null) dj.renameSession(name);
      } else if (value.startsWith('delete:')) {
        // A saved party (queue, history, settings) is gone for good: asked.
        if (!context.mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => _DjDialog(
            title: L10n.of(context).djForgetSessionQ,
            heading: djSessionName(
              L10n.of(context),
              s.sessions
                      .where((x) => x.id == value.substring(7))
                      .firstOrNull
                      ?.name ??
                  '',
            ),
            body: L10n.of(context).djForgetSessionBody,
            actions: [
              DjFlatButton(
                label: L10n.of(context).cancel.toUpperCase(),
                height: 28,
                muted: true,
                onTap: () => Navigator.pop(context, false),
              ),
              DjFlatButton(
                label: L10n.of(context).djForgetSessionGo,
                height: 28,
                onTap: () => Navigator.pop(context, true),
              ),
            ],
          ),
        );
        if (ok == true) await dj.deleteSession(value.substring(7));
      }
    }

    return PopupMenuButton<String>(
      tooltip: L10n.of(context).djSavedSessions,
      color: DjPro.mixer,
      onSelected: chosen,
      itemBuilder: (_) => [
        for (final x in s.sessions)
          PopupMenuItem(
            value: 'open:${x.id}',
            height: 30,
            enabled: x.id != s.sessionId,
            child: Row(
              children: [
                SizedBox(
                  width: 18,
                  child: x.id == s.sessionId
                      ? const Icon(Icons.check_rounded, size: 14)
                      : null,
                ),
                Text(
                  djSessionName(
                    L10n.of(context),
                    x.id == s.sessionId ? s.sessionName : x.name,
                  ),
                  style: DjPro.text(12),
                ),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'new',
          height: 30,
          child: Text(L10n.of(context).djNewSession, style: DjPro.text(12)),
        ),
        PopupMenuItem(
          value: 'rename',
          height: 30,
          child: Text(L10n.of(context).djRenameSession, style: DjPro.text(12)),
        ),
        if (others.isNotEmpty) const PopupMenuDivider(),
        for (final x in others)
          PopupMenuItem(
            value: 'delete:${x.id}',
            height: 30,
            child: Text(
              L10n.of(context)
                  .djForgetSession(djSessionName(L10n.of(context), x.name)),
              style: DjPro.text(12, c: DjPro.fg2),
            ),
          ),
      ],
      child:
          child ??
          Container(
            width: 210,
            height: 24,
            padding: const EdgeInsets.only(left: 10, right: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF1C1C1C),
              border: Border.all(color: DjPro.border),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    djSessionName(L10n.of(context), s.sessionName),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DjPro.text(12, weight: 600, c: DjPro.white),
                  ),
                ),
                const Icon(
                  Icons.expand_more_rounded,
                  size: 16,
                  color: DjPro.label,
                ),
              ],
            ),
          ),
    );
  }
}

/// AFFICHAGE: the waveform band and the jogs can leave (mockup).
class _DisplayMenu extends ConsumerWidget {
  const _DisplayMenu();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waves = ref.watch(djProvider.select((s) => s.showWaves));
    final jogs = ref.watch(djProvider.select((s) => s.showJogs));
    final dj = ref.read(djProvider.notifier);
    return PopupMenuButton<String>(
      tooltip: L10n.of(context).djDisplay,
      color: DjPro.mixer,
      onSelected: (v) => v == 'waves'
          ? dj.setDisplay(waves: !waves)
          : dj.setDisplay(jogs: !jogs),
      itemBuilder: (_) => [
        CheckedPopupMenuItem(
          value: 'waves',
          checked: waves,
          child: Text(L10n.of(context).djShowWaves, style: DjPro.text(12)),
        ),
        CheckedPopupMenuItem(
          value: 'jogs',
          checked: jogs,
          child: Text(L10n.of(context).djShowJogs, style: DjPro.text(12)),
        ),
      ],
      child: Text(
        L10n.of(context).djDisplayMenu,
        style: DjPro.mono(10, c: DjPro.off),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.heading,
    required this.initial,
  });
  final String title, heading, initial;
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _field = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _save() {
    final name = _field.text.trim();
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => _DjDialog(
    title: widget.title,
    heading: widget.heading,
    body: L10n.of(context).djSessionExample,
    content: TextField(
      controller: _field,
      autofocus: true,
      maxLength: 60,
      onSubmitted: (_) => _save(),
      style: DjPro.text(13),
      cursorColor: DjPro.fg,
      decoration: InputDecoration(
        filled: true,
        fillColor: DjPro.strip,
        counterStyle: DjPro.text(10, c: DjPro.off),
        enabledBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: DjPro.border),
        ),
        focusedBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: DjPro.fg2),
        ),
      ),
    ),
    actions: [
      DjFlatButton(
        label: L10n.of(context).cancel.toUpperCase(),
        height: 28,
        muted: true,
        onTap: () => Navigator.pop(context),
      ),
      DjFlatButton(
        label: L10n.of(context).save.toUpperCase(),
        height: 28,
        onTap: _save,
      ),
    ],
  );
}

// ── Dialogs ───────────────────────────────────────────────────────────────

/// The deck plays: replacing it cuts the music, so the user chooses
/// (README § 7). « Mettre en file » has the initial focus.
class _ReplaceDialog extends StatelessWidget {
  const _ReplaceDialog({
    required this.index,
    required this.deck,
    required this.next,
  });
  final int index;
  final LibraryItem? deck;
  final LibraryItem next;

  @override
  Widget build(BuildContext context) => _DjDialog(
    title: L10n.of(context).djAudibleDeck,
    heading: L10n.of(context).djReplaceQ(DjPro.letter(index)),
    body: L10n.of(
      context,
    ).djReplaceBody(deck?.title ?? L10n.of(context).djCurrentTrack, next.title),
    actions: [
      DjFlatButton(
        label: L10n.of(context).cancel.toUpperCase(),
        height: 28,
        muted: true,
        onTap: () => Navigator.pop(context),
      ),
      Focus(
        autofocus: true,
        child: DjFlatButton(
          label: L10n.of(context).djQueueIt,
          height: 28,
          onTap: () => Navigator.pop(context, 'queue'),
        ),
      ),
      DjFlatButton(
        label: L10n.of(context).djReplaceCut,
        height: 28,
        color: DjPro.destructive,
        onTap: () => Navigator.pop(context, 'replace'),
      ),
    ],
  );
}

class _BpmDialog extends StatefulWidget {
  const _BpmDialog({required this.track, required this.initial});
  final LibraryItem track;
  final String initial;
  @override
  State<_BpmDialog> createState() => _BpmDialogState();
}

class _BpmDialogState extends State<_BpmDialog> {
  late final _field = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _save() {
    final bpm = double.tryParse(_field.text.trim().replaceAll(',', '.'));
    if (bpm == null || !bpm.isFinite || bpm < 30 || bpm > 300) {
      setState(() => _error = L10n.of(context).djBpmRange);
      return;
    }
    Navigator.pop(context, bpm.toString());
  }

  @override
  Widget build(BuildContext context) => _DjDialog(
    title: L10n.of(context).djFixTempo,
    heading: widget.track.title,
    body: L10n.of(context).djFixTempoBody,
    content: TextField(
      controller: _field,
      autofocus: true,
      onSubmitted: (_) => _save(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: DjPro.mono(14),
      cursorColor: DjPro.fg,
      decoration: InputDecoration(
        labelText: L10n.of(context).djBpmField,
        labelStyle: DjPro.text(12, c: DjPro.fg2),
        errorText: _error,
        filled: true,
        fillColor: DjPro.strip,
        enabledBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: DjPro.border),
        ),
        focusedBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: DjPro.fg2),
        ),
      ),
    ),
    actions: [
      DjFlatButton(
        label: L10n.of(context).djAnalysedValue,
        height: 28,
        muted: true,
        onTap: () => Navigator.pop(context, 'reset'),
      ),
      DjFlatButton(
        label: L10n.of(context).cancel.toUpperCase(),
        height: 28,
        muted: true,
        onTap: () => Navigator.pop(context),
      ),
      DjFlatButton(
        label: L10n.of(context).save.toUpperCase(),
        height: 28,
        onTap: _save,
      ),
    ],
  );
}

/// Dialog frame of the DJ screen: 440 px, radius 4, #232323, header 32 px.
class _DjDialog extends StatelessWidget {
  const _DjDialog({
    required this.title,
    required this.heading,
    required this.body,
    required this.actions,
    this.content,
  });
  final String title, heading, body;
  final List<Widget> actions;
  final Widget? content;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: DjPro.mixer,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(4),
      side: const BorderSide(color: DjPro.lineStrong),
    ),
    child: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.centerLeft,
            decoration: const BoxDecoration(
              color: DjPro.mixerTitle,
              border: Border(bottom: BorderSide(color: DjPro.line)),
            ),
            child: Text(title, style: DjPro.cap(DjPro.warn, 10)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  heading,
                  style: DjPro.text(15, weight: 700, c: DjPro.white),
                ),
                const SizedBox(height: 8),
                Text(body, style: DjPro.text(12.5, c: DjPro.fg2)),
                if (content != null) ...[const SizedBox(height: 14), content!],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: actions,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Visible outside the DJ page while the session owns audio.
class DjSessionBar extends ConsumerWidget {
  const DjSessionBar({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    return Material(
      color: MmColors.of(context).surface,
      child: ListTile(
        leading: const Icon(Icons.album_outlined),
        title: Text(
          L10n.of(context).djSessionBar(
            s.decks[s.lead].track?.title ?? L10n.of(context).djSessionPaused,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => context.go(Routes.dj),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: s.playing
                  ? L10n.of(context).djPauseParty
                  : L10n.of(context).djResumePartyHint,
              onPressed: () => ref.read(djAudioOwnerProvider)?.toggleSession(),
              icon: Icon(s.playing ? Icons.pause : Icons.play_arrow),
            ),
            IconButton(
              tooltip: L10n.of(context).djEndHint,
              onPressed: () =>
                  ref.read(djAudioOwnerProvider.notifier).release(),
              icon: const Icon(Icons.stop),
            ),
          ],
        ),
      ),
    );
  }
}

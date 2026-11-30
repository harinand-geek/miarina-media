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
import 'dj_browser_view.dart';
import 'dj_controller.dart';
import 'dj_deck_view.dart';
import 'dj_mixer_view.dart';
import 'dj_style.dart';
import 'dj_wave_view.dart';

/// DJ familial, interface v2 (handoff `design/design_handoff_dj_familial`):
/// title bar, waveform band, banner, decks and mixer, browser, status bar.
/// The whole window: the session lives on when the screen is left.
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

  /// Loads on a deck; a playing deck is never replaced without asking
  /// (§4.2, DJ-03).
  Future<void> _load(int index, LibraryItem track) async {
    final dj = ref.read(djProvider.notifier);
    if (track.missing) {
      showMmToast(context, 'Ce fichier est manquant.');
      return;
    }
    final deck = ref.read(djProvider).decks[index];
    if (!deck.snapshot.isPlaying) {
      await dj.load(index, track);
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (_) =>
          _ReplaceDialog(index: index, deck: deck.track, next: track),
    );
    if (!mounted) return;
    switch (choice) {
      case 'queue':
        dj.enqueue(track);
      case 'replace':
        await dj.load(index, track, replace: true);
    }
  }

  Future<void> _correctBpm(LibraryItem track) async {
    final session = ref.read(djProvider);
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _BpmDialog(
        track: track,
        initial: session.effectiveBpm(track.id)?.toStringAsFixed(1) ?? '',
      ),
    );
    if (value != null && mounted) {
      await ref
          .read(djProvider.notifier)
          .correctBpm(track.id, value == 'reset' ? null : double.parse(value));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(djSupportedProvider)) {
      return const ColoredBox(
        color: DjPro.bg,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'DJ familial arrive sur Android.\nLe mixage à deux platines est disponible sur Windows.',
              textAlign: TextAlign.center,
              style: TextStyle(color: DjPro.fg),
            ),
          ),
        ),
      );
    }
    final decks = ref.watch(djProvider.select((s) => s.decks));
    final message = ref.watch(djProvider.select((s) => s.message));
    _playheads.update(decks, animate: !MediaQuery.disableAnimationsOf(context));
    final screen = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _TopBar(),
        SizedBox(height: 128, child: DjWaveStrip(playheads: _playheads)),
        if (message != null) _MessageBar(text: message),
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
                        text: 'DJ FAMILIAL',
                        style: DjPro.text(12.5, weight: 600, c: DjPro.label),
                      ),
                    ],
                  ),
                  semanticsLabel: 'DJ familial',
                ),
              const SizedBox(width: 12),
              DjFlatButton(
                label: '‹ ÉCOUTER',
                semanticLabel: 'Revenir à Écouter, la soirée continue',
                onTap: () => context.go(Routes.listenHome),
              ),
              if (session) ...[
                const SizedBox(width: 16),
                Text('SESSION', style: DjPro.cap(DjPro.label, 10)),
                const SizedBox(width: 8),
                Container(
                  width: 210,
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C1C),
                    border: Border.all(color: DjPro.border),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    'Soirée en cours',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DjPro.text(12, weight: 600, c: DjPro.white),
                  ),
                ),
              ],
              drag(),
              DjSegment(
                labels: const ['MANUEL', 'AUTO DJ'],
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
                label: 'Volume général',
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
              DjFlatButton(label: 'TOUT SUSPENDRE', onTap: dj.pauseAll),
              const SizedBox(width: 6),
              DjFlatButton(
                label: 'TERMINER',
                muted: true,
                semanticLabel: 'Terminer la session DJ',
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

class _MessageBar extends ConsumerWidget {
  const _MessageBar({required this.text});
  final String text;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suspended = ref.watch(djProvider.select((s) => s.autoSuspended));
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
              suspended ? 'AUTO DJ' : 'DJ',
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
            if (suspended) ...[
              DjFlatButton(
                label: 'REPRENDRE AUTO DJ',
                height: 22,
                fontSize: 10,
                onTap: () => dj.auto(true),
              ),
              const SizedBox(width: 4),
            ],
            DjMiniButton(
              icon: Icons.close_rounded,
              tooltip: 'Fermer le message',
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
      'AUDIO : ${ours ? 'SESSION DJ' : 'LIBRE'}',
      'LECTEUR NORMAL : ${ours ? 'SUSPENDU' : 'DISPONIBLE'}',
      'SORTIE : PÉRIPHÉRIQUE PAR DÉFAUT',
      'HORS LIGNE : OK',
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
          Text(
            savedAt == null
                ? 'SAUVEGARDE —'
                : 'SAUVEGARDE ${two(savedAt.hour)}:${two(savedAt.minute)}',
            style: DjPro.mono(10, c: DjPro.off),
          ),
        ],
      ),
    );
  }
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
    title: 'PLATINE AUDIBLE',
    heading: 'Remplacer le morceau de la platine ${DjPro.letter(index)} ?',
    body:
        '« ${deck?.title ?? 'Le morceau en cours'} » joue en ce moment. Le remplacer par « ${next.title} » coupe la musique sur cette platine.',
    actions: [
      DjFlatButton(
        label: 'ANNULER',
        height: 28,
        muted: true,
        onTap: () => Navigator.pop(context),
      ),
      Focus(
        autofocus: true,
        child: DjFlatButton(
          label: 'METTRE EN FILE',
          height: 28,
          onTap: () => Navigator.pop(context, 'queue'),
        ),
      ),
      DjFlatButton(
        label: 'REMPLACER ET COUPER',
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
      setState(() => _error = 'Saisissez un nombre entre 30 et 300.');
      return;
    }
    Navigator.pop(context, bpm.toString());
  }

  @override
  Widget build(BuildContext context) => _DjDialog(
    title: 'CORRIGER LE TEMPO',
    heading: widget.track.title,
    body: 'Cette valeur sert aux suggestions. Elle ne synchronise pas les battements.',
    content: TextField(
      controller: _field,
      autofocus: true,
      onSubmitted: (_) => _save(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: DjPro.mono(14),
      cursorColor: DjPro.fg,
      decoration: InputDecoration(
        labelText: 'BPM, de 30 à 300',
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
        label: 'VALEUR ANALYSÉE',
        height: 28,
        muted: true,
        onTap: () => Navigator.pop(context, 'reset'),
      ),
      DjFlatButton(
        label: 'ANNULER',
        height: 28,
        muted: true,
        onTap: () => Navigator.pop(context),
      ),
      DjFlatButton(label: 'ENREGISTRER', height: 28, onTap: _save),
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
          'DJ familial · ${s.decks[s.lead].track?.title ?? 'Session en pause'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => context.go(Routes.dj),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: s.playing
                  ? 'Suspendre la soirée'
                  : 'Reprendre la soirée',
              onPressed: () => ref.read(djAudioOwnerProvider)?.toggleSession(),
              icon: Icon(s.playing ? Icons.pause : Icons.play_arrow),
            ),
            IconButton(
              tooltip: 'Terminer la session DJ',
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

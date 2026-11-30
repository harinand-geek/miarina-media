import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/services.dart' show DeviceOrientation, SystemChrome;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../l10n/app_localizations.dart';
import '../../src/rust/api/library.dart';
import 'dj_analysis.dart';
import 'dj_android.dart' show djAndroidKeepScreenOn;
import 'dj_controller.dart';
import 'dj_deck_view.dart' show djDeckStatus, DjDeckStatus, djGain, djAutoLine;
import 'dj_mixer_view.dart' show DjCrossfader;
import 'dj_model.dart';
import 'dj_screen.dart'
    show djLoadTrack, djCorrectBpm, DjMessageBar, DjSessionPicker;
import 'dj_style.dart';
import 'dj_texts.dart';
import 'dj_wave_view.dart';

/// DJ familial on a phone (handoff `design/design_handoff_dj_mobile`):
/// landscape by default (decks either side of the mixer, the library in a
/// side panel), portrait stacked (library tabs pinned). Crossfader, general
/// pause and Auto DJ always within reach; touch targets ≥ 44 dp; buttons
/// A / B / + instead of drag and drop (DJ-03).
class DjMobileScreen extends ConsumerStatefulWidget {
  const DjMobileScreen({super.key});
  @override
  ConsumerState<DjMobileScreen> createState() => _DjMobileScreenState();
}

class _DjMobileScreenState extends ConsumerState<DjMobileScreen>
    with SingleTickerProviderStateMixin {
  late final DjPlayheads _playheads = DjPlayheads(this);

  // The screen's own state survives the rotation (this State stays).
  bool _libraryOpen = false;
  int _tune = -1;
  final _library = _LibraryState();

  @override
  void initState() {
    super.initState();
    final s = ref.read(djProvider);
    _keepScreenOn(s.playing || s.auto);
    // Landscape, as the owner asked (mockup: landscape by default), even
    // with the phone's auto-rotation off; the app rotates freely again
    // once the DJ screen is left.
    if (Platform.isAndroid) {
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]),
      );
    }
  }

  bool _screenOn = false;

  /// The screen stays on while the party plays here (lot DJ-L06: no
  /// foreground service yet), and sleeps again when it stops or is left.
  void _keepScreenOn(bool on) {
    if (on == _screenOn || !Platform.isAndroid) return;
    _screenOn = on;
    unawaited(djAndroidKeepScreenOn(on));
  }

  @override
  void dispose() {
    _keepScreenOn(false);
    if (Platform.isAndroid) {
      unawaited(SystemChrome.setPreferredOrientations(const []));
    }
    _playheads.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      djProvider.select((s) => s.playing || s.auto),
      (_, on) => _keepScreenOn(on),
    );
    final decks = ref.watch(djProvider.select((s) => s.decks));
    final message = ref.watch(djProvider.select((s) => s.message));
    _playheads.update(decks, animate: !MediaQuery.disableAnimationsOf(context));
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height && size.width >= 640;
    final open = landscape && _libraryOpen;
    return Scaffold(
      backgroundColor: DjPro.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AppBar(
              landscape: landscape,
              onLibrary: () => setState(() => _libraryOpen = !_libraryOpen),
            ),
            if (message != null)
              DjMessageBar(text: djMessageText(L10n.of(context), message)),
            Expanded(child: landscape ? _landscape(open) : _portrait()),
          ],
        ),
      ),
    );
  }

  Widget _deck(int i) => _Deck(
    index: i,
    playheads: _playheads,
    tune: _tune == i,
    onTune: () => setState(() => _tune = _tune == i ? -1 : i),
  );

  Widget _waves(double height) {
    final show = ref.watch(djProvider.select((s) => s.showWaves));
    return show
        ? SizedBox(
            height: height,
            child: DjWaveStrip(playheads: _playheads, titles: false),
          )
        : const SizedBox.shrink();
  }

  Widget _landscape(bool open) => Stack(
    children: [
      SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _waves(56),
            // Each column as tall as the tallest, through their colours
            // behind (the decks measure their own width).
            Stack(
              children: [
                Positioned.fill(
                  child: Row(
                    children: [
                      const Expanded(child: ColoredBox(color: DjPro.deck)),
                      Container(width: 1, color: DjPro.seam),
                      const SizedBox(
                        width: 236,
                        child: ColoredBox(color: DjPro.mixer),
                      ),
                      Container(width: 1, color: DjPro.seam),
                      const Expanded(child: ColoredBox(color: DjPro.deck)),
                    ],
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _deck(0)),
                    const SizedBox(width: 1),
                    SizedBox(width: 236, child: _Mixer(playheads: _playheads)),
                    const SizedBox(width: 1),
                    Expanded(child: _deck(1)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
      IgnorePointer(
        ignoring: !open,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: open ? 1 : 0,
          child: GestureDetector(
            onTap: () => setState(() => _libraryOpen = false),
            child: const ColoredBox(
              color: Color(0x8C000000),
              child: SizedBox.expand(),
            ),
          ),
        ),
      ),
      AnimatedPositioned(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        top: 0,
        bottom: 0,
        right: open ? 0 : -420,
        width: 400,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: DjPro.row,
            boxShadow: [
              BoxShadow(
                color: Color(0x80000000),
                blurRadius: 32,
                offset: Offset(-12, 0),
              ),
            ],
          ),
          child: _LibraryPanel(
            state: _library,
            onChanged: () => setState(() {}),
            onLoaded: () => setState(() => _libraryOpen = false),
          ),
        ),
      ),
    ],
  );

  Widget _portrait() => CustomScrollView(
    slivers: [
      SliverToBoxAdapter(child: _waves(72)),
      SliverToBoxAdapter(child: _deck(0)),
      SliverToBoxAdapter(child: Container(height: 1, color: DjPro.seam)),
      SliverToBoxAdapter(child: _deck(1)),
      SliverToBoxAdapter(child: _Mixer(playheads: _playheads)),
      SliverPersistentHeader(
        pinned: true,
        delegate: _TabsHeader(
          state: _library,
          onChanged: () => setState(() {}),
        ),
      ),
      ..._librarySlivers(
        context,
        ref,
        _library,
        () => setState(() {}),
        onLoaded: null,
      ),
    ],
  );
}

// ── App bar ──────────────────────────────────────────────────────────────

class _AppBar extends ConsumerWidget {
  const _AppBar({required this.landscape, required this.onLibrary});
  final bool landscape;
  final VoidCallback onLibrary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    return Container(
      height: 48,
      color: DjPro.bar,
      child: Row(
        children: [
          _IconTap(
            icon: Icons.arrow_back_rounded,
            label: t.djBack,
            onTap: () => context.canPop()
                ? context.pop()
                : context.go(Routes.listenHome),
          ),
          Expanded(
            child: DjSessionPicker(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.djTitleCaps, style: DjPro.cap(DjPro.label, 9.5)),
                  Text(
                    djSessionName(t, s.sessionName),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DjPro.text(13, weight: 700, c: DjPro.white),
                  ),
                ],
              ),
            ),
          ),
          DjSegment(
            labels: [t.djManual, t.djAutoShort],
            selected: s.auto ? 1 : 0,
            height: 36,
            activeBg: const [DjPro.lineStrong, DjPro.deckA],
            activeFg: const [DjPro.white, DjPro.deckAInk],
            onChanged: s.busy ? null : (i) => dj.auto(i == 1),
          ),
          const SizedBox(width: 4),
          _IconTap(
            icon: s.playing
                ? Icons.pause_circle_outline_rounded
                : Icons.play_circle_outline_rounded,
            size: 24,
            label: s.playing ? t.djPauseParty : t.djResumePartyHint,
            onTap: s.playing ? dj.pauseAll : dj.toggleSession,
          ),
          if (landscape)
            _IconTap(
              icon: Icons.queue_music_rounded,
              label: t.djOpenLibrary,
              badge: s.queue.isEmpty ? null : '${s.queue.length}',
              onTap: onLibrary,
            ),
          _IconTap(
            icon: Icons.more_vert_rounded,
            label: t.djMoreOptions,
            onTap: () => _moreSheet(context),
          ),
        ],
      ),
    );
  }

  /// ⋮: general volume, waveform band, end of the session.
  void _moreSheet(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: DjPro.mixer,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final t = L10n.of(context);
        final s = ref.watch(djProvider);
        final dj = ref.read(djProvider.notifier);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(t.djMaster.toUpperCase(), style: DjPro.cap()),
                Row(
                  children: [
                    Expanded(
                      child: DjTouchFader(
                        value: s.master,
                        onChanged: dj.master,
                        label: t.djMasterVolume,
                        format: (v) => '${(v * 100).round()} %',
                        fill: DjPro.fg2,
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      child: Text(
                        '${(s.master * 100).round()}',
                        textAlign: TextAlign.right,
                        style: DjPro.mono(12),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: s.showWaves,
                  activeThumbColor: DjPro.fg,
                  title: Text(t.djWavesBand, style: DjPro.text(13)),
                  onChanged: (v) => dj.setDisplay(waves: v),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 44,
                  child: DjFlatButton(
                    label: t.djEnd,
                    height: 44,
                    color: DjPro.destructive,
                    semanticLabel: t.djEndHint,
                    onTap: () {
                      Navigator.pop(context);
                      dj.release();
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _IconTap extends StatelessWidget {
  const _IconTap({
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 22,
    this.badge,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final String? badge;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: InkResponse(
      onTap: onTap,
      radius: 22,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: size, color: DjPro.fg),
            if (badge != null)
              Positioned(
                top: 6,
                right: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  constraints: const BoxConstraints(minWidth: 16),
                  height: 16,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: DjPro.lineStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: Text(badge!, style: DjPro.mono(9.5, bold: true)),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

// ── Deck ─────────────────────────────────────────────────────────────────

class _Deck extends ConsumerWidget {
  const _Deck({
    required this.index,
    required this.playheads,
    required this.tune,
    required this.onTune,
  });
  final int index;
  final DjPlayheads playheads;
  final bool tune;
  final VoidCallback onTune;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    final deck = s.decks[index];
    final track = deck.track;
    final analysis = s.analyses[track?.id];
    final status = djDeckStatus(s, index);
    final bpm = s.effectiveBpm(track?.id);
    final uncertain =
        track != null &&
        !s.bpmOverrides.containsKey(track.id) &&
        (analysis == null ||
            analysis.bpm == null ||
            analysis.confidence < djReliableConfidence);
    final (stateText, stateColor) = switch (status) {
      DjDeckStatus.empty => (t.djStEmpty, DjPro.off),
      DjDeckStatus.loaded => (t.djStLoaded, DjPro.fg2),
      DjDeckStatus.preparing => (t.djStPreparing, DjPro.warn),
      DjDeckStatus.muted => (t.djStMuted, DjPro.fg2),
      DjDeckStatus.audible => (t.djStAudible, DjPro.color(index)),
      DjDeckStatus.error => (t.djStError, DjPro.danger),
    };
    return Container(
      color: DjPro.deck,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 52,
            color: DjPro.deckHead,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 28,
                  alignment: Alignment.center,
                  color: status == DjDeckStatus.audible
                      ? DjPro.color(index)
                      : DjPro.button,
                  child: Text(
                    DjPro.letter(index),
                    style: DjPro.text(
                      14,
                      weight: 700,
                      c: status == DjDeckStatus.audible
                          ? DjPro.ink(index)
                          : DjPro.fg2,
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track?.title ?? t.djDropHere,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DjPro.text(
                            14,
                            weight: 700,
                            c: track == null ? DjPro.off : DjPro.white,
                          ),
                        ),
                        if (track?.artist != null)
                          Text(
                            track!.artist!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DjPro.text(12, weight: 600, c: DjPro.fg2),
                          ),
                      ],
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: const BoxDecoration(
                    border: Border(left: BorderSide(color: DjPro.seam)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        bpm == null
                            ? '—'
                            : (bpm * deck.snapshot.speed).toStringAsFixed(1),
                        style: DjPro.mono(
                          17,
                          c: DjPro.strong(index),
                          bold: true,
                        ).copyWith(height: 1.1),
                      ),
                      Text(
                        uncertain ? t.djBpmUncertain : 'BPM',
                        style: DjPro.cap(
                          uncertain ? DjPro.warn : DjPro.label,
                          8.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            // Mockup: 10 below the header, 8 above the state line.
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: SizedBox(
              height: 32,
              child: DjOverview(
                index: index,
                height: 32,
                bars: 90,
                floor: .15,
                gap: 0,
                values: analysis?.waveform ?? const [],
                duration: deck.snapshot.duration,
                cue: deck.cue,
                playheads: playheads,
                onSeek: track == null ? null : (d) => dj.seek(index, d),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ListenableBuilder(
              listenable: playheads,
              builder: (context, _) {
                final total = deck.snapshot.duration.inMilliseconds / 1000;
                final left = math.max(0.0, total - playheads.seconds(index));
                final urgent =
                    deck.snapshot.isPlaying && total > 0 && left < 20;
                return Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: stateColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      stateText,
                      style: DjPro.text(10.5, weight: 700, c: stateColor),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        djAutoLine(t, s, index, playheads),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DjPro.text(11, c: DjPro.fg2),
                      ),
                    ),
                    Text(
                      track == null || total <= 0
                          ? '—'
                          : '-${djTime(Duration(milliseconds: (left * 1000).round()), tenths: true)}',
                      style: DjPro.mono(
                        17,
                        c: urgent ? DjPro.danger : DjPro.fg,
                        bold: true,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: LayoutBuilder(
              builder: (context, box) {
                const gap = 6.0;
                final play = math.max(
                  58.0,
                  box.maxWidth - 58 - 58 - 48 - gap * 3,
                );
                return Row(
                  children: [
                    DjTransportButton(
                      label: 'CUE',
                      width: 58,
                      height: 48,
                      semanticLabel: t.djCueHint(DjPro.letter(index)),
                      onTap: track == null ? null : () => dj.cue(index),
                    ),
                    const SizedBox(width: gap),
                    DjPlayButton(
                      index: index,
                      width: play,
                      height: 48,
                      playing: deck.snapshot.isPlaying,
                      onTap: track == null || deck.loading
                          ? null
                          : () => dj.toggle(index),
                    ),
                    const SizedBox(width: gap),
                    Tooltip(
                      message: t.djSyncUnavailable,
                      child: DjTransportButton(
                        label: 'SYNC',
                        width: 58,
                        height: 48,
                        semanticLabel: t.djSyncUnavailableShort,
                        warningBadge: true,
                      ),
                    ),
                    const SizedBox(width: gap),
                    Semantics(
                      button: true,
                      toggled: tune,
                      label: t.djDeckSettings(DjPro.letter(index)),
                      excludeSemantics: true,
                      child: InkWell(
                        onTap: onTune,
                        child: Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            // Mockup: #3A3A3A when open, #2A2A2A otherwise.
                            color: tune
                                ? const Color(0xFF3A3A3A)
                                : const Color(0xFF2A2A2A),
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(color: const Color(0xFF3A3A3A)),
                          ),
                          child: const Icon(
                            Icons.tune_rounded,
                            size: 20,
                            color: DjPro.fg,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (tune) _TunePanel(index: index),
        ],
      ),
    );
  }
}

/// `tune`: tempo ±6 %, cue, analysis of the deck's title.
class _TunePanel extends ConsumerWidget {
  const _TunePanel({required this.index});
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    final deck = s.decks[index];
    final track = deck.track;
    final analysis = s.analyses[track?.id];
    final speed = deck.snapshot.speed;
    final percent = (speed - 1) * 100;
    final tempo =
        '${percent >= 0 ? '+' : '−'}${percent.abs().toStringAsFixed(1)} %';
    final (confidence, confidenceColor) = djAnalysisWord(
      t,
      s,
      track ??
          const LibraryItem(
            id: -1,
            title: '',
            path: '',
            isVideo: false,
            missing: false,
            favorite: false,
            plays: 0,
          ),
    );
    final corrected = s.bpmOverrides[track?.id];
    Widget label(String text) => SizedBox(
      width: 50,
      child: Text(text, style: DjPro.cap(DjPro.label, 9.5)),
    );
    // Mockup: a card inside the deck, 12 from its sides.
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: const Color(0xFF161616),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: const Color(0xFF2A2A2A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              label('TEMPO'),
              const SizedBox(width: 8),
              Expanded(
                child: DjTouchFader(
                  value: ((speed - .94) / .12).clamp(0.0, 1.0),
                  centerMark: true,
                  onChanged: track == null
                      ? null
                      : (v) => dj.tempo(index, .94 + v * .12),
                  label: t.djTempoHint(DjPro.letter(index)),
                  format: (v) {
                    final p = (v * .12 - .06) * 100;
                    return '${p >= 0 ? '+' : '−'}${p.abs().toStringAsFixed(1)} %';
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 46,
                child: Text(
                  tempo,
                  textAlign: TextAlign.right,
                  style: DjPro.mono(11),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 48,
                child: DjFlatButton(
                  label: '0 %',
                  height: 44,
                  fontSize: 10.5,
                  semanticLabel: t.djTempoReset(DjPro.letter(index)),
                  onTap: track == null || speed == 1
                      ? null
                      : () => dj.tempo(index, 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              label(t.djCuePoint),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  track == null ? '—' : djTime(deck.cue),
                  style: DjPro.mono(12, c: DjPro.warn),
                ),
              ),
              DjFlatButton(
                label: t.djStoreCue,
                height: 44,
                fontSize: 10.5,
                semanticLabel: t.djStoreCueHint(DjPro.letter(index)),
                onTap: track == null ? null : () => dj.setCue(index),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 24),
            child: Row(
              children: [
                label(t.djBpmOrigin),
                const SizedBox(width: 8),
                Text(
                  '${corrected?.toStringAsFixed(1) ?? analysis?.bpm?.toStringAsFixed(1) ?? '—'} BPM',
                  style: DjPro.mono(11),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    track == null ? '' : confidence,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DjPro.text(11, weight: 700, c: confidenceColor),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Mixer ────────────────────────────────────────────────────────────────

class _Mixer extends ConsumerWidget {
  const _Mixer({required this.playheads});
  final DjPlayheads playheads;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    DjWave? wave(int i) {
      final id = s.decks[i].track?.id;
      return id == null ? null : ref.watch(djWaveProvider(id)).value;
    }

    Widget channel(int i) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: 40,
              child: Text('VOL ${DjPro.letter(i)}', style: DjPro.cap()),
            ),
            Expanded(
              child: DjTouchFader(
                value: s.decks[i].volume,
                onChanged: (v) => dj.volume(i, v),
                label: t.djVolumeHint(DjPro.letter(i)),
                format: (v) => '${(v * 100).round()} %',
                fill: DjPro.color(i),
              ),
            ),
            SizedBox(
              width: 28,
              child: Text(
                '${(s.decks[i].volume * 100).round()}',
                textAlign: TextAlign.right,
                style: DjPro.mono(10.5),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 50, right: 38),
          child: SizedBox(
            height: 6,
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: _MeterPainter(
                  index: i,
                  playheads: playheads,
                  wave: wave(i),
                  gain: djGain(s, i),
                  playing: s.decks[i].snapshot.isPlaying,
                ),
              ),
            ),
          ),
        ),
      ],
    );

    return Container(
      color: DjPro.mixer,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                s.transitioning ? t.djTransition : t.djMixer,
                style: DjPro.cap(
                  s.transitioning ? DjPro.deckAStrong : DjPro.label,
                ),
              ),
              const Spacer(),
              Text(
                t.djMixLevels(
                  ((1 - s.crossfader) * 100).round(),
                  (s.crossfader * 100).round(),
                ),
                style: DjPro.mono(10, c: DjPro.label),
              ),
            ],
          ),
          const SizedBox(height: 6),
          channel(0),
          const SizedBox(height: 6),
          channel(1),
          const SizedBox(height: 10),
          DjCrossfader(
            value: s.crossfader,
            onChanged: dj.crossfade,
            height: 48,
            capWidth: 24,
            capHeight: 32,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _Square(
                icon: Icons.remove_rounded,
                label: t.djFadeShorter,
                onTap: s.fadeSeconds <= 2
                    ? null
                    : () => dj.fadeLength(s.fadeSeconds - 1),
              ),
              SizedBox(
                width: 52,
                child: Column(
                  children: [
                    Text(
                      '${s.fadeSeconds.round()} s',
                      style: DjPro.mono(13, bold: true),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        t.djFade.toUpperCase(),
                        maxLines: 1,
                        style: DjPro.cap(),
                      ),
                    ),
                  ],
                ),
              ),
              _Square(
                icon: Icons.add_rounded,
                label: t.djFadeLonger,
                onTap: s.fadeSeconds >= 20
                    ? null
                    : () => dj.fadeLength(s.fadeSeconds + 1),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: DjFlatButton(
                  label: t.djMix,
                  height: 44,
                  padding: 2,
                  fontSize: 10,
                  expand: true,
                  semanticLabel: t.djMixNow,
                  onTap: s.transitioning ? null : dj.next,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Square extends StatelessWidget {
  const _Square({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: label,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: DjPro.button,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: DjPro.lineStrong),
        ),
        child: Icon(
          icon,
          size: 18,
          color: onTap == null ? DjPro.disabled : DjPro.fg,
        ),
      ),
    ),
  );
}

/// 16 segments: the analysed level at the playing position × the deck's
/// gain (as on Windows, an indication from the analysis).
class _MeterPainter extends CustomPainter {
  _MeterPainter({
    required this.index,
    required this.playheads,
    required this.wave,
    required this.gain,
    required this.playing,
  }) : super(repaint: playheads);
  final int index;
  final DjPlayheads playheads;
  final DjWave? wave;
  final double gain;
  final bool playing;

  @override
  void paint(Canvas canvas, Size size) {
    const segments = 16;
    final w = size.width / segments;
    final level = playing
        ? djWaveLevelAt(wave, playheads.seconds(index)) * gain
        : 0.0;
    final lit = (level * segments).round();
    for (var k = 0; k < segments; k++) {
      final color = k >= lit
          ? const Color(0xFF262626)
          : k >= 14
          ? DjPro.danger
          : k >= 11
          ? DjPro.warn
          : DjPro.color(index);
      canvas.drawRect(
        Rect.fromLTWH(k * w, 0, w - 2, size.height),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_MeterPainter o) => true;
}

// ── Library: tabs, rows ──────────────────────────────────────────────────

class _LibraryState {
  int tab = 0;
  String search = '';
  bool close = false, unplayed = false, analysed = false;
}

class _Tabs extends ConsumerWidget {
  const _Tabs({required this.state, required this.onChanged});
  final _LibraryState state;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final queue = ref.watch(djProvider.select((s) => s.queue.length));
    final labels = [
      t.djLibraryCaps,
      t.djTabQueue(queue),
      t.djTabSuggestions,
      t.djTabHistory,
    ];
    return Container(
      height: 44,
      color: DjPro.row,
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: state.tab == i,
                label: labels[i],
                excludeSemantics: true,
                child: InkWell(
                  onTap: () {
                    state.tab = i;
                    onChanged();
                  },
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: state.tab == i ? DjPro.tabActive : null,
                      border: Border(
                        bottom: BorderSide(
                          color: state.tab == i ? DjPro.fg : DjPro.line,
                          width: state.tab == i ? 2 : 1,
                        ),
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          labels[i],
                          maxLines: 1,
                          style: DjPro.text(
                            10.5,
                            weight: 700,
                            tracking: .04,
                            c: state.tab == i ? DjPro.white : DjPro.fg2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TabsHeader extends SliverPersistentHeaderDelegate {
  _TabsHeader({required this.state, required this.onChanged});
  final _LibraryState state;
  final VoidCallback onChanged;
  @override
  double get minExtent => 44;
  @override
  double get maxExtent => 44;
  @override
  Widget build(BuildContext context, double shrink, bool overlaps) =>
      _Tabs(state: state, onChanged: onChanged);
  @override
  bool shouldRebuild(_TabsHeader old) => true;
}

/// Landscape: the side panel (tabs and a list).
class _LibraryPanel extends ConsumerWidget {
  const _LibraryPanel({
    required this.state,
    required this.onChanged,
    required this.onLoaded,
  });
  final _LibraryState state;
  final VoidCallback onChanged;
  final VoidCallback onLoaded;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Tabs(state: state, onChanged: onChanged),
      Expanded(
        child: CustomScrollView(
          slivers: _librarySlivers(
            context,
            ref,
            state,
            onChanged,
            onLoaded: onLoaded,
          ),
        ),
      ),
    ],
  );
}

/// The current tab's content as slivers (portrait page, landscape panel).
List<Widget> _librarySlivers(
  BuildContext context,
  WidgetRef ref,
  _LibraryState state,
  VoidCallback onChanged, {
  required VoidCallback? onLoaded,
}) {
  final t = L10n.of(context);
  // Not the deck positions: playback does not refilter the library.
  ref.watch(djProvider.select((s) => s.listView));
  final s = ref.read(djProvider);
  final dj = ref.read(djProvider.notifier);
  Future<void> load(int deck, LibraryItem track) async {
    await djLoadTrack(context, ref, deck, track);
    onLoaded?.call();
  }

  Widget empty(String text) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: DjPro.text(12.5, c: DjPro.fg2),
      ),
    ),
  );

  switch (state.tab) {
    case 0:
      final lead = s.effectiveBpm(s.decks[s.lead].track?.id);
      final needle = state.search.trim().toLowerCase();
      final rows = [
        for (final tr in s.library)
          if (!tr.isVideo &&
              (needle.isEmpty ||
                  '${tr.title} ${tr.artist ?? ''}'.toLowerCase().contains(
                    needle,
                  )) &&
              (!state.unplayed || !s.played.contains(tr.id)) &&
              (!state.analysed || s.analyses.containsKey(tr.id)) &&
              (!state.close || djTempoClose(lead, s.effectiveBpm(tr.id))))
            tr,
      ];
      Widget chip(String label, bool on, VoidCallback flip) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Semantics(
          button: true,
          toggled: on,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            onTap: () {
              flip();
              onChanged();
            },
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? DjPro.lineStrong : const Color(0xFF1C1C1C),
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: on ? DjPro.fg2 : DjPro.border),
              ),
              child: Text(
                label,
                style: DjPro.text(
                  11,
                  weight: 700,
                  c: on ? DjPro.white : DjPro.fg2,
                ),
              ),
            ),
          ),
        ),
      );
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: SizedBox(
              height: 44,
              child: TextFormField(
                initialValue: state.search,
                onChanged: (v) {
                  state.search = v;
                  onChanged();
                },
                style: DjPro.text(14),
                cursorColor: DjPro.fg,
                decoration: InputDecoration(
                  hintText: t.djSearchHint,
                  hintStyle: DjPro.text(13, c: DjPro.off),
                  // Mockup: icon 10 from the edge, 6 before the text.
                  prefixIcon: const Padding(
                    padding: EdgeInsets.only(left: 10, right: 6),
                    child: Icon(Icons.search_rounded, size: 18),
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 34),
                  prefixIconColor: DjPro.label,
                  filled: true,
                  fillColor: const Color(0xFF111111),
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(2),
                    borderSide: const BorderSide(color: Color(0xFF333333)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(2),
                    borderSide: const BorderSide(color: DjPro.fg2),
                  ),
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              children: [
                chip(
                  t.djTempoClose,
                  state.close,
                  () => state.close = !state.close,
                ),
                chip(
                  t.djUnplayed,
                  state.unplayed,
                  () => state.unplayed = !state.unplayed,
                ),
                chip(
                  t.djAnalysed,
                  state.analysed,
                  () => state.analysed = !state.analysed,
                ),
              ],
            ),
          ),
        ),
        if (rows.isEmpty)
          empty(s.library.isEmpty ? t.djNoTracks : t.djNoMatch)
        else
          SliverFixedExtentList(
            itemExtent: 62,
            delegate: SliverChildBuilderDelegate(
              (context, i) =>
                  _TrackRow(track: rows[i], alt: i.isOdd, onLoad: load),
              childCount: rows.length,
            ),
          ),
      ];
    case 1:
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: DjSegment(
              labels: [t.djKeepQueue, t.djCompleteAuto],
              selected: s.complement ? 1 : 0,
              height: 44,
              expand: true,
              fontSize: 11,
              onChanged: (i) => dj.complement(i == 1),
            ),
          ),
        ),
        if (s.queue.isEmpty)
          empty(t.djQueueEmpty)
        else
          SliverFixedExtentList(
            itemExtent: 56,
            delegate: SliverChildBuilderDelegate((context, i) {
              final tr = s.queue[i];
              final bpm = s.effectiveBpm(tr.id);
              return Container(
                padding: const EdgeInsets.only(left: 10),
                decoration: BoxDecoration(
                  color: i == 0 ? DjPro.tabActive : null,
                  border: const Border(bottom: BorderSide(color: DjPro.line)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 22,
                      child: Text(
                        '${i + 1}',
                        style: DjPro.mono(11, c: DjPro.label),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DjPro.text(13, weight: 700, c: DjPro.white),
                          ),
                          Text(
                            i == 0 && s.lockedNext
                                ? t.djNextLocked
                                : tr.artist ?? '—',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DjPro.text(11.5, c: DjPro.fg2),
                          ),
                        ],
                      ),
                    ),
                    Text(bpm?.toStringAsFixed(1) ?? '—', style: DjPro.mono(11)),
                    if (i == 0)
                      DjMiniButton(
                        size: 44,
                        icon: s.lockedNext
                            ? Icons.lock_rounded
                            : Icons.lock_open_rounded,
                        color: s.lockedNext ? DjPro.fg : null,
                        tooltip: s.lockedNext ? t.djUnlockNext : t.djLockNext,
                        onTap: () => dj.lockNext(!s.lockedNext),
                      )
                    else
                      DjMiniButton(
                        size: 44,
                        icon: Icons.arrow_upward_rounded,
                        tooltip: t.djMoveUp,
                        onTap: s.lockedNext && i == 1
                            ? null
                            : () => dj.move(i, i - 1),
                      ),
                    DjMiniButton(
                      size: 44,
                      icon: Icons.close_rounded,
                      tooltip: t.djRemoveFromQueue,
                      onTap: () => dj.remove(i),
                    ),
                  ],
                ),
              );
            }, childCount: s.queue.length),
          ),
      ];
    case 2:
      final suggestions = djSuggestions(s);
      final lead = s.decks[s.lead].track;
      final bpm = s.effectiveBpm(lead?.id);
      final energy = djEnergyLevels(s.analyses)[lead?.id];
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: Text(
              lead == null
                  ? t.djReferenceNone
                  : t.djReference(
                      DjPro.letter(s.lead),
                      bpm == null ? '—' : '${bpm.round()} BPM',
                      '${energy ?? '—'}',
                    ),
              style: DjPro.mono(10.5, c: DjPro.label),
            ),
          ),
        ),
        if (suggestions.isEmpty)
          empty(t.djSuggestionsEmpty)
        else
          SliverFixedExtentList(
            itemExtent: 56,
            delegate: SliverChildBuilderDelegate((context, i) {
              final sug = suggestions[i];
              final b = s.effectiveBpm(sug.track.id);
              return Container(
                padding: const EdgeInsets.only(left: 10),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: DjPro.line)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 42,
                      child: Text(
                        b == null ? '—' : b.toStringAsFixed(0),
                        style: DjPro.mono(12, bold: true),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sug.track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DjPro.text(13, weight: 700, c: DjPro.white),
                          ),
                          Text(
                            djReasonsText(t, sug.reasons),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DjPro.text(11.5, c: DjPro.fg2),
                          ),
                        ],
                      ),
                    ),
                    DjMiniButton(
                      size: 44,
                      text: '+',
                      tooltip: t.djAddSuggestion,
                      onTap: () => dj.enqueue(sug.track),
                    ),
                  ],
                ),
              );
            }, childCount: suggestions.length),
          ),
      ];
    default:
      final byId = {for (final tr in s.library) tr.id: tr};
      final rows = [
        for (final h in s.history.reversed)
          if (byId[h.trackId] != null) (h, byId[h.trackId]!),
      ];
      String two(int v) => v.toString().padLeft(2, '0');
      return [
        if (rows.isEmpty)
          empty(t.djHistoryEmpty)
        else
          SliverFixedExtentList(
            itemExtent: 52,
            delegate: SliverChildBuilderDelegate((context, i) {
              final (h, tr) = rows[i];
              final (status, color) = switch (h.status) {
                DjHistoryStatus.played => (t.djHistPlayed, DjPro.fg2),
                DjHistoryStatus.preloaded => (t.djHistPreloaded, DjPro.off),
                DjHistoryStatus.skipped => (t.djHistSkipped, DjPro.off),
                DjHistoryStatus.error => (t.djHistError, DjPro.danger),
              };
              final deck = h.deck == null
                  ? ''
                  : t.djHistDeck(DjPro.letter(h.deck!));
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: DjPro.line)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 46,
                      child: Text(
                        '${two(h.at.hour)}:${two(h.at.minute)}',
                        style: DjPro.mono(11, c: DjPro.label),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DjPro.text(13, weight: 700, c: DjPro.white),
                          ),
                          Text(
                            '${tr.artist ?? '—'}$deck',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DjPro.text(11.5, c: DjPro.fg2),
                          ),
                        ],
                      ),
                    ),
                    Text(status, style: DjPro.text(11, weight: 700, c: color)),
                  ],
                ),
              );
            }, childCount: rows.length),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: DjFlatButton(
              label: t.djResetHistory,
              height: 44,
              fontSize: 10.5,
              expand: true,
              onTap:
                  s.history.isEmpty &&
                      s.played.isEmpty &&
                      s.excluded.isEmpty &&
                      s.excludedArtists.isEmpty
                  ? null
                  : dj.clearHistory,
            ),
          ),
        ),
      ];
  }
}

/// A library row (62 dp): title and its place in the party, artist, tempo,
/// length and analysis; A, B and + at 44 dp. A long press opens the
/// title's actions.
class _TrackRow extends ConsumerWidget {
  const _TrackRow({
    required this.track,
    required this.alt,
    required this.onLoad,
  });
  final LibraryItem track;
  final bool alt;
  final Future<void> Function(int deck, LibraryItem track) onLoad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    ref.watch(djProvider.select((s) => s.listView));
    final s = ref.read(djProvider);
    final dj = ref.read(djProvider.notifier);
    final (tag, tagColor) = djRowState(t, s, track);
    final (word, wordColor) = djAnalysisWord(t, s, track);
    final bpm = s.effectiveBpm(track.id);
    final secs = track.durationSecs ?? 0;
    // Mockup: a reliable analysis says nothing; the BPM is greyed when
    // uncertain or unknown.
    final shown = word == t.djAnaReliable ? '' : word;
    final a = s.analyses[track.id];
    final bpmColor = bpm == null
        ? DjPro.off
        : !s.bpmOverrides.containsKey(track.id) &&
              (a == null || a.confidence < djReliableConfidence)
        ? DjPro.fg2
        : DjPro.fg;
    Widget button(String label, Widget face, VoidCallback? onTap) => Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Tooltip(
        message: label,
        child: Semantics(
          button: true,
          enabled: onTap != null,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(3),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF262626),
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: const Color(0xFF3A3A3A)),
              ),
              child: Opacity(opacity: onTap == null ? .35 : 1, child: face),
            ),
          ),
        ),
      ),
    );
    return GestureDetector(
      onLongPress: () => _actions(context, ref),
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        decoration: BoxDecoration(
          color: DjPro.row,
          border: const Border(bottom: BorderSide(color: Color(0xFF222222))),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DjPro.text(13, weight: 700, c: DjPro.fg),
                        ),
                      ),
                      if (tag.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(
                          tag,
                          style: DjPro.text(9.5, weight: 700, c: tagColor),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    track.artist ?? '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DjPro.text(11.5, c: DjPro.fg2),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text:
                              '${bpm == null ? '—' : bpm.toStringAsFixed(1)} BPM',
                          style: DjPro.mono(10.5, c: bpmColor),
                        ),
                        TextSpan(
                          text:
                              '   ${secs > 0 ? djTime(Duration(milliseconds: (secs * 1000).round())) : '—'}',
                          style: DjPro.mono(10.5, c: DjPro.label),
                        ),
                        if (shown.isNotEmpty)
                          TextSpan(
                            text: '   $shown',
                            style: DjPro.text(10.5, weight: 600, c: wordColor),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            button(
              t.djLoadOn('A'),
              Text(
                'A',
                style: DjPro.text(13, weight: 700, c: DjPro.deckAStrong),
              ),
              track.missing ? null : () => onLoad(0, track),
            ),
            button(
              t.djLoadOn('B'),
              Text(
                'B',
                style: DjPro.text(13, weight: 700, c: DjPro.deckBStrong),
              ),
              track.missing ? null : () => onLoad(1, track),
            ),
            button(
              t.djAddToQueue,
              const Icon(Icons.add_rounded, size: 20, color: DjPro.fg),
              () => dj.enqueue(track),
            ),
          ],
        ),
      ),
    );
  }

  void _actions(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final dj = ref.read(djProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: DjPro.mixer,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DjPro.text(14, weight: 700, c: DjPro.white),
              ),
            ),
            for (final (label, action) in [
              (t.djFixBpm, () => djCorrectBpm(context, ref, track)),
              (t.djReanalyse, () => dj.reanalyse(track)),
              (t.djExcludeTitle, () async => dj.exclude(track)),
              if (track.artist?.trim().isNotEmpty ?? false)
                (t.djExcludeArtist, () async => dj.excludeArtist(track)),
            ])
              ListTile(
                minTileHeight: 48,
                title: Text(label, style: DjPro.text(13.5)),
                onTap: () {
                  Navigator.pop(sheet);
                  action();
                },
              ),
          ],
        ),
      ),
    );
  }
}

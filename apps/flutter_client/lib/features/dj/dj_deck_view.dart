import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../src/rust/api/library.dart';
import '../../l10n/app_localizations.dart';
import 'dj_analysis.dart';
import 'dj_controller.dart';
import 'dj_model.dart';
import 'dj_style.dart';
import 'dj_wave_view.dart';

/// Output gain of deck [i] in the mix (crossfader × deck × general).
double djGain(DjState s, int i) => djDeckGains(s)[i];

/// What a deck is doing (README § ÉTAT).
enum DjDeckStatus { empty, loaded, preparing, muted, audible, error }

DjDeckStatus djDeckStatus(DjState s, int i) {
  final d = s.decks[i];
  if (d.track == null) return DjDeckStatus.empty;
  if (d.snapshot.error != null) return DjDeckStatus.error;
  if (d.loading) return DjDeckStatus.preparing;
  if (d.snapshot.isPlaying) {
    return djGain(s, i) > .02 ? DjDeckStatus.audible : DjDeckStatus.muted;
  }
  if (s.prepared != null && s.prepared == d.track!.id) {
    return DjDeckStatus.preparing;
  }
  return DjDeckStatus.loaded;
}

/// Analysis confidence in words: reliable, uncertain, unavailable.
(String, Color) djConfidence(L10n t, DjAnalysis? a, String? error) =>
    error != null
    ? (t.djConfUnavailable, DjPro.danger)
    : a == null
    ? (t.djConfPending, DjPro.off)
    : a.bpm == null || a.confidence < djReliableConfidence
    ? (t.djConfUncertain, DjPro.warn)
    : (t.djConfReliable, DjPro.fg);

/// One deck: header (letter, title, overview, BPM and remaining time) and
/// body (information, jog with transport, tempo). B mirrors A.
class DjDeckView extends ConsumerWidget {
  const DjDeckView({
    super.key,
    required this.index,
    required this.playheads,
    required this.onDrop,
  });
  final int index;
  final DjPlayheads playheads;

  /// A track dropped on the deck (the screen protects an audible deck).
  final ValueChanged<LibraryItem> onDrop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    final deck = s.decks[index];
    final track = deck.track;
    final analysis = s.analyses[track?.id];
    final mirror = index == 1;
    final status = djDeckStatus(s, index);
    final bpm = s.effectiveBpm(track?.id);

    final head = <Widget>[
      _DeckTab(index: index, audible: status == DjDeckStatus.audible),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Column(
            crossAxisAlignment: mirror
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text.rich(
                TextSpan(
                  children: track == null
                      ? [
                          TextSpan(
                            text: L10n.of(context).djDropHere,
                            style: DjPro.text(15, c: DjPro.off, weight: 600),
                          ),
                        ]
                      : [
                          if (track.artist != null)
                            TextSpan(
                              text: '${track.artist} – ',
                              style: DjPro.text(15, c: DjPro.fg2, weight: 600),
                            ),
                          TextSpan(
                            text: track.title,
                            style: DjPro.text(15, c: DjPro.white, weight: 700),
                          ),
                        ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: mirror ? TextAlign.end : TextAlign.start,
              ),
              SizedBox(
                height: 18,
                child: DjOverview(
                  index: index,
                  values: analysis?.waveform ?? const [],
                  duration: deck.snapshot.duration,
                  cue: deck.cue,
                  playheads: playheads,
                  onSeek: track == null ? null : (d) => dj.seek(index, d),
                ),
              ),
            ],
          ),
        ),
      ),
      _BpmRemaining(
        index: index,
        bpm: bpm == null ? null : bpm * deck.snapshot.speed,
        deck: deck,
        playheads: playheads,
        mirror: mirror,
      ),
    ];

    final body = <Widget>[
      SizedBox(
        width: 192,
        child: _DeckInfo(index: index, playheads: playheads),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) {
            final jog = math.max(
              120.0,
              math.min(216.0, math.min(box.maxWidth, box.maxHeight - 50)),
            );
            // 70 px buttons, narrower in a small window.
            final button = ((box.maxWidth - 16) / 3).clamp(40.0, 70.0);
            return Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (!s.showJogs)
                  const SizedBox.shrink()
                else
                  SizedBox.square(
                    dimension: jog,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _JogPainter(
                          index: index,
                          playheads: playheads,
                          duration:
                              deck.snapshot.duration.inMilliseconds / 1000,
                          loaded: track != null,
                        ),
                      ),
                    ),
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DjTransportButton(
                      width: button,
                      label: 'CUE',
                      semanticLabel: L10n.of(context)
                          .djCueHint(DjPro.letter(index)),
                      onTap: track == null ? null : () => dj.cue(index),
                    ),
                    const SizedBox(width: 8),
                    DjPlayButton(
                      width: button,
                      index: index,
                      playing: deck.snapshot.isPlaying,
                      onTap: track == null || deck.loading
                          ? null
                          : () => dj.toggle(index),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: L10n.of(context).djSyncUnavailable,
                      child: DjTransportButton(
                        width: button,
                        label: 'SYNC',
                        semanticLabel: L10n.of(context).djSyncUnavailableShort,
                        warningBadge: true,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
      const SizedBox(width: 10),
      SizedBox(
        width: 62,
        child: _TempoColumn(
          index: index,
          speed: deck.snapshot.speed,
          onChanged: track == null ? null : (v) => dj.tempo(index, v),
        ),
      ),
    ];

    return DragTarget<LibraryItem>(
      onAcceptWithDetails: (d) => onDrop(d.data),
      builder: (context, candidates, _) => Container(
        foregroundDecoration: candidates.isEmpty
            ? null
            : BoxDecoration(
                border: Border.all(color: DjPro.color(index), width: 2),
              ),
        color: DjPro.deck,
        child: Column(
          children: [
            Container(
              height: 58,
              color: DjPro.deckHead,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: mirror ? head.reversed.toList() : head,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: mirror ? body.reversed.toList() : body,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeckTab extends StatelessWidget {
  const _DeckTab({required this.index, required this.audible});
  final int index;
  final bool audible;
  @override
  Widget build(BuildContext context) => Semantics(
    label: audible
        ? L10n.of(context).djDeckAudible(DjPro.letter(index))
        : L10n.of(context).djDeck(DjPro.letter(index)),
    excludeSemantics: true,
    child: Container(
      width: 24,
      alignment: Alignment.center,
      color: audible ? DjPro.color(index) : DjPro.button,
      child: Text(
        DjPro.letter(index),
        style: DjPro.text(
          14,
          weight: 700,
          c: audible ? DjPro.ink(index) : DjPro.fg2,
        ),
      ),
    ),
  );
}

class _BpmRemaining extends StatelessWidget {
  const _BpmRemaining({
    required this.index,
    required this.bpm,
    required this.deck,
    required this.playheads,
    required this.mirror,
  });
  final int index;
  final double? bpm;
  final DjDeck deck;
  final DjPlayheads playheads;
  final bool mirror;

  @override
  Widget build(BuildContext context) {
    Widget line(String label, Widget value) {
      final fitted = Flexible(
        child: FittedBox(fit: BoxFit.scaleDown, child: value),
      );
      return Row(
        mainAxisAlignment: mirror
            ? MainAxisAlignment.start
            : MainAxisAlignment.end,
        children: mirror
            ? [
                fitted,
                const SizedBox(width: 12),
                Text(label, style: DjPro.cap()),
              ]
            : [
                Text(label, style: DjPro.cap()),
                const SizedBox(width: 12),
                fitted,
              ],
      );
    }

    return Container(
      width: 150,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        border: Border(
          left: mirror ? BorderSide.none : const BorderSide(color: DjPro.seam),
          right: mirror ? const BorderSide(color: DjPro.seam) : BorderSide.none,
        ),
      ),
      child: Column(
        crossAxisAlignment: mirror
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          line(
            'BPM',
            Text(
              bpm == null ? '—' : bpm!.toStringAsFixed(2),
              style: DjPro.mono(
                20,
                c: DjPro.strong(index),
                bold: true,
              ).copyWith(height: 1.1),
            ),
          ),
          line(
            L10n.of(context).djRemaining,
            ListenableBuilder(
              listenable: playheads,
              builder: (context, _) {
                final total = deck.snapshot.duration.inMilliseconds / 1000;
                final left = math.max(0.0, total - playheads.seconds(index));
                final urgent =
                    deck.snapshot.isPlaying && total > 0 && left < 20;
                return Text(
                  deck.track == null || total <= 0
                      ? '—'
                      : djTime(
                          Duration(milliseconds: (left * 1000).round()),
                          tenths: true,
                        ),
                  style: DjPro.mono(
                    15,
                    c: urgent ? DjPro.danger : DjPro.fg,
                    bold: true,
                  ).copyWith(height: 1.1),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DeckInfo extends ConsumerWidget {
  const _DeckInfo({required this.index, required this.playheads});
  final int index;
  final DjPlayheads playheads;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    final deck = s.decks[index];
    final track = deck.track;
    final analysis = s.analyses[track?.id];
    final status = djDeckStatus(s, index);
    final (stateText, stateColor) = switch (status) {
      DjDeckStatus.empty => (L10n.of(context).djStEmpty, DjPro.off),
      DjDeckStatus.loaded => (L10n.of(context).djStLoaded, DjPro.fg2),
      DjDeckStatus.preparing => (L10n.of(context).djStPreparing, DjPro.warn),
      DjDeckStatus.muted => (L10n.of(context).djStMuted, DjPro.fg2),
      DjDeckStatus.audible => (
        L10n.of(context).djStAudible,
        DjPro.color(index),
      ),
      DjDeckStatus.error => (L10n.of(context).djStError, DjPro.danger),
    };
    final corrected = s.bpmOverrides[track?.id];
    final (confidence, confidenceColor) = djConfidence(
      L10n.of(context),
      analysis,
      s.analysisErrors[track?.id],
    );

    Widget box({required Widget child, double height = 40}) => Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: DjPro.box,
        border: Border.all(color: DjPro.line),
        borderRadius: BorderRadius.circular(2),
      ),
      child: child,
    );

    Widget measure(String value, String label, Color color) => Expanded(
      child: box(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: DjPro.mono(
                  13,
                  c: color,
                  bold: true,
                ).copyWith(height: 1.1),
              ),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: DjPro.cap(DjPro.label, 8.5).copyWith(letterSpacing: .4),
              ),
            ),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DjSectionTitle(L10n.of(context).djState),
        Semantics(
          label: L10n.of(context).djStateOf(DjPro.letter(index), stateText),
          child: box(
            height: 28,
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: stateColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    stateText,
                    maxLines: 1,
                    style: DjPro.text(10.5, weight: 700, c: stateColor),
                  ),
                ),
                ListenableBuilder(
                  listenable: playheads,
                  builder: (context, _) => Text(
                    track == null
                        ? ''
                        : '${djTime(Duration(milliseconds: (playheads.seconds(index) * 1000).round()))}/${djTime(deck.snapshot.duration)}',
                    style: DjPro.mono(10.5, c: DjPro.fg2),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 9),
        DjSectionTitle(L10n.of(context).djAnalysis),
        Row(
          children: [
            measure(
              corrected != null
                  ? corrected.toStringAsFixed(1)
                  : analysis?.bpm?.toStringAsFixed(1) ?? '—',
              corrected != null
                  ? L10n.of(context).djBpmCorrected
                  : L10n.of(context).djBpmOriginal,
              DjPro.fg,
            ),
            const SizedBox(width: 6),
            measure(confidence, L10n.of(context).djConfidence, confidenceColor),
          ],
        ),
        const SizedBox(height: 9),
        DjSectionTitle(L10n.of(context).djCuePoint),
        Row(
          children: [
            Expanded(
              child: DjFlatButton(
                label: L10n.of(context).djStoreCue,
                height: 30,
                fontSize: 9.5,
                padding: 1,
                semanticLabel: L10n.of(context)
                    .djStoreCueHint(DjPro.letter(index)),
                onTap: track == null ? null : () => dj.setCue(index),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: DjFlatButton(
                label: L10n.of(context).djRecallCue,
                height: 30,
                fontSize: 9.5,
                padding: 1,
                semanticLabel: L10n.of(context)
                    .djRecallCueHint(DjPro.letter(index)),
                onTap: track == null ? null : () => dj.cue(index),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              width: 44,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: DjPro.box,
                border: Border.all(color: DjPro.line),
                borderRadius: BorderRadius.circular(2),
              ),
              child: Text(
                track == null ? '—' : djTime(deck.cue),
                style: DjPro.mono(11, c: DjPro.warn, bold: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        const DjSectionTitle('AUTO DJ'),
        ListenableBuilder(
          listenable: playheads,
          builder: (context, _) {
            final text = _autoLine(L10n.of(context), s, index, playheads);
            return Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  color: s.auto ? DjPro.color(index) : DjPro.off,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DjPro.text(11, c: s.auto ? DjPro.fg : DjPro.fg2),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  static String _autoLine(L10n t, DjState s, int i, DjPlayheads playheads) =>
      djAutoLine(t, s, i, playheads);
}

/// The deck's Auto DJ line: « Manuel », « Sortie dans 0:19 »…
String djAutoLine(L10n t, DjState s, int i, DjPlayheads playheads) {
  {
    if (!s.auto) return t.djAutoManual;
    final deck = s.decks[i];
    final fade = (s.transitionSeconds ?? s.fadeSeconds).round();
    final incoming = s.prepared != null && deck.track?.id == s.prepared;
    if (s.transitioning) {
      final kind = s.shortTransition ? t.djKindShort : t.djKindFade;
      return incoming ? t.djAutoIn(kind, fade) : t.djAutoOut(kind, fade);
    }
    final lead = s.decks[s.lead];
    final total = lead.snapshot.duration.inMilliseconds / 1000;
    final left = total <= 0
        ? null
        : math.max(
            0.0,
            (total - playheads.seconds(s.lead)) /
                    lead.snapshot.speed.clamp(.1, 4) -
                s.fadeSeconds,
          );
    String when() => left == null
        ? '—'
        : djTime(Duration(milliseconds: (left * 1000).round()));
    if (i == s.lead && deck.track != null) return t.djOutIn(when());
    if (incoming) return t.djPreloadedIn(when());
    if (s.queue.isEmpty && !s.complement) {
      return t.djQueueEmptyEnd;
    }
    return t.djPreparingNext;
  }
}

class _TempoColumn extends StatelessWidget {
  const _TempoColumn({
    required this.index,
    required this.speed,
    required this.onChanged,
  });
  final int index;
  final double speed;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final percent = (speed - 1) * 100;
    final text =
        '${percent >= 0 ? '+' : '−'}${percent.abs().toStringAsFixed(1)}%';
    return Column(
      children: [
        Text('TEMPO', style: DjPro.cap()),
        const SizedBox(height: 4),
        Text(text, style: DjPro.mono(11, c: DjPro.fg, bold: true)),
        const SizedBox(height: 6),
        Expanded(
          child: DjVFader(
            value: ((speed - .94) / .12).clamp(0.0, 1.0),
            onChanged: onChanged == null
                ? null
                : (v) => onChanged!(.94 + v * .12),
            label: L10n.of(context).djTempoHint(DjPro.letter(index)),
            format: (v) {
              final p = (v * .12 - .06) * 100;
              return '${p >= 0 ? '+' : '−'}${p.abs().toStringAsFixed(1)} %';
            },
            centerMark: true,
          ),
        ),
        const SizedBox(height: 6),
        Text('±6 %', style: DjPro.mono(9.5, c: DjPro.label)),
        const SizedBox(height: 6),
        DjFlatButton(
          label: '0 %',
          height: 22,
          fontSize: 10,
          semanticLabel: L10n.of(context).djTempoReset(DjPro.letter(index)),
          onTap: onChanged == null || speed == 1 ? null : () => onChanged!(1),
        ),
      ],
    );
  }
}

/// Jog: progress ring, graduated crown, grooved platter turning at 33 rpm
/// while the deck plays (its angle follows the position), centre label in
/// the deck's subtle colour.
class _JogPainter extends CustomPainter {
  _JogPainter({
    required this.index,
    required this.playheads,
    required this.duration,
    required this.loaded,
  }) : super(repaint: playheads);
  final int index;
  final DjPlayheads playheads;
  final double duration;
  final bool loaded;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    final position = playheads.seconds(index);
    final progress = duration <= 0 ? 0.0 : (position / duration).clamp(0.0, 1);
    canvas.drawCircle(c, r, Paint()..color = DjPro.button);
    if (loaded) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r - 1.5),
        -math.pi / 2,
        progress * math.pi * 2,
        false,
        Paint()
          ..color = DjPro.color(index)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
    canvas.drawCircle(c, r - 3, Paint()..color = DjPro.jogFace);
    final tick = Paint()
      ..color = const Color(0xFF4A4A4A)
      ..strokeWidth = 1.6;
    for (var a = 0.0; a < 360; a += 5) {
      final rad = a * math.pi / 180;
      final dir = Offset(math.cos(rad), math.sin(rad));
      canvas.drawLine(c + dir * (r - 9), c + dir * (r - 17), tick);
    }
    canvas.drawCircle(c, r - 19, Paint()..color = const Color(0xFF111111));
    final groove = Paint()
      ..color = const Color(0xFF1B1B1B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final label = r * .36;
    for (var rr = r - 27; rr > label + 3; rr -= 4) {
      canvas.drawCircle(c, rr, groove);
    }
    canvas.drawCircle(c, label, Paint()..color = DjPro.subtle(index));
    canvas.drawCircle(c, 4, Paint()..color = const Color(0xFF0A0A0A));
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(position * 198 * math.pi / 180);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-2, -(r - 21), 4, 18),
        const Radius.circular(1),
      ),
      Paint()..color = loaded ? DjPro.white : DjPro.off,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_JogPainter o) =>
      o.duration != duration || o.loaded != loaded || o.index != index;
}

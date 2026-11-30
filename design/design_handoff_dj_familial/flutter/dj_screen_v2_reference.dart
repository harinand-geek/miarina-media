// RÉFÉRENCE DE DESIGN — DJ familial v2 (interface « logiciel DJ »).
// Squelette non compilé : structure, painters et valeurs exactes du
// prototype `DJ familial v2.dc.html`. Branché sur les noms actuels de
// `DjController` / `DjState` (features/dj) ; adapter les signatures.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/tokens.dart';
import '../../design/widgets/logo.dart';
import 'dj_analysis.dart';
import 'dj_controller.dart';
import 'dj_model.dart';

/// Surfaces et gris propres à l'écran DJ (à déplacer dans tokens.dart).
abstract final class DjPro {
  static const strip = Color(0xFF0C0C0C);
  static const bar = Color(0xFF101010);
  static const bg = Color(0xFF141414);
  static const box = Color(0xFF161616);
  static const deckHead = Color(0xFF181818);
  static const row = Color(0xFF191919);
  static const rowAlt = Color(0xFF1C1C1C);
  static const deck = Color(0xFF1E1E1E);
  static const mixer = Color(0xFF232323);
  static const button = Color(0xFF2A2A2A);
  static const buttonHover = Color(0xFF333333);
  static const selected = Color(0xFF2A2A2A);
  static const line = Color(0xFF2A2A2A);
  static const lineStrong = Color(0xFF3A3A3A);
  static const seam = Color(0xFF0E0E0E);
  static const slot = Color(0xFF050505);
  // 4 niveaux de texte uniquement.
  static const fg = Color(0xFFE0E0E0);
  static const fg2 = Color(0xFFA8A8A8);
  static const label = Color(0xFF8C8C8C);
  static const off = Color(0xFF6E6E6E);
  // Couleurs de platine : jamais pour la sélection d'UI.
  static const deckA = Color(0xFF35C9BD), deckAStrong = Color(0xFF5FE0D5);
  static const deckASubtle = Color(0xFF1F3A3C), deckAInk = Color(0xFF062320);
  static const deckADim = Color(0xFF1D6E68), deckAHi = Color(0xFF7FEAE1);
  static const deckB = Color(0xFFFF7A45), deckBStrong = Color(0xFFFF9166);
  static const deckBSubtle = Color(0xFF3A2620), deckBInk = Color(0xFF1F0C03);
  static const deckBDim = Color(0xFF8A3F22), deckBHi = Color(0xFFFFB591);
  static const warn = Color(0xFFE8B04B), danger = Color(0xFFF07070);

  static Color color(int i) => i == 0 ? deckA : deckB;
  static Color strong(int i) => i == 0 ? deckAStrong : deckBStrong;
  static Color subtle(int i) => i == 0 ? deckASubtle : deckBSubtle;
  static Color ink(int i) => i == 0 ? deckAInk : deckBInk;

  /// Étiquette 9.5 px majuscules, tracking .1 em.
  static TextStyle cap([Color c = label]) => MmType.overline.copyWith(
    fontSize: 9.5,
    letterSpacing: 0.95,
    fontWeight: FontWeight.w700,
    color: c,
  );
  static TextStyle mono(double size, {Color c = fg, bool bold = false}) =>
      MmType.monoStyle(size: size, weight: bold ? 700 : 500, color: c);
}

class DjScreenV2 extends ConsumerWidget {
  const DjScreenV2({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    return ColoredBox(
      color: DjPro.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _TopBar(), // 34 px (barre de titre custom Windows)
          const SizedBox(height: 128, child: _WaveStrip()),
          if (s.message != null) _MessageBar(text: s.message!),
          const SizedBox(
            height: 358,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _Deck(index: 0)),
                SizedBox(width: 300, child: _Mixer()),
                Expanded(child: _Deck(index: 1)),
              ],
            ),
          ),
          const Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 200, child: _Sources()),
                Expanded(child: _TrackTable()),
                SizedBox(width: 360, child: _SidePanel()),
              ],
            ),
          ),
          const _StatusBar(), // 22 px
        ],
      ),
    );
  }
}

// ── Barre de titre ────────────────────────────────────────────────────────
class _TopBar extends ConsumerWidget {
  const _TopBar();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    return Container(
      height: 34,
      padding: const EdgeInsets.only(left: 10),
      decoration: const BoxDecoration(
        color: DjPro.bar,
        border: Border(bottom: BorderSide(color: Colors.black)),
      ),
      child: Row(
        children: [
          const MiarinaLogo(size: 20),
          const SizedBox(width: 10),
          Text.rich(
            TextSpan(
              text: 'MIARINA ',
              style: MmType.labelStrong.copyWith(fontSize: 12.5, color: DjPro.fg),
              children: const [
                TextSpan(text: 'DJ FAMILIAL', style: TextStyle(color: DjPro.label, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _FlatButton(label: '‹ ÉCOUTER', onTap: () {/* context.go(Routes.listen) */}),
          const SizedBox(width: 16),
          Text('SESSION', style: DjPro.cap()),
          const SizedBox(width: 8),
          const _SessionPicker(width: 210), // nom de session + expand_more
          const Spacer(),
          _Segment(
            labels: const ['MANUEL', 'AUTO DJ'],
            selected: s.auto ? 1 : 0,
            // Auto actif = seul bouton teal plein de la vue.
            activeBg: [DjPro.lineStrong, DjPro.deckA],
            activeFg: [Colors.white, DjPro.deckAInk],
            onChanged: (i) => dj.auto(i == 1),
          ),
          const Spacer(),
          SizedBox(
            width: 170,
            child: _HFader(value: s.master, onChanged: dj.master, label: 'Volume général', thumb: DjPro.fg),
          ),
          const SizedBox(width: 10),
          _FlatButton(label: 'TOUT SUSPENDRE', onTap: dj.pauseAll),
          const SizedBox(width: 10),
          _FlatButton(label: 'TERMINER', onTap: dj.release, muted: true),
          const _WindowButtons(), // 3 × 42 px, fermer hover #C8423B
        ],
      ),
    );
  }
}

// ── Bande des formes d'onde (A au-dessus, B dessous, curseur central) ────
class _WaveStrip extends ConsumerWidget {
  const _WaveStrip();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    return ColoredBox(
      color: DjPro.strip,
      child: CustomPaint(
        painter: _StripPainter(
          lanes: [
            for (var i = 0; i < 2; i++)
              _Lane(
                waveform: s.analyses[s.decks[i].track?.id]?.waveform ?? const [],
                seconds: s.analyses[s.decks[i].track?.id]?.seconds ?? 0,
                position: s.decks[i].snapshot.position.inMilliseconds / 1000,
                bpm: s.effectiveBpm(s.decks[i].track?.id),
                dim: i == 0 ? DjPro.deckADim : DjPro.deckBDim,
                hi: i == 0 ? DjPro.deckAHi : DjPro.deckBHi,
              ),
          ],
        ),
      ),
    );
  }
}

class _Lane {
  const _Lane({required this.waveform, required this.seconds, required this.position, required this.bpm, required this.dim, required this.hi});
  final List<double> waveform;
  final double seconds, position;
  final double? bpm;
  final Color dim, hi;
}

class _StripPainter extends CustomPainter {
  const _StripPainter({required this.lanes});
  final List<_Lane> lanes;
  static const window = 12.0; // ± secondes autour du curseur
  @override
  void paint(Canvas canvas, Size size) {
    final laneH = size.height / 2;
    for (var l = 0; l < lanes.length; l++) {
      final lane = lanes[l];
      final top = l * laneH, waveH = laneH - 6, mid = top + waveH / 2;
      if (lane.waveform.isEmpty || lane.seconds <= 0) continue;
      const bars = 240;
      final w = size.width / bars;
      for (var k = 0; k < bars; k++) {
        final t = lane.position + (k - bars / 2) / bars * window * 2;
        if (t < 0 || t > lane.seconds) continue;
        final v = lane.waveform[(t / lane.seconds * (lane.waveform.length - 1)).round()];
        final h = v * waveH;
        canvas.drawRect(Rect.fromCenter(center: Offset(k * w + w / 2, mid), width: w, height: h), Paint()..color = lane.dim);
        canvas.drawRect(Rect.fromCenter(center: Offset(k * w + w / 2, mid), width: w, height: h * .55), Paint()..color = lane.hi);
      }
      // Repères de battement : estimation uniquement (pas de grille, pas de sync).
      if (lane.bpm != null) {
        final beat = 60 / lane.bpm!;
        var t = (lane.position - window) - ((lane.position - window) % beat);
        for (var n = (t / beat).round(); t < lane.position + window; t += beat, n++) {
          final x = (t - lane.position + window) / (window * 2) * size.width;
          canvas.drawRect(Rect.fromLTWH(x, top + waveH, 1, n % 4 == 0 ? 6 : 3), Paint()..color = const Color(0xFF5A5A5A));
        }
      }
    }
    canvas.drawRect(Rect.fromLTWH(size.width / 2 - .5, 0, 1, size.height), Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_StripPainter old) => true;
}

// ── Platine (B = miroir de A) ─────────────────────────────────────────────
class _Deck extends ConsumerWidget {
  const _Deck({required this.index});
  final int index;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    final deck = s.decks[index];
    final analysis = s.analyses[deck.track?.id];
    final mirror = index == 1;
    final head = <Widget>[
      _DeckTab(index: index, audible: _audible(s, index)),
      Expanded(child: _DeckTitle(deck: deck, analysis: analysis, index: index, alignEnd: mirror)),
      _BpmRemaining(deck: deck, bpm: s.effectiveBpm(deck.track?.id), index: index, mirror: mirror),
    ];
    final body = <Widget>[
      SizedBox(width: 192, child: _DeckInfo(index: index)),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SizedBox.square(
              dimension: 216,
              child: CustomPaint(
                painter: _JogPainter(
                  color: DjPro.color(index),
                  label: DjPro.subtle(index),
                  progress: _progress(deck),
                  rotation: deck.snapshot.position.inMilliseconds / 1000 * 198 * math.pi / 180,
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TransportButton(label: 'CUE', onTap: deck.track == null ? null : () => dj.cue(index)),
                const SizedBox(width: 8),
                _PlayButton(index: index, playing: deck.snapshot.isPlaying, onTap: deck.track == null || deck.loading ? null : () => dj.toggle(index)),
                const SizedBox(width: 8),
                const Tooltip(
                  message: 'Synchronisation rythmique indisponible : moteur non qualifié (DJ-07)',
                  child: _TransportButton(label: 'SYNC', onTap: null, warningBadge: true),
                ),
              ],
            ),
          ],
        ),
      ),
      SizedBox(
        width: 62,
        child: _TempoColumn(
          // Haut = +6 %. speed ∈ [0.94, 1.06]
          value: (deck.snapshot.speed - .94) / .12,
          text: '${deck.snapshot.speed >= 1 ? '+' : ''}${((deck.snapshot.speed - 1) * 100).toStringAsFixed(1)}%',
          onChanged: deck.track == null ? null : (v) => dj.tempo(index, .94 + v * .12),
          onReset: () => dj.tempo(index, 1),
        ),
      ),
    ];
    return DragTarget<Object>(
      onAcceptWithDetails: (d) => dj.load(index, d.data as dynamic), // protège la platine audible (dialogue)
      builder: (context, candidates, _) => DecoratedBox(
        decoration: BoxDecoration(
          color: DjPro.deck,
          border: Border.all(color: candidates.isNotEmpty ? DjPro.color(index) : Colors.transparent, width: 2),
        ),
        child: Column(
          children: [
            Container(
              height: 58,
              color: DjPro.deckHead,
              child: Row(children: mirror ? head.reversed.toList() : head),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: mirror ? body.reversed.toList() : body),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static bool _audible(DjState s, int i) {
    final gain = i == 0 ? 1 - s.crossfader : s.crossfader;
    return s.decks[i].snapshot.isPlaying && gain > .05;
  }

  static double _progress(DjDeck d) {
    final dur = d.snapshot.duration.inMilliseconds;
    return dur <= 0 ? 0 : (d.snapshot.position.inMilliseconds / dur).clamp(0, 1);
  }
}

/// Jog : anneau de progression 3 px, couronne graduée, plateau rainuré qui
/// tourne (33 tr/min), étiquette centrale à la couleur subtile de la platine.
class _JogPainter extends CustomPainter {
  const _JogPainter({required this.color, required this.label, required this.progress, required this.rotation});
  final Color color, label;
  final double progress, rotation;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = DjPro.button);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r - 1.5), -math.pi / 2, progress * math.pi * 2, false,
        Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 3);
    canvas.drawCircle(c, r - 3, Paint()..color = const Color(0xFF0D0D0D));
    final tick = Paint()..color = const Color(0xFF4A4A4A)..strokeWidth = 2;
    for (var a = 0.0; a < 360; a += 5) {
      final rad = a * math.pi / 180, dir = Offset(math.cos(rad), math.sin(rad));
      canvas.drawLine(c + dir * (r - 9), c + dir * (r - 17), tick);
    }
    canvas.drawCircle(c, r - 19, Paint()..color = const Color(0xFF111111));
    for (var rr = r - 27; rr > 42; rr -= 4) {
      canvas.drawCircle(c, rr, Paint()..color = const Color(0xFF1B1B1B)..style = PaintingStyle.stroke..strokeWidth = 1);
    }
    canvas.drawCircle(c, 39, Paint()..color = label);
    canvas.drawCircle(c, 4, Paint()..color = const Color(0xFF0A0A0A));
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rotation);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-2, -(r - 21), 4, 18), const Radius.circular(1)), Paint()..color = Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_JogPainter o) => o.progress != progress || o.rotation != rotation || o.color != color;
}

// ── Mélangeur ─────────────────────────────────────────────────────────────
class _Mixer extends ConsumerWidget {
  const _Mixer();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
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
            color: const Color(0xFF1A1A1A),
            child: Text(s.transitioning ? 'TRANSITION' : 'MÉLANGEUR', style: DjPro.cap(s.transitioning ? DjPro.deckAStrong : DjPro.label)),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 62, child: _ChannelFader(index: 0, value: s.decks[0].volume, onChanged: (v) => dj.volume(0, v))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MixerCenter(
                      master: s.master,
                      fade: s.fadeSeconds,
                      onMaster: dj.master,
                      onFade: dj.fadeLength,
                      levels: [_level(s, 0), _level(s, 1)], // niveau réel du moteur si disponible
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(width: 62, child: _ChannelFader(index: 1, value: s.decks[1].volume, onChanged: (v) => dj.volume(1, v))),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Column(
              children: [
                _Crossfader(value: s.crossfader, onChanged: dj.crossfade), // un déplacement manuel suspend Auto DJ
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('A ${((1 - s.crossfader) * 100).round()} %', style: DjPro.mono(10, c: DjPro.label)),
                    Text('fondu simple ${s.fadeSeconds.round()} s', style: DjPro.mono(10, c: DjPro.label)),
                    Text('B ${(s.crossfader * 100).round()} %', style: DjPro.mono(10, c: DjPro.label)),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: _FlatButton(label: 'ENCHAÎNER MAINTENANT', height: 28, onTap: s.transitioning ? null : dj.next),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static double _level(DjState s, int i) {
    final d = s.decks[i];
    if (!d.snapshot.isPlaying) return 0;
    return (i == 0 ? 1 - s.crossfader : s.crossfader) * d.volume * s.master;
  }
}

/// Molette 42 px : rotation −135°→+135°, glisser vertical (160 px = course).
class _Knob extends StatefulWidget {
  const _Knob({required this.value, required this.onChanged, required this.label, required this.text});
  final double value;
  final ValueChanged<double> onChanged;
  final String label, text;
  @override
  State<_Knob> createState() => _KnobState();
}

class _KnobState extends State<_Knob> {
  double _start = 0, _startY = 0;
  @override
  Widget build(BuildContext context) => Semantics(
    slider: true,
    label: widget.label,
    value: widget.text,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onVerticalDragStart: (d) => (_start = widget.value, _startY = d.globalPosition.dy),
          onVerticalDragUpdate: (d) => widget.onChanged((_start + (_startY - d.globalPosition.dy) / 160).clamp(0, 1)),
          child: SizedBox.square(dimension: 50, child: CustomPaint(painter: _KnobPainter(widget.value))),
        ),
        const SizedBox(height: 4),
        Text(widget.label, style: DjPro.cap()),
        Text(widget.text, style: DjPro.mono(10.5)),
      ],
    ),
  );
}

class _KnobPainter extends CustomPainter {
  const _KnobPainter(this.value);
  final double value;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, 25, Paint()..color = const Color(0xFF333333));
    canvas.drawCircle(c, 24, Paint()..color = const Color(0xFF1A1A1A));
    canvas.drawCircle(c, 21, Paint()..shader = const RadialGradient(center: Alignment(-.2, -.3), colors: [Color(0xFF4A4A4A), Color(0xFF262626)]).createShader(Rect.fromCircle(center: c, radius: 21)));
    final a = (-135 + value * 270) * math.pi / 180 - math.pi / 2;
    final dir = Offset(math.cos(a), math.sin(a));
    canvas.drawLine(c + dir * 4, c + dir * 17, Paint()..color = DjPro.fg..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_KnobPainter o) => o.value != value;
}

// ── Navigateur, panneau droit, barre d'état ───────────────────────────────
// _Sources : lignes 26 px ; sélection = fond DjPro.selected + liseré 2 px DjPro.fg2.
// _TrackTable : colonnes 22 | 1.4fr | 1fr | 56 | 104 | 62 | 48 | 84 | 98, lignes
//   28 px alternées DjPro.row / DjPro.rowAlt, Draggable vers les platines,
//   boutons A / B / + (DJ-03), colonne Analyse : voir [AnalysisCell].
// _SidePanel : onglets FILE · n / SUGGESTIONS / HISTORIQUE, voir README §5.
// _StatusBar : 22 px, mono 10 px DjPro.off, segments séparés par 1×10 DjPro.line.

/// Colonne Analyse — couleur seulement pour les exceptions.
class AnalysisCell extends StatelessWidget {
  const AnalysisCell({super.key, required this.analysis, this.error});
  final DjAnalysis? analysis;
  final String? error;
  @override
  Widget build(BuildContext context) {
    final (text, color) = error != null
        ? ('Indisponible', DjPro.danger)
        : analysis == null
        ? ('En attente', DjPro.off)
        : analysis!.bpm == null || analysis!.confidence < .55
        ? ('Incertain', DjPro.warn)
        : ('Fiable', DjPro.label);
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Text(text, style: MmType.caption.copyWith(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }
}

// ── Primitives ────────────────────────────────────────────────────────────
class _FlatButton extends StatelessWidget {
  const _FlatButton({required this.label, this.onTap, this.muted = false, this.height = 24});
  final String label;
  final VoidCallback? onTap;
  final bool muted;
  final double height;
  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF1C1C1C),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3), side: const BorderSide(color: Color(0xFF333333))),
    child: InkWell(
      onTap: onTap,
      hoverColor: const Color(0xFF262626),
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        child: Text(label, style: MmType.captionStrong.copyWith(fontSize: 11, letterSpacing: .44, color: muted ? DjPro.fg2 : DjPro.fg)),
      ),
    ),
  );
}

class _TransportButton extends StatelessWidget {
  const _TransportButton({required this.label, this.onTap, this.warningBadge = false});
  final String label;
  final VoidCallback? onTap;
  final bool warningBadge;
  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: enabled ? DjPro.button : const Color(0xFF1A1A1A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3), side: BorderSide(color: enabled ? DjPro.lineStrong : const Color(0xFF2E2E2E))),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 70,
              height: 38,
              child: Center(child: Text(label, style: MmType.labelStrong.copyWith(fontSize: 12, letterSpacing: .7, color: enabled ? DjPro.fg : const Color(0xFF5E5E5E)))),
            ),
          ),
        ),
        if (warningBadge)
          Positioned(
            top: -6,
            right: -4,
            child: Container(
              width: 14,
              height: 14,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: DjPro.warn, borderRadius: BorderRadius.circular(2)),
              child: Text('!', style: MmType.captionStrong.copyWith(fontSize: 10, color: const Color(0xFF1A1204))),
            ),
          ),
      ],
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.index, required this.playing, this.onTap});
  final int index;
  final bool playing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: playing ? DjPro.color(index) : DjPro.button,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3), side: BorderSide(color: playing ? DjPro.color(index) : DjPro.lineStrong)),
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        width: 70,
        height: 38,
        child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 24, color: playing ? DjPro.ink(index) : DjPro.strong(index), semanticLabel: playing ? 'Pause' : 'Lecture'),
      ),
    ),
  );
}

// À implémenter selon README : _SessionPicker, _Segment, _WindowButtons,
// _MessageBar, _DeckTab, _DeckTitle (vue d'ensemble 150 barres + repère
// ambre), _BpmRemaining, _DeckInfo (ÉTAT / ANALYSE / REPÈRE / AUTO DJ),
// _TempoColumn, _ChannelFader, _MixerCenter (2 _Knob + vumètres 18 seg.),
// _Crossfader, _HFader, _Sources, _TrackTable, _SidePanel, _StatusBar.

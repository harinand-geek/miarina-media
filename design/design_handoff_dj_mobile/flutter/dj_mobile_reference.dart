// RÉFÉRENCE DE DESIGN — DJ familial mobile / Android (paysage par défaut).
// Squelette non compilé ; réutilise DjPro et les primitives de
// dj_screen_v2_reference.dart. Voir MOBILE.md pour les mesures.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dj_controller.dart';
import 'dj_screen_v2_reference.dart' show DjPro;

class DjMobileScreen extends ConsumerStatefulWidget {
  const DjMobileScreen({super.key});
  @override
  ConsumerState<DjMobileScreen> createState() => _DjMobileScreenState();
}

class _DjMobileScreenState extends ConsumerState<DjMobileScreen> {
  bool _libraryOpen = false;
  int _expandedDeck = -1; // panneau « tune » ouvert (un seul)

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height && size.width >= 640;
    if (!landscape && _libraryOpen) _libraryOpen = false;
    final s = ref.watch(djProvider);

    return Scaffold(
      backgroundColor: DjPro.bg,
      body: SafeArea(
        child: Column(
          children: [
            _MobileAppBar(
              landscape: landscape,
              queueCount: s.queue.length,
              onLibrary: () => setState(() => _libraryOpen = !_libraryOpen),
            ), // 48 dp
            if (s.message != null) _MobileMessage(text: s.message!),
            Expanded(child: landscape ? _landscape() : _portrait()),
          ],
        ),
      ),
    );
  }

  Widget _deck(int i) => _MobileDeck(
    index: i,
    expanded: _expandedDeck == i,
    onToggleTune: () => setState(() => _expandedDeck = _expandedDeck == i ? -1 : i),
  );

  Widget _landscape() => Stack(
    children: [
      SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 56, child: _MobileWaveStrip()),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _deck(0)),
                  const SizedBox(width: 1),
                  const SizedBox(width: 236, child: _MobileMixer()),
                  const SizedBox(width: 1),
                  Expanded(child: _deck(1)),
                ],
              ),
            ),
          ],
        ),
      ),
      if (_libraryOpen)
        GestureDetector(
          onTap: () => setState(() => _libraryOpen = false),
          child: const ColoredBox(color: Color(0x8C000000), child: SizedBox.expand()),
        ),
      AnimatedPositioned(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        top: 0,
        bottom: 0,
        right: _libraryOpen ? 0 : -420,
        width: 400,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: DjPro.row,
            boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 32, offset: Offset(-12, 0))],
          ),
          child: _MobileLibrary(onLoaded: () => setState(() => _libraryOpen = false)),
        ),
      ),
    ],
  );

  Widget _portrait() => CustomScrollView(
    slivers: [
      const SliverToBoxAdapter(child: SizedBox(height: 72, child: _MobileWaveStrip())),
      SliverToBoxAdapter(child: _deck(0)),
      SliverToBoxAdapter(child: _deck(1)),
      const SliverToBoxAdapter(child: _MobileMixer()),
      // Onglets épinglés + contenu de l'onglet en ligne.
      const SliverFillRemaining(hasScrollBody: true, child: _MobileLibrary()),
    ],
  );
}

// À implémenter selon MOBILE.md :
// _MobileAppBar   — retour · titre/session · MANUEL|AUTO · pause · [paysage] queue_music+badge · ⋮ (bottom sheet : général, bande, terminer)
// _MobileMessage  — bandeau ambre + REPRENDRE
// _MobileWaveStrip— réutiliser _StripPainter (desktop) avec 200 barres (paysage) / 120 (portrait)
// _MobileDeck     — en-tête 52 · vue d'ensemble 32 · ligne état · transport 48 (58|1fr|58|48) · panneau tune
// _MobileMixer    — VOL A/B horizontaux + vumètre, crossfader 48, FONDU −/+, ENCHAÎNER
// _MobileLibrary  — TabBar 44 dp (BIBLIOTHÈQUE / FILE · n / SUGGESTIONS / HISTORIQUE), lignes 62/56/48 dp, boutons A/B/+ 44 dp

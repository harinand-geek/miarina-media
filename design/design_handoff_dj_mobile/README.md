# Passation : DJ familial — Android / mobile

Référence : `DJ familial mobile.dc.html` (prototype HTML, ouvrir avec `support.js` à côté). À recréer en Flutter dans `features/dj`, derrière `--dart-define=MM_DJ_ANDROID=true` (lot DJ-L06). Mêmes tokens, couleurs et règles « anti design IA » que `README.md` (desktop).

## Principe
- **Paysage par défaut.** L’écran suit la rotation de l’appareil (auto-rotation) ; le portrait est supporté.
- Cahier §5.1 : platines empilées ou en panneaux ; **crossfader, pause générale et Auto DJ toujours accessibles** ; commandes tactiles ≥ 44 dp.
- Glisser-déposer remplacé par les boutons A / B / + sur chaque ligne (DJ-03, alternative accessible).
- Choix de mise en page : `MediaQuery.orientationOf(context)` (ou largeur ≥ 640 dp et largeur > hauteur).

## Structure commune
1. Barre système Android (24 dp) puis **barre d’app 48 dp** `#101010` : retour (44) · « DJ FAMILIAL » 9.5/700 + nom de session 13/700 · segment MANUEL | AUTO (36 dp, Auto actif = `#35C9BD`/`#062320`) · pause générale `pause_circle` 24 · [paysage] bouton bibliothèque `queue_music` avec badge nombre en file · menu ⋮.
2. Bandeau message ambre (`#2B2616`) avec REPRENDRE + fermer, quand Auto DJ est suspendu (DJ-12).
3. Bande formes d’onde A/B (56 dp paysage, 72 dp portrait), curseur central blanc, « SYNC OFF ».
4. **Platine** (fond `#1E1E1E`) :
   - en-tête 52 dp `#181818` : onglet lettre 28 dp (couleur platine si audible) · titre 14/700 + artiste 12/600 · BPM appliqué mono 17/700 + « BPM » / « BPM INCERTAIN » ambre ;
   - vue d’ensemble 32 dp (toucher = positionner, repère triangle ambre) ;
   - ligne état : pastille + AUDIBLE / PRÉPARATION / CHARGÉ / MUETTE / VIDE · état Auto DJ (« Entrée dans 0:17 ») · restant mono 17/700 (rouge < 20 s) ;
   - transport 48 dp : grille `58 | 1fr | 58 | 48` → CUE · LECTURE/PAUSE (fond couleur platine si lecture) · SYNC désactivé + badge « ! » (DJ-07) · `tune` ;
   - `tune` déplie : TEMPO fader horizontal ±6 % + valeur + « 0 % », REPÈRE + MÉMORISER, ORIGINE BPM + confiance. Un seul panneau ouvert à la fois.
5. **Mélangeur** (`#232323`) : titre MÉLANGEUR / TRANSITION + « A 100 · B 0 » ; VOL A / VOL B faders horizontaux 44 dp avec vumètre 16 segments dessous ; crossfader 48 dp (capuchon 24×32) ; FONDU − / valeur / + (2–20 s) et ENCHAÎNER.
6. **Bibliothèque** : onglets BIBLIOTHÈQUE / FILE · n / SUGGESTIONS / HISTORIQUE (44 dp, actif `#262626` + soulignement `#E0E0E0`).
   - Bibliothèque : recherche 44 dp, filtres TEMPO PROCHE / NON JOUÉS / ANALYSÉS (36 dp, défilement horizontal), lignes 62 dp : titre + tag (SUR A / SUR B / EN FILE / JOUÉ), artiste, « 120.0 BPM 4:05 Incertain », boutons A, B, + (44 dp).
   - File : RESPECTER MA FILE | COMPLÉTER AUTO ; lignes 56 dp (n°, titre, artiste/« verrouillé », BPM, cadenas sur la 1re, monter, retirer).
   - Suggestions : référence « A 120 BPM ÉN. 3 », lignes 56 dp avec raison courte + « + ».
   - Historique : heure, titre, « artiste, platine A », statut ; RÉINITIALISER HISTORIQUE ET EXCLUSIONS.
7. Menu ⋮ = bottom sheet `#232323` : volume GÉNÉRAL, bande des formes d’onde affichée/masquée, Terminer la session (rouge).
8. Dialogue « PLATINE AUDIBLE » : ANNULER / METTRE EN FILE (focus) / REMPLACER (`#E05A5A`).

## Paysage (défaut) — 892 × 412 dp de référence
- `Column` : barre système · barre d’app · [message] · zone défilante.
- Zone : bande formes d’onde pleine largeur, puis `Row` : **Platine A (Expanded) | Mélangeur 236 dp | Platine B (Expanded)**.
- Bibliothèque = **volet latéral droit 400 dp** (slide 220 ms, voile `rgba(0,0,0,.55)`, ombre gauche), ouvert par le bouton `queue_music`. Se ferme après un chargement.

## Portrait
- Tout empilé dans un `CustomScrollView` : bande · Platine A · Platine B · Mélangeur · onglets bibliothèque (en-tête d’onglets épinglé, `SliverPersistentHeader`).
- Le bouton `queue_music` est masqué (bibliothèque en ligne).

## Rotation
- Ne pas verrouiller l’orientation dans l’écran DJ ; conserver l’état (platines, onglet, panneau `tune`) à la rotation (état dans `DjController`, pas dans les widgets).
- Fermer le volet bibliothèque lors du passage en portrait.
- Indicateur dans la barre système du prototype : `screen_lock_landscape` / `screen_lock_portrait` (visuel de démo uniquement).

## Réglages du prototype (Tweaks)
- Plateforme : Android (cadre 892 × 412) / Navigateur (responsive).
- Orientation : Paysage (défaut) / Portrait / Auto-rotation (bouton « Tourner l’appareil »).
- Bande des formes d’onde : affichée / masquée.

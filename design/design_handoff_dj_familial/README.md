# Passation : DJ familial — interface « logiciel DJ » (v2)

## Vue d’ensemble
Refonte visuelle de l’écran `features/dj/dj_screen.dart` (route `/listen/dj`, Windows). Objectif : une ergonomie de logiciel DJ professionnel (deux platines, mélangeur central, bande de formes d’onde, bibliothèque dense), au branding Miarina, en couvrant les exigences DJ-01 à DJ-18 de `docs/CAHIER-DES-CHARGES-DJ-FAMILIAL.md`. Aucune ressource, skin ou logo VirtualDJ n’est utilisé.

## À propos des fichiers
`DJ familial v2.dc.html` est une **référence de design en HTML** (prototype interactif simulé), pas du code de production. La tâche est de **recréer cet écran dans le client Flutter existant** (Riverpod, `DjController`, `MmColors`, `MmType`) en suivant ses conventions. Ouvrir le fichier dans un navigateur (avec `support.js` à côté) pour voir le comportement.

`flutter/dj_screen_v2_reference.dart` est un **squelette de référence** : structure de widgets, painters et valeurs exactes, branché sur les noms du `DjController` actuel. Il n’a pas été compilé ; à adapter (signatures, imports, providers manquants).

## Fidélité
**Haute fidélité** pour la mise en page, couleurs, typographie, tailles et états. Les données (titres, BPM, durées, analyse) sont fictives et simulées.

## Règles visuelles (anti « design IA »)
- Panneaux plats, séparés par des traits `#0E0E0E` ; pas de cartes arrondies flottantes. Rayon 2–3 px (boutons/champs), 0 pour les panneaux.
- Teal `#35C9BD` = platine A, corail `#FF7A45` = platine B. **Jamais** pour la sélection d’UI (source, filtre, onglet, file) : la sélection est en gris (`#2A2A2A`/`#3A3A3A`, liseré `#A8A8A8`).
- Ambre `#E8B04B` / rouge `#F07070` uniquement pour une exception (incertain, erreur, temps < 20 s).
- 4 niveaux de texte seulement : `#FFFFFF` titres, `#E0E0E0` primaire, `#A8A8A8` secondaire, `#8C8C8C` étiquettes, `#6E6E6E` inactif.
- Étiquettes en MAJUSCULES 9.5–10.5 px, graisse 700, tracking +0.06…0.1 em. Graisse max 700.
- Icônes Material Symbols seulement si fonctionnelles (fenêtre, recherche, volume, lecture/pause, cadenas, monter, retirer). Pas d’icône décorative.
- Textes courts, virgules plutôt que « · ».

## Écran — disposition (fenêtre min 1360 × 860)
Colonne verticale, de haut en bas :

1. **Barre de titre** 34 px, fond `#101010`, bordure basse `#000`. Padding gauche 10, gap 10.
   Logo 20 px · « MIARINA » 12.5/700 + « DJ FAMILIAL » `#8C8C8C` 600 · bouton « ‹ ÉCOUTER » · libellé « SESSION » + sélecteur 210 px (nom de session) · espace · segment MANUEL | AUTO DJ (24 px, actif Auto = fond `#35C9BD` texte `#062320`, actif Manuel = `#3A3A3A`/`#FFFFFF`) · espace · volume général (piste 110 px, pouce 8×14 `#E0E0E0`, valeur mono) · TOUT SUSPENDRE · TERMINER · contrôles fenêtre 42 px (fermer hover `#C8423B`).
   Boutons barre : h 24, rayon 3, bordure `#333`, fond `#1C1C1C`, hover `#262626`, 11/700 tracking .04em.

2. **Bande formes d’onde** 128 px, fond `#0C0C0C`. Deux pistes de 64 px (A puis B), 240 barres chacune (0,1 s par barre, fenêtre ±12 s), barre = enveloppe sombre (A `#1D6E68`, B `#8A3F22`) + cœur clair (A `#7FEAE1`, B `#FFB591`) proportionnel à l’attaque ; sous chaque piste 6 px de repères de battement (1 px `#5A5A5A`, 6 px tous les 4 temps, 3 px sinon). Curseur central 1 px blanc. Étiquette « A  TITRE » en haut à gauche sur fond `rgba(12,12,12,.85)` ; « SYNC OFF » en bas à droite. Masquable (préférence).

3. **Bandeau message** (conditionnel) 28 px, fond `#2B2616`, bordure `#4A3F1F` : « AUTO DJ » ambre + message + « REPRENDRE AUTO DJ » + fermer. Affiché quand une intervention manuelle suspend Auto DJ (DJ-12) ou à la pause générale.

4. **Rangée platines** : grille `1fr 300px 1fr`, fond `#1E1E1E`. Platine B = miroir de A.
   - **En-tête platine** 58 px, fond `#181818` : onglet lettre 24 px (fond couleur platine + encre si audible, sinon `#2A2A2A`) · artiste `#A8A8A8` 600 – titre `#FFFFFF` 700, 15 px, + vue d’ensemble 18 px (150 barres, partie jouée à 45 %, curseur blanc 2 px, repère = triangle ambre 8×6 ; clic = positionner) · bloc 150 px : BPM appliqué mono 20/700 (couleur forte platine) et RESTANT mono 15/700 au dixième (rouge si < 20 s en lecture).
   - **Corps** padding 12/10 : colonne infos 192 px · zone jog flex · colonne tempo 62 px.
     - Infos, sections titrées « — ÉTAT — », « ANALYSE », « REPÈRE », « AUTO DJ » (titre 9.5/700 tracking .1em entre deux filets `#333`) :
       ÉTAT = boîte 28 px `#161616`/bordure `#2A2A2A` : pastille + VIDE / CHARGÉ / PRÉPARATION (ambre) / LECTURE MUETTE / AUDIBLE (couleur platine) / EN ERREUR (rouge) + « 0:00/3:34 » mono.
       ANALYSE = 2 boîtes 40 px : BPM ORIGINAL (mono 13) et CONFIANCE (FIABLE gris clair, INCERTAIN ambre, INDISPONIBLE rouge).
       REPÈRE = grille `1fr 1fr 44px` : MÉMORISER, RAPPELER (30 px, 10/700), position du repère mono ambre.
       AUTO DJ = carré 6 px + texte (« Manuel », « Préchargé, entrée dans 0:17 », « Sortie dans 0:09 », « Entrée, fondu 8 s »).
     - Jog 216 px : anneau de progression 3 px (conic, couleur platine sur `#2A2A2A`), fond `#0D0D0D`, couronne de graduations (1,2° tous les 5°, `#4A4A4A`), plateau rainuré qui tourne à 33 tr/min (198°/s) quand la platine lit, repère blanc 4×18, étiquette centrale 78 px couleur subtile de la platine avec axe. Masquable.
       Transport sous le jog : CUE / LECTURE-PAUSE / SYNC, 70×38, rayon 3. Lecture active = fond couleur platine + encre ; SYNC désactivé (`#1A1A1A`, texte `#5E5E5E`) avec badge « ! » ambre 14 px + infobulle « Synchronisation rythmique indisponible : moteur non qualifié (DJ-07) ».
     - Tempo : « TEMPO », valeur « +0.0% », fader vertical 44 px (fente `#050505` 3 px, trait central = 0, capuchon 22 px dégradé `#4A4A4A→#2E2E2E`), « ±6 % », bouton « 0 % ». Haut = +6 %.
   - **Mélangeur** 300 px, fond `#232323` : titre 30 px « MÉLANGEUR » / « TRANSITION » (teal pendant un fondu). Grille `62px 1fr 62px` : fader VOL A, bloc central (`#1C1C1C`) avec molettes GÉNÉRAL et FONDU (42 px, rotation −135°→+135°, glisser vertical), vumètres A/B 18 segments (couleur platine, ambre ≥ 13, rouge ≥ 16), fader VOL B (remplissage couleur platine). Crossfader 38 px (moitiés teal/corail dont l’opacité suit la position, capuchon 20×26), légende « A 100 % | fondu simple 8 s | B 0 % », bouton ENCHAÎNER MAINTENANT.

5. **Navigateur** (flex restant) : grille `200px 1fr 360px`, fond `#191919`.
   - Sources 26 px/ligne (BIBLIOTHÈQUE, PLAYLISTS, DOSSIERS) ; sélection fond `#2A2A2A` + liseré gauche 2 px `#A8A8A8`. Pied : ANALYSE LOCALE n/248, barre 3 px, « En cours » + SUSPENDRE/REPRENDRE (DJ-09).
   - Table : barre 34 px (recherche 280 px, filtres TEMPO PROCHE / NON JOUÉS / ANALYSÉS, compteur), en-tête 24 px `#232323`, lignes 28 px alternées `#191919/#1C1C1C`, hover `#2A2A2A`. Colonnes : `22 | 1.4fr TITRE | 1fr ARTISTE | 56 BPM | 104 ANALYSE | 62 ÉNERGIE (5 carrés 8 px) | 48 DURÉE | 84 ÉTAT (SUR A / SUR B / EN FILE / JOUÉ / ERREUR) | 98 CHARGER (A, B, +)`. Lignes glissables vers une platine (DJ-03) ; boutons alternatifs obligatoires.
   - Panneau droit : onglets FILE · n / SUGGESTIONS / HISTORIQUE (actif `#262626` + soulignement `#E0E0E0`).
     FILE : segment RESPECTER MA FILE | COMPLÉTER AUTO ; lignes 38 px (n°, titre, artiste, BPM, cadenas sur la 1re = prochain verrouillé DJ-08, monter, retirer).
     SUGGESTIONS : référence « A 120 BPM ÉN. 3 » ; lignes 44 px BPM + titre + raison courte (« Tempo proche, énergie similaire, jamais joué ») + « + » (DJ-10).
     HISTORIQUE : heure, titre, « artiste, platine A », statut JOUÉ / IGNORÉ / ERREUR / EN COURS (DJ-13) ; bouton RÉINITIALISER HISTORIQUE ET EXCLUSIONS.

6. **Barre d’état** 22 px `#101010`, mono 10 px `#6E6E6E`, segments séparés par traits 1×10 `#2A2A2A` : AUDIO : SESSION DJ | LECTEUR NORMAL : SUSPENDU | SORTIE : HAUT-PARLEURS | HORS LIGNE : OK … SAUVEGARDE hh:mm (DJ-15, DJ-16, DJ-18).

7. **Dialogue « platine audible »** (DJ-03 / §4.2) : 440 px, rayon 4, fond `#232323`, en-tête 32 px « PLATINE AUDIBLE » ambre, titre « Remplacer le morceau de la platine A ? », corps, boutons ANNULER / METTRE EN FILE (focus initial) / REMPLACER ET COUPER (`#E05A5A`).

## Interactions
- Lecture/pause, CUE (retour au repère sans lecture), MÉMORISER, tempo ±6 %, volumes, crossfader, général, fondu 2–20 s.
- Auto DJ : quand le restant de la platine principale ≤ durée du fondu, la platine préchargée démarre et le crossfader glisse linéairement ; à la fin, l’ancienne s’arrête, est marquée « joué », et reçoit le 1er titre de la file (ou une suggestion si COMPLÉTER AUTO).
- Suspension d’Auto DJ (bandeau) : crossfader touché, position changée, platine audible remplacée, lecture/pause pendant une transition. Le volume général ne suspend pas.
- Glisser-déposer : contour 2 px couleur platine sur la cible.
- Titres en erreur : refusés au chargement et à la file avec message.
- Molettes : glisser vertical, 160 px = course complète. Faders : position absolue au pointeur.

## État (correspondance `DjController`)
`decks[i].{track, snapshot.position/duration/isPlaying/speed, volume, loading}`, `crossfader`, `master`, `fadeSeconds`, `auto`, `transitioning`, `queue`, `complement` (= COMPLÉTER AUTO), `analyses`, `bpmOverrides`, `analysing/analysed/analysisTotal`, `message`, `lead`. À ajouter : verrouillage du prochain titre, historique par occurrence, état « préparation » par platine, préférence d’affichage de l’analyse.

## Tokens
Couleurs : voir règles ci-dessus + `MmColors.dark` (`accent #35C9BD`, `coral #FF7A45`, `coralStrong #FF9166`, `chipText #5FE0D5`, `accentSubtle #1F3A3C`, `coralSubtle #3A2620`, `warning #E8B04B`, `danger #F07070`). Surfaces DJ : `#0C0C0C` bande, `#101010` barres, `#141414` fond, `#161616` boîtes, `#181818` en-têtes, `#191919`/`#1C1C1C` lignes, `#1E1E1E` platines, `#232323` mélangeur, `#262626`/`#2A2A2A` boutons, bordures `#2A2A2A`/`#333`/`#3A3A3A`, séparateurs `#0E0E0E`.
Typo : Manrope (UI), JetBrains Mono tabulaire (BPM, temps, compteurs). Tailles 9.5 / 10.5 / 11 / 12 / 15 / 20 px.
Espacement base 4 ; rayons 2, 3, 4.

## Assets
- `assets/logo-windows.svg` (copie de `design/brand/miarina-media-logo/icon/miarina-media-icon-windows.svg`) — utiliser `MiarinaLogo` existant.
- Material Symbols Rounded (déjà au design system).

## Fichiers
- `DJ familial v2.dc.html` + `support.js` — prototype de référence.
- `flutter/dj_screen_v2_reference.dart` — squelette Flutter de référence.

# 0014 — Outils PC : un espace de travail à part, proposition B

Date : 30 novembre 2026. Décision du propriétaire.

## Contexte

Le propriétaire trouvait l’interface des Outils PC trop « design IA ». Il a demandé une présentation plus professionnelle, inspirée de l’organisation d’un convertisseur du commerce installé sur son PC : onglets de formats, liste de formats, puis qualités. Les Outils PC doivent aussi s’ouvrir dans un espace à part, comme DJ familial.

Deux maquettes lui ont été présentées (`design/proposition-convertir-pro/`) :
- `maquette.html` (A) : turquoise partout, cartes encadrées ;
- `maquette-b.html` (B) : graphite neutre et une seule couleur d’accent.

Il a choisi **B** (« ok B, appliquer »).

## Décision

- **Espace de travail plein écran.** Convertir, Enregistrer l’écran et Capture d’écran (nouvelle route `/get/screenshot`) n’ont plus la barre latérale ni la barre de lecture. L’espace comprend :
  - une barre de titre de 44 px : retour à Miarina Media, fil « Miarina Media › Outils PC », état de la file, boutons de la fenêtre ;
  - un rail d’outils à gauche : Convertir, Compresser, Découper, Rogner, Fusionner, Extraire l’audio, Exporter les images, Redimensionner, puis Enregistrer l’écran et Capture d’écran.

  Code : `features/tools/tools_workspace.dart`, appelé par `desktop_shell.dart`.
- **Style B.**
  - Couleurs : gris graphite (`MmColors.graphite`, `Tk` dans `features/tools/tools_style.dart`). L’accent turquoise est réservé à l’action principale, à la sélection et à la progression. Dans cet espace, le corail des interrupteurs devient cet accent.
  - Texte : la police de Windows (Segoe UI Variable, Manrope à défaut), chiffres alignés.
  - Icônes : monochromes. Celles des formats sont un document avec un fin trait de couleur (vidéo, audio, image), de la même famille que les icônes de fichiers de l’app.
- **Convertir.**
  - Les fichiers ajoutés entrent directement dans la file, avec la sortie de leur type :
    - vidéo : MP4, identique à la source ;
    - son : MP3, 320 kbit/s ;
    - image : PNG.
  - La file est un tableau : nom, durée, taille, sortie, état.
  - La sortie de chaque ligne se change dans un sélecteur :
    - onglets Récents, Vidéo, Audio, Image et Appareils, avec une recherche ;
    - formats à gauche, préréglages à droite ;
    - « Appliquer aux n fichiers ».
  - Un panneau d’inspection montre le fichier sélectionné. En bas : « Tout convertir en », le dossier, les options (multi-conversion, éteindre le PC, notifier) et le bouton Convertir.
  - Les outils du rail gardent leur dialogue de réglages. Les fichiers choisis ou déposés y passent avant d’entrer dans la file.
- **Uniquement ce que le moteur sait faire.** Les préréglages et les appareils correspondent aux options existantes (qualité, hauteur, débit audio) ; aucune fonction n’a été ajoutée au cœur Rust. Comme le cœur ne sait pas modifier une conversion en attente, changer une sortie retire la conversion et la remet à la même place. Ne figurent pas dans l’interface :
  - les tailles estimées et le préréglage « Personnaliser » de la maquette ;
  - la 4K ;
  - la pause par fichier ;
  - les vraies vignettes (pas encore de miniatures).

## Conséquences

- Les tests de Convertir et de l’enregistreur suivent le nouveau parcours. Un enregistrement envoyé à Convertir entre directement dans la file.
- Les textes malgaches ajoutés (clés `tk…`) restent à faire relire.
- La boîte de réglages des outils et l’écran Enregistrer l’écran gardent leur disposition. Ils ont pris les couleurs graphite, des angles serrés et un titre sobre ; leurs commandes en pilule restent à revoir.

# Module DJ familial — première tranche Windows

Date : 29 novembre 2026. Développement autorisé par le propriétaire après rédaction du cahier des charges.

## Fonctionnement implémenté

Accès depuis Écouter → DJ familial, route `/listen/dj`. Deux lecteurs MPV indépendants, chargement depuis la bibliothèque par glisser-déposer ou menu, lecture/pause, repères, position, volume par platine, tempo manuel ±6 %, crossfader et volume général. Les panneaux reprennent les couleurs teal/corail, fonds neutres, typographies et logo Miarina.

La file permet ajout, retrait et déplacement vers le haut. Auto DJ respecte cet ordre, précharge la platine libre et réalise un fondu ; une option complète la file à partir des suggestions. Les exclusions et les titres déjà joués filtrent les suggestions. La prise de contrôle manuelle désactive l’automatisme. La session DJ suspend le lecteur normal ; une barre dédiée permet de revenir au module après navigation. Lecture/pause, suivant et les raccourcis de volume sont redirigés vers la session.

L’analyse automatique utilise uniquement les fichiers présents dans la bibliothèque. FFmpeg, déjà distribué avec Miarina Windows, décode le signal progressivement. Un isolate Dart calcule une enveloppe, une estimation BPM, sa corrélation et une forme d’onde bornée. Les résultats sont conservés dans la table de réglages SQLite existante avec chemin, taille, date et version d’algorithme. La file, les exclusions et les réglages sont sauvegardés sans reprise sonore automatique.

## Choix de cette tranche

- Aucun binaire, skin ou asset de VirtualDJ n’est incorporé. Son [SDK public](https://virtualdj.com/wiki/developers.html) vise les extensions de VirtualDJ ; Miarina reste autonome.
- Réutilisation des moteurs MPV plutôt qu’ajout immédiat d’un moteur DSP.
- Mélange linéaire dont la somme des gains ne dépasse pas le volume général. Il ne fournit pas le niveau constant d’un mélange à puissance constante, mais préserve une marge prévisible sur les sources corrélées.
- Analyse dans un isolate Dart et persistance via les API SQLite existantes : écart volontaire par rapport au composant Rust et aux tables dédiées proposés. Aucun changement de schéma ni dépendance supplémentaire pour cette tranche.

## Limites explicites

- Windows uniquement ; Android indique l’indisponibilité du moteur DJ.
- Fondus pilotés côté applicatif, sans synchronisation précise des battements, sans correction automatique de tempo ni grille musicale. L’interface le précise.
- Estimation BPM initiale entre 60 et 180, sur les trois premières minutes d’enveloppe ; décodage et forme d’onde limités aux trente premières minutes. Confiance issue de corrélation, pas probabilité calibrée sur de la musique réelle.
- Suspension de l’analyse entre fichiers ; le fichier en cours termine dans son isolate, avec timeout du décodeur à trois minutes.
- Bibliothèque limitée aux 10 000 premiers titres de cette tranche. Cache sans politique d’éviction dédiée.
- Une seule session sauvegardée ; noms de sessions et historique détaillé restent à persister.
- Dépôt depuis l’Explorateur, tonalité, préécoute casque, enregistrement et MIDI non implémentés.
- Textes DJ en français ; intégration complète aux catalogues de traduction restante.
- Recette audio sur appareil, interruptions de sortie, mesure de dérive et endurance de quatre heures encore requises avant qualification de production.

## Vérifications

Le probe `apps/flutter_client/tool/dj_analysis_probe.dart` génère un WAV synthétique de 20 secondes à 120 BPM et utilise le FFmpeg de l’installation Miarina : résultat 120 BPM, corrélation 0,9871, 500 barres de forme d’onde. Il ne lit aucune musique personnelle.

Les tests `test/dj_test.dart` couvrent analyse, exclusions, chargement silencieux, priorité audio, bornes de gain, protection d’une platine en lecture, préchargement, annulation d’un démarrage tardif, sauvegarde et disposition desktop/étroite. Le 29 novembre 2026 : **34 tests réussis**, en incluant `system_media_test`, `smart_playback_test`, `shortcuts_test`, `crossfade_engine_test` et `alarm_test`.

Le cahier des charges reste la cible complète ; cette tranche ne doit pas être annoncée comme son achèvement.

## Reprise de session

Les deux morceaux chargés, positions, repères, vitesses, volumes et crossfader sont maintenant conservés. La restauration reste silencieuse : aucun moteur n’ouvre les fichiers tant qu’une commande explicite ne le nécessite. Les données numériques sont bornées et les références à des médias absents sont ignorées. Les positions sont sauvegardées toutes les cinq secondes pendant la lecture et après les commandes significatives ; un arrêt brutal peut perdre les dernières secondes.

Après cette évolution, les **11 tests DJ passent**, notamment la restauration sans lecture, la reprise à la position sauvegardée, les repères, les valeurs invalides et la finalisation d’un fondu avec arrêt de la platine sortante.

## Correction BPM et exclusions

Le menu d’un morceau propose « Corriger le BPM » : valeur entre 30 et 300, saisie décimale avec point ou virgule, indication « BPM corrigé » et retour à la valeur analysée. Les corrections sont persistées séparément dans `dj.bpmOverrides.v1`, restaurées au lancement et utilisées par les suggestions sans écraser les mesures ni autoriser une synchronisation des battements.

Le classement tient compte de la confiance des deux tempos comparés. Les fichiers signalés manquants sont exclus des suggestions. La file automatique filtre les exclusions restaurées ; l’ajout d’un fichier manquant ou d’un titre exclu est refusé avec une explication.

Les **15 tests DJ passent** : validation du formulaire, saisie avec virgule, sauvegarde et restauration des corrections, retour à la mesure initiale, données invalides et exclusions persistées. Analyse statique sans problème. Ces ajouts ne réalisent pas encore la synchronisation rythmique ni le moteur Android.

## Interface v2, étape 1 : forme d’onde fine et battements (30 novembre 2026)

Préparation de la bande de formes d’onde de la maquette `design/design_handoff_dj_familial` (défilement sous un curseur central, à la manière des logiciels DJ). L’aperçu de 512 barres pour tout le morceau était trop grossier pour ce défilement.

- **Forme d’onde fine** : 50 trames par seconde, chacune avec un niveau et un « cœur » clair (contenu aigu et percussif, jamais au-dessus du niveau), sur 30 minutes au plus. Elle est conservée dans un fichier binaire versionné par titre (`%LOCALAPPDATA%\org.miarina.media\dj-waves\<id>.mmdw`, environ 24 Ko pour 4 minutes), écrit de façon atomique avant l’enregistrement de l’analyse. Elle n’est lue que pour les titres affichés (`djWaveProvider`), jamais pour toute la bibliothèque. Le cache est borné à 256 Mo ; les fichiers les plus anciens partent d’abord, et seuls les `.mmdw` de ce dossier sont concernés. Un fichier abîmé ou manquant fait refaire l’analyse du titre.
- **Battements** : BPM affiné entre deux trames de 10 ms (repliement des attaques sur la période) et position du premier battement estimé (`beatOffset`). Ces traits restent une estimation : ni mesures, ni synchronisation (DJ-07 inchangé).
- **Version d’analyse 2** dans l’empreinte : la bibliothèque est réanalysée une fois. Les anciens enregistrements sans `beatOffset` restent lisibles.

Vérifié : le probe sur un signal synthétique à 123 BPM, premier battement à 0,21 s, avec le FFmpeg de Miarina, donne 123,00 BPM, un premier battement à 0,207 s et 1 500 trames pour 30 s (3 Ko). **21 tests DJ réussis** (6 nouveaux : affinage du tempo et du premier battement, anciens enregistrements, bornes de la forme d’onde, format de fichier et refus des fichiers abîmés, limite du cache sans toucher aux autres fichiers, écriture avant l’enregistrement, réutilisation et réanalyse d’une forme d’onde perdue ou d’une ancienne version). Tests de lecture, raccourcis, fondu et alarme sans régression (26 réussis), analyse statique sans problème. L’aspect sur de vraies musiques sera jugé à l’étape 2, à l’écran.

## Interface v2, étape 2 : nouvel écran (30 novembre 2026)

L’écran suit la maquette `design/design_handoff_dj_familial` et remplace la v1. Il prend toute la fenêtre avec sa barre de titre :
- **Barre de titre** : retour à Écouter, session, MANUEL / AUTO DJ, volume général, TOUT SUSPENDRE, TERMINER.
- **Bande des formes d’onde** : défilement fluide sous le curseur central, forme d’onde fine de l’étape 1, battements estimés, « SYNC OFF ».
- **Bandeau** : messages, et « REPRENDRE AUTO DJ » après une intervention manuelle.
- **Platines** : vue d’ensemble cliquable avec le repère, BPM appliqué, temps restant (rouge sous 20 s), ÉTAT, ANALYSE (BPM d’origine ou corrigé, confiance), REPÈRE, AUTO DJ (« Préchargé, entrée dans… », « Sortie dans… »), jog, CUE / lecture / SYNC désactivé avec son explication, tempo ±6 %.
- **Mélangeur** : volumes A et B, molettes GÉNÉRAL et FONDU, vumètres, crossfader, ENCHAÎNER MAINTENANT.
- **Navigateur** :
  - sources : toute la musique, playlists, dossiers ;
  - avancement de l’analyse, à suspendre, reprendre ou relancer ;
  - table : recherche, filtres TEMPO PROCHE, NON JOUÉS et ANALYSÉS, énergie relative sur 5, état SUR A / SUR B / EN FILE / JOUÉ / EXCLU / MANQUANT, boutons A, B et + ;
  - menu du clic droit : charger, mettre en file, corriger le BPM, exclure ;
  - onglets FILE (dépôt par glisser), SUGGESTIONS et HISTORIQUE.
- **Barre d’état** : propriétaire audio, lecteur normal, sortie, hors ligne, heure de la dernière sauvegarde.

Contrôleur :
- `load(…, replace: true)` après confirmation : le dialogue « platine audible » propose ANNULER, METTRE EN FILE ou REMPLACER ET COUPER (§4.2, DJ-03).
- État `prepared` pour la platine préchargée.
- `autoSuspended` quand une action manuelle arrête Auto DJ (DJ-12). L’arrêt explicite et la fin de sélection n’affichent pas ce bandeau.
- `savedAt` pour la barre d’état.

Écarts assumés :
- Les vumètres indiquent le niveau analysé à la position de lecture multiplié par le gain de la platine. C’est une indication tirée de l’analyse, pas une mesure de la sortie.
- L’historique affiche les titres joués et ignorés sans heure : l’historique par occurrence est l’étape suivante.
- Le cadenas du prochain titre, les sessions nommées et la préférence d’affichage de l’analyse restent à faire.
- La sortie audio affichée est « périphérique par défaut » : le moteur ne donne pas encore son nom.

Correction transverse : les messages (toasts) de l’application restent centrés au-dessus de la barre de lecture. Dans un coin, ils masquaient les boutons des lignes, comme « Convertir » dans les enregistrements récents. Les messages informatifs avec un bouton (enregistrement, capture, conversion, titre manquant) se ferment désormais seuls.

Vérifié : **22 tests DJ réussis**, dont deux tests d’écran :
- 1440 × 900 et 960 × 640 sans débordement, avec les polices de l’application ;
- correction du BPM par le menu ;
- dialogue de la platine audible : mise en file sans couper, puis remplacement ;
- bandeau de reprise d’Auto DJ.

Suite complète : **402 tests réussis**. Le test de la sidebar fait maintenant défiler la liste jusqu’à « Livres audio », que l’entrée DJ familial pousse sous le bas d’une fenêtre de 800 px. Analyse statique sans problème. Rendus comparés à la maquette, avec des titres fictifs et des formes d’onde synthétiques (`test/tool/dj_shots_test.dart`, variable `MM_DJ_SHOT`).

## Étape 3, première tranche : analyse v3, enchaînements, dossiers (30 novembre 2026)

**Volume pendant les fondus (défaut corrigé).** mpv applique un volume cubique (gain = (volume/100)³). Le mélange envoyait des valeurs linéaires, si bien qu’au milieu d’un fondu chaque platine tombait vers −24 dB. Le contrôleur calcule désormais l’amplitude de chaque platine et la convertit (`djVolumeForGain`). Le fondu est à puissance constante (cos/sin, §9.3) avec une marge de −1,4 dB au milieu, soit au plus 1,2 fois le volume général en amplitude, même pour deux titres identiques. Le lecteur ordinaire (`CrossfadeEngine`) a le même fondu linéaire : il n’est pas modifié dans cette tranche.

**Analyse v3 (version 3 : la bibliothèque est réanalysée une fois).** Une seule passe FFmpeg :
- `ebur128` donne le volume perçu intégré (LUFS) et le pic vrai ;
- une copie mono à 8 kHz est séparée en quatre canaux : signal entier, graves < 150 Hz, médiums autour de 800 Hz, aigus > 2,5 kHz ;
- un seul fil de calcul.

Sont calculés :
- les attaques par bande (hausses de l’énergie logarithmique, graves d’abord) ;
- le tempo par autocorrélation entre 50 et 220 BPM, pondérée par une préférence pour 120 BPM sur une octave (moitié et double tranchés) ;
- le suivi des battements sur tout le morceau par programmation dynamique (Ellis, 2007), qui suit un tempo qui dérive, et la **stabilité** (part des battements à ±5 % de la période) ;
- le **premier et le dernier son** (40 dB sous le maximum, au-dessus de −60 dBFS) et le **début de la fin** (la moyenne sur 2 s passe sous la moitié de la médiane) ;
- une **intensité** : volume perçu, attaques par seconde et part de graves.

Les battements suivis sont rangés avec la forme d’onde (format 2 du fichier `.mmdw`) et dessinés dans la bande ; à défaut, la grille régulière.

**Enchaînements.**
- Chaque platine est ramenée à −14 LUFS, par atténuation seulement : le moteur ne sait pas amplifier.
- Le repère d’un titre chargé se place sur son premier son, en sautant le silence du début.
- Auto DJ fait finir le fondu avec le dernier son au lieu de la fin du fichier. Si la fin calme dure plus que le fondu, celui-ci commence au milieu de cette fin (`djMixOutAt`).

**Dossiers et analyse en arrière-plan.**
- Les sources DJ listent les dossiers suivis par la bibliothèque, avec leur nombre de titres, et marquent « non connecté » un dossier absent, par exemple une clé USB débranchée.
- « + Ajouter un dossier » reprend le parcours de Réglages : le dossier est suivi, indexé, puis analysé.
- La **portée** de l’analyse est soit toute la musique, soit un dossier. Les platines et la file passent toujours d’abord.
- « EN ARRIÈRE-PLAN », actif par défaut : l’analyse démarre seule 45 s après l’ouverture de Miarina, écran DJ ouvert ou non, un fichier à la fois, sans moteur audio ni son.
- La portée et ce choix sont sauvegardés avec la session.

Vérifié :
- probe FFmpeg sur 123 BPM : 123,00 BPM, stabilité 1,0, −22,3 LUFS, pic +0,2 dBFS, premier son à 0,21 s, 62 battements en 30 s ;
- **31 tests DJ réussis** : silences et fin calme, lecture du résumé ebur128, battements sur un tempo de 118 à 124 BPM, préférence de tempo, forme d’onde avec battements et refus des anciens fichiers, point de sortie, égalisation des volumes, appartenance à un dossier, portée de l’analyse, fondu à puissance constante ;
- **suite complète : 411 tests réussis**, analyse statique sans problème.

**Mesure sur de vraies musiques et recalibrage (version d’analyse 4).** L’outil `tool/dj_corpus_stats.dart` analyse un échantillon d’un dossier et n’affiche que des statistiques, sans nom de fichier. Mesures sur 40 titres de la bibliothèque du propriétaire (D:\HIRA, 475 fichiers), avec le FFmpeg de Miarina.

Version 3 :
- 19 titres sans tempo, confiance jamais au-dessus de 0,5 ;
- des tempos peu crédibles ;
- 3,8 s par titre (médiane).

La corrélation globale était trop stricte sur des attaques brutes et bruitées.

Version 4 :
- **attaques préparées** : lissées, puis diminuées de leur moyenne locale sur 1 s ;
- **autocorrélation renforcée par la période double** ;
- **fiabilité** mesurée sur la grille régulière plutôt que sur les battements suivis, qui choisissent des pics même dans du bruit. Part des attaques sur la grille : 0,063 à 0,070 pour du bruit, 0,76 pour des impulsions nettes, 0,06 à 0,38 sur les vrais titres. Combinée à la stabilité (environ 0,5 pour du bruit, 0,7 à 1,0 sur la musique), sur l’échelle `grille × (0,5 + 0,5 × régularité)`, avec un seuil « fiable » à 0,5 (`djReliableConfidence`).

Résultat sur le même échantillon :
- un seul titre sans tempo ;
- confiance médiane de 0,51, soit environ la moitié des titres jugés fiables, les autres enchaînés par un fondu simple ;
- BPM de 50 à 168 (médiane 92) ;
- 1,9 s par titre (médiane), soit environ 15 min pour 475 titres en arrière-plan ;
- volume perçu de −20,5 à −4,7 LUFS, silence de début jusqu’à 6,6 s et de fin jusqu’à 20 s.

Les BPM restent à valider à l’écoute : il n’existe pas de valeur de référence pour ces titres.

## Étape 3, fin : genres, classement des suggestions, sortie sur un battement (30 novembre 2026)

**Genre.** `LibraryItem` porte désormais le genre des étiquettes, déjà enregistré par la bibliothèque (`genre`, pont Rust régénéré avec flutter_rust_bridge 2.13.0). Les sources DJ ont une section GENRES : les 12 plus fréquents, regroupés sans tenir compte des majuscules. La **portée** de la soirée peut être toute la musique, un dossier ou un genre (`genre:<nom>`). Elle limite l’analyse (les platines et la file passent toujours d’abord) et les suggestions.

**Classement des suggestions (§8).** Les règles strictes s’appliquent d’abord : portée, ni manquant, ni exclu, ni chargé, ni en file, ni déjà joué. Vient ensuite une note sur 100 :
- **tempo, 40 %** : au mieux dans les ±6 % ajustables, en courbe gaussienne ; moitié et double acceptés à 75 % ; une analyse incertaine ramène le critère vers une note neutre au lieu de l’annuler ;
- **intensité, 25 %** : sur l’intensité mesurée (0–1), en suivant une courbe de soirée, avec une légère montée pour les quatre premiers titres puis une attirance vers 0,7, par petits pas ;
- **variété, 20 %** : artiste du titre en cours ou des trois derniers joués fortement pénalisé ; même album à moitié ;
- **préférences, 15 %** : favoris et écoutes.

Les 12 meilleurs candidats regardent un titre plus loin : 15 % de la note vient de la meilleure suite qu’ils laissent possible. La raison affichée reprend les critères qui ont pesé le plus (« 124 BPM, tempo proche, intensité qui monte »). Le calcul est mémorisé tant que ses données ne changent pas. Les poids sont des valeurs de départ, à ajuster à l’écoute. Les niveaux d’intensité de 1 à 5 de la table restent un rang d’affichage : un test a montré qu’un rang exagère des écarts minimes sur une petite bibliothèque, d’où le score sur la valeur mesurée.

**Sortie sur un battement.** Si le tempo est fiable, le début du fondu recule sur le battement qui ouvre un groupe de quatre, compté depuis le premier battement de la musique, au plus huit battements plus tôt (`djSnapMixOut`). Les battements sont lus dans le fichier de forme d’onde au chargement du titre. Rien ne garantit une vraie mesure musicale.

Vérifié : **33 tests DJ réussis**, dont le calage sur un battement et le classement (portée par genre, variété, explications). Suite complète : **413 tests réussis**. Rust et Dart compilent, analyse statique sans problème.

Limites : poids et courbe de soirée non encore réglés à l’écoute ; durée de fondu indépendante du tempo ; tonalité (harmonie) en évolution, comme prévu au cahier des charges.

## Finalisation du cahier des charges (30 novembre 2026)

- **DJ-08** : cadenas sur le premier titre de la file (`lockNext`). Rien ne se place au-dessus d’un titre verrouillé ; le déplacer, le retirer ou le jouer le déverrouille.
- **DJ-13** : historique par occurrence (`DjHistoryEntry` : heure, titre, platine, statut). Statuts : préchargé (jamais compté comme écoute), joué (audible 10 s), ignoré (préparé puis abandonné) ou en erreur. Un même titre joué deux fois a deux entrées ; les 200 dernières sont sauvegardées avec la session.
- **DJ-14** : un artiste peut être écarté de la soirée (menu du clic droit). Il sort de la file, des suggestions et d’Auto DJ ; les favoris restent intacts.
- **DJ-15** : soirées nommées. Le sélecteur de la barre de titre permet d’ouvrir une soirée enregistrée, d’en commencer une nouvelle, de la renommer ou d’oublier les autres. Si la musique joue, une confirmation avertit que les platines s’arrêtent. Une liste (`dj.sessions.v1`) et un enregistrement par soirée ; la première soirée garde sa clé d’origine, donc rien n’est à migrer. Les préférences d’application (arrière-plan, affichage) sont à part (`dj.prefs.v1`).
- **DJ-17** : la pause générale suspend Auto DJ et la transition au lieu de les annuler ; « REPRENDRE LA SOIRÉE » repart du même point du fondu. Un démarrage en cours est abandonné.
- **DJ-09 / §7.3** :
  - l’ordre d’analyse est recalculé à chaque fichier : platines, réanalyse demandée, file (titre verrouillé en tête), suggestions affichées, puis la portée ;
  - l’annulation est immédiate : un isolate dédié tue FFmpeg au bloc suivant ;
  - « Réanalyser » est proposé pour un titre ;
  - « Vider le cache » efface les formes d’onde et rend caducs tous les enregistrements, grâce à une époque dans l’empreinte, sans toucher à la bibliothèque ni aux corrections de BPM.
- **§9.3 / §5.2** : le type de transition est affiché, « enchaînement court » quand le fondu est raccourci, avec sa durée réelle.
- **Maquette** : menu AFFICHAGE pour masquer la bande des formes d’onde et les platines tournantes.
- **§5.2, traductions** : tous les textes du module passent par les catalogues de Miarina, en français, anglais et malgache (237 clés `dj…`). Les messages du contrôleur et les raisons des suggestions sont des codes (`DjMessage`, `DjReason`) traduits à l’affichage. Rendu vérifié sans débordement dans les trois langues à 1280 × 800 ; les libellés longs se réduisent. **Les textes malgaches sont à relire par un locuteur natif.**

Vérifié :
- **40 tests DJ réussis**, dont le cadenas, l’artiste écarté, l’historique par occurrence, les soirées nommées, la pause et la reprise d’une transition, la réanalyse, le cache vidé et l’annulation immédiate ;
- **suite complète : 421 tests réussis**, analyse statique sans problème.

Hors de cette tranche, comme le prévoit le cahier des charges :
- synchronisation des battements (DJ-07), tant que le moteur n’est pas qualifié ;
- dépôt depuis l’Explorateur (décision ouverte) ;
- Android (lot DJ-L06) ;
- détection d’une perte de sortie audio (non exposée par le moteur actuel) ;
- recette audio d’endurance de 4 h sur appareil.

## Lot DJ-L06 : prototype technique Android (30 novembre 2026)

But : vérifier sur téléphone, avant de concevoir l’écran mobile, que les platines, l’analyse et Auto DJ tiennent sur Android. Rien n’est visible dans l’application publiée : l’écran DJ n’apparaît sous Android qu’avec `--dart-define=MM_DJ_ANDROID=true`, en attendant une maquette mobile approuvée.

**Côté Android (`DjAudioChannel.kt`)** :
- deux ExoPlayer mélangés par le système ;
- volume linéaire (le mélangeur lui donne l’amplitude ; mpv, lui, demande une conversion cubique) ;
- tempo avec hauteur conservée (`PlaybackParameters`, Sonic) ;
- une seule demande de focus audio pour toute la soirée : aucun lecteur ne la prend lui-même, sinon chacun couperait l’autre ;
- perte du focus (appel, autre application) et casque débranché : les deux platines s’arrêtent et l’évènement remonte ;
- analyse : décodage MediaExtractor + MediaCodec, qui lit aussi les URI `content://`. On en tire ce que FFmpeg fournit sur Windows : RMS par 10 ms du signal entier et de trois bandes (biquads RBJ : passe-bas 150 Hz, passe-bande 800 Hz sur deux octaves, passe-haut 2,5 kHz), volume intégré BS.1770-4 (pondération K de libebur128, blocs de 400 ms, portes −70 LUFS puis −10 LU) et crête par échantillon (et non crête vraie) ;
- 30 min au plus, 3 min de calcul au plus, annulation immédiate.

**Côté Dart** :
- `AndroidDjDeck` respecte le même contrat que les platines mpv ;
- `analyseAndroid` passe les enveloppes au **même** `analyseBands` que Windows, dans un isolate ;
- tout le reste du module est inchangé : suggestions, Auto DJ, soirées, traductions ;
- par plateforme (providers) : platines, analyseur, courbe de volume, dossier de cache (cache de l’application) et session audio ;
- une interruption met la soirée en pause générale ; Auto DJ et la transition attendent et ne repartent pas seuls (§13.2) ;
- nouveaux messages : sortie occupée, interruption, casque débranché.

**Recette sur appareil** (`integration_test/dj_android_test.dart`, sons générés uniquement) :
- analyse d’une pulsation à 120 BPM précédée de 0,5 s de silence ;
- deux platines simultanées : focus, positions après 4 s, dérive entre platines, rapport de tempo à +6 % ;
- Auto DJ réel de A vers B.

**Mesures du 30 novembre 2026** : Redmi Note 10 Pro (M2101K6G), Android 13. Test installé comme « Miarina Media Bêta » (`org.miarina.media.beta`), à côté de l’application du propriétaire, qui n’a pas été touchée. **3 tests réussis.**
- **Analyse** d’un WAV de 30 s (44,1 kHz) : 1,5 s. BPM 120,05 pour 120 attendus, confiance 1,0, stabilité 1,0, −21,4 LUFS, crête −1,1 dBFS, premier son à 0,50 s pour 0,50 s attendu, fin à 29,55 s, 59 battements pour 59 attendus.
- **Deux platines simultanées** : après 4 s, A à 3,852 s et B à 3,823 s, soit un écart de **29 ms**.
- **Tempo +6 %** : rapport mesuré sur 6 s de **1,035** au lieu de 1,06, dans la tolérance du test. ExoPlayer applique la nouvelle vitesse au son pas encore tamponné : l’écart (environ 150 ms) correspond à ce tampon. Le test mesure désormais après 1 s (voir l’audit ci-dessous) ; à remesurer au prochain branchement du téléphone.
- **Auto DJ** : transition complète de A vers B (crossfader à 1, A arrêtée, B en lecture).

Sur Xiaomi (MIUI), l’installation par USB doit être acceptée sur le téléphone, faute de quoi elle échoue avec `INSTALL_FAILED_USER_RESTRICTED`.

Reste pour l’adaptation complète :
- écran mobile, d’après une maquette ;
- service de premier plan pour une soirée écran éteint longtemps ;
- commandes de la notification et de l’écran verrouillé ;
- analyse en arrière-plan sur secteur ;
- recette des appels et du Bluetooth sur appareil réel.

## Lot DJ-L06 : écran mobile (30 novembre 2026)

Maquette : `design/design_handoff_dj_mobile/`. Écran `DjMobileScreen` (`lib/features/dj/dj_mobile_screen.dart`). Sous Android, `DjScreen` le choisit ; il reste réservé aux builds `MM_DJ_ANDROID=true`. Il est alors ouvert par une tuile « DJ familial » de l’accueil musique du téléphone et occupe tout l’écran du shell mobile.

- **Paysage** (défaut, largeur ≥ 640 dp et plus large que haute) : barre d’app de 48 dp (retour, « DJ FAMILIAL » et nom de la soirée qui ouvre le choix des soirées, MANUEL | AUTO, pause générale, bibliothèque avec le nombre de titres en file, menu ⋮), bande des formes d’onde de 56 dp, puis platine A | mélangeur 236 dp | platine B. La bibliothèque est un volet droit de 400 dp (220 ms, voile) qui se ferme après un chargement.
- **Portrait** : tout est empilé (bande 72 dp, platines, mélangeur), les onglets de la bibliothèque restent épinglés en haut au défilement.
- **Platine** :
  - en-tête de 52 dp : lettre, titre, artiste, BPM appliqué, « BPM INCERTAIN » en ambre ;
  - vue d’ensemble de 32 dp, qu’on touche pour se positionner ;
  - ligne d’état, ligne Auto DJ et temps restant ;
  - transport de 48 dp : CUE, lecture, SYNC désactivé et `tune` ;
  - le panneau `tune` donne le tempo ±6 %, le repère et le BPM avec sa confiance ; un seul est ouvert à la fois.
- **Mélangeur** : VOL A et VOL B en faders horizontaux tactiles (`DjTouchFader`, 44 dp) avec vumètre de 16 segments, crossfader de 48 dp, fondu − / + (2 à 20 s) et ENCHAÎNER.
- **Bibliothèque** : onglets BIBLIOTHÈQUE, FILE, SUGGESTIONS et HISTORIQUE.
  - Lignes de 62 dp : titre et sa place dans la soirée, artiste, « BPM durée analyse », boutons A, B et + de 44 dp.
  - Un appui long ouvre les actions du titre en feuille du bas : corriger le BPM, réanalyser, exclure le titre ou l’artiste.
  - File (cadenas, monter, retirer), suggestions expliquées, historique.
- **Menu ⋮** (feuille du bas) : volume général, bande des formes d’onde, Terminer.
- Rien n’est verrouillé : l’écran suit la rotation, et son état (volet, onglet, panneau ouvert) passe d’une orientation à l’autre.

Partagé avec Windows :
- `djLoadTrack` (dialogue « platine audible ») et `djCorrectBpm` ;
- `DjMessageBar`, `DjSessionPicker` et `DjCrossfader` (hauteur réglable) ;
- `djRowState` et `djAnalysisWord`, la ligne `djAutoLine` ;
- la hauteur de `DjOverview` ; les libellés de la bande s’adaptent à sa hauteur.

12 clés de traduction ajoutées dans les trois langues.

Vérifié :
- rendus à 892 × 412 et 412 × 892 : platine `tune` ouverte et volet bibliothèque ouvert, en français, anglais et malgache, sans débordement ;
- 40 tests DJ et suite complète de 421 tests réussis.

Sur le Redmi : le test `integration_test/dj_android_test.dart` a réussi (mesures ci-dessus). Une version bêta avec l’écran (`org.miarina.media.beta`) y a été installée pour l’essai du propriétaire ; ses retours sont attendus.

## Audit du module (30 novembre 2026)

Relecture complète du contrôleur, de l’analyse, du canal Android et des écrans. Défauts trouvés et corrigés :
- **Auto DJ complété par les suggestions (file vide)** : le titre préchargé quittait les suggestions puisqu’il était sur une platine. Le choix suivant changeait donc à chaque battement de l’automate (80 ms), et la seconde platine se rechargeait sans cesse : 6 chargements en 0,5 s dans le test. Le titre préchargé reste désormais le suivant tant qu’il est valable (test ajouté, qui échoue sans la correction).
- **Erreur de platine répétée** : un moteur renvoie son erreur dans chaque instantané suivant (Android en envoie un à chaque réglage de volume). Chaque instantané coupait de nouveau Auto DJ et réaffichait le bandeau. L’erreur n’est désormais traitée qu’à son apparition (test ajouté).
- **Annulation d’analyse sur Android** : un seul drapeau d’annulation servait à toutes les analyses. Une nouvelle analyse le remettait à zéro, et une analyse annulée pouvait alors continuer en retardant la suivante. Chaque analyse a maintenant son propre drapeau ; une réponse arrivée après la fermeture est ignorée.
- **Son bref d’une autre application** (notification qui demande seulement à baisser le son) : il mettait toute la soirée en pause. Android baisse désormais le mélange lui-même et la soirée continue ; un appel ou une autre application de musique arrête toujours les platines.
- **Annulation pendant un décodeur muet** (disque lent, Windows) : elle attendait le prochain bloc de FFmpeg, jusqu’à 3 min. Le processus est maintenant arrêté dans les 100 ms.
- **Battements d’un titre chargé avant son analyse** : il n’en recevait jamais, donc la sortie Auto DJ ne se calait pas sur un battement. Ils sont lus dès que l’analyse se termine.
- **Listes de titres recalculées 10 fois par seconde** pendant la lecture : la table Windows, la bibliothèque et les lignes du téléphone suivaient tout l’état, y compris la position des platines. Elles ne suivent plus que ce qu’elles affichent (`DjState.listView`).
- **« Oublier » une soirée enregistrée** l’effaçait d’un clic, sans retour possible : une confirmation est demandée (test ajouté, 3 clés de traduction).
- Logique d’état des lignes dédoublée entre Windows et le téléphone : la table Windows utilise maintenant `djRowState` et `djAnalysisWord`.
- Mesure du tempo sur Android : le 1,035 relevé venait du son déjà en mémoire tampon, qui joue encore à l’ancienne vitesse. Le test mesure maintenant après 1 s de stabilisation.

Vérifié après correction : `flutter analyze` sans remarque ; 43 tests DJ et suite complète de 424 tests réussis (15 ignorés, comme avant) ; exécutable Windows et APK bêta arm64 compilés.

Nouveau passage de `integration_test/dj_android_test.dart` sur le Redmi (30 novembre 2026, 19 h 45), **3 tests réussis** :
- analyse en 1,37 s, 120,05 BPM, confiance 1,0, −21,4 LUFS, premier son à 0,50 s, 59 battements ;
- deux platines : écart de 40 ms après 4 s ;
- tempo +6 % mesuré après 1 s de stabilisation : rapport de **1,080**, contre 1,035 au premier passage. Les positions remontent toutes les 100 ms : sur 6 s, cela donne une incertitude d’environ ±0,03, qui couvre les deux valeurs. La vitesse est donc conforme à la précision de cette mesure. Une synchronisation demanderait une mesure plus fine, prise sur l’horloge audio ;
- Auto DJ de A vers B réussi.

La version de test et la bêta n’ont pas la même signature : lancer ce test désinstalle la bêta et efface ses données. Le propriétaire l’a accepté ; la bêta a été réinstallée vide ensuite.

## Écran mobile : paysage et fidélité à la maquette (30 novembre 2026, soir)

Demandes du propriétaire après essai de la bêta : l’écran DJ doit être en paysage, et la maquette mobile doit être suivie fidèlement.
- **Paysage imposé** à l’ouverture de l’écran DJ sur Android, même avec la rotation automatique du téléphone coupée. La rotation libre revient en quittant l’écran. La maquette disait « paysage par défaut, ne pas verrouiller » ; la demande du propriétaire prime. La mise en page portrait reste dans le code.
- **Écran allumé** tant qu’une soirée joue sur l’écran DJ (`FLAG_KEEP_SCREEN_ON`). Il n’y a pas encore de service de premier plan, et l’écran éteint pourrait laisser le système couper la musique.
- **DJ activé par défaut sur Android** : l’option de compilation `MM_DJ_ANDROID` est retirée.
- Rendus comparés à 892 × 412 avec la maquette HTML (Edge sans interface) :
  - bande des formes d’onde avec la seule lettre A ou B, sans le titre ;
  - vue d’ensemble en 90 barres jointives d’au moins 15 % de hauteur, espacements 10 et 8 dp ;
  - panneau `tune` en carte (`#161616`, bord `#2A2A2A`, marge 12 dp) : TEMPO, REPÈRE avec MÉMORISER à droite, ORIGINE « 120.0 BPM » et confiance ; bouton `tune` ouvert en `#3A3A3A` ;
  - lignes de bibliothèque sans alternance de fond, séparées par `#222` ; boutons A, B et + de 44 dp écartés de 6 dp ; BPM grisé si incertain ; « Fiable » non affiché ;
  - champ de recherche : fond `#111`, bord `#333`, texte de 14.
- 1 clé de traduction (`djBpmOrigin`).

## Correspondance avec le cahier des charges

| Exigence | État au 30 novembre 2026 (Windows) |
|---|---|
| DJ-01 à DJ-06 | Implémentés : entrée Écouter, deux platines, glisser-déposer interne et boutons, repère, volumes, tempo ±6 % |
| DJ-07 | Synchronisation désactivée et expliquée (« SYNC », badge) : moteur non qualifié |
| DJ-08 | File réordonnable, verrouillage du prochain titre |
| DJ-09 | Analyse locale v4 en arrière-plan, priorités, portée (dossier, genre), annulation immédiate, réanalyse, vidage du cache |
| DJ-10 | Suggestions classées sur 100 et expliquées (tempo, intensité, variété, préférences, anticipation) |
| DJ-11, DJ-12 | Auto DJ : préchargement, volumes égalisés, sortie sur le dernier son et sur un battement, fondu de secours, reprise manuelle |
| DJ-13 | Historique par occurrence : préchargé, joué, ignoré, erreur |
| DJ-14 | Exclusions par titre et par artiste |
| DJ-15 | Soirées nommées, restaurées en pause |
| DJ-16 | Arbitrage avec le lecteur normal et commandes système |
| DJ-17 | Pause générale qui suspend et reprend la transition |
| DJ-18 | Traitements locaux sans réseau |

Prochains travaux :
- écoute en conditions réelles : réglage des poids des suggestions et de la courbe de soirée, endurance de 4 h ;
- relecture des textes malgaches ;
- qualification du moteur audio avant la synchronisation ;
- adaptation Android.

La matrice du cahier des charges demeure la référence de recette finale. L’exécutable compilé (`apps/flutter_client/build/windows/x64/runner/Release/miarina_media.exe`) n’est pas installé à la place de la version personnelle ; les outils FFmpeg doivent être présents dans le dossier `tools` du paquet distribué pour l’analyse.

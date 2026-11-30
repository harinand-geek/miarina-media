# Builds de test

Préversions publiées sur https://media.miarina.org. Depuis la 0.1.7, recherche automatique et téléchargement des mises à jour dans les réglages, puis installation à la demande. L’installateur Windows n’est pas signé avec Authenticode.

## Windows et Android 0.4.0 — 2026-11-30

DJ familial (Windows et Android) : deux platines, mélangeur, tempo ±6 %, analyse locale (tempo, battements, volume perçu, début et fin), suggestions expliquées, Auto DJ, soirées nommées, historique, exclusions, pause générale ; sur Android, écran en paysage et écran allumé pendant la soirée (pas encore de service de premier plan). Audit du module (voir `docs/lots/DJ-familial-implementation.md`). Outils PC dans un espace à part, proposition B (décision 0014), ouverts par un seul bouton. Lecteur : fondu enchaîné à puissance constante. Pas de changement de schéma de la base. Android Stable `org.miarina.media`, versionCode 2015, ARM64, même certificat (`11de8715…6479e1`), **aucune permission ajoutée**.

| Fichier | Octets | SHA-256 |
|---|---:|---|
| MiarinaMedia-0.4.0-x64-setup.exe | 137899564 | 26c5d66a0967325a1c33dfd96e7e8c71649de4c3cd3506d50788839ba591edb5 |
| MiarinaMedia-0.4.0.apk | 69764760 | 4a7af0fcec98652b426fe5cbb8ae93209aea93d767651171af143eadaf74c19f |
| MiarinaMedia-0.4.0-website.tar.gz | — | b2ab32fcbcd0cfa25f123b8c5fe11eaf1d39413a30a4f5c2dc210e6a065b7a54 |

Validation : 425 tests Flutter, `flutter analyze` sans remarque. Les deux tests de l'égaliseur ont échoué une fois dans la suite complète, puis réussi seuls et dans le passage suivant (charge de la machine). Build du site.
- Test DJ sur le Redmi Note 10 Pro (Android 13) : 3 sur 3 réussis.
- Bêtas essayées par le propriétaire : DJ sur le Redmi (`org.miarina.media.beta`), puis Outils PC sur ce PC ; « c'est bon ».

**Non testé** :
- machine Windows propre ;
- mise à jour par Réglages › Mises à jour depuis la 0.3.2 ;
- APK Stable installé par-dessus la 0.3.2 du propriétaire.

Installateur non signé Authenticode.

Publication du 2026-11-30, avec l'accord explicite du propriétaire, dans cet ordre :
1. envoi par morceaux vérifiés ;
2. fichiers ;
3. site (sauvegarde `/root/miarina-site-before-0.4.0-20261130-204407.tar.gz`) ;
4. manifestes stable et bêta en dernier.

`verify-app-update.mjs` a réussi sur les manifestes locaux, puis sur `https://media.miarina.org/updates/{stable,beta}.json` (Windows et Android 0.4.0). En ligne : `/`, `/en/`, licences, confidentialité et `SHA256SUMS-0.4.0` répondent en HTTP 200 ; les liens 0.4.0 sont présents.

## Windows et Android 0.3.2 — 2026-11-28

Décision 0013 : goûts appris sur l'appareil, lecture aléatoire intelligente, radio d'un titre, suite automatique, mix du moment (matin, après-midi, soir, nuit) et listes suggérées qui s'ouvrent d'abord, rétrospective du mois, recherche tolérante aux fautes, égaliseur par sortie, réveil en musique, widget d'écran d'accueil et Android Auto (Android) ; écoute en ligne avec NewPipeExtractor (Android dans l'app, Windows dans un petit processus Java livré avec un environnement réduit), yt-dlp en secours ; flux YouTube demandés par plages (Android) ; partie chargée sur la barre de lecture ; passage au clip sans coupure. Pas de changement de schéma de la base. Android Stable `org.miarina.media`, versionCode 2014, ARM64, même certificat (`11de8715…6479e1`). **Deux permissions ajoutées** pour le réveil : `SCHEDULE_EXACT_ALARM` (Android 12+ la demande une fois) et `RECEIVE_BOOT_COMPLETED`. L'installateur Windows passe de 113,8 à 131,3 Mio (environnement Java réduit de 29 Mo et bibliothèques de l'écoute en ligne). La 0.3.1 n'a pas été publiée : elle a seulement été installée sur le PC et le téléphone du propriétaire.

| Fichier | Octets | SHA-256 |
|---|---:|---|
| MiarinaMedia-0.3.2-x64-setup.exe | 137708463 | f7c87547fba6dd479d0b13757b43e59e18fbd5be3902e646a4cd0cd6b7b32cd9 |
| MiarinaMedia-0.3.2.apk | 69455316 | 478e67d0a80817246ea6ca52d76d11c9e42ddc0084357dcb1827db3af4b47690 |
| MiarinaMedia-0.3.2-website.tar.gz | — | 804187efed62fa2623d3110f5d02ac73e100ddfae3c9722a9fca886254fb512b |

Validation : 378 tests Flutter, tests Rust (download-engine, storage, pont), clippy, `flutter analyze`, TypeScript du site ; test d'intégration du processus Java empaqueté (recherche, flux, identifiant refusé, arrêt et relance). Mesures (PC du propriétaire, connexion lente le soir) : un flux YouTube en 6 s avec le processus Java chaud contre 10,6 à 14 s avec yt-dlp et Node ; sur la JVM de bureau plus tôt, 2,5 à 3,8 s. Le propriétaire a essayé la 0.3.1 sur le Redmi (écoute en ligne) : « c'est bon ». Installateur 0.3.2 installé en silence sur le PC du propriétaire (retour 0, version 0.3.2, données gardées, appli lancée). **Non testé** : machine Windows propre, Android Auto (pas de Desktop Head Unit), widget et réveil sur téléphone, mise à jour par Réglages › Mises à jour. Installateur non signé Authenticode.

## Windows et Android 0.3.0 — 2026-11-26

Décision 0011 : écoute en ligne dans le lecteur de l'app, grilles de clips, voir le clip, Obtenir (Original, MP3 320, MP3 128) et obtention automatique en option, paroles automatiques (sous-titres YouTube, LRCLIB, Tononkira lu deux fois pour retirer les mots parasites), recherche manuelle, web et import .lrc, remplacer ou supprimer des paroles gardées ; thème sombre neutre, logos des sites, vol de la pochette et du titre vers le mini-lecteur (Android), écoutes en ligne dans les statistiques. Pas de changement de schéma de la base. Android Stable `org.miarina.media`, versionCode 2012, ARM64, même certificat (`11de8715…6479e1`), aucune permission ajoutée. La recherche de sous-titres OpenSubtitles n'est pas incluse (clé hors dépôt, version suivante).

| Fichier | Octets | SHA-256 |
|---|---:|---|
| MiarinaMedia-0.3.0-x64-setup.exe | 119119103 | 82230c2cb5547aa35f5a8da0a139ff06f377a01ff4ffb741ee3f114df28dba84 |
| MiarinaMedia-0.3.0.apk | 68320287 | fc7e329635e410b459235ca20448016d9d59decd9f08f6f100070e3d29c19ff5 |
| MiarinaMedia-0.3.0-website.tar.gz | — | ad9d1bb11cf30e32d2e902a334f53a299c1737868309fd62de7a2340815e5637 |

Validation : 331 tests Flutter, tests Rust (download-engine, storage, pont), clippy, `flutter analyze`, TypeScript du site. Builds de test essayées par le propriétaire sur ce PC et sur le Redmi Note 10 Pro (bêta `org.miarina.media.beta`) : écoute en ligne, clip, Obtenir, paroles sur PC et téléphone. Paquets publiés installés tels quels par-dessus la 0.2.10 : Windows (installation silencieuse, retour 0, version 0.3.0+12, appli lancée) et téléphone (adb `install -r`, données gardées, démarrage sans plantage). **Non testé** : machine Windows propre, mise à jour par Réglages › Mises à jour depuis la 0.2.10 (les deux appareils du propriétaire ont été mis à jour directement, à sa demande). Installateur non signé Authenticode.

Publication le 2026-11-26, avec l'accord explicite du propriétaire : envoi par morceaux vérifiés, fichiers, site (sauvegarde `/root/miarina-site-before-0.3.0-20261126-193555.tar.gz`), manifestes stable et bêta en dernier. `verify-app-update.mjs` réussi sur les manifestes locaux puis sur `https://media.miarina.org/updates/{stable,beta}.json`. En ligne : `/`, `/en/`, licences, confidentialité (Tononkira mentionné) et `SHA256SUMS-0.3.0` en HTTP 200 ; liens 0.3.0 présents.

## Windows et Android 0.1.11 — 2026-11-15

Décision 0006 : le lecteur d'abord, recherche unique (logos des sites), style arrondi, en-tête « retour rapide » et lecteur qui se réduit au glissement (Android), écran d'attente de l'analyse, pages du navigateur au thème de l'app (Windows). Android passe de 0.1.9 à 0.1.11 (versionCode 1011) et n'est plus publié qu'en **ARM64** (téléphones 64 bits) : 64,0 Mio au lieu de 128,3 Mio pour l'APK universel ; yt-dlp n'y est plus qu'en un exemplaire (même version 2026.08.19).

| Fichier | Octets | SHA-256 |
|---|---:|---|
| MiarinaMedia-0.1.11-x64-setup.exe | 95677569 | 0e912bc1605184bf4c58db934ef560b169e980f9804cd19fc4380ece0f2222b7 |
| MiarinaMedia-0.1.11.apk | 67089532 | 7d88ca7857cb8835959db368fb11b476dc1f87d3b7f2b35f90cc81b58150b76a |

Validation : 220 tests frontend, TypeScript, ESLint ; 246 tests Rust de l'espace de travail ; paquet NSIS vérifié avec 7-Zip (318 fichiers, exécutable 0.1.11) ; APK signé avec le certificat habituel (`11de8715…6479e1`), versionCode 1011, `arm64-v8a`. Cet APK exact installé par adb sur le Redmi Note 10 Pro (Android 13 / MIUI 14) par-dessus la build de test : démarrage sans plantage, version 0.1.11 affichée par le système. La build de test Windows équivalente (même code, version 0.1.10) a été installée et lancée sur ce PC. **Non testé** : téléchargement YouTube/MP3 sur téléphone après le changement de nom de la ressource yt-dlp, installation de ces paquets exacts sur une machine Windows propre, mise à jour réelle depuis la 0.1.9/0.1.10 par l'app. Installateur non signé Authenticode.

Sources : révision `979349734e25b99ef08864d4e14626596b65ccc4`, archive `MiarinaMedia-0.1.11-source.tar.gz` (34 218 904 octets, SHA-256 `5bff57fda1de30ea02f8570393782e508925fb38afe2e14158224503811750d9`) avec le sous-module Mister Download Manager (`46bb3bcd`), notice `RELEASE-SOURCE-0.1.11.txt` incluse ; aucune clé.

Site : landing aux formes arrondies de l'app (boutons en pilule, bouton principal plein, groupes de fonctions et lignes de téléchargement en cartes), plateforme du visiteur mise en avant (Windows sur ordinateur, Android sur un téléphone Android, détection locale du navigateur, badge « Pour cet appareil »), ligne « Une seule recherche », Android 64 bits (ARM), nouvelles captures des applications 0.1.11 réelles : Windows via le port de débogage WebView2 d'une build de capture (identifiant `org.miarina.media.recette.capture`, bibliothèque d'œuvres libres de Wikimedia Commons, aucune lecture), Android via WebView CDP sur l'émulateur (APK x86_64 0.1.11, mêmes œuvres en MP3 étiquetés avec pochettes). Les pochettes de la démo animée gardent l'ancienne capture (`demo-covers.jpg`). Rendu vérifié à 1440 × 900 et sur téléphone Android (390 × 844) avant publication.

Publication le 2026-11-15 : envoi par morceaux vérifiés, fichiers, puis site (sauvegarde `/root/miarina-site-before-0.1.11-20261115-164640.tar.gz`), puis manifeste en dernier. `verify-app-update.mjs` réussi sur le manifeste local puis sur `https://media.miarina.org/updates/stable.json` (signature, tailles et SHA-256 Windows et Android 0.1.11). En ligne : `/`, `/en/`, licences, confidentialité, trois captures et sommes de contrôle en HTTP 200 ; liens 0.1.11 présents.

## Windows 0.1.10 — 2026-11-14

Correction du thème clair du lecteur vidéo : titre, commandes, volume, progression et erreurs suivent les tokens du thème. Android reste en 0.1.9.

- Installateur : `MiarinaMedia-0.1.10-x64-setup.exe`, 95 677 520 octets ; SHA-256 `50b5f101dcdfd4e6c804003e7108684168d4a1f950aae6870bbfd610764d1b7e`.
- Sources : `MiarinaMedia-0.1.10-source.tar.gz`, SHA-256 `9a9385752c0a019595f806877af392b8de59f74fc901263d0c417b6171246e86`. Instantané des fichiers suivis de l’arbre de travail, base `f00511f935421b8879ad920a3ef3e090f92fb141`, incluant correctif et version ; sous-module MDM `46bb3bcd`. Notice dans `builds/RELEASE-SOURCE-0.1.10.txt`. Clés privées et sauvegarde locale exclues.

Validation : build Windows release/NSIS réussi, intégrité des 318 fichiers vérifiée par 7-Zip, binaire 0.1.10. TypeScript, ESLint complet et 210 tests frontend réussis avec un worker. Le premier passage parallèle sous charge avait rencontré trois délais de tests et quatre délais de démarrage de workers, absents au passage séquentiel. Styles compilés clair/sombre contrôlés. Installation réelle par-dessus 0.1.8 sur ce PC (retour 0), copie préalable de la base ; bibliothèque et lecture libVLC vérifiées. Contrôle visuel à 1280 × 800 : titre et commandes clairs et lisibles. Lecteur laissé en pause. Pas de nouveau build Android, de test sur Windows propre ni de relance de la suite Rust pour ce correctif CSS. Installateur non signé Authenticode.

Site compilé et publié après sauvegarde `/root/miarina-site-before-0.1.10-20261114-194023.tar.gz`. Pages `/`, `/en/`, licences et confidentialité : HTTP 200 ; liens 0.1.10 présents. Installateur public vérifié par téléchargement complet et SHA-256.

Manifeste stable signé publié en dernier ; `verify-app-update.mjs` réussi avant publication sur le manifeste local, puis après publication sur `https://media.miarina.org/updates/stable.json` (signature, versions, tailles et SHA-256 Windows 0.1.10 / Android 0.1.9). Neuf ressources du site contrôlées HTTP OK. Exécutable installé identique à celui extrait du paquet NSIS (SHA-256 `b331a4897b45267ab4835d2206bb301ab014e130ff116645da31bfe3cca88695`).

## Windows et Android 0.1.9 — 2026-11-13

Sources : révision `5f36cda` (code de l’application identique à `01fdf35`, seul le site diffère), archive `MiarinaMedia-0.1.9-source.tar.gz` avec le sous-module Mister Download Manager (`46bb3bcd`). Android passe de 0.1.7 à 0.1.9 (versionCode 1009).

| Fichier | Octets | SHA-256 |
|---|---:|---|
| MiarinaMedia-0.1.9-x64-setup.exe | 95673997 | 728f3da58c54f6f686eb3ce3ae8d5dfc9720088f64a74e36639057166c1e6c6e |
| MiarinaMedia-0.1.9.apk | 134546044 | bbfdf3dcf9c31d62d709b4c98cb2f7272f4111ae9bc8de529e717e7634845585 |
| MiarinaMedia-0.1.9-source.tar.gz | 34163076 | 5a2d2906ef72b78dfdb08877fcc86a99a0f91f27e0332aeb30cfc5941b77a402 |

Préparé dans `builds/` (non versionné) : les trois fichiers, `SHA256SUMS-0.1.9`, `release-0.1.9.json`, `update-notes-0.1.9.txt`, le manifeste signé `stable-0.1.9.json` (clé de publication, canal stable), `upload-release-0.1.9.ps1` et `publish-0.1.9.sh` (étapes `files`, `site`, `manifest`).

Publication le 2026-11-13 : envoi par morceaux vérifiés, fichiers puis site (sauvegarde du site précédent sur le serveur : `/root/miarina-site-before-0.1.9-20261113-115936.tar.gz`) puis manifeste en dernier. Vérifié en ligne : `/` et `/en/` (redirection de `/en`), pages Licences et Confidentialité, en-tête CSP inchangé, tailles des trois fichiers, `verify-app-update.mjs` sur le manifeste local puis sur `https://media.miarina.org/updates/stable.json` (signature, tailles et SHA-256). Page chargée dans un navigateur sans tête : images, police d’icônes, démo et apparitions fonctionnent, aucune violation de CSP par le site ; seul le script d’analyse injecté par Cloudflare (`beacon.min.js`) est bloqué par la CSP (réglage Cloudflare, rien n’est envoyé).

Validation : 210 tests frontend, tests Rust de l’espace de travail, TypeScript, ESLint, clippy, rustfmt. Windows : paquet NSIS vérifié avec 7-Zip (318 fichiers, yt-dlp, FFmpeg, QuickJS-NG et libVLC présents), `miarina-media.exe` en version 0.1.9. Android : signature v2 avec le certificat habituel (`11de8715…6479e1`), versionCode 1009, ARM64 et x86_64, permissions `READ_MEDIA_AUDIO`, `READ_MEDIA_VIDEO`, `READ_EXTERNAL_STORAGE` (≤ Android 12). Cet APK exact installé sur l’émulateur Android 15 : démarrage, accès aux médias du téléphone (un fichier copié par adb apparaît après autorisation), lecture d’un MP3 avec pochette. **Non testé** : ces paquets exacts sur téléphone réel et sur une machine Windows propre, mise à jour réelle depuis 0.1.7 / 0.1.8.

Défaut connu trouvé pendant la capture : sur Android, « Lecture depuis » garde la langue du moment où la lecture a commencé (la source de la file est enregistrée déjà traduite) ; corrigé au prochain lancement de lecture.

Site : landing v4 (`design_handoff_landing_v4`), français `/` et anglais `/en/`. Capture Android tirée de l’application 0.1.9 réelle sur émulateur ; captures Windows de l’application 0.1.8 réelle, interface identique en 0.1.9 (vérifié avec l’application 0.1.9 de recette).

## Windows 0.1.8 — 2026-11-12

Sources : révision 9f9922c (archive `MiarinaMedia-0.1.8-source.tar.gz`, avec le sous-module Mister Download Manager). Windows seulement : le manifeste signé garde Android sur l’APK 0.1.7 déjà publié (même fichier, même empreinte).

| Fichier | Octets | SHA-256 |
|---|---:|---|
| MiarinaMedia-0.1.8-x64-setup.exe | 95642632 | e90bc6e275bf8f0d8bdd955a56b11bed459bb03ec1a6406141297d96335a7d49 |
| MiarinaMedia-0.1.8-source.tar.gz | 33964997 | e5bd088fcfebf440fc3a06095ba749059f97d787593c244367cc6c7b427e282a |

Contenu : nouvelle interface Windows v2, bibliothèque musicale et playlists, lecteur libVLC 3.0.24 (280 modules, inventaire DEP-03 validé tel quel par le propriétaire) avec égaliseur, ouverture de fichiers et glisser-déposer, onglets et historique du navigateur, reprise de téléchargement vérifiée, mises à jour robustes (L09), logo 4d, textes français de l’installateur corrigés. Image dans l’image retirée avec le lecteur libVLC.

Validation : tests Rust de l’espace de travail et 186 tests frontend, TypeScript, ESLint, clippy ; recette T-06 entre versions isolées (0.1.98 → 0.1.99 → 0.1.100, `docs/lots/LOT-L09-mises-a-jour.md`) ; endurance 60 min sans échec (L00) ; intégrité NSIS vérifiée avec 7-Zip (318 fichiers, exécutable 0.1.8). Publication : fichiers, puis site (sauvegarde préalable sur le serveur), puis manifeste signé en dernier ; signature publique, tailles et empreintes vérifiées en ligne. **Non testé** : installation de ce paquet exact et mise à jour réelle depuis la 0.1.7 installée (le parcours est celui de la 0.1.7), machine sans VLC, DPI ≠ 100 %. Installateur non signé avec Authenticode. Défaut connu mineur : bande verte en haut de l’image pour une vidéo VP9 de 854 × 364 (Sintel 480p de Wikimedia), absente en 854 × 480.

## Windows et Android 0.1.7 — 2026-11-10

Sources : révision 0ccc620. Recherche automatique des nouvelles versions ; téléchargement et installation depuis les réglages sur action utilisateur. Une installation manuelle depuis la 0.1.6 est nécessaire.

| Fichier | Octets | SHA-256 |
|---|---:|---|
| MiarinaMedia-0.1.7-x64-setup.exe | 73603463 | f083a6ee5aa85bedd8d131ce97864342c905866bcbe3d3b7fe53c0472c00a767 |
| MiarinaMedia-0.1.7.apk | 132922457 | b9a04fba921bffa60eca104adc219af25de2814aaf1507a52ca7a9b85c8eba23 |
| MiarinaMedia-0.1.7-source.tar.gz | 33828715 | bf36e137a8bffb2eea50e965686308e76f0768aa3bbb86e173d034fb702049f6 |

Validation : 79 tests frontend, TypeScript et ESLint ; trois tests Rust de version, signature et altération du manifeste. Builds release Windows et Android réussis. Intégrité NSIS, signature APK v2 (certificat inchangé), versionCode 1007, ARM64/x86_64 et alignement vérifiés. Pas de validation de bout en bout d’une installation depuis l’interface, ni de test sur téléphone réel. Windows reste sans signature Authenticode. Voir app-updates.md pour le protocole et les limites : application ouverte pendant le téléchargement, pas de reprise par octets ni de téléchargement automatique Wi-Fi.

## Windows et Android 0.1.6 — 2026-11-09

Révision application : `4fb262f05fa16d75e1d60844f0c0d72506f33386`. Moteur HTTP MDM expérimental désactivé.

| Fichier | Octets | SHA-256 |
|---|---:|---|
| MiarinaMedia-0.1.6-x64-setup.exe | 73556226 | 3acfbbea71b4a268d45c4a62b4b36be53ac22dec4fc91ae1e78c42916c0192d8 |
| MiarinaMedia-0.1.6.apk | 132841589 | ac237f14819fd57c977b5aa1ff819b3c8bcb3edae310d8adab3e95269bb7a7f0 |
| MiarinaMedia-0.1.6-source.tar.gz | 33819407 | 3a4b22047f0dfed8e0b1c8c99701d9eded5a63af7dda242a449883ad90d0910d |

Windows : compilation release et paquet NSIS réussis ; intégrité du paquet vérifiée avec 7-Zip. L’extension Chrome/Edge, sa passerelle native, les outils multimédias et les notices sont présents. Installateur non signé ; installation et interface de ce paquet non rejouées.

Android : APK universel signé, versionCode 1006, Android 7+, ARM64 et x86_64. Signature v2 et alignement vérifiés. Certificat SHA-256 : `11de871564b14382fd46a210ea06327e6d260101125ad2b545159e8b1c6479e1`. Aucun appareil connecté lors de cette publication : essais téléphone, cycle de vie en arrière-plan et lecture native restent à effectuer. Avertissements de compilation non bloquants (imports inutilisés et API Gradle dépréciées).

L’audit automatisé et le transfert torrent local sont décrits dans `archive/prebuild-audit-2026-11-09.md`. La connexion de l’extension dans Chrome/Edge reste à valider manuellement ; distribution en mode développeur, sans publication en magasin. Les fonctions torrent sont Windows uniquement.

L’archive source inclut la révision application et le sous-module Mister Download Manager épinglé ; elle ne constitue pas un ensemble complet des sources natives Android tierces (voir `android-extractor-validation.md`).

## Android 0.1.4 — instruction de publication du 2026-10-28

APK : `MiarinaMedia-0.1.4.apk`, 132 808 453 octets (126,7 Mio), code 1004.
SHA-256 : `9468d53eae471013bcc91154559450050061003612f2febfacc4e1863a64183d`.
Même certificat de publication, arm64-v8a et x86_64, Android 7+.
Parcours YouTube testé sur émulateur sur un build de développement précédent.
Conversion MP3 complète et téléphone physique non validés. Inventaire des sources
natives incomplet : voir `android-extractor-validation.md`. Publication explicitement
demandée par le propriétaire après information de ces limites.

## Windows 0.1.4 — 2026-10-28

Installateur : `MiarinaMedia-0.1.4-x64-setup.exe`, 72 483 476 octets (69,13 Mio).
SHA-256 : `a86968b36c9ce9cf272a563bdc8a11c4df0340aca343847f385cb4ab7aed75d9`.

Binaire Windows compilé en release puis paquet NSIS terminé. Interface de fin
vérifiée dans un aperçu sans installation : textes clairs, accents corrects,
icône officielle dans la barre de titre. Le paquet contient aussi le logo
discret pour les miniatures absentes et les corrections de fiabilité décrites
dans `archive/desktop-audit-2026-10-28.md` (170 tests Rust et 65 tests frontend).
L'installation complète de ce paquet n'a pas été rejouée.

Le second passage du bundler signale que le marqueur de type de paquet a déjà
été remplacé dans le binaire ; aucune mise à jour automatique n'est configurée.
Windows reste non signé. Voir la mise à jour Android 0.1.4 ci-dessus pour la
décision de publication et les limites restantes des sources natives.

## Version 0.1.3 — 2026-10-18

| Plateforme | Fichier | Taille | SHA-256 |
|---|---|---|---|
| Windows 10/11 x64 | `MiarinaMedia-0.1.3-x64-setup.exe` | 69,1 Mo (72 478 784 octets) | `d9b545b13735630700427e507fe20fd7e2a465652296a8276788772ff56e564c` |
| Android 7.0+ | `MiarinaMedia-0.1.3.apk` | 35 Mo (36 928 485 octets) | `1bcfd16e46c24a7c1b7aecb8be2c80d895d124d2b2d4e97f746a8326c2e21008` |

APK signé avec la clé de publication (certificat `11de8715…c6479e1`, vérifié avec `apksigner`), versionCode 1003 ; aucune permission ajoutée. Nouveautés : navigateur intégré Android (M1/M3) ; navigateur Windows dans la fenêtre principale, même présentation qu'Android ; favoris ; recherche depuis le champ de l'accueil ; présélection ≤ 1080p ; fond flou dans le lecteur. Vérifié : Windows sur une variante de test isolée (identifiant `org.miarina.media.test`, données supprimées ensuite) — navigateur, favoris, recherche depuis l'accueil, retour arrière, bouton flottant, lecteur vidéo/MP3 ; APK de publication sur l'émulateur Android 15 (recherche depuis l'accueil, étoile). Pas d'appareil physique.

## Version 0.1.2 — 2026-10-18

| Plateforme | Fichier | Taille | SHA-256 |
|---|---|---|---|
| Windows 10/11 x64 | `MiarinaMedia-0.1.2-x64-setup.exe` | 69,1 Mo (72 472 445 octets) | `2ae0daae2bf5433fe8108956f5bd695c19c0809e2736dff6b4ada33459d26098` |
| Android 7.0+ | `MiarinaMedia-0.1.2.apk` | 35 Mo (36 751 269 octets) | `2480eb7f8057bfcfc393ae78eb7dae4b6b27c55fed5e9e36c2c125278ae11dd1` |

APK signé avec la clé de publication (certificat `11de8715…c6479e1`), versionCode 1002. APK de publication vérifié sur l'émulateur Android 15 (partage d'un lien, téléchargement avec notification, galerie, miniature, lecture). Permissions : INTERNET, FOREGROUND_SERVICE, FOREGROUND_SERVICE_DATA_SYNC, POST_NOTIFICATIONS, plus ACCESS_NETWORK_STATE et WAKE_LOCK ajoutées par Media3. Nouveautés : correction des titres accentués et mise à jour vérifiée de yt-dlp (Windows) ; lecteur Media3, miniatures/durées, Films/Musique (Android 11+), notifications et téléchargements en arrière-plan, partage entrant/sortant, icône et écran de démarrage (Android).

## Version 0.1.1 — 2026-10-17

| Plateforme | Fichier | Taille | SHA-256 |
|---|---|---|---|
| Windows 10/11 x64 | `MiarinaMedia-0.1.1-x64-setup.exe` | 68,8 Mo (72 109 015 octets) | `1836fac49c4e4d7dd0ccafdf64b34867d0e2f2c26a0ba12aba9ece0e90763dc0` |
| Android 7.0+ | `MiarinaMedia-0.1.1.apk` | 31,4 Mo (32 885 379 octets) | `0054ec0802d4d88cf6e0de8a3771174682c3194483adb876b7a8c3fe689fa8ce` |

APK signé avec la clé de publication (certificat `11de8715…c6479e1`, vérifié avec `apksigner`), versionCode 1001 : s'installe par-dessus la 0.1.0. Nouveautés : outils inclus dans l'installeur Windows (yt-dlp, FFmpeg, QuickJS-NG), MP3 320/256/192/128 kbps et FLAC, miniatures source pendant l'analyse et le téléchargement, retour plus clair sur le champ de lien (Windows et Android).

## Version 0.1.0 — 2026-10-14

| Plateforme | Fichier (dossier `builds/`, non versionné) | Taille | Contenu |
|---|---|---|---|
| Windows 10/11 x64 | `MiarinaMedia-0.1.0-x64-setup.exe` | 8,2 Mo | Installateur NSIS, exécutable **non signé** (Windows SmartScreen affichera un avertissement) |
| Android 7.0+ (arm64 téléphones, x86_64 émulateurs) | `MiarinaMedia-0.1.0.apk` | 31,3 Mo | Rust en release (≈ 14 Mo par architecture), signé avec la **clé de publication** (voir ci-dessous) |

Depuis le 2026-10-17 (décision 0002), yt-dlp et FFmpeg sont **inclus dans l'installeur Windows** : 68,8 Mo au lieu de 8,2 Mo (avec QuickJS-NG pour YouTube), plus aucun téléchargement d'outils au premier usage. Le build les prépare automatiquement (téléchargement vérifié par SHA-256, ~88 Mo la première fois).

## Installer

- **Windows** : lancer l'installateur ; si SmartScreen bloque, « Informations complémentaires » → « Exécuter quand même ».
- **Android (téléphone)** : copier l'APK sur le téléphone et l'ouvrir (autoriser « Installer des applications inconnues » pour le gestionnaire de fichiers), ou `adb install MiarinaMedia-0.1.0.apk`.
- Un APK signé avec une autre clé (build debug) doit d'abord être désinstallé.

## Ce qui fonctionne / limites connues

| | Windows | Android |
|---|---|---|
| Analyse de lien, formats, téléchargement HTTP direct | ✅ | ✅ (vérifié sur émulateur) |
| Pages web via yt-dlp (YouTube, etc.), conversion audio | ✅ | ❌ (extracteur Android à évaluer) |
| File, pause/reprise, historique, reprise après redémarrage | ✅ | ✅ (non vérifié en arrière-plan) |
| Bibliothèque, miniatures, métadonnées | ✅ | ✅ via les API Android (vérifié sur émulateur ; version suivante) |
| Lecture | ✅ | ✅ lecteur natif Media3 (vérifié sur émulateur ; version suivante) |
| Navigateur intégré | ✅ (un onglet) | ❌ — à venir |
| Fichiers visibles dans la galerie / Téléchargements | — | ✅ Android 11+ : vidéo dans `Movies/Miarina`, audio dans `Music/Miarina` (vérifié sur émulateur ; version suivante). Android 7–10 : stockage de l'app |
| Partage de lien depuis une autre app | — | ✅ « Partager → Miarina Media » (vérifié sur émulateur ; version suivante) |
| Partager / ouvrir un fichier avec une autre app | — | ✅ (vérifié sur émulateur ; version suivante) |
| Notifications, téléchargement en arrière-plan | — | ✅ service au premier plan + notification de progression (Pause, Cancel, Pause all) et « Download complete · tap to play » (vérifié sur émulateur ; version suivante) |

## Reproduire

- Windows : `pnpm tauri build` (dans `apps/client`).
- Android (mode développeur Windows activé) : `pnpm tauri android build --apk --target aarch64 --target x86_64` produit directement `app-universal-release.apk`, signé et aligné.

## Clé de signature Android

- Clé de publication créée le 2026-10-14 : `%USERPROFILE%\.miarina\miarina-release.jks` (RSA 4096, valable 30 ans, alias `miarina-media`), mot de passe dans `miarina-release.pass` à côté. Empreinte SHA-256 du certificat : `11de871564b14382fd46a210ea06327e6d260101125ad2b545159e8b1c6479e1`.
- Gradle la lit via `src-tauri/gen/android/keystore.properties` (ignoré par Git). Sans ce fichier, l'APK release n'est pas signé.
- **À sauvegarder hors de ce PC** (clé et mot de passe, séparément) : sans elle, aucune mise à jour ne pourra s'installer par-dessus les versions publiées.
- La clé de test du tout premier APK (`miarina-test.jks`) n'est plus utilisée.
- La signature du code Windows (certificat Authenticode) reste à décider avant une version stable.

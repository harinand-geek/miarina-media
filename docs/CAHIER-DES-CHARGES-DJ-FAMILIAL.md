# Cahier des charges — Module DJ familial de Miarina Media

**Référence :** CDC-MIARINA-DJ-001  
**Version :** 1.0  
**Date :** 29 novembre 2026  
**Statut :** développement autorisé par le propriétaire ; première tranche Windows en cours.  
**Destination :** rubrique Écouter de l’application Flutter, Windows et Android.  
**Autorisation actuelle :** le propriétaire a demandé de commencer le développement après rédaction, avec une ergonomie inspirée de VirtualDJ et le branding Miarina Media. L’autorisation ne vaut pas déclaration de livraison de toutes les exigences. Voir [l’état de réalisation](lots/DJ-familial-implementation.md).

## Sommaire

1. Objectif et vocabulaire
2. Périmètre et priorités
3. Socle existant
4. Parcours utilisateur
5. Interface et accessibilité
6. Exigences fonctionnelles
7. Analyse des morceaux
8. Suggestions musicales
9. Mixage automatique
10. Architecture technique
11. Modèle de données
12. Contrats et événements
13. Plateformes et cycle de vie
14. Performances et confidentialité
15. Erreurs et comportements de secours
16. Stratégie de validation et recette
17. Lots et livrables
18. Risques et décisions à valider
19. Références du dépôt

## 1. Objectif et vocabulaire

Permettre à une personne sans expérience de DJ d’animer une fête familiale avec les musiques présentes sur son appareil. Le module doit proposer deux platines indépendantes, le chargement par glisser-déposer, une file de soirée et un mode automatique capable de sélectionner et d’enchaîner des morceaux compatibles avec le tempo en cours.

VirtualDJ est une référence de fonctionnement : deux platines, un mélangeur et une bibliothèque. Le module conserve l’identité visuelle de Miarina et utilise ses propres composants et ressources.

| Terme | Sens dans ce module |
|---|---|
| Platine A ou B | Lecteur indépendant contenant un morceau, sa position, son volume et son tempo |
| Canal | Chemin audio d’une platine ; chaque canal peut être stéréo |
| Crossfader | Commande qui fait varier la contribution de A et B au mélange final |
| BPM | Nombre estimé de battements par minute |
| Grille rythmique | Positions temporelles estimées des battements ; le BPM seul ne suffit pas à les aligner |
| Repère ou cue | Position de départ mémorisée dans un morceau ; distincte d’une préécoute casque |
| Fondu | Diminution du niveau d’un morceau pendant que le suivant augmente |
| Synchronisation | Ajustement du tempo et de la position pour rapprocher les battements des deux morceaux |
| Session | État d’une soirée : file, historique, exclusions, réglages et état des platines |

Le succès du module se mesure à la continuité de la musique, à la simplicité de préparation de la soirée et à la possibilité de reprendre la main sans conflit avec les automatismes.

## 2. Périmètre et priorités

### 2.1 Besoins exprimés

- Accès depuis Écouter.
- Deux pistes et deux platines avec commandes indépendantes.
- Chargement de morceaux par glisser-déposer.
- Mixage automatique pour une fête familiale.
- Analyse automatique de la musique présente sur l’appareil.
- Suggestions du prochain morceau selon le tempo.
- Validation de l’architecture avant développement.

### 2.2 Périmètre fonctionnel proposé pour la première version complète

La première version complète comprend les platines manuelles, la file de soirée, l’analyse locale, les recommandations et l’Auto DJ. Une démonstration de deux platines seules ne constitue pas la livraison du besoin complet.

| Priorité | Contenu |
|---|---|
| Obligatoire | Deux platines, crossfader, volumes, file réordonnable, glisser-déposer interne, lecture locale |
| Obligatoire | BPM avec confiance, forme d’onde, suggestions expliquées, cache des analyses |
| Obligatoire | Auto DJ avec préchargement, fondu de secours, reprise manuelle et exclusion des titres indisponibles |
| Obligatoire | Sauvegarde de session, gestion des interruptions et absence de conflit avec le lecteur normal |
| Sous condition technique | Synchronisation des battements et ajustement du tempo sans changement de hauteur audible |
| Évolution | Tonalité musicale et compatibilité harmonique, effets, boucles avancées, contrôleurs MIDI |

La synchronisation est un objectif de l’architecture. Si le prototype ne démontre pas sa qualité, sa livraison doit être différée explicitement après validation produit ; elle ne doit pas être simulée par une simple animation.

### 2.3 Hors périmètre initial

- Scratch réaliste, séparation voix/instruments et mixage de plusieurs pistes d’un même morceau.
- Enregistrement ou export audio du mix.
- Routage casque séparé et interfaces audio multicanaux.
- Streaming, téléchargements automatiques ou mixage de médias protégés.
- Collaboration entre appareils et contrôle à distance par les invités.
- Détection automatique garantie des paroles explicites ou du caractère « familial » d’un titre.

Les exclusions manuelles et une sélection de morceaux autorisés permettent de préparer une soirée adaptée. Le mot « familial » désigne l’usage, pas une certification du contenu.

### 2.4 Ordre des plateformes

**Proposition à valider : Windows d’abord, Android ensuite.** L’architecture prévoit les deux plateformes dès le départ. Aucun engagement de parité immédiate ni de date de livraison n’est pris avant les prototypes et la validation du périmètre.

## 3. Socle existant

État constaté dans le code consulté le 29 novembre 2026 :

| Élément | Constat | Conséquence |
|---|---|---|
| Application active | Flutter, Riverpod, go_router | Ajouter une fonctionnalité dans le client existant |
| Écouter | `ListenHomeScreen` et accueil mobile | Prévoir les entrées desktop et mobile |
| Lecture Windows | `CrossfadeEngine(MpvEngine(), MpvEngine())` | Deux lecteurs existent déjà pour les fondus ordinaires |
| Fondu Windows | Rampe de volume pilotée par minuterie Dart | Base de fondu, sans preuve de synchronisation rythmique précise |
| Lecture Android | Adaptateur `Media3Engine` | Double platine et mixage à valider séparément |
| Bibliothèque | Import, indexation, métadonnées et accès aux médias de l’appareil | Réutiliser les identifiants et les sources existantes |
| Échanges natifs | flutter_rust_bridge et canaux plateforme | Réutiliser les mécanismes d’intégration |
| Persistance | Crate `storage`, SQLite et migrations | Ajouter des données DJ sans modifier les fichiers musicaux |

Les documents historiques relatifs à Tauri ou libVLC ne constituent pas le choix moteur de ce module. Le code Flutter actuel est la référence pour l’intégration.

## 4. Parcours utilisateur

### 4.1 Préparer une soirée

1. Ouvrir Écouter puis DJ familial.
2. Créer une session nommée ou reprendre une session sauvegardée.
3. Choisir des morceaux, playlists ou dossiers déjà autorisés.
4. Voir la progression de l’analyse, sans attendre la fin pour écouter.
5. Définir la file, les exclusions et la liberté laissée aux suggestions.
6. Charger un premier morceau puis démarrer en mode manuel ou automatique.

### 4.2 Mixer manuellement

1. Glisser un morceau vers la platine A, puis un autre vers B.
2. Lire A et préparer B avec un repère de départ.
3. Consulter le BPM et les suggestions ; activer la synchronisation si disponible.
4. Démarrer B et déplacer le crossfader.
5. Recharger la platine devenue libre.

Le chargement d’un nouveau morceau sur une platine audible doit être protégé contre une interruption accidentelle. L’interface propose de le mettre en attente ou de confirmer le remplacement ; aucun remplacement silencieux n’est permis.

### 4.3 Utiliser Auto DJ

1. Activer Auto DJ et choisir « respecter ma file » ou « compléter avec les suggestions ».
2. Afficher le prochain morceau retenu et la raison du choix.
3. Précharger la platine libre avant la transition.
4. Enchaîner puis marquer le titre comme joué.
5. Permettre à tout moment de choisir un autre prochain titre, de suspendre l’automatisme ou de reprendre le crossfader.

### 4.4 Quitter et reprendre

Quitter l’écran n’arrête pas implicitement la soirée : un état compact permet d’y revenir. « Terminer la session » arrête les platines, sauvegarde la session et libère la priorité audio. Après redémarrage de l’application, une session se restaure en pause, sans lecture sonore inattendue.

## 5. Interface et accessibilité

### 5.1 Organisation desktop

```text
┌─────────────────────────────────────────────────────────┐
│ DJ familial · Session   Manuel / Auto DJ   Volume général│
├────────────────────────────┬────────────────────────────┤
│ PLATINE A                  │ PLATINE B                  │
│ Titre · Artiste · BPM       │ Titre · Artiste · BPM       │
│ Forme d’onde · Position     │ Forme d’onde · Position     │
│ Lecture · Pause · Repère    │ Lecture · Pause · Repère    │
│ Volume · Tempo · Sync       │ Volume · Tempo · Sync       │
├────────────────────────────┴────────────────────────────┤
│                  A ◀── Crossfader ──▶ B                 │
├────────────────────────────┬────────────────────────────┤
│ Bibliothèque · Recherche   │ File de la soirée          │
│ BPM · Analyse · Filtres    │ Suggestions · Historique   │
└────────────────────────────┴────────────────────────────┘
```

### 5.2 Règles de présentation

- Réutiliser couleurs, typographies, composants et traductions de Miarina.
- Identifier les platines par leur lettre, pas seulement par leur couleur.
- Afficher titre, artiste, temps écoulé/restant, BPM original et tempo appliqué.
- Distinguer les états « chargé », « audible », « en préparation » et « en erreur ».
- Rendre visibles l’état Auto DJ, le type de transition et l’absence éventuelle de synchronisation.
- Afficher la confiance de l’analyse sous une forme compréhensible : fiable, incertaine, indisponible.
- Offrir une alternative au glisser-déposer : Charger sur A, Charger sur B, Ajouter à la file.
- Fournir une navigation clavier, des libellés accessibles, un focus visible et des commandes tactiles adaptées.
- Respecter la réduction des animations ; la forme d’onde ne doit pas empêcher l’usage avec un lecteur d’écran.

Sur mobile, les platines peuvent s’empiler ou se présenter par panneaux. L’accès au crossfader, à la pause générale et au mode automatique reste immédiat. Les raccourcis définitifs sont à aligner avec ceux de l’application afin d’éviter les collisions.

## 6. Exigences fonctionnelles

| ID | Exigence | Comportement attendu |
|---|---|---|
| DJ-01 | Entrée Écouter | Accès clair au module et retour à la bibliothèque |
| DJ-02 | Deux platines | Charger, lire, mettre en pause et déplacer indépendamment A et B |
| DJ-03 | Glisser-déposer | Depuis la bibliothèque et la file vers une platine ; dépôt externe Windows soumis à validation technique |
| DJ-04 | Repère | Définir et rappeler un point de départ, sans le confondre avec une sortie casque |
| DJ-05 | Volumes | Volume par platine, crossfader et volume général distincts |
| DJ-06 | Tempo | Afficher et régler le tempo dans les limites réellement supportées |
| DJ-07 | Synchronisation | Disponible uniquement si analyse et moteur la permettent ; état explicite |
| DJ-08 | File de soirée | Ajouter, retirer, réordonner et verrouiller le prochain morceau |
| DJ-09 | Analyse | Planifier automatiquement les nouveaux fichiers autorisés, avec progression et annulation |
| DJ-10 | Suggestions | Proposer des titres compatibles et expliquer leur classement |
| DJ-11 | Auto DJ | Précharger puis enchaîner avec synchronisation ou fondu de secours |
| DJ-12 | Reprise manuelle | Suspendre les automatismes concernés dès une intervention sur les platines |
| DJ-13 | Historique | Distinguer titre effectivement joué, préchargé, ignoré et en erreur |
| DJ-14 | Exclusions | Écarter des titres ou artistes de la session, indépendamment des favoris |
| DJ-15 | Persistance | Restaurer file, réglages et état utile sans relancer le son automatiquement |
| DJ-16 | Priorité audio | Un seul propriétaire entre le lecteur normal et la session DJ |
| DJ-17 | Pause générale | Suspendre les deux platines et la progression de la transition |
| DJ-18 | Mode hors ligne | Bibliothèque, analyse, suggestions et mixage local sans réseau |

Un retrait de la file ne supprime jamais le fichier sur l’appareil. Retirer le titre déjà chargé comme prochain morceau invalide sa préparation ; retirer le titre audible ne coupe pas sa lecture.

## 7. Analyse des morceaux

### 7.1 Acquisition et traitement

Le service réutilise l’inventaire de la bibliothèque. Il ne parcourt pas librement tout le disque. Sur Windows, le périmètre correspond aux dossiers ajoutés ou autorisés ; sur Android, il dépend des autorisations et des sources effectivement accessibles.

Pipeline proposé :

1. Vérifier la source, l’identité du fichier et l’existence d’un résultat compatible en cache.
2. Décoder progressivement l’audio dans un format de travail adapté à l’analyse.
3. Mesurer les variations d’énergie et détecter les attaques rythmiques.
4. Estimer le BPM, les battements, la stabilité du tempo et la confiance.
5. Déterminer les silences de début/fin et des zones candidates de transition.
6. Produire une forme d’onde à résolution limitée, des mesures de niveau et un indicateur d’énergie.
7. Enregistrer atomiquement le résultat avec la version de l’algorithme.

Le choix du décodeur et des algorithmes fait partie du prototype. Aucune bibliothèque externe n’est considérée comme sélectionnée par ce cahier des charges.

### 7.2 Informations produites

| Information | Usage | Limite |
|---|---|---|
| BPM estimé | Suggestions et ajustement de tempo | Peut être ambigu à la moitié ou au double |
| Confiance du BPM | Décider si la synchronisation est autorisée | Le seuil doit être calibré sur le corpus |
| Positions des battements | Aligner les transitions | Ne garantit pas l’identification des mesures musicales |
| Stabilité du tempo | Éviter une synchronisation rigide sur un titre variable | Une moyenne ne décrit pas toute la chanson |
| Énergie relative | Éviter les écarts brusques d’ambiance | Ne constitue pas une classification de genre |
| Niveau sonore et crêtes | Ajuster le gain et préserver une marge de mixage | L’énergie musicale et le niveau sonore sont distincts |
| Silences et zones candidates | Préparer les entrées et sorties | Ne garantit pas l’absence de voix superposées |
| Forme d’onde | Repérage visuel | Donnée dérivée, pas copie complète du signal audio |

La tonalité et la détection de phrases musicales sont des extensions. La première version ne promet pas des transitions systématiquement calées sur le premier temps d’une mesure.

### 7.3 Planification et cache

- Priorité : prochain titre verrouillé, file de soirée, suggestions proches, reste de la bibliothèque.
- Limiter la concurrence ; réduire ou suspendre les travaux lourds si la lecture est menacée.
- Ne pas charger intégralement les longs fichiers en mémoire.
- Gérer les états : en attente, en cours, terminé, incertain, erreur, annulé, obsolète.
- Invalider un résultat lorsque l’identité du contenu ou la version de l’analyse change.
- Utiliser taille/date et identifiant de source comme détection rapide ; compléter par une empreinte lorsque nécessaire. Un chemin seul ne prouve pas l’identité du contenu.
- Permettre de relancer une analyse et de vider le cache dérivé sans supprimer la bibliothèque.
- Permettre une correction manuelle du BPM ; conserver la valeur mesurée séparément. Une correction du BPM ne rend pas automatiquement fiable la grille des battements.

## 8. Suggestions musicales

### 8.1 Sélection des candidats

Le moteur applique d’abord les contraintes obligatoires : source accessible, contenu audio accepté, périmètre de session, exclusions, morceau déjà chargé et politique de répétition. Il ne propose pas automatiquement un titre indisponible ou explicitement interdit.

Deux politiques de soirée sont proposées :

- **Respecter ma file** : l’ordre manuel prévaut ; les suggestions restent consultatives.
- **Compléter ma file** : les suggestions alimentent la suite quand aucun prochain choix manuel ne s’impose.

Le prochain titre verrouillé par l’utilisateur ne peut pas être remplacé silencieusement par un meilleur score.

### 8.2 Classement

Le score combine la proximité du tempo, la continuité d’énergie, la récence des titres/artistes et les préférences de session. La confiance de l’analyse pondère l’importance des critères audio. Les poids et seuils sont des paramètres internes à calibrer, pas des mesures déjà validées.

La comparaison du tempo examine les rapports simples, notamment moitié et double, sans imposer une modification extrême de la vitesse de lecture. Un titre estimé à 70 BPM ne doit pas être accéléré automatiquement à 140 BPM sur la seule base de cette équivalence.

Exemple d’explication : « 122 BPM, proche des 120 BPM actuels ; énergie similaire ; pas encore joué ». Pour un titre sans analyse : « Tempo inconnu ; proposé depuis votre file ».

### 8.3 Absence de candidat

Élargir progressivement la tolérance de tempo et choisir un fondu simple si cela suffit. Ne jamais lever les exclusions explicites. Si aucun morceau autorisé ne reste, terminer le titre en cours et afficher « Fin de la sélection ». Une répétition n’est possible que si l’utilisateur l’a activée.

## 9. Mixage automatique

### 9.1 États du planificateur

```text
Inactif → Sélection → Préparation → Prêt → Transition → Finalisation
                       │                    │              │
                       └→ Autre candidat    └→ Repli        └→ Sélection

Tout état → Suspendu par intervention manuelle / interruption / pause
```

Chaque transition possède un identifiant et une version de session. Un résultat tardif d’analyse ou de chargement ne doit pas relancer une transition annulée.

### 9.2 Préparation

- Choisir le prochain titre assez tôt pour permettre son ouverture et son analyse prioritaire.
- Vérifier que la platine cible est libre et inaudible.
- Charger, positionner et confirmer l’état prêt avant d’engager le mélange.
- Définir un point de départ, une durée de transition et le type de transition.
- Recalculer le plan si le titre suivant, la position actuelle ou les réglages changent.

### 9.3 Types de transition

| Type | Conditions | Action |
|---|---|---|
| Synchronisée | Battements fiables, tempo stable, capacité moteur validée | Ajustement limité du tempo, alignement, mélange progressif |
| Fondu simple | Tempo incertain, morceau variable ou synchronisation non supportée | Enchaînement progressif sans promesse d’alignement |
| Enchaînement court | Titre très court, préparation tardive ou marge insuffisante | Transition raccourcie ou démarrage suivant à la fin |

Paramètres initiaux proposés pour les essais : fondu de 8 secondes, réglable de 2 à 20 secondes ; ajustement automatique du tempo limité à ±6 %. Ces valeurs restent à valider à l’écoute. La transition est bornée par les durées réellement disponibles ; aucun calcul ne doit produire une position négative ou dépasser la fin d’un fichier.

Pour un fondu à puissance constante, une courbe candidate est `gainA = cos(πx/2)` et `gainB = sin(πx/2)`, avec `x` entre 0 et 1. Cette courbe seule ne protège pas de la saturation : le moteur doit prévoir une marge de niveau et une protection de la sortie mixée, validées sur deux sources simultanées.

### 9.4 Intervention et finalisation

Un déplacement manuel du crossfader, un changement de position ou un remplacement de morceau suspend l’automatisme concerné. La reprise Auto DJ est explicite. Un simple changement de volume général ne désactive pas le mode automatique.

Après transition, la platine entrante devient principale ; l’ancienne est arrêtée puis libérée. L’historique est enregistré une seule fois selon la politique de lecture effective. Le préchargement silencieux ne compte jamais comme une écoute.

## 10. Architecture technique

### 10.1 Vue générale

```mermaid
flowchart TD
    UI[Interface DJ Flutter] --> SESSION[DjSessionController]
    SESSION --> PLAN[AutoMixPlanner]
    SESSION --> ENGINE[DjAudioEngine]
    SESSION --> OWNER[Gestionnaire de priorité audio]
    PLAN --> REC[DjRecommendationService]
    PLAN --> ENGINE
    ENGINE --> MIX[Platines A et B puis mélange et sortie]
    LIB[Bibliothèque existante] --> ANALYSIS[TrackAnalysisService Rust]
    ANALYSIS --> STORE[SQLite et cache dérivé]
    STORE --> REC
    LIB --> REC
    SESSION --> REPO[DjRepository]
    REPO --> STORE
```

### 10.2 Responsabilités

| Composant | Responsabilité | Ne doit pas faire |
|---|---|---|
| Interface Flutter | Afficher l’état et transmettre les actions | Cadencer les battements ou décoder l’audio |
| `DjSessionController` | Coordonner la session via Riverpod | Mélanger directement les échantillons audio |
| `AutoMixPlanner` | Planifier les transitions et leurs annulations | Faire dépendre la précision sonore du rendu UI |
| `DjAudioEngine` | Exposer les platines, la lecture et les capacités natives | Prétendre supporter une fonction absente |
| `TrackAnalysisService` | Analyser hors du fil UI, gérer progression et annulation | Modifier les fichiers originaux |
| `DjRecommendationService` | Filtrer, classer et expliquer les candidats | Ignorer les choix manuels |
| `DjRepository` | Persister analyses et sessions | Stocker des objets de lecteur ou handles natifs |
| Gestionnaire de priorité audio | Arbitrer lecteur normal, DJ et commandes système | Laisser deux sessions concurrentes posséder la sortie |

### 10.3 Organisation proposée

```text
apps/flutter_client/lib/features/dj/
  presentation/        # écran, platines, mélangeur, bibliothèque et file
  application/         # session, planificateur, providers
  domain/              # états, politiques, score, plan de transition
  data/                # adaptateurs bibliothèque et persistance

apps/flutter_client/lib/engine/dj/
  dj_audio_engine.dart
  ...adaptateurs de plateforme à sélectionner après prototype

apps/flutter_client/rust/src/api/dj.rs
crates/dj-analysis/    # proposition : analyse réutilisable hors Flutter
crates/storage/       # migrations et stockage des données DJ
```

Ces chemins sont une proposition d’organisation, pas des fichiers annoncés comme existants. Les interfaces générées par flutter_rust_bridge seront régénérées avec l’outillage du projet, sans modifications manuelles des fichiers générés.

### 10.4 Choix du moteur

Deux pistes doivent être comparées après autorisation :

1. Adapter les moteurs existants pour les deux platines, le fondu et les premières commandes.
2. Utiliser un moteur natif dédié avec horloge commune et mélange central si la précision ou la protection de sortie ne peut pas être obtenue autrement.

La preuve doit porter sur la synchronisation réelle, les recherches temporelles, la dérive, la conservation de hauteur lors du changement de tempo et le comportement de deux sources simultanées. Deux lecteurs indépendants ne constituent pas à eux seuls une preuve de précision.

Pour une synchronisation précise, la programmation audio et les rampes critiques vivent dans le moteur natif. Les minuteries Flutter servent à l’affichage et à la coordination non critique. Si un traitement temps réel est retenu, son callback ne réalise ni lecture disque bloquante, ni accès SQLite, ni allocation non bornée.

### 10.5 Isolation du lecteur existant

Entrer dans le module sans démarrer de lecture ne coupe pas automatiquement le lecteur normal. Démarrer une session DJ suspend le lecteur normal et désactive son enchaînement automatique. Sa file et sa position sont conservées. La sortie du mode DJ rend la priorité au lecteur normal sans reprise sonore implicite.

Les commandes système doivent être routées vers le propriétaire audio actif. Pendant une session DJ, lecture/pause concerne la session entière ; suivant demande une transition contrôlée. Les alarmes, la minuterie de sommeil et les changements de route audio doivent passer par une politique d’arbitrage explicite, à tester avec les fonctionnalités existantes.

## 11. Modèle de données

### 11.1 Entités proposées

| Entité | Champs principaux |
|---|---|
| `DjTrackAnalysis` | Identifiant média, empreinte source, version d’analyse, statut, BPM, confiance, stabilité, énergie, niveau, crêtes, silences, date, code d’erreur |
| `DjAnalysisAssets` | Références de cache pour forme d’onde et battements, format/version, taille |
| `DjTrackOverride` | BPM corrigé, repère, date de modification ; indépendant du résultat mesuré |
| `DjSession` | Identifiant, nom, dates, mode, politique de file, réglages, état sauvegardé |
| `DjSessionItem` | Identifiant d’occurrence, session, média, ordre, statut, verrouillage du prochain titre |
| `DjPlayEvent` | Session, occurrence, platine, début/fin, durée audible estimée, résultat et motif d’ignorance |
| `DjSessionExclusion` | Session, titre ou artiste exclu |

Un identifiant d’occurrence permet de placer volontairement deux fois le même média dans une file sans confondre leurs états. Les unités sont explicites : positions et durées en millisecondes à la frontière applicative, ratio de tempo distinct du BPM, confiance bornée entre 0 et 1.

### 11.2 Persistance et cohérence

- Ajouter des migrations versionnées à la base existante, avec la stratégie de sauvegarde du projet.
- Indexer les recherches par média/version d’analyse et par session/ordre.
- Conserver les résultats d’analyse séparés des préférences et corrections utilisateur.
- Stocker les grandes données dérivées dans un cache borné ; SQLite en référence les fichiers.
- Écrire les fichiers de cache de façon atomique avant de publier leur référence.
- Invalider proprement les références aux médias retirés sans détruire l’historique de soirée.
- Sauvegarder lors des changements significatifs, avec regroupement des positions fréquentes ; pas d’écriture à chaque image.
- Après interruption brutale, restaurer le dernier état cohérent, jamais une transition sonore en cours.

## 12. Contrats et événements

Contrats conceptuels, à traduire en API typées après validation :

| Commande | Données attendues | Résultat |
|---|---|---|
| Charger une platine | Session, platine, média, version de commande | État prêt ou erreur de chargement |
| Lire / pause / repère | Session, platine, position éventuelle | État confirmé par le moteur |
| Régler le mélange | Volumes, crossfader, volume général | Valeurs appliquées et bornées |
| Régler le tempo | Platine, ratio, conservation de hauteur demandée | Capacité acceptée ou refus explicite |
| Planifier une transition | Sources, positions, durée, courbe, instant audio cible | Plan accepté ou erreur de capacité |
| Annuler une transition | Identifiant et version du plan | Annulation idempotente |
| Analyser | Identifiants médias, priorité | Identifiants des tâches et progression |
| Recommander | Session, morceau actuel, filtres, limite | Candidats avec score et raisons |
| Sauvegarder une session | Révision attendue, état persistant | Nouvelle révision ou conflit |

Événements minimaux : `deckStateChanged`, `transitionStateChanged`, `analysisProgress`, `analysisCompleted`, `recommendationsUpdated`, `audioRouteChanged`, `sessionSaved`, `djError`.

Les événements portent un identifiant de session et une révision ou génération permettant d’ignorer les réponses obsolètes. Les erreurs sont structurées avec code, contexte et action possible. Les commandes de chargement/annulation doivent rester sûres lorsqu’elles sont répétées.

## 13. Plateformes et cycle de vie

### 13.1 Windows

- Valider simultanément deux sources sur la sortie par défaut et sur une sortie sélectionnée.
- Gérer les chemins Unicode, les espaces et les fichiers déplacés.
- Vérifier les modes de sortie exclusifs : les désactiver pour la session si incompatibles avec le moteur retenu, avec indication visible.
- Le dépôt de fichiers depuis l’Explorateur, s’il est retenu, passe par les validations d’import existantes.
- Éviter de multiplier les lecteurs natifs au-delà des besoins ; libérer les ressources à la fin de session.

### 13.2 Android

- Respecter les autorisations de médias, les URI et l’accès réel fournis par la plateforme ; ne pas supposer qu’un chemin classique est toujours disponible.
- Vérifier la lecture simultanée, le service audio et les commandes de notification/écran verrouillé.
- Tester appels, perte de focus audio, Bluetooth, débranchement du casque et mise en arrière-plan.
- Au débranchement du casque, suspendre la session pour éviter un démarrage inattendu sur haut-parleur.
- Reprendre seulement selon la politique de focus validée ; ne pas relancer une transition devenue obsolète.
- Réduire l’analyse en cas de contrainte thermique ou énergétique ; l’utilisateur peut la suspendre.

La fermeture de l’écran DJ ne doit pas détruire un moteur nécessaire à une session en cours. La destruction de l’application libère les ressources ; la restauration suivante reste en pause.

## 14. Performances et confidentialité

### 14.1 Objectifs de recette proposés

Les seuils ci-dessous sont des objectifs à valider sur des appareils de référence documentés, pas des performances déjà mesurées.

| Domaine | Objectif proposé | Mesure |
|---|---|---|
| Interaction | Retour visuel d’une commande en moins de 100 ms au 95e percentile | Mesure UI sur appareil de référence |
| Suggestions en cache | Première liste en moins de 500 ms au 95e percentile sur 10 000 titres | Sans inclure une nouvelle analyse audio |
| Préparation | Anticipation suffisante pour ne pas ouvrir le fichier au dernier instant | Traces du chargement et des transitions |
| Stabilité | Session de 4 heures sans crash, interruption causée par le module ni croissance mémoire continue | Lecture, transitions et analyse concurrente |
| Synchronisation | Écart entre battements inférieur ou égal à 30 ms sur les passages synthétiques à tempo fixe retenus | Capture audio et comparaison des attaques |
| Niveau | Absence de saturation numérique causée par la somme des deux sources sur le corpus de recette | Mesure de la sortie et écoute |
| Réactivité | Recherche et défilement utilisables pendant l’analyse | Profilage Flutter et essai utilisateur |

Les budgets CPU, RAM, batterie et cache seront chiffrés à l’issue du prototype. Le débit d’analyse doit être mesuré selon durée, format et appareil ; aucune estimation de temps universelle n’est affichée sans données suffisantes.

### 14.2 Données et dépendances

- Analyse et recommandations locales, sans compte obligatoire ni envoi des fichiers musicaux.
- Aucun réseau requis pour les fonctions du périmètre initial.
- Aucun changement des tags, du nom ou du contenu des originaux.
- Journaux techniques limités : éviter les chemins complets et noms personnels dans les rapports exportés.
- Limiter les tailles d’entrée et les ressources de décodage ; traiter les fichiers invalides comme des erreurs récupérables.
- Inventorier les versions, licences, plateformes supportées et coûts de distribution des nouvelles dépendances avant de retenir le moteur.

## 15. Erreurs et comportements de secours

| Situation | Comportement requis |
|---|---|
| Fichier absent ou permission retirée | Marquer indisponible, prévenir et sélectionner un autre titre autorisé |
| Format non décodable | Ignorer le fichier pour cette session, conserver le reste de la file |
| Analyse incertaine | Afficher l’incertitude ; fondu simple, sans synchronisation imposée |
| Analyse en échec | Lecture ordinaire possible si le décodeur de lecture accepte le fichier |
| Aucun prochain titre | Fin naturelle puis arrêt ; pas de boucle implicite |
| Platine suivante non prête | Continuer le titre courant, raccourcir ou reporter la transition |
| Erreur pendant le mélange | Préserver la platine encore valide si possible ; éviter un saut brutal de gain |
| Saturation potentielle | Réduire le gain ou appliquer la protection de sortie prévue |
| Suppression d’un titre préparé de la file | Annuler sa préparation et recalculer le prochain choix |
| Changement manuel de position | Annuler le plan devenu invalide et suspendre l’automatisme concerné |
| Perte de sortie audio | Suspendre proprement et afficher le besoin de sélectionner/retrouver une sortie |
| Cache plein ou écriture impossible | Continuer la lecture ; signaler l’absence de sauvegarde/cache |
| Arrêt de l’application | Conserver le dernier état persistant cohérent ; restauration en pause |

Le silence initial volontaire d’un fichier et un trou audio provoqué par une défaillance du module doivent être distingués dans les mesures de recette.

## 16. Stratégie de validation et recette

### 16.1 Corpus

Préparer un corpus d’essai autorisé comprenant : MP3, AAC/M4A, FLAC, WAV et OGG selon les décodeurs retenus ; fichiers courts et longs ; chemins Unicode ; niveaux sonores variés ; silences ; voix seule ; musique sans percussion ; tempo fixe et variable ; ambiguïtés moitié/double ; fichiers tronqués et sources disparues.

La liste finale des formats garantis sera celle testée sur chaque plateforme, pas une promesse générale de lecture universelle. Les pistes synthétiques fournissent une vérité de référence pour BPM et battements ; les morceaux réels complètent la validation par écoute.

### 16.2 Niveaux de vérification

- Tests unitaires : filtrage, classement, limites de tempo, ordre manuel, états, annulation et migrations.
- Tests d’intégration : moteur, pont Rust, persistance, changement de priorité audio et défaillances.
- Tests UI : chargement accessible, glisser-déposer, protection de la platine audible et adaptation mobile.
- Recette audio réelle : dérive, transitions, clics, niveaux et comportement sous charge.
- Endurance : quatre heures avec transitions, analyse et changements de file.

Les tests doivent vérifier les comportements observables et les invariants métier. Une animation correcte ou un test de contrôleur seul ne valide pas la qualité audio.

### 16.3 Matrice de recette

| Test | Exigences | Critère d’acceptation |
|---|---|---|
| R-DJ-01 | DJ-01, DJ-16 | Démarrer DJ suspend le lecteur normal ; sa file reste récupérable |
| R-DJ-02 | DJ-02, DJ-05 | A et B jouent indépendamment et les extrémités du crossfader isolent la bonne platine |
| R-DJ-03 | DJ-03 | Dépôt interne et boutons alternatifs chargent le bon morceau ; platine audible protégée |
| R-DJ-04 | DJ-04 | Le repère restitue la position attendue sans déclencher une lecture involontaire |
| R-DJ-05 | DJ-08 | Réordonner, retirer et verrouiller le prochain titre affecte le plan sans couper le titre courant |
| R-DJ-06 | DJ-09 | Analyse en arrière-plan, annulation et reprise ne bloquent pas la lecture |
| R-DJ-07 | DJ-09 | Modification du fichier invalide le cache ; un fichier inchangé ne se réanalyse pas inutilement |
| R-DJ-08 | DJ-10, DJ-14 | Suggestions expliquées ; exclusions strictement respectées ; choix manuel prioritaire |
| R-DJ-09 | DJ-06, DJ-07 | Limites de tempo respectées ; synchronisation conforme au seuil sur corpus fixe ou fonction désactivée |
| R-DJ-10 | DJ-11 | Alternance A/B sur une file prolongée avec préchargement et niveau maîtrisé |
| R-DJ-11 | DJ-11 | Tempo incertain entraîne un fondu de secours affiché clairement |
| R-DJ-12 | DJ-12 | Une intervention manuelle annule le plan actif ; aucun événement tardif ne le réactive |
| R-DJ-13 | DJ-13 | Un titre préchargé n’est pas compté comme joué ; une transition ne crée pas de doublon |
| R-DJ-14 | DJ-15 | Redémarrage : file et réglages restaurés, sortie audio silencieuse |
| R-DJ-15 | DJ-17 | Pause générale suspend les deux sources ; reprise cohérente de la session |
| R-DJ-16 | DJ-18 | Analyse, suggestions et soirée fonctionnent sans connexion |
| R-DJ-17 | DJ-11, DJ-16 | Fichier manquant, route audio perdue et interruption système suivent les replis prévus |
| R-DJ-18 | Transverse | Session d’endurance conforme aux objectifs, logs et mesures conservés |
| R-DJ-19 | Transverse | Lecteur normal, playlists, historique, minuterie et commandes système sans régression |

### 16.4 Conditions de livraison

- Exigences obligatoires couvertes par une preuve de recette sur la plateforme annoncée.
- Capacités non validées masquées ou désactivées avec une explication utile.
- Dépendances retenues documentées et intégrables dans les paquets distribués.
- Migration testée depuis une base existante et sauvegarde de session vérifiée.
- Aucune promesse de synchronisation précise sans résultat audio mesuré.
- Limites connues et différences Windows/Android consignées dans les notes de version.

## 17. Lots et livrables

| Lot | Contenu | Livrables et condition de sortie |
|---|---|---|
| DJ-L00 | Validation produit | Cahier des charges approuvé, plateformes et périmètre décidés ; autorisation de développer |
| DJ-L01 | Faisabilité audio et analyse | Prototype après autorisation, mesures, moteur recommandé, dépendances et décision d’architecture |
| DJ-L02 | Platines manuelles | Écran, file, A/B, repères, volumes, crossfader, priorité audio et tests associés |
| DJ-L03 | Analyse et recommandations | Pipeline local, cache, BPM, forme d’onde, suggestions et explications |
| DJ-L04 | Auto DJ | Planificateur, préchargement, transitions, repli, reprise manuelle et persistance |
| DJ-L05 | Recette Windows | Endurance, performances, migrations, intégration distribution et guide utilisateur |
| DJ-L06 | Adaptation Android | Moteur validé, interface tactile, service audio et recette sur appareil réel |

Cet ordre est proposé pour une livraison Windows d’abord. Si les deux plateformes sont retenues pour la première livraison, leurs prototypes doivent précéder le choix définitif du moteur. Chaque lot doit mettre à jour les limites et la matrice de recette ; la fin du lot manuel ne clôt pas la demande initiale.

Aucun calendrier ni budget de réalisation n’est arrêté dans cette version. L’estimation dépend principalement du choix moteur et du niveau de synchronisation retenu après prototype.

## 18. Risques et décisions à valider

### 18.1 Risques techniques

| Risque | Réponse prévue |
|---|---|
| Dérive entre deux lecteurs indépendants | Mesurer tôt ; préférer une horloge commune si nécessaire |
| Mauvaise estimation du BPM | Confiance, corpus varié, correction manuelle et repli sans synchronisation |
| Artefacts de changement de tempo | Limiter l’amplitude automatique et valider à l’écoute |
| Pics de niveau pendant le mélange | Marge de gain et protection de sortie validées sur le signal final |
| Analyse trop coûteuse | Décodage progressif, cache et priorité à la lecture |
| Contraintes Android | Prototype natif et essais de cycle de vie sur appareil réel |
| Conflit avec le lecteur normal | Gestionnaire de priorité audio et commandes système centralisées |
| Complexité disproportionnée | Lots séparés, capacités explicites et validation avant extension |

### 18.2 Décisions produit ouvertes

| Décision | Proposition | Statut |
|---|---|---|
| Plateforme de première livraison | Windows puis Android | À valider |
| Périmètre des sources | Musiques locales accessibles à la bibliothèque | À valider |
| Synchronisation rythmique | Objectif conditionné à une preuve technique ; fondu toujours disponible | À valider |
| File par défaut | Respecter l’ordre manuel ; complétion automatique activée explicitement | À valider |
| Réglages initiaux | Fondu 8 s, ajustement automatique maximal ±6 % | À valider à l’écoute |
| Dépôt depuis l’Explorateur | Complément au dépôt interne Windows si faisable sans élargir fortement le lot | À valider |
| Préécoute casque et enregistrement | Hors première version | À valider |

Le propriétaire a ensuite autorisé le développement avec le branding Miarina Media. La première tranche implémente le parcours Windows et les fondus ; son état et ses écarts sont consignés dans [le suivi de réalisation](lots/DJ-familial-implementation.md). La qualification du moteur pour la synchronisation rythmique et la livraison Android restent à traiter.

## 19. Références du dépôt

- [Dépendances Flutter](../apps/flutter_client/pubspec.yaml).
- [Accueil Écouter](../apps/flutter_client/lib/features/home/listen_home_screen.dart).
- [Fabrique des moteurs](../apps/flutter_client/lib/engine/engine_factory.dart).
- [Contrat du lecteur actuel](../apps/flutter_client/lib/engine/media_engine.dart).
- [Fondu Windows existant](../apps/flutter_client/lib/engine/crossfade_engine.dart).
- [Adaptateur MPV](../apps/flutter_client/lib/engine/mpv_engine.dart).
- [Adaptateur Media3](../apps/flutter_client/lib/engine/media3_engine.dart).
- [Contrôleur de lecture et file actuelle](../apps/flutter_client/lib/features/playback/playback.dart).
- [Accès aux médias de l’appareil](../apps/flutter_client/lib/features/device_media/device_media.dart).
- [Bibliothèque Rust](../crates/library/src/lib.rs).
- [Persistance SQLite](../crates/storage/src/lib.rs).
- [Migrations](../crates/storage/src/migrations.rs).
- [Cahier des charges général](CAHIER-DES-CHARGES-AMELIORATIONS-MIARINA.md), contexte historique à distinguer du code Flutter actuel.

### Historique du document

| Version | Date | Modification |
|---|---|---|
| 1.0 | 29 novembre 2026 | Première proposition complète ; aucune implémentation autorisée ou déclarée livrée |

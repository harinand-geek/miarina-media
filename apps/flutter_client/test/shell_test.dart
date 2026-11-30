import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:miarina_media/app/app.dart';
import 'package:miarina_media/app/router.dart';
import 'package:miarina_media/design/widgets/pressable.dart';
import 'package:miarina_media/features/alarm/alarm_data.dart';
import 'package:miarina_media/features/alarm/alarm_screen.dart';
import 'package:miarina_media/features/focus/focus_data.dart';
import 'package:miarina_media/features/home/mix_screen.dart';
import 'package:miarina_media/features/home/month_recap.dart';
import 'package:miarina_media/features/import/import_data.dart';
import 'package:miarina_media/features/library/library_data.dart';
import 'package:miarina_media/features/library/phone_library.dart'
    show PhoneTrackRow;
import 'package:miarina_media/features/now_playing/lyrics_view.dart';
import 'package:miarina_media/features/playback/listen_months.dart';
import 'package:miarina_media/features/playback/playback.dart';
import 'package:miarina_media/features/playback/playback_memory.dart';
import 'package:miarina_media/features/playback/settings_store.dart';
import 'package:miarina_media/features/shell/sidebar.dart' show Sidebar;
import 'package:miarina_media/src/rust/api/library.dart';

import 'alarm_test.dart' show FakeAlarm;
import 'support/fakes.dart';

/// Lets transitions finish. pumpAndSettle cannot be used: the progress bar
/// animates for as long as something plays.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  late FakeAlarm alarm;
  late FakeEngine engine;
  late FakeLibraryApi library;
  late FakeSettingsStore settings;

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
    bool desktop = true,
    String start = Routes.tracks,
    FakePlaybackStore? store,
    bool launchedWithMedia = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaEngineProvider.overrideWithValue(engine),
          libraryApiProvider.overrideWithValue(library),
          focusApiProvider.overrideWithValue(FakeFocusApi()),
          desktopShellProvider.overrideWithValue(desktop),
          settingsStoreProvider.overrideWithValue(settings),
          indexerApiProvider.overrideWithValue(FakeIndexerApi()),
          lyricsLoaderProvider.overrideWithValue((_) async => null),
          playbackStoreProvider.overrideWithValue(store ?? FakePlaybackStore()),
          initialRouteProvider.overrideWithValue(start),
          launchedWithMediaProvider.overrideWithValue(launchedWithMedia),
          alarmApiProvider.overrideWithValue(alarm),
        ],
        child: const MiarinaApp(),
      ),
    );
    await settle(tester);
  }

  setUp(() {
    alarm = FakeAlarm();
    engine = FakeEngine();
    settings = FakeSettingsStore()..values['onboardingDone'] = true;
    library = FakeLibraryApi([
      track(1, 'Basse marée', artist: 'Nafy Rakoto'),
      track(2, 'Échos', artist: 'Collectif Rova', favorite: true),
      track(3, 'Seuil', artist: 'Nafy Rakoto', missing: true),
    ]);
  });

  testWidgets('opens on Titres with the Listen sidebar and the library rows', (
    tester,
  ) async {
    await pumpApp(tester);
    for (final label in [
      'Accueil',
      'Albums',
      'Artistes',
      'Titres',
      'Playlists',
      'Favoris',
      'Films & séries',
      'Vidéos perso',
      'Podcasts & cours',
      'Réglages',
      'Obtenir',
      'Écouter',
      if (Platform.isWindows) 'DJ familial',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    // The last entries scroll into a 800 px window.
    await tester.scrollUntilVisible(
      find.text('Livres audio'),
      40,
      scrollable: find
          .descendant(
            of: find.byType(Sidebar),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Livres audio'), findsOneWidget);
    expect(find.text('3 titres'), findsOneWidget);
    expect(find.text('Basse marée'), findsOneWidget);
    expect(find.text('Fichier introuvable · Localiser'), findsOneWidget);
    expect(find.text('Rien en lecture'), findsOneWidget);
  });

  testWidgets('double-click plays the row; the bar shows it', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Échos'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Échos'));
    await settle(tester);
    expect(
      engine.opened.single.uri.toFilePath(windows: true),
      r'C:\Musique\Échos.flac',
    );
    expect(find.text('Collectif Rova'), findsWidgets);
    expect(find.text('Rien en lecture'), findsNothing);
  });

  testWidgets('the heart writes the favorite through the library', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('Ajouter aux favoris').first);
    await settle(tester);
    expect(library.favoriteCalls, [(1, true)]);
  });

  testWidgets('Favoris: the favorite tracks, counted in the sidebar', (
    tester,
  ) async {
    await pumpApp(tester);
    // One favorite in the fixtures, counted next to the entry.
    final entry = find.ancestor(
      of: find.text('Favoris').first,
      matching: find.byType(Row),
    );
    expect(
      find.descendant(of: entry.first, matching: find.text('1')),
      findsOneWidget,
    );
    await tester.tap(find.text('Favoris').first);
    await settle(tester);
    expect(find.text('Échos'), findsOneWidget);
    expect(find.text('Basse marée'), findsNothing);
    expect(find.text('1 titre'), findsOneWidget);

    // The heart taken off: the row stays (it can be put back), the count
    // follows.
    await tester.tap(find.bySemanticsLabel('Retirer des favoris').first);
    await settle(tester);
    expect(library.favoriteCalls.last, (2, false));
    expect(find.text('Échos'), findsOneWidget);
    expect(
      find.descendant(of: entry.first, matching: find.text('0')),
      findsOneWidget,
    );

    // "Tous" leads back to Titres.
    await tester.tap(find.text('Tous'));
    await settle(tester);
    expect(find.text('Basse marée'), findsOneWidget);
  });

  testWidgets('Favoris without favorites says how to add one', (tester) async {
    library = FakeLibraryApi([track(1, 'Basse marée')]);
    await pumpApp(tester, start: Routes.favorites);
    expect(find.text("Aucun favori pour l'instant"), findsOneWidget);
    expect(find.text('Titres'), findsWidgets);
  });

  testWidgets('below 1280 px the sidebar keeps only icons', (tester) async {
    await pumpApp(tester, size: const Size(1100, 760));
    expect(find.text('Albums'), findsNothing);
    expect(find.byTooltip('Albums'), findsOneWidget);
  });

  testWidgets('Android: tabs, 60 dp rows, a tap plays, mini player appears', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(392, 850), desktop: false);
    // Expressive library (decision 0010): title, tabs, toolbar.
    for (final label in [
      'Musique',
      'Cinéma',
      'Focus',
      'Obtenir',
      'Bibliothèque',
      'Titres',
      'Albums',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('Rien en lecture'), findsNothing);
    await tester.tap(find.text('Basse marée'));
    await settle(tester);
    expect(engine.opened.single.uri.pathSegments.last, 'Basse marée.flac');
    expect(
      find.text('Basse marée'),
      findsNWidgets(2),
      reason: 'row and mini player',
    );
    await tester.tap(find.text('Focus'));
    await settle(tester);
    // No podcast, course or audiobook in these fixtures: the empty state.
    expect(find.text('Aucun podcast, cours ou livre audio'), findsOneWidget);
  });

  Future<void> playFirstRow(WidgetTester tester) async {
    await tester.tap(find.text('Basse marée'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Basse marée'));
    await settle(tester);
  }

  testWidgets('the bar opens Now playing; tabs show queue and sound', (
    tester,
  ) async {
    await pumpApp(tester);
    await playFirstRow(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Ouvrir En lecture')));
    await settle(tester);
    expect(find.text('Pas de paroles pour ce titre'), findsOneWidget);
    expect(find.text('FLAC'), findsWidgets);
    await tester.tap(find.text('File'));
    await settle(tester);
    expect(find.text('Échos'), findsOneWidget, reason: 'next in the queue');
    expect(find.text('P1'), findsNothing, reason: 'Smart Queue works');
    await tester.tap(find.text('Son'));
    await settle(tester);
    await tester.tap(find.text('Voix'));
    await settle(tester);
    expect(engine.equalizer, [-2.5, -0.5, 4.0, 5.0, 2.0, -1.0]);
    expect(find.text('Voix'), findsNWidgets(2), reason: 'preset and chip');
  });

  testWidgets('Android: mini player opens the full player; chevron closes', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(392, 850), desktop: false);
    await tester.tap(find.text('Basse marée'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Ouvrir En lecture')));
    await settle(tester);
    expect(find.bySemanticsLabel('Réduire le lecteur'), findsOneWidget);
    // Expressive player: format chip, the other actions behind the dots.
    expect(find.text('FLAC'), findsWidgets);
    await tester.tap(find.bySemanticsLabel("Plus d'options").last);
    await settle(tester);
    for (final label in [
      'Minuteur',
      'Égaliseur',
      'Vitesse de lecture',
      'Reculer de 10 secondes',
      'Afficher le vinyle',
      "Voir l'album",
      'Infos du morceau',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text('Afficher le vinyle'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Afficher les paroles'));
    await settle(tester);
    expect(find.text('Pas de paroles pour ce titre'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Réduire le lecteur'));
    await settle(tester);
    expect(find.bySemanticsLabel('Réduire le lecteur'), findsNothing);
    expect(find.text('Bibliothèque'), findsOneWidget);
  });

  group('albums and artists', () {
    setUp(() {
      library = FakeLibraryApi([
        track(
          1,
          'Vent de sable',
          artist: 'Nafy Rakoto',
          album: 'Saisons de sel',
          trackNo: 3,
        ),
        track(
          2,
          'Lumière basse',
          artist: 'Nafy Rakoto',
          album: 'Saisons de sel',
          trackNo: 1,
        ),
        track(
          3,
          'Marée haute',
          artist: 'Nafy Rakoto',
          album: 'Saisons de sel',
          trackNo: 2,
        ),
        track(
          4,
          'Basse marée',
          artist: 'Nafy Rakoto',
          album: 'Basse marée',
          trackNo: 1,
        ),
        track(5, 'Kabary', artist: 'Toky', album: 'Ny lanitra', trackNo: 1),
      ]);
    });

    testWidgets('album grid, album page in track order, play from it', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(find.text('Albums'));
      await settle(tester);
      expect(find.text('3 albums · 5 titres · 4,8 Mo'), findsOneWidget);
      await tester.tap(find.text('Saisons de sel'));
      await settle(tester);
      expect(find.text('ALBUM'), findsOneWidget);
      bool lit(String label) => tester
          .widget<Pressable>(
            find
                .ancestor(
                  of: find.text(label),
                  matching: find.byType(Pressable),
                )
                .first,
          )
          .selected;
      expect(lit('Albums'), isTrue, reason: 'album page keeps Albums lit');
      expect(lit('Accueil'), isFalse);
      final rows = [
        'Lumière basse',
        'Marée haute',
        'Vent de sable',
      ].map((t) => tester.getTopLeft(find.text(t)).dy).toList();
      expect(rows, orderedEquals([...rows]..sort()), reason: 'disc order');
      await tester.tap(find.text('Lire'));
      await settle(tester);
      expect(engine.opened.first.uri.pathSegments.last, 'Lumière basse.flac');
      await tester.tap(find.text('Nafy Rakoto').first);
      await settle(tester);
      expect(find.text('Titres'), findsWidgets);
      expect(
        find.text('Basse marée'),
        findsWidgets,
        reason: 'their other album',
      );
    });

    testWidgets('artists are circles with their album count', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Artistes'));
      await settle(tester);
      expect(find.textContaining('2 artistes · regroupés'), findsOneWidget);
      expect(find.text('2 albums'), findsOneWidget);
      expect(find.text('1 album'), findsOneWidget);
    });

    testWidgets('Android: chips reach albums; back returns to the grid', (
      tester,
    ) async {
      await pumpApp(tester, size: const Size(392, 850), desktop: false);
      await tester.tap(find.text('Albums').first);
      await settle(tester);
      await tester.tap(find.text('Ny lanitra'));
      await settle(tester);
      expect(find.text('Kabary'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Retour'));
      await settle(tester);
      expect(find.text('3 albums · 5 titres · 4,8 Mo'), findsOneWidget);
    });
  });

  testWidgets('the month recap: time, days, artists, titles, play the top', (
    tester,
  ) async {
    final now = DateTime.now();
    final last = DateTime(now.year, now.month - 1, 3);
    final months = ListenMonths.empty
        .add(now, 600, artist: 'Nafy Rakoto', trackId: 1)
        .add(now, 300, artist: 'Collectif Rova', trackId: 2)
        .add(now, 200, artist: 'Nafy Rakoto', trackId: 3) // missing file
        .add(last, 50, artist: 'Iony');
    final store = FakePlaybackStore()
      ..values[listenMonthsKey] = months.encode();
    await pumpApp(
      tester,
      desktop: false,
      size: const Size(400, 900),
      start: Routes.recap,
      store: store,
    );
    expect(find.text('Votre mois'), findsOneWidget);
    expect(find.text("1 jour d'écoute"), findsOneWidget);
    expect(find.text('Vos artistes'), findsOneWidget);
    expect(find.text('Nafy Rakoto'), findsWidgets);
    expect(find.text('Vos titres'), findsOneWidget);
    expect(find.text('Basse marée'), findsOneWidget);
    expect(find.text('Seuil'), findsNothing, reason: 'missing file');

    await tester.tap(find.text('Lire votre top'));
    await settle(tester);
    expect(
      Uri.decodeFull(engine.opened.first.uri.path),
      contains('Basse marée'),
    );

    // Last month: its own figures.
    final name = DateFormat.yMMMM('fr').format(last);
    await tester.tap(find.text(name[0].toUpperCase() + name.substring(1)));
    await settle(tester);
    expect(find.text('Iony'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MonthRecapScreen),
        matching: find.text('Basse marée'),
      ),
      findsNothing,
      reason: 'the mini player still shows it',
    );
  });

  testWidgets('the alarm rings over the app; « Arrêter » ends it', (
    tester,
  ) async {
    await pumpApp(tester, desktop: false, size: const Size(400, 860));
    alarm.fire();
    await settle(tester);
    expect(find.byType(AlarmRingingScreen), findsOneWidget);
    expect(find.text('Bonjour'), findsOneWidget);
    expect(find.text('Encore 10 min'), findsOneWidget);
    await tester.tap(find.text('Arrêter'));
    await settle(tester);
    expect(find.byType(AlarmRingingScreen), findsNothing);
    expect(alarm.released, 1);
  });

  testWidgets('files without tags give an honest empty album list', (
    tester,
  ) async {
    library = FakeLibraryApi([
      LibraryItem(
        id: 1,
        title: 'Sans tags',
        path: 'C:/m/a.mp3',
        isVideo: false,
        missing: false,
        favorite: false,
        plays: 0,
      ),
    ]);
    await pumpApp(tester);
    await tester.tap(find.text('Albums'));
    await settle(tester);
    expect(find.text("Pas encore d'album"), findsOneWidget);
  });

  group('Listen home', () {
    FakePlaybackStore storeWithHistory() {
      final store = FakePlaybackStore();
      store.values[historyKey] = jsonEncode([
        {
          'id': 2,
          'title': 'Échos',
          'kind': 'audio',
          'at': 1794000000000,
          'position': 94,
          'duration': 245,
        },
        {'id': 1, 'title': 'Basse marée', 'kind': 'audio', 'at': 1793000000000},
        {'id': 2, 'title': 'Échos', 'kind': 'audio', 'at': 1792000000000},
      ]);
      store.values[positionKey(2)] = '94';
      return store;
    }

    testWidgets('resume card, automatic lists, resume at the saved time', (
      tester,
    ) async {
      await pumpApp(
        tester,
        start: Routes.listenHome,
        store: storeWithHistory(),
      );
      expect(find.text('Reprendre · Musique'), findsOneWidget);
      expect(find.text('Reprendre à 1:34'), findsOneWidget);
      expect(find.text('Écoutés souvent'), findsOneWidget);
      expect(find.text('Ajoutés récemment'), findsOneWidget);
      expect(find.text('Vos titres favoris'), findsOneWidget);
      expect(find.text('Rien en lecture'), findsWidgets);
      await tester.tap(find.text('Reprendre à 1:34'));
      await settle(tester);
      expect(engine.starts.single, const Duration(seconds: 94));
    });

    testWidgets('a first launch on an empty library opens W-O1', (
      tester,
    ) async {
      library = FakeLibraryApi([]);
      settings.values.remove('onboardingDone');
      await pumpApp(tester, start: Routes.listenHome);
      expect(find.text('Langue et apparence'), findsWidgets);
      expect(find.text('Passer'), findsOneWidget);
    });

    testWidgets('a first launch that opens a file plays it before W-O1', (
      tester,
    ) async {
      library = FakeLibraryApi([]);
      settings.values.remove('onboardingDone');
      await pumpApp(tester, start: Routes.listenHome, launchedWithMedia: true);
      expect(find.text('Langue et apparence'), findsNothing);
      expect(settings.values['onboardingDone'], isNull, reason: 'next launch');
    });

    testWidgets('an empty library and history gives the welcome state', (
      tester,
    ) async {
      library = FakeLibraryApi([]);
      await pumpApp(tester, start: Routes.listenHome);
      expect(find.text("Votre espace d'écoute est prêt"), findsOneWidget);
      expect(find.text('Obtenir de la musique'), findsOneWidget);
      expect(find.text('Voir les titres'), findsOneWidget);
    });

    testWidgets('Android: Music home with resume and recent albums', (
      tester,
    ) async {
      library = FakeLibraryApi([
        track(1, 'Basse marée', artist: 'Nafy Rakoto', album: 'Basse marée'),
        track(
          2,
          'Échos',
          artist: 'Collectif Rova',
          album: 'Échos',
          favorite: true,
        ),
      ]);
      await pumpApp(
        tester,
        size: const Size(392, 850),
        desktop: false,
        start: Routes.listenHome,
        store: storeWithHistory(),
      );
      // Expressive home (decision 0010): carousel of the last plays, quick
      // tiles, sections further down, shuffle button.
      expect(find.text('Musique'), findsWidgets);
      expect(find.text('Plus joués'), findsOneWidget);
      // « Mix du matin », « Mix du soir »… after the time of day.
      expect(find.textContaining(RegExp(r'^Mix d')), findsOneWidget);
      expect(find.text('Tout mélanger'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await settle(tester);
      expect(find.text('Récemment joués'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, 500));
      await settle(tester);
      // The first card of the carousel resumes where it stopped.
      await tester.tap(find.text('Échos').first);
      await settle(tester);
      expect(engine.starts.single, const Duration(seconds: 94));
    });

    testWidgets('a suggested mix opens its titles first, then plays', (
      tester,
    ) async {
      library = FakeLibraryApi([
        track(1, 'Basse marée', artist: 'Nafy Rakoto'),
        track(2, 'Échos', artist: 'Collectif Rova', favorite: true),
        track(3, 'Seuil', artist: 'Iony'),
      ]);
      await pumpApp(
        tester,
        size: const Size(392, 850),
        desktop: false,
        start: Routes.listenHome,
      );
      await tester.tap(find.textContaining(RegExp(r'^Mix d')).first);
      await settle(tester);
      expect(find.byType(MixScreen), findsOneWidget);
      expect(engine.opened, isEmpty, reason: 'nothing plays yet');
      expect(find.text('Seuil'), findsOneWidget);
      expect(find.text('Lecture'), findsOneWidget);
      // The mix's order follows the time of day: its first row.
      final row = find.byType(PhoneTrackRow).first;
      final title = tester.widget<PhoneTrackRow>(row).item.title;
      await tester.tap(row);
      await settle(tester);
      expect(Uri.decodeFull(engine.opened.single.uri.path), contains(title));
    });
  });
}

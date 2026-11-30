import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miarina_media/design/theme.dart';
import 'package:miarina_media/design/tokens.dart';
import 'package:miarina_media/engine/media_engine.dart';
import 'package:miarina_media/features/dj/dj_analysis.dart';
import 'package:miarina_media/features/dj/dj_controller.dart';
import 'package:miarina_media/features/dj/dj_model.dart';
import 'package:miarina_media/features/dj/dj_screen.dart';
import 'package:miarina_media/features/dj/dj_texts.dart';
import 'package:miarina_media/features/library/library_data.dart';
import 'package:miarina_media/l10n/app_localizations.dart';
import 'package:miarina_media/features/playback/audio_owner.dart';
import 'package:miarina_media/features/playback/playback.dart';
import 'package:miarina_media/features/playback/settings_store.dart';
import 'package:miarina_media/features/playlists/playlists_data.dart';
import 'package:miarina_media/src/rust/api/library.dart' show LibraryItem;

import 'support/fakes.dart';

DjAnalysis bpm(double value) => DjAnalysis(
  bpm: value,
  confidence: .9,
  energy: .2,
  waveform: const [],
  seconds: 60,
);

class DelayedDeck extends FakeEngine {
  Completer<void>? gate;
  @override
  Future<void> open(
    MediaSource media, {
    bool autoplay = true,
    Duration? startAt,
  }) async {
    await gate?.future;
    await super.open(media, autoplay: autoplay, startAt: startAt);
  }
}

Future<void> _font(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

/// The French texts, as the owner reads them.
final fr = lookupL10n(const Locale('fr'));

void main() {
  // The screen is measured with the app's own fonts, not the test glyphs.
  setUpAll(() async {
    await _font('Manrope', 'assets/fonts/Manrope-Variable.ttf');
    await _font('JetBrainsMono', 'assets/fonts/JetBrainsMono-Variable.ttf');
  });

  test(
    'tempo detects fixed pulses, silence is uncertain, waveform is bounded',
    () {
      final envelope = List<double>.generate(
        6000,
        (i) => i % 50 < 3 ? .8 : .02,
      );
      final result = analyseEnvelope(envelope);
      expect(result.bpm, closeTo(120, 1));
      expect(result.confidence, greaterThan(.8));
      expect(result.waveform.length, lessThanOrEqualTo(512));
      expect(analyseEnvelope(List.filled(6000, 0)).bpm, isNull);
      expect(() => analyseEnvelope([]), throwsFormatException);
    },
  );

  test(
    'suggestions honour exclusions, loaded and played tracks before tempo',
    () {
      final tracks = [for (var i = 1; i <= 5; i++) track(i, 'Track $i')];
      final s = DjState(
        library: tracks,
        decks: [
          DjDeck(track: tracks[0]),
          const DjDeck(),
        ],
        analyses: {
          1: bpm(120),
          2: bpm(122),
          3: bpm(121),
          4: bpm(120),
          5: bpm(170),
        },
        excluded: {3},
        played: {4},
      );
      final choices = djSuggestions(s);
      expect(choices.map((e) => e.track.id), [2, 5]);
      expect(
        djReasonsText(fr, choices.first.reasons),
        contains('tempo proche'),
      );
    },
  );

  late ProviderContainer container;
  late FakeEngine ordinary;
  late List<FakeEngine> decks;
  late FakeSettingsStore store;
  Future<DjController> setup({
    List<FakeEngine>? engines,
    Object? saved,
    Object? corrections,
  }) async {
    ordinary = FakeEngine();
    decks = engines ?? [FakeEngine(), FakeEngine()];
    store = FakeSettingsStore();
    if (saved != null) store.values['dj.session.v1'] = saved;
    if (corrections != null) store.values['dj.bpmOverrides.v1'] = corrections;
    var index = 0;
    container = ProviderContainer(
      overrides: [
        djSupportedProvider.overrideWithValue(true),
        djEngineFactoryProvider.overrideWithValue(() => decks[index++]),
        djDecoderProvider.overrideWith((ref) async => null),
        libraryApiProvider.overrideWithValue(
          FakeLibraryApi([track(1, 'One'), track(2, 'Two'), track(3, 'Three')]),
        ),
        settingsStoreProvider.overrideWithValue(store),
        mediaEngineProvider.overrideWithValue(ordinary),
      ],
    );
    final dj = container.read(djProvider.notifier);
    await Future<void>.delayed(const Duration(milliseconds: 15));
    addTearDown(() async {
      container.dispose();
      await ordinary.dispose();
    });
    return dj;
  }

  test(
    'loading is silent, starting claims audio and crossfade bounds total gain',
    () async {
      final dj = await setup();
      await ordinary.play();
      await dj.load(0, track(1, 'One'));
      expect(ordinary.current.isPlaying, isTrue);
      expect(decks[0].current.isPlaying, isFalse);
      await dj.toggle(0);
      expect(ordinary.current.isPlaying, isFalse);
      expect(container.read(djAudioOwnerProvider), same(dj));
      await dj.load(1, track(2, 'Two'));
      await dj.toggle(1);
      for (final x in [0.0, .25, .5, .75, 1.0]) {
        await dj.crossfade(x);
        // The engines get mpv's cubic volume: back to amplitudes.
        final a = math.pow(decks[0].current.volume, 3).toDouble();
        final b = math.pow(decks[1].current.volume, 3).toDouble();
        // Constant power, minus the middle margin; never above 1.2 × the
        // general volume in amplitude, even for identical tracks.
        final margin = 1 - .15 * math.sin(math.pi * x);
        expect(a * a + b * b, closeTo(.64 * margin * margin, 1e-9));
        expect(a + b, lessThanOrEqualTo(.8 * 1.21));
      }
      await dj.crossfade(.5);
      // The old linear mix sent 0.4 each, heard as 0.064 (−24 dB): now each
      // deck is about −4.4 dB under the general volume.
      expect(math.pow(decks[0].current.volume, 3), closeTo(.8 * .601, .001));
      await dj.load(1, track(3, 'Three'));
      expect(
        decks[1].opened.length,
        1,
        reason: 'Do not replace a playing deck',
      );
      await dj.release();
      expect(decks.any((d) => d.current.isPlaying), isFalse);
      expect(container.read(djAudioOwnerProvider), isNull);
    },
  );

  test('Auto DJ respects queue, preloads silently and manual control cancels automation', () async {
    final dj = await setup();
    dj.enqueue(track(1, 'One'));
    dj.enqueue(track(2, 'Two'));
    await dj.auto(true);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    expect(decks[0].current.isPlaying, isTrue);
    expect(decks[1].current.isPlaying, isFalse);
    expect(decks[1].opened.single.title, 'Two');
    expect(container.read(djProvider).queue.single.id, 2);
    decks[0].emit(
      decks[0].current.copyWith(position: const Duration(seconds: 239)),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(container.read(djProvider).transitioning, isTrue);
    expect(container.read(djProvider).queue, isEmpty);
    await dj.crossfade(.2);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(container.read(djProvider).auto, isFalse);
    expect(container.read(djProvider).crossfader, .2);
  });

  test('pause while loading cancels stale automatic start', () async {
    final delayed = DelayedDeck();
    final dj = await setup(engines: [delayed, FakeEngine()]);
    delayed.gate = Completer<void>();
    dj.enqueue(track(1, 'One'));
    final starting = dj.auto(true);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final pausing = dj.pauseAll();
    delayed.gate!.complete();
    await starting;
    await pausing;
    expect(container.read(djProvider).auto, isFalse);
    expect(decks.any((d) => d.current.isPlaying), isFalse);
    expect(container.read(djProvider).queue.single.id, 1);
  });

  test('suggestions completing an empty queue preload one title, once', () async {
    final dj = await setup();
    dj.complement(true);
    await dj.auto(true);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(decks[0].current.isPlaying, isTrue);
    // The preloaded title leaves the suggestions (it is on a deck): it must
    // stay the next one, not be swapped at every tick.
    expect(decks[1].opened.length, 1);
    final next = decks[1].opened.single.title;
    decks[0].emit(
      decks[0].current.copyWith(position: const Duration(seconds: 239)),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final s = container.read(djProvider);
    expect(s.transitioning, isTrue);
    expect(decks[1].current.isPlaying, isTrue);
    expect(decks[1].opened.single.title, next);
  });

  test('a deck error is acted on once, not at every later snapshot', () async {
    final dj = await setup();
    await dj.load(0, track(1, 'One'));
    await dj.load(1, track(2, 'Two'));
    final failed = decks[0].current.copyWith(
      error: const PlaybackError('decoder'),
    );
    decks[0].emit(failed);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    int errors() => container
        .read(djProvider)
        .history
        .where((h) => h.status == DjHistoryStatus.error)
        .length;
    expect(errors(), 1);
    expect(container.read(djProvider).message?.notice, DjNotice.audioError);
    dj.dismissMessage();
    // The engine repeats its error with each change (here the mix volume):
    // no new history entry, no new banner.
    decks[0].emit(failed.copyWith(volume: .5));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(errors(), 1);
    expect(container.read(djProvider).message, isNull);
  });

  test(
    'saved queue preserves duplicate occurrences and restores silently',
    () async {
      final dj = await setup();
      dj.enqueue(track(1, 'One'));
      dj.enqueue(track(1, 'One'));
      dj.enqueue(track(2, 'Two'));
      dj.move(2, 0);
      dj.remove(1);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final raw = store.values['dj.session.v1'] as Map;
      expect(raw['queue'], [2, 1]);
      expect(raw.containsKey('auto'), isFalse);
      expect(decks.every((d) => d.opened.isEmpty), isTrue);
    },
  );

  testWidgets(
    'v2 screen: desktop and small windows without overflow, BPM correction from the menu',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const long =
          'Un titre de soirée particulièrement long pour vérifier la mise en page';
      for (final size in [const Size(1440, 900), const Size(960, 640)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              djSupportedProvider.overrideWithValue(true),
              djDecoderProvider.overrideWith((ref) async => null),
              playlistsProvider.overrideWith((ref) async => []),
              libraryApiProvider.overrideWithValue(
                FakeLibraryApi(size.width > 1000 ? [track(1, long)] : []),
              ),
              settingsStoreProvider.overrideWithValue(FakeSettingsStore()),
            ],
            child: MaterialApp(
              theme: buildMmTheme(MmColors.dark),
              locale: const Locale('fr'),
              localizationsDelegates: [
                L10n.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: L10n.supportedLocales,
              home: const Scaffold(body: DjScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('MÉLANGEUR'), findsOneWidget);
        expect(find.text('TOUT SUSPENDRE'), findsOneWidget);
        expect(find.text('SYNC'), findsNWidgets(2));
        expect(tester.takeException(), isNull);
        if (size.width > 1000) {
          await tester.tap(find.text(long), buttons: kSecondaryButton);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Corriger le BPM'));
          await tester.pumpAndSettle();
          final field = find.descendant(
            of: find.byType(Dialog),
            matching: find.byType(TextField),
          );
          await tester.enterText(field, '999');
          await tester.tap(find.text('ENREGISTRER'));
          await tester.pump();
          expect(
            find.text('Saisissez un nombre entre 30 et 300.'),
            findsOneWidget,
          );
          await tester.enterText(field, '123,5');
          await tester.tap(find.text('ENREGISTRER'));
          await tester.pumpAndSettle();
          expect(find.text('123.5'), findsOneWidget);
          expect(find.text('Corrigé'), findsOneWidget);
          expect(tester.takeException(), isNull);
        } else {
          expect(
            find.text(
              'Aucun titre. Ajoutez votre musique à la bibliothèque Miarina.',
            ),
            findsOneWidget,
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets('forgetting a saved party is asked first', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final store = FakeSettingsStore();
    final now = DateTime(2026, 11, 30).millisecondsSinceEpoch;
    store.values['dj.sessions.v1'] = {
      'current': djDefaultSession,
      'list': [
        {'id': djDefaultSession, 'name': '', 'updated': now},
        {'id': '42', 'name': 'Anniversaire', 'updated': now},
      ],
    };
    store.values['dj.session.v1.42'] = {'queue': <int>[]};
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          djSupportedProvider.overrideWithValue(true),
          djDecoderProvider.overrideWith((ref) async => null),
          playlistsProvider.overrideWith((ref) async => []),
          libraryApiProvider.overrideWithValue(FakeLibraryApi([])),
          settingsStoreProvider.overrideWithValue(store),
        ],
        child: MaterialApp(
          theme: buildMmTheme(MmColors.dark),
          locale: const Locale('fr'),
          localizationsDelegates: [
            L10n.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: L10n.supportedLocales,
          home: const Scaffold(body: DjScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> forget() async {
      await tester.tap(find.byTooltip('Soirées enregistrées'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oublier « Anniversaire »'));
      await tester.pumpAndSettle();
      expect(find.text('OUBLIER CETTE SOIRÉE ?'), findsOneWidget);
    }

    await forget();
    await tester.tap(find.text('ANNULER'));
    await tester.pumpAndSettle();
    expect(store.values['dj.session.v1.42'], isA<Map>());
    await forget();
    await tester.tap(find.text('OUBLIER'));
    await tester.pumpAndSettle();
    expect(store.values['dj.session.v1.42'], isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'an audible deck asks before replacing; a manual move offers to resume Auto DJ',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final dj = (await tester.runAsync(setup))!;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildMmTheme(MmColors.dark),
            locale: const Locale('fr'),
            localizationsDelegates: [
              L10n.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: L10n.supportedLocales,
            // A still screen: the playing deck does not animate.
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: const Scaffold(body: DjScreen()),
          ),
        ),
      );
      await tester.runAsync(() async {
        await dj.load(0, track(1, 'One'));
        await dj.toggle(0);
      });
      await tester.pumpAndSettle();
      expect(find.text('AUDIBLE'), findsOneWidget);

      // Row « Two »: A → the dialog; « Mettre en file » keeps One playing.
      await tester.tap(find.byTooltip('Charger sur A').at(1));
      await tester.pumpAndSettle();
      expect(find.text('PLATINE AUDIBLE'), findsOneWidget);
      await tester.tap(find.text('METTRE EN FILE'));
      await tester.pumpAndSettle();
      expect(container.read(djProvider).queue.map((t) => t.id), [2]);
      expect(container.read(djProvider).decks[0].track!.id, 1);
      expect(decks[0].current.isPlaying, isTrue);

      // Row « Three »: replacing cuts and loads it, paused.
      await tester.tap(find.byTooltip('Charger sur A').at(2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('REMPLACER ET COUPER'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(container.read(djProvider).decks[0].track!.id, 3);
      expect(decks[0].opened.last.title, 'Three');
      expect(decks[0].current.isPlaying, isFalse);

      // Auto DJ, then a manual crossfader move: the banner offers to resume.
      await tester.runAsync(() async {
        await dj.auto(true);
        await dj.crossfade(.3);
      });
      await tester.pumpAndSettle();
      expect(container.read(djProvider).auto, isFalse);
      expect(find.text('REPRENDRE AUTO DJ'), findsOneWidget);
      await tester.tap(find.text('REPRENDRE AUTO DJ'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(container.read(djProvider).auto, isTrue);
      expect(find.text('REPRENDRE AUTO DJ'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.runAsync(dj.release);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('noisy input does not manufacture strong tempo confidence', () {
    final random = math.Random(42);
    final result = analyseEnvelope(
      List.generate(12000, (_) => random.nextDouble()),
    );
    expect(result.confidence, lessThan(.55));
  });

  test('manual BPM correction drives suggestions without changing measured analysis', () async {
    final dj = await setup();
    await dj.correctBpm(1, 120);
    await dj.correctBpm(2, 121.5);
    await dj.correctBpm(3, 170);
    final state = container
        .read(djProvider)
        .copy(
          decks: [
            DjDeck(track: track(1, 'One')),
            const DjDeck(),
          ],
        );
    expect(djSuggestions(state).first.track.id, 2);
    expect(
      djReasonsText(fr, djSuggestions(state).first.reasons),
      contains('corrigé'),
    );
    expect(state.analyses, isEmpty);
    expect((store.values['dj.bpmOverrides.v1'] as Map)['2'], 121.5);
    await dj.correctBpm(2, null);
    expect(container.read(djProvider).bpmOverrides.containsKey(2), isFalse);
    expect(
      (store.values['dj.bpmOverrides.v1'] as Map).containsKey('2'),
      isFalse,
    );
    await expectLater(dj.correctBpm(2, double.nan), throwsArgumentError);
    await expectLater(dj.correctBpm(2, 400), throwsArgumentError);
  });

  test('missing music is never a tempo suggestion', () {
    final state = DjState(
      library: [track(1, 'Missing', missing: true), track(2, 'Available')],
      bpmOverrides: const {1: 120, 2: 121},
    );
    expect(djSuggestions(state).map((s) => s.track.id), [2]);
  });

  test('excluded tracks cannot reenter queue and restored exclusions are respected', () async {
    final dj = await setup(
      saved: {
        'queue': [1, 2],
        'excluded': [1],
      },
    );
    dj.enqueue(track(1, 'One'));
    dj.enqueue(track(3, 'Missing', missing: true));
    expect(container.read(djProvider).queue.length, 2);
    await dj.auto(true);
    expect(decks[0].opened.single.title, 'Two');
    expect(container.read(djProvider).queue, isEmpty);
  });

  test('BPM corrections restore independently and ignore malformed persisted values', () async {
    await setup(corrections: {'1': 123.5, '2': -2, '3': 'fast', 'bad': 120});
    expect(container.read(djProvider).bpmOverrides, {1: 123.5});
    expect(container.read(djProvider).effectiveBpm(1), 123.5);
    expect(container.read(djProvider).analyses, isEmpty);
  });

  test(
    'restored decks remain silent and resume position, cue, speed and gain',
    () async {
      final dj = await setup(
        saved: {
          'queue': [3],
          'crossfader': .25,
          'decks': [
            {
              'id': 1,
              'positionMs': 42000,
              'cueMs': 12000,
              'speed': 1.03,
              'volume': .6,
            },
            {
              'id': 2,
              'positionMs': 21000,
              'cueMs': 4000,
              'speed': .98,
              'volume': .7,
            },
          ],
        },
      );
      expect(decks.every((engine) => engine.opened.isEmpty), isTrue);
      expect(container.read(djAudioOwnerProvider), isNull);
      expect(
        container.read(djProvider).decks[0].snapshot.position.inSeconds,
        42,
      );
      await dj.toggle(0);
      expect(decks[0].current.position.inSeconds, 42);
      expect(decks[0].current.speed, 1.03);
      expect(
        decks[0].current.volume,
        closeTo(djVolumeForGain(djCrossfadeGains(.25).$1 * .8 * .6), .0001),
      );
      expect(decks[1].opened, isEmpty);
      expect(
        container.read(djProvider).decks[1].snapshot.position.inSeconds,
        21,
      );
      await dj.cue(0);
      expect(decks[0].current.position.inSeconds, 12);
      await dj.pauseAll();
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final raw = store.values['dj.session.v1'] as Map;
      expect((raw['decks'] as List)[0]['positionMs'], 12000);
      expect((raw['decks'] as List)[0]['cueMs'], 12000);
      expect((raw['decks'] as List)[1]['positionMs'], 21000);
    },
  );

  test('invalid and missing restored deck values are safely bounded', () async {
    await setup(
      saved: {
        'decks': [
          {
            'id': 1,
            'positionMs': -1,
            'cueMs': 999999999,
            'speed': 8,
            'volume': -3,
          },
          {'id': 999, 'positionMs': 10},
        ],
        'crossfader': 8,
      },
    );
    final s = container.read(djProvider);
    expect(s.decks[0].snapshot.position, Duration.zero);
    expect(s.decks[0].cue.inSeconds, 245);
    expect(s.decks[0].snapshot.speed, 1.06);
    expect(s.decks[0].volume, 0);
    expect(s.decks[1].track, isNull);
    expect(s.crossfader, 1);
  });

  test(
    'automatic transition finishes and releases the outgoing deck',
    () async {
      final dj = await setup();
      dj.enqueue(track(1, 'One'));
      dj.enqueue(track(2, 'Two'));
      await dj.auto(true);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      decks[0].emit(
        decks[0].current.copyWith(
          position: const Duration(milliseconds: 239900),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 650));
      expect(container.read(djProvider).crossfader, 1);
      expect(container.read(djProvider).transitioning, isFalse);
      expect(decks[0].current.isPlaying, isFalse);
      expect(decks[1].current.isPlaying, isTrue);
      expect(container.read(djProvider).queue, isEmpty);
    },
  );

  // ── Étape 1 de la v2 : forme d'onde fine et battements ──────────────────

  test('tempo is refined between whole frames and the first beat is found', () {
    // 123 BPM: 48.78 frames of 10 ms, first beat 0.17 s in.
    const period = 6000 / 123;
    final envelope = List<double>.generate(12000, (i) {
      final since = (i - 17) % period;
      return i >= 17 && since < 3 ? .8 : .02;
    });
    final result = analyseEnvelope(envelope);
    expect(result.bpm, closeTo(123, .3));
    // Any beat is a valid answer; the offset is measured within one beat.
    final beat = 60 / result.bpm!;
    final error = (result.beatOffset! - .17) % beat;
    expect(math.min(error, beat - error), lessThan(.02));
    expect(result.beatOffset, inInclusiveRange(0, beat));
  });

  test('no tempo, no beat offset; old records without one still load', () {
    expect(analyseEnvelope(List.filled(6000, 0)).beatOffset, isNull);
    final old = DjAnalysis.fromJson({
      'bpm': 120,
      'confidence': .9,
      'energy': .2,
      'waveform': [0.5],
      'seconds': 60,
    });
    expect(old.beatOffset, isNull);
    final back = DjAnalysis.fromJson(bpm(120).toJson()..['beatOffset'] = .3);
    expect(back.beatOffset, .3);
  });

  test('fine wave: 50 frames a second, core within level, bounded', () {
    final rms = List<double>.generate(1000, (i) => i % 50 < 4 ? .8 : .01);
    final highs = List<double>.generate(1000, (i) => i % 50 < 2 ? .5 : 0);
    final wave = buildWave(rms, highs);
    expect(wave.fps, 50);
    expect(wave.length, 500);
    expect(wave.seconds, 10);
    expect(wave.level[0], 255);
    expect(wave.core[0], greaterThan(0));
    expect(wave.core[10], 0);
    for (var i = 0; i < wave.length; i++) {
      expect(wave.core[i], lessThanOrEqualTo(wave.level[i]));
    }
    expect(buildWave(const [], const []).length, 0);
    expect(
      buildWave(
        List.filled(400, 0),
        List.filled(400, 0),
      ).level.every((v) => v == 0),
      isTrue,
    );
  });

  test('wave files round-trip and damaged ones are refused', () async {
    final wave = DjWave(
      fps: 50,
      level: Uint8List.fromList([0, 10, 255]),
      core: Uint8List.fromList([0, 5, 200]),
    );
    final back = DjWave.decode(wave.encode())!;
    expect(back.fps, 50);
    expect(back.level, [0, 10, 255]);
    expect(back.core, [0, 5, 200]);
    final bytes = wave.encode();
    expect(
      DjWave.decode(Uint8List.sublistView(bytes, 0, bytes.length - 1)),
      isNull,
    );
    expect(DjWave.decode(Uint8List.fromList([...bytes]..[0] = 0)), isNull);
    expect(DjWave.decode(Uint8List(4)), isNull);

    final dir = await Directory.systemTemp.createTemp('mm-dj-wave');
    addTearDown(() => dir.delete(recursive: true));
    final sep = Platform.pathSeparator;
    final path = '${dir.path}${sep}7.mmdw';
    await writeWaveFile(path, wave);
    expect((await readWaveFile(path))!.level, [0, 10, 255]);
    expect(File('$path.tmp').existsSync(), isFalse);
    expect(await readWaveFile('${dir.path}${sep}8.mmdw'), isNull);
  });

  test(
    'the wave cache drops its oldest waves only, never other files',
    () async {
      final dir = await Directory.systemTemp.createTemp('mm-dj-trim');
      addTearDown(() => dir.delete(recursive: true));
      final sep = Platform.pathSeparator;
      final other = File('${dir.path}${sep}notes.txt')
        ..writeAsBytesSync(List.filled(4000, 1));
      final now = DateTime.now();
      for (var i = 0; i < 4; i++) {
        File('${dir.path}$sep$i.mmdw')
          ..writeAsBytesSync(List.filled(1000, 0))
          ..setLastModifiedSync(now.subtract(Duration(minutes: 10 - i)));
      }
      await trimWaveCache(dir.path, 2500);
      expect(other.existsSync(), isTrue);
      expect(
        [
          for (var i = 0; i < 4; i++)
            File('${dir.path}$sep$i.mmdw').existsSync(),
        ],
        [false, false, true, true],
      );
      await trimWaveCache('${dir.path}${sep}absent', 0);
    },
  );

  test('analysis writes the wave before its record, reuses both, redoes a lost wave', () async {
    final dir = await Directory.systemTemp.createTemp('mm-dj-cache');
    addTearDown(() => dir.delete(recursive: true));
    final sep = Platform.pathSeparator;
    LibraryItem real(int id) {
      final file = File('${dir.path}${sep}t$id.mp3')..writeAsBytesSync([id]);
      final base = track(id, 'T$id');
      return LibraryItem(
        id: base.id,
        title: base.title,
        path: file.path,
        isVideo: false,
        durationSecs: base.durationSecs,
        artist: base.artist,
        album: base.album,
        format: base.format,
        missing: false,
        favorite: false,
        plays: 0,
      );
    }

    final waves = '${dir.path}${sep}waves';
    final calls = <String>[];
    final records = FakeSettingsStore();
    final wavePresentAtRecord = <bool>[];
    final local = ProviderContainer(
      overrides: [
        djSupportedProvider.overrideWithValue(true),
        djEngineFactoryProvider.overrideWithValue(FakeEngine.new),
        djDecoderProvider.overrideWith((ref) async => 'ffmpeg'),
        djWaveDirProvider.overrideWith((ref) async => waves),
        djAnalyserProvider.overrideWithValue((decoder, path, {cancel}) async {
          calls.add(path);
          return (
            analysis: const DjAnalysis(
              bpm: 120,
              confidence: .9,
              energy: .2,
              waveform: [.5],
              seconds: 1,
              beatOffset: .25,
            ),
            wave: DjWave(
              fps: 50,
              level: Uint8List.fromList([9, 9]),
              core: Uint8List.fromList([1, 1]),
            ),
          );
        }),
        libraryApiProvider.overrideWithValue(
          FakeLibraryApi([real(1), real(2)]),
        ),
        settingsStoreProvider.overrideWithValue(
          _RecordingStore(records, (key) {
            if (key.startsWith('dj.analysis.')) {
              final id = key.substring('dj.analysis.'.length);
              wavePresentAtRecord.add(File('$waves$sep$id.mmdw').existsSync());
            }
          }),
        ),
        mediaEngineProvider.overrideWithValue(FakeEngine()),
      ],
    );
    addTearDown(local.dispose);
    final dj = local.read(djProvider.notifier);
    for (var i = 0; i < 300 && calls.length < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    for (var i = 0; i < 300 && local.read(djProvider).analysing; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(calls.length, 2);
    expect(wavePresentAtRecord, [true, true]);
    expect(local.read(djProvider).analyses[1]!.beatOffset, .25);
    expect(
      (records.values['dj.analysis.1'] as Map)['fingerprint'],
      endsWith('|$djAnalysisVersion'),
    );
    final shown = await local.read(djWaveProvider(1).future);
    expect(shown!.level, [9, 9]);

    await dj.analyseLibrary();
    expect(calls.length, 2, reason: 'unchanged files are not redone');

    File('$waves${sep}2.mmdw').deleteSync();
    await dj.analyseLibrary();
    expect(calls.length, 3);
    expect(calls.last, endsWith('t2.mp3'));

    // A record of the previous analysis version is redone.
    final old = records.values['dj.analysis.1'] as Map;
    final fingerprint = old['fingerprint'] as String;
    records.values['dj.analysis.1'] = {
      ...old,
      'fingerprint':
          '${fingerprint.substring(0, fingerprint.lastIndexOf('|'))}|1',
    };
    await dj.analyseLibrary();
    expect(calls.length, 4);
    expect(calls.last, endsWith('t1.mp3'));
  });

  // ── Étape 3 : analyse v3 ──────────────────────────────────────────────

  test('silences around the music and the start of a quiet ending', () {
    // 2 s of silence, 60 s of music, a 20 s quieter outro, 3 s of silence.
    final full = <double>[
      ...List.filled(200, 0.0),
      ...List.generate(6000, (i) => i % 50 < 5 ? .8 : .3),
      ...List.filled(2000, .05),
      ...List.filled(300, 0.0),
    ];
    final b = findBounds(full);
    expect(b.start, 200);
    expect(b.end, 8200);
    // The 2-second average leaves half the median about 1 s into the outro.
    expect(b.outro, inInclusiveRange(6150, 6250));
    final silent = findBounds(List.filled(500, 0.0));
    expect((silent.start, silent.end), (0, 500));
  });

  test('loudness and true peak come from the ebur128 summary only', () {
    const log = '''
[Parsed_ebur128_1 @ 0] t: 1.0 TARGET:-23 LUFS M: -20.0 S: -21.0 I: -19.0 LUFS
[Parsed_ebur128_1 @ 0] Summary:
  Integrated loudness:
    I:         -9.8 LUFS
    Threshold: -20.1 LUFS
  True peak:
    Peak:        0.4 dBFS
''';
    final l = parseLoudness(log);
    expect(l.lufs, -9.8);
    expect(l.truePeak, .4);
    expect(parseLoudness('no summary').lufs, isNull);
    // −9.8 LUFS is brought to −14: −4.2 dB.
    final a = DjAnalysis(
      confidence: 1,
      energy: .5,
      waveform: const [],
      seconds: 1,
      lufs: l.lufs,
    );
    expect(a.loudnessGain, closeTo(math.pow(10, -4.2 / 20), 1e-9));
    // Quieter tracks are left alone; no measure, no change.
    expect(bpm(120).loudnessGain, 1);
  });

  test('beats follow a slowly drifting tempo and measure stability', () {
    // 118 → 124 BPM over three minutes.
    final onset = List<double>.filled(18000, 0);
    final truth = <double>[];
    for (var t = 50.0; t < 18000;) {
      truth.add(t);
      onset[t.round()] = 1;
      final bpm = 118 + 6 * t / 18000;
      t += 6000 / bpm;
    }
    final beats = trackBeats(onset, 6000 / 121);
    expect(beats.length, closeTo(truth.length, 2));
    var near = 0;
    for (final t in truth) {
      if (beats.any((b) => (b - t).abs() <= 2)) near++;
    }
    expect(near / truth.length, greaterThan(.95));
    expect(trackBeats(List.filled(100, 0), 50), isEmpty);
  });

  test('the tempo prior prefers 140 to its half, and 100 stays 100', () {
    List<double> pulses(double bpm, {bool accentHalf = false}) {
      final env = List<double>.filled(12000, .02);
      final period = 6000 / bpm;
      var k = 0;
      for (var t = 0.0; t < 11990; t += period, k++) {
        final v = accentHalf && k.isOdd ? .4 : .8;
        for (var j = 0; j < 3; j++) {
          env[t.round() + j] = v;
        }
      }
      return env;
    }

    expect(analyseEnvelope(pulses(140, accentHalf: true)).bpm, closeTo(140, 1));
    expect(analyseEnvelope(pulses(100)).bpm, closeTo(100, 1));
    final a = analyseEnvelope(pulses(128));
    expect(a.stability, greaterThan(.9));
  });

  test('waves keep their beats; older wave files are refused', () {
    final wave = buildWave(
      List.filled(400, .5),
      List.filled(400, .1),
      beatsMs: [0, 480, 960, 99999999],
    );
    expect(wave.beats, [0, 480, 960], reason: 'beats past the end dropped');
    final back = DjWave.decode(wave.encode())!;
    expect(back.beats, [0, 480, 960]);
    final old = wave.encode()..[4] = 1;
    expect(DjWave.decode(old), isNull);
  });

  test('the fade ends with the last sound, or rides a long quiet ending', () {
    // No analysis: 8 s before the file's end.
    expect(djMixOutAt(duration: 240, fade: 8), 232);
    // 6 s of silence at the end: the fade ends with the music.
    expect(djMixOutAt(duration: 240, fade: 8, endAt: 234), 226);
    // A 30 s quiet ending: start halfway into the fade around it.
    expect(djMixOutAt(duration: 240, fade: 8, endAt: 234, outroAt: 204), 200);
    // Short ending (≤ fade): as without one. Never before the start.
    expect(djMixOutAt(duration: 240, fade: 8, endAt: 234, outroAt: 230), 226);
    expect(djMixOutAt(duration: 5, fade: 8), 0);
  });

  test('loud tracks are brought down to the same loudness in the mix', () {
    final loud = DjAnalysis(
      confidence: 1,
      energy: .5,
      waveform: const [],
      seconds: 1,
      lufs: -8,
    );
    final quiet = DjAnalysis(
      confidence: 1,
      energy: .5,
      waveform: const [],
      seconds: 1,
      lufs: -18,
    );
    final s = DjState(
      decks: [
        DjDeck(track: track(1, 'Loud')),
        DjDeck(track: track(2, 'Quiet')),
      ],
      analyses: {1: loud, 2: quiet},
      master: 1,
    );
    final g = djDeckGains(s);
    // A alone (crossfader 0): −6 dB. B is silent at this position.
    expect(g[0], closeTo(math.pow(10, -6 / 20), 1e-9));
    expect(g[1], 0);
    final b = djDeckGains(s.copy(crossfader: 1));
    expect(b[1], closeTo(1, 1e-9), reason: 'quieter: unchanged, never louder');
  });

  test('a title is in a folder whatever the separators and the case', () {
    expect(djInFolder(r'E:\Fête\Salegy\a.mp3', r'E:\'), isTrue);
    expect(djInFolder(r'E:\Fête\a.mp3', 'e:/fête'), isTrue);
    expect(djInFolder(r'D:\Musique2\a.mp3', r'D:\Musique'), isFalse);
    expect(djInFolder(r'D:\Musique\a.mp3', ''), isFalse);
  });

  test(
    'a scope limits the analysis to a folder, after the decks and the queue',
    () async {
      final dir = await Directory.systemTemp.createTemp('mm-dj-scope');
      addTearDown(() => dir.delete(recursive: true));
      final sep = Platform.pathSeparator;
      final usb = Directory('${dir.path}${sep}usb')..createSync();
      final home = Directory('${dir.path}${sep}home')..createSync();
      LibraryItem real(int id, Directory folder) {
        final file = File('${folder.path}${sep}t$id.mp3')
          ..writeAsBytesSync([id]);
        final base = track(id, 'T$id');
        return LibraryItem(
          id: base.id,
          title: base.title,
          path: file.path,
          isVideo: false,
          durationSecs: base.durationSecs,
          artist: base.artist,
          album: base.album,
          format: base.format,
          missing: false,
          favorite: false,
          plays: 0,
        );
      }

      final items = [real(1, home), real(2, usb), real(3, usb), real(4, home)];
      final calls = <String>[];
      final records = FakeSettingsStore()
        ..values['dj.session.v1'] = {
          'queue': [4],
          'analysisScope': usb.path,
          'backgroundAnalysis': false,
        };
      final local = ProviderContainer(
        overrides: [
          djSupportedProvider.overrideWithValue(true),
          djEngineFactoryProvider.overrideWithValue(FakeEngine.new),
          djDecoderProvider.overrideWith((ref) async => 'ffmpeg'),
          djWaveDirProvider.overrideWith(
            (ref) async => '${dir.path}${sep}waves',
          ),
          djAnalyserProvider.overrideWithValue((decoder, path, {cancel}) async {
            calls.add(path.split(sep).last);
            return (
              analysis: bpm(120),
              wave: DjWave(fps: 50, level: Uint8List(2), core: Uint8List(2)),
            );
          }),
          libraryApiProvider.overrideWithValue(FakeLibraryApi(items)),
          settingsStoreProvider.overrideWithValue(records),
          mediaEngineProvider.overrideWithValue(FakeEngine()),
        ],
      );
      addTearDown(local.dispose);
      final dj = local.read(djProvider.notifier);
      for (var i = 0; i < 300 && calls.length < 3; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      for (var i = 0; i < 300 && local.read(djProvider).analysing; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      // The queue (4) first, then the USB folder only; 1 waits.
      expect(calls, ['t4.mp3', 't2.mp3', 't3.mp3']);
      expect(local.read(djProvider).analysisScope, usb.path);
      expect(local.read(djProvider).backgroundAnalysis, isFalse);

      await dj.setAnalysisScope(null);
      expect(calls.last, 't1.mp3', reason: 'all the music: the rest follows');
      dj.setBackgroundAnalysis(true);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final saved = records.values['dj.session.v1'] as Map;
      expect(saved['analysisScope'], isNull);
      // The background choice belongs to the app, not to a session.
      expect(
        (records.values['dj.prefs.v1'] as Map)['backgroundAnalysis'],
        isTrue,
      );
    },
  );

  test('the fade starts on a beat opening a group of four, if close', () {
    // 120 BPM from 1 s: beats every 500 ms.
    final beats = [for (var k = 0; k < 400; k++) 1000 + k * 500];
    // 200.3 s: beat 398 is 200.0 s, but groups of four start at 199.0 s
    // (beat 396) — within eight beats.
    expect(djSnapMixOut(200.3, beats, startAt: 1), closeTo(199, 1e-9));
    // Counting starts at the first beat of the music, not of the file.
    expect(djSnapMixOut(200.3, beats, startAt: 1.4), closeTo(199.5, 1e-9));
    // Too few beats: unchanged.
    expect(djSnapMixOut(12, [0, 500, 1000], startAt: 0), 12);
  });

  test('suggestions follow the scope, keep variety and explain themselves', () {
    LibraryItem t(int id, String artist, {String? genre, bool fav = false}) {
      final base = track(id, 'T$id', artist: artist);
      return LibraryItem(
        id: base.id,
        title: base.title,
        path: 'C:/Musique/${genre ?? 'Divers'}/T$id.mp3',
        isVideo: false,
        durationSecs: 200,
        artist: artist,
        album: 'Album $id',
        format: 'MP3',
        missing: false,
        favorite: fav,
        plays: 0,
        genre: genre,
      );
    }

    DjAnalysis a(double bpm, double energy) => DjAnalysis(
      bpm: bpm,
      confidence: .9,
      energy: energy,
      waveform: const [],
      seconds: 200,
    );
    final lib = [
      t(1, 'Ny Ainga', genre: 'Salegy'),
      t(2, 'Ny Ainga', genre: 'Salegy'),
      t(3, 'Jaojoby', genre: 'Salegy'),
      t(4, 'Mahaleo', genre: 'Ballade'),
      t(5, 'Rossy', genre: 'Salegy', fav: true),
    ];
    final s = DjState(
      library: lib,
      decks: [
        DjDeck(track: lib[0]),
        const DjDeck(),
      ],
      analyses: {
        1: a(124, .5),
        2: a(124, .5),
        3: a(123, .55),
        4: a(124, .5),
        5: a(150, .5),
      },
    );
    final all = djSuggestions(s);
    // Same tempo, but the artist just heard falls behind another.
    final ids = all.map((x) => x.track.id).toList();
    expect(ids.indexOf(3), lessThan(ids.indexOf(2)));
    expect(djReasonsText(fr, all.first.reasons), contains('tempo proche'));
    expect(
      djReasonsText(fr, all.firstWhere((x) => x.track.id == 2).reasons),
      contains('artiste entendu'),
    );
    // The genre scope keeps the ballad out.
    final salegy = djSuggestions(s.copy(analysisScope: 'genre:salegy'));
    expect(salegy.map((x) => x.track.id), isNot(contains(4)));
    expect(djInScope(lib[3], 'genre:Ballade'), isTrue);
    expect(djGenre(t(9, 'X', genre: ' Genre inconnu ')), isNull);
    expect(djGenre(t(9, 'X', genre: 'Other')), isNull);
    expect(djGenre(t(9, 'X', genre: ' Salegy ')), 'Salegy');
    expect(salegy.every((x) => x.score >= 0 && x.score <= 100), isTrue);
  });

  test(
    'Auto DJ on an empty queue completes with suggestions and says so',
    () async {
      final dj = await setup();
      await dj.load(0, track(1, 'One'));
      expect(container.read(djProvider).complement, isFalse);
      await dj.auto(true);
      final s = container.read(djProvider);
      expect(s.auto, isTrue);
      expect(s.complement, isTrue);
      expect(s.message?.notice, DjNotice.queueEmptyCompleting);
      expect(djMessageText(fr, s.message!), contains('COMPLÉTER AUTO'));
      // A queued title keeps the user's choice.
      dj.complement(false);
      dj.enqueue(track(2, 'Two'));
      await dj.auto(false);
      await dj.auto(true);
      expect(container.read(djProvider).complement, isFalse);
    },
  );

  // ── Exigences restantes du cahier des charges ─────────────────────────

  test('the locked next title keeps its place (DJ-08)', () async {
    final dj = await setup();
    dj.enqueue(track(1, 'One'));
    dj.enqueue(track(2, 'Two'));
    dj.enqueue(track(3, 'Three'));
    dj.lockNext(true);
    expect(container.read(djProvider).lockedNext, isTrue);
    dj.move(2, 0);
    expect(container.read(djProvider).queue.map((t) => t.id), [1, 3, 2]);
    expect(container.read(djProvider).lockedNext, isTrue);
    dj.remove(0);
    expect(container.read(djProvider).lockedNext, isFalse);
    dj.lockNext(true);
    dj.move(0, 1);
    expect(container.read(djProvider).lockedNext, isFalse);
  });

  test('an artist set aside leaves the queue and stays out (DJ-14)', () async {
    final dj = await setup();
    final a = track(7, 'Seven', artist: 'Rossy');
    final b = track(8, 'Eight', artist: 'rossy ');
    dj.enqueue(a);
    dj.enqueue(track(1, 'One'));
    dj.excludeArtist(a);
    final s = container.read(djProvider);
    expect(s.queue.map((t) => t.id), [1]);
    dj.enqueue(b);
    expect(container.read(djProvider).queue.length, 1);
    expect(container.read(djProvider).message?.notice, DjNotice.artistExcluded);
    final suggestions = djSuggestions(
      s.copy(
        library: [
          a,
          b,
          track(9, 'Nine', artist: 'Mahaleo'),
        ],
      ),
    );
    expect(suggestions.map((x) => x.track.id), [9]);
    dj.clearHistory();
    expect(container.read(djProvider).excludedArtists, isEmpty);
  });

  test(
    'history keeps each occurrence: preloaded, played, skipped (DJ-13)',
    () async {
      final dj = await setup();
      dj.enqueue(track(1, 'One'));
      dj.enqueue(track(2, 'Two'));
      await dj.auto(true);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      var h = container.read(djProvider).history;
      expect(h.single.trackId, 2);
      expect(h.single.status, DjHistoryStatus.preloaded);
      expect(h.single.deck, 1);
      // One audible for 10 s: played, once.
      decks[0].emit(
        decks[0].current.copyWith(
          position: const Duration(seconds: 12),
          volume: .5,
        ),
      );
      decks[0].emit(
        decks[0].current.copyWith(
          position: const Duration(seconds: 13),
          volume: .5,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      h = container.read(djProvider).history;
      expect(h.where((e) => e.trackId == 1).map((e) => e.status), [
        DjHistoryStatus.played,
      ]);
      // Two removed before it plays: skipped, never heard.
      dj.remove(0);
      h = container.read(djProvider).history;
      expect(
        h.firstWhere((e) => e.trackId == 2).status,
        DjHistoryStatus.skipped,
      );
      expect(container.read(djProvider).played, {1});
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final saved = store.values['dj.session.v1'] as Map;
      expect((saved['history'] as List).length, 2);
    },
  );

  test(
    'named sessions: a new one starts empty, the old one comes back (DJ-15)',
    () async {
      final dj = await setup();
      dj.enqueue(track(1, 'One'));
      dj.excludeArtist(track(5, 'Five', artist: 'Rossy'));
      await dj.newSession('Mariage de Hanta');
      var s = container.read(djProvider);
      expect(s.sessionName, 'Mariage de Hanta');
      expect(s.queue, isEmpty);
      expect(s.excludedArtists, isEmpty);
      expect(s.sessions.length, 2);
      dj.enqueue(track(2, 'Two'));
      final mariage = s.sessionId;
      await dj.switchSession(djDefaultSession);
      s = container.read(djProvider);
      expect(s.queue.map((t) => t.id), [1]);
      expect(s.excludedArtists, {'rossy'});
      expect(decks.every((d) => !d.current.isPlaying), isTrue);
      await dj.switchSession(mariage);
      expect(container.read(djProvider).queue.map((t) => t.id), [2]);
      dj.renameSession('Mariage');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final index = store.values['dj.sessions.v1'] as Map;
      expect(index['current'], mariage);
      expect(
        (index['list'] as List).map((e) => (e as Map)['name']),
        // The first session has no name of its own: « Soirée » on screen.
        containsAll(['', 'Mariage']),
      );
      expect(store.values['dj.session.v1.$mariage'], isA<Map>());
      await dj.deleteSession(djDefaultSession);
      expect(container.read(djProvider).sessions.length, 1);
    },
  );

  test(
    'a general pause freezes a transition, resume goes on (DJ-17)',
    () async {
      final dj = await setup();
      dj.fadeLength(2);
      dj.enqueue(track(1, 'One'));
      dj.enqueue(track(2, 'Two'));
      await dj.auto(true);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      decks[0].emit(
        decks[0].current.copyWith(position: const Duration(seconds: 238)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(container.read(djProvider).transitioning, isTrue);
      await dj.pauseAll();
      final frozen = container.read(djProvider).crossfader;
      expect(container.read(djProvider).sessionPaused, isTrue);
      expect(container.read(djProvider).auto, isTrue);
      expect(decks.every((d) => !d.current.isPlaying), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(container.read(djProvider).crossfader, frozen);
      await dj.toggleSession();
      expect(container.read(djProvider).sessionPaused, isFalse);
      expect(decks.every((d) => d.current.isPlaying), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2300));
      expect(container.read(djProvider).crossfader, 1);
      expect(container.read(djProvider).transitioning, isFalse);
    },
  );

  test(
    're-analysis, a cleared cache and an immediate cancel (DJ-09)',
    () async {
      final dir = await Directory.systemTemp.createTemp('mm-dj-redo');
      addTearDown(() => dir.delete(recursive: true));
      final sep = Platform.pathSeparator;
      LibraryItem real(int id) {
        final file = File('${dir.path}${sep}t$id.mp3')..writeAsBytesSync([id]);
        return LibraryItem(
          id: id,
          title: 'T$id',
          path: file.path,
          isVideo: false,
          durationSecs: 200,
          format: 'MP3',
          missing: false,
          favorite: false,
          plays: 0,
        );
      }

      final items = [real(1), real(2), real(3)];
      final calls = <String>[];
      var block = false;
      final local = ProviderContainer(
        overrides: [
          djSupportedProvider.overrideWithValue(true),
          djEngineFactoryProvider.overrideWithValue(FakeEngine.new),
          djDecoderProvider.overrideWith((ref) async => 'ffmpeg'),
          djWaveDirProvider.overrideWith((ref) async => '${dir.path}${sep}w'),
          djAnalyserProvider.overrideWithValue((decoder, path, {cancel}) async {
            calls.add(path.split(sep).last);
            if (block) {
              await Future.any([
                cancel ?? Completer<void>().future,
                Future<void>.delayed(const Duration(seconds: 20)),
              ]);
              throw const FormatException('Analyse annulée');
            }
            return (
              analysis: bpm(120),
              wave: DjWave(fps: 50, level: Uint8List(2), core: Uint8List(2)),
            );
          }),
          libraryApiProvider.overrideWithValue(FakeLibraryApi(items)),
          settingsStoreProvider.overrideWithValue(FakeSettingsStore()),
          mediaEngineProvider.overrideWithValue(FakeEngine()),
        ],
      );
      addTearDown(local.dispose);
      final dj = local.read(djProvider.notifier);
      Future<void> idle() async {
        for (var i = 0; i < 300; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          if (!local.read(djProvider).analysing && calls.isNotEmpty) return;
        }
      }

      await idle();
      expect(calls.length, 3);
      await dj.reanalyse(items[1]);
      await idle();
      expect(calls.last, 't2.mp3');
      expect(calls.length, 4);
      await dj.clearAnalysisCache();
      await idle();
      expect(calls.length, 7, reason: 'every title again');

      // A long file: the cancel stops it at once, not after 20 s.
      block = true;
      await dj.reanalyse(items[2]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final watch = Stopwatch()..start();
      dj.cancelAnalysis();
      await idle();
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(local.read(djProvider).analysing, isFalse);
    },
  );
}

/// Tells each write's key before storing it.
class _RecordingStore implements SettingsStore {
  _RecordingStore(this.inner, this.onWrite);
  final FakeSettingsStore inner;
  final void Function(String key) onWrite;

  @override
  Future<Object?> read(String key) => inner.read(key);

  @override
  Future<void> write(String key, Object? value) {
    onWrite(key);
    return inner.write(key, value);
  }
}

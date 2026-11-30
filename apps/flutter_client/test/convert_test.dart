import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miarina_media/app/app.dart';
import 'package:miarina_media/app/router.dart';
import 'package:miarina_media/features/cinema/cinema_data.dart';
import 'package:miarina_media/features/convert/convert_data.dart';
import 'package:miarina_media/features/convert/convert_screen.dart';
import 'package:miarina_media/features/focus/focus_data.dart';
import 'package:miarina_media/features/get/get_data.dart';
import 'package:miarina_media/features/health/health_data.dart';
import 'package:miarina_media/features/import/import_data.dart';
import 'package:miarina_media/features/library/library_data.dart';
import 'package:miarina_media/features/now_playing/lyrics_view.dart';
import 'package:miarina_media/features/playback/playback.dart';
import 'package:miarina_media/features/playback/playback_memory.dart';
import 'package:miarina_media/features/playback/settings_store.dart';

import 'support/fakes.dart';

// Outils PC › Convertir.

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

class FakeConvertApi implements ConvertApi {
  final added = <(String, String, List<String>, ConvertOptions)>[];
  final _events = StreamController<ConvertJob>.broadcast();
  var jobs_ = <ConvertJob>[];
  bool? startedMulti;
  var stops = 0;
  final removed = <String>[];

  ConvertJob job(String id, String name, String state, {double pct = 0}) =>
      ConvertJob(
        id: id,
        inputs: ['C:\\in\\$name'],
        name: name,
        category: 'video',
        target: 'mp4',
        source: SourceInfo(
          size: BigInt.from(96783155),
          width: 1280,
          height: 720,
          kbps: 417,
          durationSecs: 1811,
          totalSecs: 1811,
        ),
        state: state,
        percent: pct,
        outPath: state == 'done' ? 'C:\\out\\$name.mp4' : null,
        outSize: state == 'done' ? BigInt.from(52 * 1024 * 1024) : null,
        error: null,
      );

  void emit(ConvertJob j) {
    jobs_ = [for (final x in jobs_) x.id == j.id ? j : x];
    _events.add(j);
  }

  @override
  Future<List<ConvertJob>> add(
    String category,
    String target,
    List<String> inputs,
    ConvertOptions options,
  ) async {
    added.add((category, target, inputs, options));
    final made = [
      for (final i in inputs)
        job(
          'j${jobs_.length}-${i.split('\\').last}',
          i.split('\\').last,
          'waiting',
        ),
    ];
    jobs_ = [...jobs_, ...made];
    return made;
  }

  @override
  Future<List<ConvertJob>> jobs() async => jobs_;

  @override
  Future<void> start({required bool multi}) async => startedMulti = multi;

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> remove(String id) async => removed.add(id);

  @override
  Future<void> clear() async => jobs_ = [];

  @override
  Stream<ConvertJob> events() => _events.stream;

  @override
  String defaultDir() => r'C:\Users\Hery\Videos\Miarina\Converti';
}

void main() {
  late FakeConvertApi api;
  late StreamController<List<String>> drops;

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaEngineProvider.overrideWithValue(FakeEngine()),
          libraryApiProvider.overrideWithValue(FakeLibraryApi(const [])),
          cinemaApiProvider.overrideWithValue(FakeCinemaApi(const [])),
          focusApiProvider.overrideWithValue(FakeFocusApi()),
          indexerApiProvider.overrideWithValue(FakeIndexerApi()),
          healthApiProvider.overrideWithValue(FakeHealthApi()),
          getApiProvider.overrideWithValue(FakeGetApi()),
          convertApiProvider.overrideWithValue(api),
          convertFilePickerProvider.overrideWithValue(
            (_, _) async => [r'C:\in\Film.mkv', r'C:\in\Clip.mp4'],
          ),
          droppedFilesProvider.overrideWith((_) => drops.stream),
          desktopShellProvider.overrideWithValue(true),
          settingsStoreProvider.overrideWithValue(
            FakeSettingsStore()..values['onboardingDone'] = true,
          ),
          lyricsLoaderProvider.overrideWithValue((_) async => null),
          playbackStoreProvider.overrideWithValue(FakePlaybackStore()),
          initialRouteProvider.overrideWithValue(Routes.convert),
        ],
        child: const MiarinaApp(),
      ),
    );
    await settle(tester);
  }

  setUp(() {
    api = FakeConvertApi();
    drops = StreamController<List<String>>.broadcast();
  });
  tearDown(() => drops.close());

  testWidgets('Convertir: files take their output, one changes, run, done', (
    tester,
  ) async {
    await pumpApp(tester);
    // The workspace of its own (proposition B).
    expect(find.text('Outils PC'), findsOneWidget);
    expect(find.text('La liste est vide'), findsOneWidget);

    await tester.tap(find.text('Ajouter des fichiers').first);
    await settle(tester);
    var (cat, target, inputs, o) = api.added.single;
    expect((cat, target), ('video', 'mp4'));
    expect(inputs, [r'C:\in\Film.mkv', r'C:\in\Clip.mp4']);
    expect((o.quality, o.height), ('source', 0));
    expect(o.outDir, r'C:\Users\Hery\Videos\Miarina\Converti');
    expect(find.text('MKV · 1280 × 720 · 417 kbit/s'), findsOneWidget);
    expect(find.text('En attente'), findsNWidgets(2));

    // The first file's output, in the chooser.
    final first = api.jobs_.first;
    await tester.tap(find.text('MP4 · Source').first);
    await settle(tester);
    expect(find.text('Identique à la source'), findsOneWidget);
    await tester.tap(find.text('HD 720p'));
    await settle(tester);
    expect(api.removed, [first.id]);
    (cat, target, inputs, o) = api.added.last;
    expect(inputs, [r'C:\in\Film.mkv']);
    expect((target, o.quality, o.height), ('mp4', 'high', 720));
    expect(find.text('MP4 · 720p'), findsWidgets);
    // It kept its place: Film first.
    final rows = tester
        .widgetList<Text>(find.textContaining(RegExp(r'^(Film|Clip)')))
        .map((w) => w.data)
        .toList();
    expect(rows.first, 'Film.mkv');

    await tester.tap(find.text('Convertir').last);
    await settle(tester);
    expect(api.startedMulti, isTrue);
    expect(find.text('Arrêter'), findsOneWidget);
    final film = api.jobs_.lastWhere((j) => j.name == 'Film.mkv');
    api.emit(api.job(film.id, film.name, 'converting', pct: 62));
    await settle(tester);
    expect(find.text('62%'), findsOneWidget);
    expect(find.text('Conversion…'), findsOneWidget);
    for (final j in List.of(api.jobs_)) {
      api.emit(api.job(j.id, j.name, 'done'));
    }
    await settle(tester);
    expect(find.textContaining('Terminé'), findsNWidgets(2));
    expect(find.text('Conversion terminée'), findsOneWidget);

    // Remove the selected one; clear the list.
    await tester.tap(find.text('Clip.mp4').first);
    await settle(tester);
    await tester.tap(find.text('Retirer'));
    await settle(tester);
    expect(api.removed.last, isNot(first.id));
    await tester.tap(find.text('Vider'));
    await settle(tester);
    expect(find.text('La liste est vide'), findsOneWidget);
  });

  testWidgets('Tout convertir en MP3; files no tool takes are left out', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Ajouter des fichiers').first);
    await settle(tester);
    // « Tout convertir en », below: the sound of the videos.
    await tester.tap(find.text('MP4 · Source').last);
    await settle(tester);
    await tester.tap(find.text('Audio'));
    await settle(tester);
    await tester.tap(find.text('Haute qualité'));
    await settle(tester);
    final retargeted = api.added.skip(1).toList();
    expect(retargeted.length, 2);
    for (final (cat, target, _, o) in retargeted) {
      expect((cat, target, o.audioKbps), ('audio', 'mp3', 320));
    }

    drops.add([r'C:\in\notes.txt', r'C:\in\song.flac']);
    await settle(tester);
    final (cat, target, inputs, _) = api.added.last;
    expect((cat, target), ('audio', 'mp3'));
    expect(inputs, [r'C:\in\song.flac']);
    expect(
      find.text('Fichiers ignorés (type non pris en charge) : 1'),
      findsOneWidget,
    );
  });

  testWidgets('Compresser from the rail: AV1, a size aimed at; 3GP sizes', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Compresser').first);
    await settle(tester);
    await tester.tap(find.text('Ajouter des fichiers').first);
    await settle(tester);
    expect(find.text('AV1'), findsOneWidget);
    await tester.tap(find.text('Ajouter à la liste (2)'));
    await settle(tester);
    var (_, target, _, o) = api.added.last;
    expect(
      (target, o.codec, o.quality, o.targetMb),
      ('compress', 'av1', 'medium', 0),
    );

    await tester.tap(find.text('Ajouter des fichiers').first);
    await settle(tester);
    await tester.tap(find.text('Taille maximale'));
    await tester.tap(find.text('H.264'));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('compress-size')), '200');
    await tester.tap(find.text('Ajouter à la liste (2)'));
    await settle(tester);
    (_, target, _, o) = api.added.last;
    expect((o.codec, o.targetMb), ('h264', 200));

    // Back to Convertir (the rail's item, under its caption): a file's
    // chooser offers 3GP for small phones.
    await tester.tap(find.text('Convertir').at(1));
    await settle(tester);
    await tester.tap(find.text('Vider'));
    await settle(tester);
    await tester.tap(find.text('Ajouter des fichiers').first);
    await settle(tester);
    await tester.tap(find.text('MP4 · Source').first);
    await settle(tester);
    await tester.tap(find.text('3GP').last);
    await settle(tester);
    expect(find.text('144p'), findsOneWidget, reason: 'small phones');
  });

  testWidgets('Découper: files dropped open its settings, videos only', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Découper').first);
    await settle(tester);
    drops.add([r'C:\in\a.mp4', r'C:\in\notes.txt']);
    await settle(tester);
    expect(find.text('a.mp4'), findsOneWidget);
    expect(find.text('notes.txt'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('cut-from')), '00:00:05');
    await tester.enterText(find.byKey(const ValueKey('cut-to')), '00:00:20');
    await tester.tap(find.text('Ajouter à la liste (1)'));
    await settle(tester);
    final (_, target, inputs, o) = api.added.single;
    expect(target, 'cut');
    expect(inputs, [r'C:\in\a.mp4']);
    expect((o.fromMs.toInt(), o.toMs.toInt()), (5000, 20000));
  });
}

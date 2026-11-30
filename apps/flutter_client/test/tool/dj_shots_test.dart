// Screenshots of the DJ familial screen (v2) with fictional titles and
// synthetic waves, to compare with the mockup
// (design/design_handoff_dj_familial). No personal music is read.
//
//   $env:MM_DJ_SHOT = "<folder>"; flutter test test/tool/dj_shots_test.dart
//
// Skipped when MM_DJ_SHOT is not set. Writes dj-v2-1440.png and
// dj-v2-1280.png (MM_DJ_LANG=en or mg for the other languages).
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miarina_media/app/malagasy_fallback.dart';
import 'package:miarina_media/design/theme.dart';
import 'package:miarina_media/design/tokens.dart';
import 'package:miarina_media/features/dj/dj_analysis.dart';
import 'package:miarina_media/features/dj/dj_controller.dart';
import 'package:miarina_media/features/dj/dj_mobile_screen.dart';
import 'package:miarina_media/features/dj/dj_screen.dart';
import 'package:miarina_media/features/library/library_data.dart';
import 'package:miarina_media/features/playback/playback.dart';
import 'package:miarina_media/features/playback/settings_store.dart';
import 'package:miarina_media/l10n/app_localizations.dart';
import 'package:miarina_media/src/rust/api/library.dart' show LibraryItem;

import '../support/fakes.dart';

final _out = Platform.environment['MM_DJ_SHOT'];
final _lang = Platform.environment['MM_DJ_LANG'] ?? 'fr';

/// MM_DJ_SCREEN=mobile: the phone screen, landscape then portrait.
final _mobile = Platform.environment['MM_DJ_SCREEN'] == 'mobile';
final _key = GlobalKey();

Future<void> _font(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

/// Music-like synthetic wave: beats at [bpm], phrases, a breakdown.
DjWave _wave(double bpm, int seed, double seconds) {
  final r = math.Random(seed);
  final n = (seconds * 50).round();
  final level = Uint8List(n), core = Uint8List(n);
  final beat = 60 / bpm;
  for (var f = 0; f < n; f++) {
    final t = f / 50;
    final phase = (t % beat) / beat;
    final phrase = (t / (beat * 32)).floor();
    final quiet = phrase % 4 == 3 ? .45 : 1.0;
    final kick = math.exp(-phase * 7);
    final body = .35 + .25 * math.sin(t * 1.3 + seed) + r.nextDouble() * .15;
    final l = ((.25 + .6 * kick + body * .4) * quiet).clamp(0.0, 1.0);
    final hat = ((t * 2 / beat) % 1) < .12 ? .9 : .2 + r.nextDouble() * .2;
    level[f] = (l * 255).round();
    core[f] = (math.min(l, l * hat * (.6 + kick)) * 255).round();
  }
  return DjWave(fps: 50, level: level, core: core);
}

void main() {
  for (final size
      in _mobile
          ? const [Size(892, 412), Size(412, 892)]
          : const [Size(1440, 900), Size(1280, 800)]) {
    testWidgets('dj v2 shot ${size.width.round()}', (tester) async {
      if (_out == null) return;
      await tester.runAsync(() async {
        await _font('Manrope', 'assets/fonts/Manrope-Variable.ttf');
        await _font('JetBrainsMono', 'assets/fonts/JetBrainsMono-Variable.ttf');
        await _font('PhosphorRegular', 'assets/icons/Phosphor.ttf');
        await _font(
          'MaterialIcons',
          r'C:\apps\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf',
        );
      });
      final dir = Directory.systemTemp.createTempSync('mm-dj-shot');
      addTearDown(() {
        try {
          dir.deleteSync(recursive: true);
        } on FileSystemException {
          // Still held by the test process: the system cleans it later.
        }
      });
      final titles = [
        ('Rivotra mahery', 'Nosy Be Collective', 120.0),
        ('Soleil de dimanche', 'Les Cousins Ravel', 122.0),
        ('Mora mora', 'Tsiky Band', 118.0),
        ('La valse de Mamie', 'Orchestre du Village', 92.0),
        ('Danse des lampions', 'Fanfare Lumière', 124.0),
        ('Tonga soa', 'Mahery & Fils', 126.0),
        ('Petit bal du samedi', 'Les Cousins Ravel', 116.0),
        ('Salegy an-dakana', 'Ambanja Groove', 132.0),
        ('Comptine électrique', 'Kids Disco Club', 0.0),
        ('Lambada des copains', 'Tropic Family', 119.0),
      ];
      final items = <LibraryItem>[
        for (var i = 0; i < titles.length; i++)
          () {
            final f = File('${dir.path}${Platform.pathSeparator}t$i.mp3')
              ..writeAsBytesSync([i]);
            return LibraryItem(
              id: i + 1,
              title: titles[i].$1,
              path: f.path,
              isVideo: false,
              durationSecs: 200.0 + i * 13,
              artist: titles[i].$2,
              album: 'Album',
              format: 'MP3',
              missing: false,
              favorite: false,
              plays: 0,
            );
          }(),
      ];
      final decks = [FakeEngine(), FakeEngine()];
      var index = 0;
      final container = ProviderContainer(
        overrides: [
          djSupportedProvider.overrideWithValue(true),
          djEngineFactoryProvider.overrideWithValue(() => decks[index++]),
          djDecoderProvider.overrideWith((ref) async => 'ffmpeg'),
          djWaveDirProvider.overrideWith(
            (ref) async => '${dir.path}${Platform.pathSeparator}waves',
          ),
          djAnalyserProvider.overrideWithValue((decoder, path, {cancel}) async {
            final i = items.indexWhere((t) => t.path == path);
            final bpm = titles[i].$3;
            final wave = _wave(bpm == 0 ? 100 : bpm, i, 240);
            return (
              analysis: DjAnalysis(
                bpm: bpm == 0 ? null : bpm,
                confidence: i == 3 || i == 9 ? .4 : .9,
                energy: .05 + (i * 37 % 10) / 50,
                waveform: [
                  for (var k = 0; k < 500; k++)
                    wave.level[k * wave.length ~/ 500] / 255,
                ],
                seconds: 240,
                beatOffset: .12,
              ),
              wave: wave,
            );
          }),
          djWaveProvider.overrideWith(
            (ref, id) async => _wave(
              titles[id - 1].$3 == 0 ? 100 : titles[id - 1].$3,
              id - 1,
              240,
            ),
          ),
          libraryApiProvider.overrideWithValue(FakeLibraryApi(items)),
          settingsStoreProvider.overrideWithValue(FakeSettingsStore()),
          mediaEngineProvider.overrideWithValue(FakeEngine()),
        ],
      );
      addTearDown(container.dispose);
      // Start the session (library, analysis: real files) in real time.
      final dj = await tester.runAsync(() async {
        final dj = container.read(djProvider.notifier);
        for (
          var i = 0;
          i < 200 && container.read(djProvider).analyses.length < items.length;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        return dj;
      });
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
            key: _key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildMmTheme(MmColors.dark),
              locale: Locale(_lang),
              localizationsDelegates: [
                L10n.delegate,
                ...GlobalMaterialLocalizations.delegates,
                ...malagasyFallbacks,
              ],
              supportedLocales: L10n.supportedLocales,
              home: Scaffold(
                body: _mobile ? const DjMobileScreen() : const DjScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await dj!.load(0, items[0]);
        await dj.load(1, items[1]);
        dj.enqueue(items[4]);
        dj.enqueue(items[5]);
        dj.enqueue(items[2]);
        await dj.toggle(0);
        decks[0].emit(
          decks[0].current.copyWith(position: const Duration(seconds: 38)),
        );
      });
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.runAsync(() async {
        final b =
            _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await b.toImage();
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$_out/dj-${_mobile ? 'mobile' : 'v2'}-$_lang-${size.width.round()}.png',
        ).writeAsBytes(png!.buffer.asUint8List());
      });
      if (_mobile) {
        Future<void> shot(String name) => tester.runAsync(() async {
          final b =
              _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await b.toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$_out/dj-mobile-$_lang-$name.png')
              .writeAsBytes(png!.buffer.asUint8List());
        });
        await tester.tap(find.byIcon(Icons.tune_rounded).first);
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await shot('${size.width.round()}-tune');
        if (size.width > size.height) {
          await tester.tap(find.byIcon(Icons.queue_music_rounded));
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          await shot('${size.width.round()}-library');
        }
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
    });
  }
}

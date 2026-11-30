// DJ familial on a real Android device (prototype, lot DJ-L06). Generated
// sounds only (no personal music):
//
//   flutter test integration_test/dj_android_test.dart -d <device> \
//     --dart-define=MM_DJ_ANDROID=true
//
// Prints its measurements (analysis time, positions, drift between the two
// decks, tempo ratio) for docs/lots/DJ-familial-implementation.md.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:miarina_media/engine/media_engine.dart';
import 'package:miarina_media/features/dj/dj_android.dart';
import 'package:miarina_media/features/dj/dj_controller.dart';
import 'package:miarina_media/features/library/library_data.dart';
import 'package:miarina_media/features/playback/playback.dart';
import 'package:miarina_media/features/playback/settings_store.dart';
import 'package:miarina_media/src/rust/api/library.dart';
import 'package:path_provider/path_provider.dart';

/// A 16-bit mono WAV: [lead] s of silence, then a decaying tone and a noise
/// click on every beat of [bpm], for [seconds].
File _wav(String path, double bpm, {double lead = .5, int seconds = 30}) {
  const rate = 44100;
  final n = rate * seconds;
  final bytes = ByteData(44 + n * 2);
  void tag(int at, String v) {
    for (var i = 0; i < v.length; i++) {
      bytes.setUint8(at + i, v.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  bytes.setUint32(4, 36 + n * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  bytes
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  tag(36, 'data');
  bytes.setUint32(40, n * 2, Endian.little);
  final period = 60 / bpm;
  final r = math.Random(3);
  for (var i = 0; i < n; i++) {
    final t = i / rate;
    var v = 0.0;
    if (t >= lead) {
      final since = (t - lead) % period;
      if (since < .05) {
        v = math.sin(2 * math.pi * 220 * t) * .6 * (1 - since / .05);
        if (since < .008) v += (r.nextDouble() * 2 - 1) * .3;
      }
    }
    bytes.setInt16(44 + i * 2, (v.clamp(-1, 1) * 32767).round(), Endian.little);
  }
  return File(path)..writeAsBytesSync(bytes.buffer.asUint8List());
}

Future<void> _wait(bool Function() ok, {int seconds = 10}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!ok() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

class _Store implements SettingsStore {
  final values = <String, Object?>{};
  @override
  Future<Object?> read(String key) async => values[key];
  @override
  Future<void> write(String key, Object? value) async => values[key] = value;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUpAll(() async {
    dir = await (await getTemporaryDirectory()).createTemp('dj-spike');
    _wav('${dir.path}/a120.wav', 120);
    _wav('${dir.path}/b128.wav', 128);
  });

  testWidgets('analysis by the platform decoder', (tester) async {
    if (!Platform.isAndroid) return;
    final watch = Stopwatch()..start();
    final (:analysis, :wave) = await analyseAndroid(
      'android',
      '${dir.path}/a120.wav',
    );
    // ignore: avoid_print
    print(
      'DJ-ANDROID analyse ${watch.elapsedMilliseconds} ms: '
      'bpm ${analysis.bpm} conf ${analysis.confidence} '
      'stab ${analysis.stability} lufs ${analysis.lufs} '
      'peak ${analysis.truePeak} start ${analysis.startAt} '
      'end ${analysis.endAt} beats ${wave.beats.length}',
    );
    expect(analysis.bpm, closeTo(120, .5));
    expect(analysis.confidence, greaterThan(.5));
    expect(analysis.startAt, closeTo(.5, .03));
    expect(analysis.lufs, isNotNull);
    expect(wave.beats.length, inInclusiveRange(55, 62));
  });

  testWidgets('two decks at once: focus, drift, tempo, pause', (tester) async {
    if (!Platform.isAndroid) return;
    final a = AndroidDjDeck(0), b = AndroidDjDeck(1);
    addTearDown(() async {
      await a.dispose();
      await b.dispose();
      await djAndroidReleaseFocus();
    });
    expect(await djAndroidClaimFocus(), isTrue);
    await a.open(MediaSource.file('${dir.path}/a120.wav'), autoplay: false);
    await b.open(MediaSource.file('${dir.path}/b128.wav'), autoplay: false);
    await _wait(
      () =>
          a.current.duration > Duration.zero &&
          b.current.duration > Duration.zero,
    );
    await a.setVolume(.5);
    await b.setVolume(.5);
    await a.play();
    await b.play();
    await _wait(() => a.current.isPlaying && b.current.isPlaying);
    expect(a.current.isPlaying && b.current.isPlaying, isTrue);
    await Future<void>.delayed(const Duration(seconds: 4));
    final pa = a.current.position, pb = b.current.position;
    final drift = (pa - pb).inMilliseconds;
    // ignore: avoid_print
    print('DJ-ANDROID after 4 s: A $pa, B $pb, drift $drift ms');
    expect(pa.inMilliseconds, inInclusiveRange(3300, 4700));
    expect(drift.abs(), lessThan(300));

    // Tempo +6 % on B: it runs 1.06 times as fast as A.
    await b.setSpeed(1.06);
    // The audio already buffered plays at the old speed: measure once the
    // new one is heard (the first run, measured at once, read 1.035).
    await Future<void>.delayed(const Duration(seconds: 1));
    final a0 = a.current.position, b0 = b.current.position;
    await Future<void>.delayed(const Duration(seconds: 6));
    final ratio =
        (b.current.position - b0).inMilliseconds /
        (a.current.position - a0).inMilliseconds;
    // ignore: avoid_print
    print('DJ-ANDROID tempo ratio B/A ${ratio.toStringAsFixed(3)}');
    expect(ratio, closeTo(1.06, .03));

    await a.pause();
    await b.pause();
    await _wait(() => !a.current.isPlaying && !b.current.isPlaying);
    expect(a.current.isPlaying || b.current.isPlaying, isFalse);
  });

  testWidgets('Auto DJ goes from A to B on the phone', (tester) async {
    if (!Platform.isAndroid) return;
    LibraryItem item(int id, String name) => LibraryItem(
      id: id,
      title: name,
      path: '${dir.path}/$name.wav',
      isVideo: false,
      durationSecs: 30,
      format: 'WAV',
      missing: false,
      favorite: false,
      plays: 0,
    );
    final tracks = [item(1, 'a120'), item(2, 'b128')];
    final container = ProviderContainer(
      overrides: [
        djSupportedProvider.overrideWithValue(true),
        libraryApiProvider.overrideWithValue(_Library(tracks)),
        settingsStoreProvider.overrideWithValue(_Store()),
        mediaEngineProvider.overrideWithValue(null),
      ],
    );
    addTearDown(container.dispose);
    final dj = container.read(djProvider.notifier);
    await _wait(() => container.read(djProvider).library.length == 2);
    // Both analysed first: the fade then ends with the last sound.
    await _wait(
      () => container.read(djProvider).analyses.length == 2,
      seconds: 30,
    );
    dj.fadeLength(4);
    dj.enqueue(tracks[0]);
    dj.enqueue(tracks[1]);
    await dj.auto(true);
    await _wait(() => container.read(djProvider).decks[0].snapshot.isPlaying);
    // Straight to the end of A: the transition starts.
    await dj.seek(0, const Duration(seconds: 22));
    await dj.auto(true);
    await _wait(() => container.read(djProvider).transitioning, seconds: 15);
    expect(container.read(djProvider).transitioning, isTrue);
    await _wait(
      () =>
          container.read(djProvider).crossfader == 1 &&
          !container.read(djProvider).transitioning,
      seconds: 15,
    );
    final s = container.read(djProvider);
    // ignore: avoid_print
    print(
      'DJ-ANDROID auto: crossfader ${s.crossfader}, '
      'A playing ${s.decks[0].snapshot.isPlaying}, '
      'B playing ${s.decks[1].snapshot.isPlaying}',
    );
    expect(s.crossfader, 1);
    expect(s.decks[1].snapshot.isPlaying, isTrue);
    expect(s.decks[0].snapshot.isPlaying, isFalse);
    await dj.release();
  });
}

/// The two generated tracks as the library.
class _Library implements LibraryApi {
  _Library(this.items);
  final List<LibraryItem> items;

  @override
  Future<LibraryPage> tracks({
    required String search,
    required bool favoritesOnly,
    required int offset,
    required int limit,
    String? album,
    String? artist,
    bool recent = false,
    TrackSort sort = TrackSort.title,
    bool reverse = false,
    DateTime? addedSince,
    bool neverPlayed = false,
    bool hiRes = false,
  }) async => LibraryPage(
    items: offset == 0 ? items : const [],
    total: BigInt.from(items.length),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

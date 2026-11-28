import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miarina_media/engine/media_engine.dart';
import 'package:miarina_media/features/online/native_online.dart';
import 'package:miarina_media/features/online/online_data.dart';
import 'package:miarina_media/features/online/online_playback.dart';
import 'package:miarina_media/src/rust/api/online.dart' show OnlineTrack;

class FakeNative implements NativeOnline {
  FakeNative({this.fail});

  final OnlineFailure? fail;
  final calls = <String>[];

  @override
  Future<List<OnlineTrack>> search(String query, {int limit = 20}) async {
    calls.add('search $query $limit');
    if (fail case final f?) throw f;
    return const [
      OnlineTrack(
        videoId: 'AwzMlI1WyQY',
        title: 'Agrad - ANY HO ANY',
        channel: 'Agrad Officiel',
        durationSecs: 229,
      ),
    ];
  }

  @override
  Future<NativeStream> resolve(
    String videoId, {
    bool clip = false,
    bool fresh = false,
  }) async {
    calls.add('resolve $videoId clip=$clip fresh=$fresh');
    if (fail case final f?) throw f;
    return NativeStream(
      Uri.parse('https://rr1.googlevideo.com/videoplayback?id=$videoId'),
      clip ? 'application/x-mpegURL' : 'audio/mp4',
    );
  }
}

void main() {
  ProviderContainer containerWith(NativeOnline native) {
    final c = ProviderContainer(
      overrides: [nativeOnlineProvider.overrideWithValue(native)],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('the in-app extractor answers: its results and stream', () async {
    final native = FakeNative();
    final c = containerWith(native);
    final tracks = await c.read(onlineApiProvider).search('agrad', limit: 5);
    expect(tracks.single.channel, 'Agrad Officiel');
    final source = await c
        .read(onlineStreamsProvider)
        .resolve(MediaSource(onlineSourceUri('AwzMlI1WyQY')), 'AwzMlI1WyQY');
    expect(source.stream?.host, 'rr1.googlevideo.com');
    expect(source.mimeType, 'audio/mp4');
    expect(native.calls, [
      'search agrad 5',
      'resolve AwzMlI1WyQY clip=false fresh=false',
    ]);
  });

  test(
    'it fails: yt-dlp is tried (here absent, so its failure shows)',
    () async {
      final native = FakeNative(
        fail: const OnlineFailure(OnlineFailureKind.blocked, 'check'),
      );
      final c = containerWith(native);
      await expectLater(
        c
            .read(onlineStreamsProvider)
            .resolve(
              MediaSource(onlineSourceUri('AwzMlI1WyQY')),
              'AwzMlI1WyQY',
            ),
        throwsA(
          isA<OnlineFailure>().having(
            (f) => f.kind,
            'kind',
            OnlineFailureKind.tools,
          ),
        ),
      );
    },
  );

  test('canceled: not tried again with yt-dlp', () async {
    var fallback = 0;
    await expectLater(
      nativeFirst<int>(
        () async => throw const OnlineFailure(OnlineFailureKind.canceled),
        () async => ++fallback,
      ),
      throwsA(isA<OnlineFailure>()),
    );
    expect(fallback, 0);
    expect(await nativeFirst<int>(null, () async => 7), 7);
    expect(
      await nativeFirst<int>(
        () async => throw const OnlineFailure(OnlineFailureKind.network),
        () async => 9,
      ),
      9,
    );
  });
}

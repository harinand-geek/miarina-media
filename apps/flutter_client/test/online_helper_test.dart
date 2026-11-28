import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miarina_media/features/online/online_data.dart';
import 'package:miarina_media/features/online/online_helper.dart';

/// Talks to the real helper over the network: run with
/// MM_ONLINE_HELPER set to the folder holding runtime/bin/javaw.exe and lib/.
void main() {
  final root = Platform.environment['MM_ONLINE_HELPER'];
  test(
    'search and streams through the Java helper',
    () async {
      final lib = Directory('$root/lib');
      final helper = HelperOnline(
        '$root/runtime/bin/javaw.exe',
        [
          for (final f in lib.listSync())
            if (f.path.endsWith('.jar')) f.path,
        ].join(';'),
        idle: const Duration(seconds: 2),
      );
      final watch = Stopwatch()..start();
      final tracks = await helper.search('agrad', limit: 5);
      expect(tracks, isNotEmpty);
      expect(tracks.first.thumbnail, startsWith('https://i.ytimg.com/vi/'));
      final first = await helper.resolve(tracks.first.videoId);
      expect(first.url.host, endsWith('googlevideo.com'));
      expect(first.mime, 'audio/mp4');
      // ignore: avoid_print
      print('search + first stream: ${watch.elapsedMilliseconds} ms');
      await expectLater(
        helper.resolve('xxxxxxxxxxx'),
        throwsA(isA<OnlineFailure>()),
      );
      // Stopped when idle, started again when needed.
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(helper.waiting, 0);
      final again = await helper.resolve(tracks.first.videoId);
      expect(again.url.host, endsWith('googlevideo.com'), reason: 'restarted');
    },
    skip: root == null ? 'set MM_ONLINE_HELPER to run' : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../src/rust/api/online.dart' show OnlineTrack;
import 'online_data.dart' show OnlineFailure, OnlineFailureKind;
import 'online_helper.dart';

/// Online listening found by NewPipeExtractor (Android: NewPipeOnline.kt in
/// the app's process; Windows: online_helper.dart; decision 0013): 2 to 4 s per stream instead of 15 to 30 s with yt-dlp.
/// yt-dlp stays the fallback when this fails.
@immutable
class NativeStream {
  const NativeStream(this.url, this.mime);

  final Uri url;
  final String? mime;
}

abstract interface class NativeOnline {
  /// Throws an [OnlineFailure].
  Future<List<OnlineTrack>> search(String query, {int limit = 20});

  /// Throws an [OnlineFailure]. [clip]: the video with its sound.
  Future<NativeStream> resolve(
    String videoId, {
    bool clip = false,
    bool fresh = false,
  });
}

class NewPipeOnline implements NativeOnline {
  static const _channel = MethodChannel('org.miarina.media/newpipe');

  static OnlineFailure _failure(Object e) {
    if (e is OnlineFailure) return e;
    if (e is PlatformException) {
      final kind = OnlineFailureKind.values.firstWhere(
        (k) => k.name == e.code,
        orElse: () => OnlineFailureKind.other,
      );
      return OnlineFailure(kind, e.message ?? '');
    }
    return OnlineFailure(OnlineFailureKind.other, '$e');
  }

  @override
  Future<List<OnlineTrack>> search(String query, {int limit = 20}) async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('search', {
        'query': query,
        'limit': limit,
      });
      return [
        for (final r in raw ?? const <Object?>[])
          if (r is Map &&
              r['videoId'] is String &&
              r['title'] is String &&
              r['durationSecs'] is num)
            OnlineTrack(
              videoId: r['videoId'] as String,
              title: r['title'] as String,
              channel: r['channel'] as String?,
              durationSecs: (r['durationSecs'] as num).toDouble(),
              thumbnail: r['thumbnail'] as String?,
            ),
      ];
    } catch (e) {
      throw _failure(e);
    }
  }

  @override
  Future<NativeStream> resolve(
    String videoId, {
    bool clip = false,
    bool fresh = false,
  }) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'resolve',
        {'videoId': videoId, 'clip': clip, 'fresh': fresh},
      );
      final url = raw?['url'];
      if (url is! String || !url.startsWith('https://')) {
        throw const OnlineFailure(OnlineFailureKind.unavailable, 'no stream');
      }
      return NativeStream(Uri.parse(url), raw?['mime'] as String?);
    } catch (e) {
      throw _failure(e);
    }
  }
}

/// Android: in the app's process; Windows: the helper shipped in
/// tools/online (none in a development build: yt-dlp only).
final nativeOnlineProvider = Provider<NativeOnline?>((_) {
  if (Platform.isAndroid) return NewPipeOnline();
  if (Platform.isWindows) return HelperOnline.find();
  return null;
});

/// Tries [native] first, then [fallback] (yt-dlp), unless the request was
/// canceled; the fallback's own failure is the one shown.
Future<T> nativeFirst<T>(
  Future<T> Function()? native,
  Future<T> Function() fallback,
) async {
  if (native != null) {
    try {
      return await native();
    } on OnlineFailure catch (f) {
      if (f.kind == OnlineFailureKind.canceled) rethrow;
      debugPrint('online: in-app extractor failed (${f.kind.name}), yt-dlp');
    }
  }
  return fallback();
}

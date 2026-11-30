import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../engine/media_engine.dart';
import 'dj_analysis.dart';

/// DJ familial on Android (prototype, lot DJ-L06): the two decks are
/// ExoPlayers of `DjAudioChannel`; one audio focus for the session.
const _methods = MethodChannel('org.miarina.media/dj');
const _events = EventChannel('org.miarina.media/dj/events');

Stream<Map<String, Object?>>? _shared;
Stream<Map<String, Object?>> get _stream => _shared ??= _events
    .receiveBroadcastStream()
    .where((e) => e is Map)
    .map((e) => (e as Map).cast<String, Object?>())
    .asBroadcastStream();

/// Session events of the platform: `focusLost` (a call, another app),
/// `focusGained`, `noisy` (headphones unplugged). Both decks are already
/// paused when they arrive.
Stream<String> djAndroidSessionEvents() => _stream
    .map((e) => e['type'])
    .where((t) => t is String && t != 'deck')
    .cast<String>();

/// Takes the audio focus for the whole session (false: refused, e.g.
/// during a call).
Future<bool> djAndroidClaimFocus() async =>
    await _methods.invokeMethod<bool>('claim') ?? false;

Future<void> djAndroidReleaseFocus() => _methods.invokeMethod<void>('release');

/// Keeps the phone's screen on while a party plays (no foreground service
/// yet: with the screen off, the system could stop the music).
Future<void> djAndroidKeepScreenOn(bool on) async {
  try {
    await _methods.invokeMethod<void>('keepScreenOn', {'on': on});
  } on MissingPluginException {
    // Not on a phone (tests, captures).
  }
}

/// One deck, as the DJ controller drives the Windows mpv engines.
class AndroidDjDeck implements MediaEngine {
  AndroidDjDeck(this.deck) {
    _sub = _stream.listen((e) {
      if (e['type'] != 'deck' || e['deck'] != deck) return;
      final error = e['error'] as Map?;
      _emit(
        PlaybackSnapshot(
          status:
              PlaybackStatus.values.asNameMap()[e['status']] ??
              PlaybackStatus.idle,
          source: e['item'] == null ? null : _state.source,
          position: Duration(
            milliseconds: (e['positionMs'] as num?)?.toInt() ?? 0,
          ),
          duration: Duration(
            milliseconds: (e['durationMs'] as num?)?.toInt() ?? 0,
          ),
          volume: (e['volume'] as num?)?.toDouble() ?? _state.volume,
          speed: (e['speed'] as num?)?.toDouble() ?? _state.speed,
          error: error == null ? null : PlaybackError('${error['message']}'),
        ),
      );
    });
  }

  final int deck;
  late final StreamSubscription<Map<String, Object?>> _sub;
  final _controller = StreamController<PlaybackSnapshot>.broadcast();
  PlaybackSnapshot _state = const PlaybackSnapshot();

  void _emit(PlaybackSnapshot s) {
    _state = s;
    if (!_controller.isClosed) _controller.add(s);
  }

  Future<void> _call(String method, [Map<String, Object?> args = const {}]) =>
      _methods.invokeMethod<void>(method, {'deck': deck, ...args});

  @override
  EngineCapabilities get capabilities => const EngineCapabilities(
    video: false,
    speed: true,
    audioTrackSelection: false,
    embeddedSubtitles: false,
    externalSubtitles: false,
    assSubtitles: false,
    chapters: false,
    equalizer: false,
    backgroundPlayback: true,
    audioOutputs: false,
    exclusiveAudio: false,
    sidecarSubtitles: false,
    subtitleLanguage: false,
    frameStep: false,
    normalization: false,
    gapless: false,
    crossfade: false,
    abLoop: false,
    audioDelay: false,
    subtitleTiming: false,
    videoFrame: false,
    hardwareDecoding: false,
    skipSilence: false,
    voiceBoost: false,
  );

  @override
  PlaybackSnapshot get current => _state;

  @override
  Stream<PlaybackSnapshot> get snapshots => _controller.stream;

  @override
  Future<void> open(
    MediaSource media, {
    bool autoplay = true,
    Duration? startAt,
  }) async {
    final uri = media.playable;
    // The source is known at once: the controller compares it with the
    // deck's title.
    _emit(_state.copyWith(source: media, status: PlaybackStatus.loading));
    await _call('open', {
      'uri': uri.isScheme('file') ? uri.toFilePath() : uri.toString(),
      'autoplay': autoplay,
      'startMs': startAt?.inMilliseconds,
    });
  }

  @override
  Future<void> play() => _call('play');

  @override
  Future<void> pause() => _call('pause');

  @override
  Future<void> stop() => _call('stop');

  @override
  Future<void> seek(Duration position) =>
      _call('seek', {'ms': position.inMilliseconds});

  /// A linear amplitude, as the mixer computes it (ExoPlayer's volume).
  @override
  Future<void> setVolume(double value) =>
      _call('setVolume', {'value': value.clamp(0.0, 1.0)});

  @override
  Future<void> setSpeed(double value) => _call('setSpeed', {'value': value});

  @override
  Future<void> dispose() async {
    await _sub.cancel();
    await _controller.close();
    await _call('dispose');
  }

  // Not used by the DJ decks: audio only.
  @override
  Widget buildVideoView({BoxFit fit = BoxFit.contain, double? aspectRatio}) =>
      const SizedBox.shrink();
  @override
  Future<void> setRepeatMode(RepeatSetting mode) async {}
  @override
  Future<void> selectAudioTrack(String trackId) async {}
  @override
  Future<void> selectSubtitleTrack(String? trackId) async {}
  @override
  Future<void> loadExternalSubtitle(Uri uri) async {}
  @override
  Future<void> setSubtitleEnabled(bool enabled) async {}
  @override
  Future<bool?> setEqualizer(List<double>? gainsDb) async => null;
  @override
  Future<List<AudioOutput>> audioOutputs() async => const [];
  @override
  Future<void> frameStep() async {}
  @override
  Future<void> applyPreferences(EnginePreferences preferences) async {}
  @override
  Future<void> setVideoEnabled(bool on) async {}
  @override
  Future<void> setSpeechAids({
    required bool skipSilence,
    required bool voiceBoost,
  }) async {}
  @override
  Future<void> setAbLoop(Duration? a, Duration? b) async {}
  @override
  Future<void> setAudioDelay(Duration delay) async {}
  @override
  Future<void> setSubtitleDelay(Duration delay) async {}
  @override
  Future<void> setSubtitleScale(double scale) async {}
  @override
  Future<String?> hardwareDecoder() async => null;
  @override
  Future<void> prepareNext(
    MediaSource? next, {
    Duration crossfade = Duration.zero,
  }) async {}
}

/// Android analysis: the platform decoder (MediaCodec, files and content
/// URIs) gives the same envelopes as FFmpeg on Windows; the analysis itself
/// is the same Dart code, in an isolate. [cancel] stops the decode at once.
Future<({DjAnalysis analysis, DjWave wave})> analyseAndroid(
  String decoder,
  String path, {
  Future<void>? cancel,
}) async {
  unawaited(cancel?.then((_) => _methods.invokeMethod<void>('cancelAnalysis')));
  final Map raw;
  try {
    raw =
        await _methods.invokeMethod<Map>('analyse', {'uri': path}) ?? const {};
  } on PlatformException catch (e) {
    throw FormatException(e.message ?? 'Fichier non décodable');
  }
  List<double> list(Object? v) => v is Float32List
      ? List<double>.from(v)
      : v is List
      ? [for (final x in v) (x as num).toDouble()]
      : const [];
  final bands = DjBands(
    full: list(raw['full']),
    low: list(raw['low']),
    mid: list(raw['mid']),
    high: list(raw['high']),
  );
  final lufs = (raw['lufs'] as num?)?.toDouble();
  final peak = (raw['peak'] as num?)?.toDouble();
  return Isolate.run(() => analyseBands(bands, lufs: lufs, truePeak: peak));
}

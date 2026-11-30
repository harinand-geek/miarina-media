import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../engine/media_engine.dart';
import '../../engine/mpv_engine.dart';
import '../../src/rust/api/library.dart';
import '../import/import_data.dart';
import '../library/library_data.dart';
import '../playback/audio_owner.dart';
import '../playback/playback.dart';
import '../playback/settings_store.dart';

import 'package:path_provider/path_provider.dart';

import 'dj_analysis.dart';
import 'dj_android.dart';
import 'dj_model.dart';

/// Windows; Android only in builds with `--dart-define=MM_DJ_ANDROID=true`
/// (prototype, lot DJ-L06: the phone screen awaits its mockup).
final djSupportedProvider = Provider<bool>(
  (ref) =>
      Platform.isWindows ||
      (Platform.isAndroid && const bool.fromEnvironment('MM_DJ_ANDROID')),
);

/// The two decks: libmpv on Windows, ExoPlayers on Android.
final djEngineFactoryProvider = Provider<MediaEngine Function()>((ref) {
  if (Platform.isAndroid) {
    var next = 0;
    return () => AndroidDjDeck(next++ % 2);
  }
  return MpvEngine.new;
});

/// FFmpeg of the Miarina tools on Windows; the platform decoder on Android.
final djDecoderProvider = FutureProvider<String?>(
  (ref) =>
      Platform.isAndroid ? Future.value('android') : findDjDecoder(toolsDir()),
);

/// How an amplitude becomes an engine volume: mpv's volume is cubic,
/// ExoPlayer's linear.
final djVolumeCurveProvider = Provider<double Function(double gain)>(
  (ref) => Platform.isAndroid
      ? (g) => g.clamp(0.0, 1.0).toDouble()
      : djVolumeForGain,
);

/// The session's hold on the audio output where the platform arbitrates it
/// (Android's audio focus); null on Windows.
class DjPlatformSession {
  const DjPlatformSession({
    required this.claim,
    required this.release,
    required this.events,
  });
  final Future<bool> Function() claim;
  final Future<void> Function() release;

  /// `focusLost`, `focusGained`, `noisy`.
  final Stream<String> events;
}

final djPlatformSessionProvider = Provider<DjPlatformSession?>(
  (ref) => Platform.isAndroid
      ? DjPlatformSession(
          claim: djAndroidClaimFocus,
          release: djAndroidReleaseFocus,
          events: djAndroidSessionEvents(),
        )
      : null,
);

/// The audio output is taken (a call): nothing plays.
class DjFocusRefused implements Exception {
  const DjFocusRefused();
}

/// Folder of the fine waves (derived data, safe to clear): the local, not
/// roaming, application data on Windows. Null where there is none.
final djWaveDirProvider = FutureProvider<String?>((ref) async {
  if (Platform.isAndroid) {
    final cache = await getApplicationCacheDirectory();
    return '${cache.path}${Platform.pathSeparator}dj-waves';
  }
  final local = Platform.isWindows
      ? Platform.environment['LOCALAPPDATA']
      : null;
  if (local == null || local.isEmpty) return null;
  final sep = Platform.pathSeparator;
  return '$local$sep$appId${sep}dj-waves';
});

/// Decodes and analyses one file (FFmpeg in an isolate); [cancel] stops
/// it at once. Tests answer it.
typedef DjAnalyser = Future<({DjAnalysis analysis, DjWave wave})> Function(
  String decoder,
  String path, {
  Future<void>? cancel,
});

final djAnalyserProvider = Provider<DjAnalyser>(
  (ref) => Platform.isAndroid ? analyseAndroid : analyseFile,
);

/// Bound of the wave cache: about 1,300 four-minute tracks.
const djWaveCacheBytes = 256 * 1024 * 1024;

String djWavePath(String dir, int trackId) =>
    '$dir${Platform.pathSeparator}$trackId.mmdw';

/// The fine wave of one track, read only while something shows it (the
/// decks). Null until the track is analysed, or when its file is gone.
final djWaveProvider = FutureProvider.autoDispose.family<DjWave?, int>((
  ref,
  trackId,
) async {
  final dir = await ref.watch(djWaveDirProvider.future);
  if (dir == null) return null;
  try {
    return await readWaveFile(djWavePath(dir, trackId));
  } on FileSystemException {
    return null;
  }
});
final djProvider = NotifierProvider<DjController, DjState>(DjController.new);

/// Session lives beyond the screen. Native engines are lazy, so visiting the
/// library does not allocate two audio outputs. Commands are serialised.
class DjController extends Notifier<DjState> implements DjAudioOwner {
  List<MediaEngine>? _engines;
  final _subscriptions = <StreamSubscription<PlaybackSnapshot>>[];
  Future<void> _commands = Future.value();
  Future<void> _writes = Future.value();
  Timer? _timer;
  Timer? _saveTimer;
  Timer? _checkpoint;
  bool _disposed = false, _ticking = false;
  bool _restored = false;
  int _generation = 0, _analysisGeneration = 0;
  DateTime? _fadeStart;
  int _fadeFrom = 0;
  double _fadeLength = 8;
  int? _preparedId;

  /// Tracked beats (ms) of the loaded tracks, from their wave files.
  final _beats = <int, List<int>>{};
  final _resume = <int>{};

  /// History entry of each deck's occurrence, and whether it was counted
  /// as played.
  final _deckEntry = <int?>[null, null];
  final _counted = [false, false];
  int _historyId = 0;

  /// General pause during Auto DJ (DJ-17): the automation and the
  /// transition wait; [_fadeElapsed] is how far the fade had gone.
  bool _paused = false;
  double? _fadeElapsed;

  /// Titles to analyse before the others (re-analysis asked), and the ones
  /// the running pass has seen.
  final _priority = <int>[];
  final _done = <int>{};
  Completer<void>? _cancelCurrent;

  /// Changes when the analysis cache is cleared: every record is redone.
  int _epoch = 0;

  /// Session records: the first session keeps the key it always had.
  static const sessionKey = 'dj.session.v1';
  static const sessionsKey = 'dj.sessions.v1';
  static const prefsKey = 'dj.prefs.v1';
  static String keyFor(String id) =>
      id == djDefaultSession ? sessionKey : '$sessionKey.$id';

  @override
  DjState build() {
    ref.onDispose(() {
      _disposed = true;
      _generation++;
      _analysisGeneration++;
      _timer?.cancel();
      _saveTimer?.cancel();
      _checkpoint?.cancel();
      for (final s in _subscriptions) {
        unawaited(s.cancel());
      }
      for (final engine in _engines ?? <MediaEngine>[]) {
        unawaited(engine.dispose());
      }
    });
    final platform = ref.read(djPlatformSessionProvider);
    final platformEvents = platform?.events.listen(_onPlatformEvent);
    ref.onDispose(() => platformEvents?.cancel());
    unawaited(Future<void>.microtask(_restore));
    return const DjState();
  }

  Future<void> _restore() async {
    try {
      final api = ref.read(libraryApiProvider);
      final tracks = <LibraryItem>[];
      // Bounded pages rather than one huge bridge response.
      for (var offset = 0; offset < 10000; offset += 250) {
        final page = await api.tracks(
          search: '',
          favoritesOnly: false,
          offset: offset,
          limit: 250,
        );
        tracks.addAll(page.items.where((t) => !t.isVideo));
        if (page.items.length < 250) break;
      }
      final store = ref.read(settingsStoreProvider);
      final index = await store.read(sessionsKey);
      final prefs = await store.read(prefsKey);
      final corrections = await store.read('dj.bpmOverrides.v1');
      if (_disposed) return;
      if (_restored) {
        state = state.copy(library: tracks, busy: false);
        unawaited(analyseLibrary());
        return;
      }
      _restored = true;
      final sessions = index is Map && index['list'] is List
          ? [for (final e in index['list'] as List) ?DjSessionInfo.fromJson(e)]
          : <DjSessionInfo>[];
      final current = index is Map && index['current'] is String
          ? index['current'] as String
          : djDefaultSession;
      final known = sessions.where((x) => x.id == current).firstOrNull;
      final id = known?.id ?? djDefaultSession;
      final raw = await store.read(keyFor(id));
      if (_disposed) return;
      final byId = {for (final t in tracks) t.id: t};
      _epoch = prefs is Map && prefs['epoch'] is int
          ? prefs['epoch'] as int
          : 0;
      state = _withSession(
        state.copy(
          library: tracks,
          sessionId: id,
          sessionName: known?.name ?? '',
          sessions: sessions.isEmpty
              ? [
                  DjSessionInfo(
                    id: djDefaultSession,
                    name: '',
                    updated: DateTime.now(),
                  ),
                ]
              : sessions,
          // Display and background choices belong to the app, not a
          // session (the first session held the background choice).
          backgroundAnalysis: prefs is Map
              ? prefs['backgroundAnalysis'] != false
              : !(raw is Map && raw['backgroundAnalysis'] == false),
          showWaves: !(prefs is Map && prefs['showWaves'] == false),
          showJogs: !(prefs is Map && prefs['showJogs'] == false),
        ),
        raw,
        byId,
      );
      state = state.copy(
        library: tracks,
        bpmOverrides: {
          if (corrections is Map)
            for (final entry in corrections.entries)
              if (int.tryParse(entry.key.toString()) != null &&
                  entry.value is num &&
                  (entry.value as num).isFinite &&
                  (entry.value as num) >= 30 &&
                  (entry.value as num) <= 300)
                int.parse(entry.key.toString()): (entry.value as num)
                    .toDouble(),
        },
        busy: false,
      );
      // Analysis starts automatically on authorised library files; no audio plays.
      unawaited(analyseLibrary());
    } catch (_) {
      if (!_disposed) {
        state = state.copy(
          busy: false,
          message: const DjMessage(DjNotice.libraryFailed),
        );
      }
    }
  }

  /// [base] with the session record [raw] applied: decks as bookmarks (no
  /// engine opens a file), queue, history, exclusions and settings, every
  /// value bounded and references to absent titles dropped.
  DjState _withSession(DjState base, Object? raw, Map<int, LibraryItem> byId) {
    final r = raw is Map ? raw : const {};
    List<LibraryItem> items(Object? ids) => ids is List
        ? [
            for (final id in ids)
              if (byId[id] != null) byId[id]!,
          ]
        : [];
    Set<int> ids(Object? v) => v is List
        ? {
            for (final x in v)
              if (x is int) x,
          }
        : {};
    final history = r['history'] is List
        ? [
            for (final e in r['history'] as List)
              if (DjHistoryEntry.fromJson(e) case final h?)
                if (byId.containsKey(h.trackId)) h,
          ]
        : <DjHistoryEntry>[];
    _historyId = history.fold(0, (m, h) => math.max(m, h.id));
    final queue = items(r['queue']);
    final scope = r['analysisScope'];
    return base.copy(
      decks: [
        for (var i = 0; i < 2; i++)
          _restoreDeck(
            r['decks'] is List && (r['decks'] as List).length > i
                ? (r['decks'] as List)[i]
                : null,
            byId,
          ),
      ],
      crossfader: _number(r['crossfader'], 0, 0, 1),
      queue: queue,
      lockedNext: queue.isNotEmpty && r['lockedNext'] == true,
      played: ids(r['played']),
      excluded: ids(r['excluded']),
      excludedArtists: r['excludedArtists'] is List
          ? {
              for (final a in r['excludedArtists'] as List)
                if (a is String && a.trim().isNotEmpty) a.trim().toLowerCase(),
            }
          : {},
      history: history,
      master: _number(r['master'], .8, 0, 1),
      complement: r['complement'] == true,
      analysisScope: scope is String && scope.isNotEmpty ? scope : null,
      clearAnalysisScope: !(scope is String && scope.isNotEmpty),
      fadeSeconds: _number(r['fade'], 8, 2, 20),
      auto: false,
      transitioning: false,
      clearTransitionSeconds: true,
      clearPrepared: true,
      sessionPaused: false,
      autoSuspended: false,
      clearMessage: true,
    );
  }

  Future<void> refreshLibrary() => _restore();

  /// Overrides are separate from measured results: reanalysis never erases them
  /// and a BPM correction does not grant beat-grid/synchronisation confidence.
  Future<void> correctBpm(int id, double? bpm) async {
    if (bpm != null && (!bpm.isFinite || bpm < 30 || bpm > 300)) {
      throw ArgumentError('Le BPM doit être compris entre 30 et 300.');
    }
    final next = {...state.bpmOverrides};
    if (bpm == null) {
      next.remove(id);
    } else {
      next[id] = bpm;
    }
    state = state.copy(bpmOverrides: next);
    final store = ref.read(settingsStoreProvider);
    _writes = _writes
        .then(
          (_) => store.write('dj.bpmOverrides.v1', {
            for (final entry in next.entries) entry.key.toString(): entry.value,
          }),
        )
        .catchError((Object e) {
          if (!_disposed) {
            state = state.copy(message: const DjMessage(DjNotice.bpmNotSaved));
          }
        });
    await _writes;
  }

  static double _number(
    Object? value,
    double fallback,
    double min,
    double max,
  ) => value is num && value.toDouble().isFinite
      ? value.toDouble().clamp(min, max)
      : fallback;

  DjDeck _restoreDeck(Object? raw, Map<int, LibraryItem> tracks) {
    if (raw is! Map || tracks[raw['id']] == null) return const DjDeck();
    final track = tracks[raw['id']]!;
    final duration = ((track.durationSecs ?? 0) * 1000).round();
    final limit = duration > 0 ? duration.toDouble() : 86400000.0;
    return DjDeck(
      track: track,
      volume: _number(raw['volume'], 1, 0, 1),
      cue: Duration(milliseconds: _number(raw['cueMs'], 0, 0, limit).round()),
      snapshot: PlaybackSnapshot(
        status: PlaybackStatus.paused,
        position: Duration(
          milliseconds: _number(raw['positionMs'], 0, 0, limit).round(),
        ),
        duration: Duration(milliseconds: duration),
        speed: _number(raw['speed'], 1, .94, 1.06),
      ),
    );
  }

  void _save() {
    if (_disposed) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), _writeNow);
  }

  /// Writes the session, the list of sessions and the app's DJ choices.
  Future<void> _writeNow() {
    if (_disposed) return _writes;
    _saveTimer?.cancel();
    final store = ref.read(settingsStoreProvider);
    final now = DateTime.now();
    final sessions = [
      for (final x in state.sessions)
        x.id == state.sessionId
            ? DjSessionInfo(id: x.id, name: state.sessionName, updated: now)
            : x,
      if (!state.sessions.any((x) => x.id == state.sessionId))
        DjSessionInfo(
          id: state.sessionId,
          name: state.sessionName,
          updated: now,
        ),
    ];
    final index = {
      'current': state.sessionId,
      'list': [for (final x in sessions) x.toJson()],
    };
    final prefs = {
      'backgroundAnalysis': state.backgroundAnalysis,
      'showWaves': state.showWaves,
      'showJogs': state.showJogs,
      'epoch': _epoch,
    };
    final history = state.history.length > 200
        ? state.history.sublist(state.history.length - 200)
        : state.history;
    final key = keyFor(state.sessionId);
    {
      final data = {
        'name': state.sessionName,
        'queue': state.queue.map((t) => t.id).toList(),
        'lockedNext': state.lockedNext,
        'played': state.played.toList(),
        'excluded': state.excluded.toList(),
        'excludedArtists': state.excludedArtists.toList(),
        'history': [for (final h in history) h.toJson()],
        'master': state.master,
        'complement': state.complement,
        'analysisScope': state.analysisScope,
        'fade': state.fadeSeconds,
        'crossfader': state.crossfader,
        'decks': [
          for (final deck in state.decks)
            {
              'id': deck.track?.id,
              'positionMs': deck.snapshot.position.inMilliseconds,
              'cueMs': deck.cue.inMilliseconds,
              'speed': deck.snapshot.speed,
              'volume': deck.volume,
            },
        ],
      };
      _writes = _writes
          .then((_) => store.write(key, data))
          .then((_) => store.write(sessionsKey, index))
          .then((_) => store.write(prefsKey, prefs))
          .then((_) {
            if (!_disposed) {
              state = state.copy(savedAt: DateTime.now(), sessions: sessions);
            }
          })
          .catchError((Object e) {
            if (!_disposed) {
              state = state.copy(
                message: const DjMessage(DjNotice.sessionNotSaved),
              );
            }
          });
    }
    return _writes;
  }

  // ── Named sessions (DJ-15) ─────────────────────────────────────────────

  /// Starts a new, empty session named [name]; the current one is saved
  /// and the decks stop.
  Future<void> newSession(String name) async {
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    await _leaveSession();
    if (_disposed) return;
    final title = name.trim();
    state = _withSession(
      state.copy(
        sessionId: id,
        sessionName: title,
        sessions: [
          ...state.sessions,
          DjSessionInfo(id: id, name: title, updated: DateTime.now()),
        ],
      ),
      {'master': state.master, 'fade': state.fadeSeconds},
      const {},
    );
    await _writeNow();
    unawaited(_restartAnalysis());
  }

  /// Resumes the saved session [id], paused (no sound starts).
  Future<void> switchSession(String id) async {
    if (id == state.sessionId) return;
    final info = state.sessions.where((x) => x.id == id).firstOrNull;
    if (info == null) return;
    await _leaveSession();
    final raw = await ref.read(settingsStoreProvider).read(keyFor(id));
    if (_disposed) return;
    final byId = {for (final t in state.library) t.id: t};
    state = _withSession(
      state.copy(sessionId: id, sessionName: info.name),
      raw,
      byId,
    );
    await _writeNow();
    unawaited(_restartAnalysis());
  }

  void renameSession(String name) {
    final title = name.trim();
    if (title.isEmpty) return;
    state = state.copy(sessionName: title);
    _save();
  }

  /// Forgets a saved session other than the current one.
  Future<void> deleteSession(String id) async {
    if (id == state.sessionId) return;
    state = state.copy(
      sessions: state.sessions.where((x) => x.id != id).toList(),
    );
    await ref.read(settingsStoreProvider).write(keyFor(id), null);
    await _writeNow();
  }

  /// Stops the decks and the automation, saves, forgets deck state.
  Future<void> _leaveSession() async {
    _cancelAuto(manual: false);
    await _run(() async {
      for (final e in _engines ?? <MediaEngine>[]) {
        await e.pause();
      }
    });
    _resume.clear();
    _setPrepared(null);
    _deckEntry
      ..[0] = null
      ..[1] = null;
    _counted
      ..[0] = false
      ..[1] = false;
    await _writeNow();
    await _writes;
  }

  Future<void> _run(Future<void> Function() command) {
    final task = _commands.then((_) async {
      if (!_disposed) await command();
    });
    _commands = task.catchError((Object e) {
      if (!_disposed) {
        _cancelAuto();
        state = state.copy(
          message: e is DjFocusRefused
              ? const DjMessage(DjNotice.focusRefused)
              : DjMessage(DjNotice.actionFailed, '$e'),
        );
      }
    });
    return _commands;
  }

  Future<void> _ensureEngines() async {
    if (_engines != null) return;
    if (!ref.read(djSupportedProvider)) {
      throw StateError('DJ audio disponible sur Windows');
    }
    final factory = ref.read(djEngineFactoryProvider);
    _engines = [factory(), factory()];
    for (var i = 0; i < 2; i++) {
      final index = i;
      await _engines![i].setVideoEnabled(false);
      await _engines![i].setRepeatMode(RepeatSetting.off);
      _subscriptions.add(
        _engines![i].snapshots.listen((snapshot) {
          if (_disposed) return;
          // A restored deck is a bookmark until explicitly opened. Events
          // from a different/empty native source must not erase that bookmark.
          final expected = state.decks[index].track;
          if (expected != null &&
              snapshot.source?.uri != Uri.file(expected.path)) {
            return;
          }
          // An engine repeats its error in every later snapshot (a volume
          // change of the mix pushes one): it is acted on once.
          final newError =
              snapshot.error != null &&
              state.decks[index].snapshot.error == null;
          _deck(index, state.decks[index].copy(snapshot: snapshot));
          final track = state.decks[index].track;
          // Heard: audible for 10 s (a silent preload never counts).
          if (track != null &&
              snapshot.isPlaying &&
              snapshot.volume > .01 &&
              snapshot.position >= const Duration(seconds: 10) &&
              !_counted[index]) {
            _counted[index] = true;
            state = state.copy(played: {...state.played, track.id});
            _mark(index, track.id, DjHistoryStatus.played);
            _save();
          }
          if (newError) {
            if (track != null) _mark(index, track.id, DjHistoryStatus.error);
            _cancelAuto();
            state = state.copy(
              message: DjMessage(DjNotice.audioError, index == 0 ? 'A' : 'B'),
            );
          }
        }),
      );
    }
    _timer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      if (!_ticking && !_disposed) {
        _ticking = true;
        unawaited(_run(_tick).whenComplete(() => _ticking = false));
      }
    });
    _checkpoint = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_disposed && state.playing) _save();
    });
  }

  /// A call, another app or unplugged headphones (Android): both decks are
  /// already paused; the session pauses as a whole (Auto DJ and a running
  /// transition wait) and says why. Nothing resumes by itself (§13.2).
  void _onPlatformEvent(String type) {
    if (_disposed || (type != 'focusLost' && type != 'noisy')) return;
    if (!state.playing && !state.auto) return;
    unawaited(
      pauseAll().then((_) {
        if (_disposed) return;
        state = state.copy(
          message: DjMessage(
            type == 'noisy' ? DjNotice.headphones : DjNotice.interrupted,
          ),
        );
      }),
    );
  }

  /// Sets the status of deck [index]'s occurrence of [trackId], or starts
  /// one.
  void _mark(int index, int trackId, DjHistoryStatus status) {
    final entryId = _deckEntry[index];
    final history = [...state.history];
    final at = entryId == null
        ? -1
        : history.lastIndexWhere(
            (h) => h.id == entryId && h.trackId == trackId,
          );
    if (at >= 0) {
      history[at] = history[at].withStatus(status);
    } else {
      final entry = DjHistoryEntry(
        id: ++_historyId,
        trackId: trackId,
        at: DateTime.now(),
        status: status,
        deck: index,
      );
      history.add(entry);
      _deckEntry[index] = entry.id;
    }
    if (history.length > 300) history.removeRange(0, history.length - 300);
    state = state.copy(history: history);
  }

  void _deck(int index, DjDeck deck) {
    final decks = [...state.decks];
    decks[index] = deck;
    state = state.copy(decks: decks);
  }

  /// Stops the automation. A [manual] action on the decks while Auto DJ
  /// runs leaves the banner that offers to resume it (DJ-12).
  void _cancelAuto({bool manual = true}) {
    _generation++;
    _fadeStart = null;
    _paused = false;
    _fadeElapsed = null;
    final suspended = manual && state.auto;
    state = state.copy(
      auto: false,
      transitioning: false,
      clearTransitionSeconds: true,
      sessionPaused: false,
      autoSuspended: suspended ? true : null,
      message: suspended ? const DjMessage(DjNotice.autoSuspended) : null,
    );
  }

  /// The banner's close button.
  void dismissMessage() =>
      state = state.copy(clearMessage: true, autoSuspended: false);

  void _setPrepared(int? id) {
    final previous = _preparedId;
    if (id == null && previous != null) {
      for (var i = 0; i < 2; i++) {
        final entry = _deckEntry[i];
        if (entry == null || state.decks[i].snapshot.isPlaying) continue;
        final h = state.history.where((h) => h.id == entry).firstOrNull;
        if (h != null &&
            h.trackId == previous &&
            h.status == DjHistoryStatus.preloaded) {
          _mark(i, previous, DjHistoryStatus.skipped);
        }
      }
    }
    _preparedId = id;
    if (state.prepared != id) {
      state = state.copy(prepared: id, clearPrepared: id == null);
    }
  }

  Future<void> _claim() async {
    final platform = ref.read(djPlatformSessionProvider);
    if (platform != null && !await platform.claim()) {
      throw const DjFocusRefused();
    }
    ref.read(djAudioOwnerProvider.notifier).set(this);
    final ordinary = ref.read(mediaEngineProvider);
    await ordinary?.prepareNext(null);
    await ordinary?.pause();
  }

  Future<void> _load(int index, LibraryItem track) async {
    await _ensureEngines();
    _deckEntry[index] = null;
    _counted[index] = false;
    _deck(index, state.decks[index].copy(loading: true));
    try {
      await _engines![index].setVolume(0);
      await _engines![index].open(
        MediaSource.file(track.path, title: track.title),
        autoplay: false,
      );
      await _engines![index].pause();
      await _engines![index].setSpeed(1);
      // Ready on the first sound: the cue skips a silent start.
      final start = state.analyses[track.id]?.startAt ?? 0;
      final cue = start > .25
          ? Duration(milliseconds: (start * 1000).round())
          : Duration.zero;
      if (cue > Duration.zero) await _engines![index].seek(cue);
      unawaited(_readBeats(track.id));
      _deck(
        index,
        DjDeck(track: track, snapshot: _engines![index].current, cue: cue),
      );
      await _gains();
    } finally {
      if (!_disposed) _deck(index, state.decks[index].copy(loading: false));
    }
  }

  /// Tracked beats of [id] from its wave file, kept for the eight last
  /// loaded titles.
  Future<void> _readBeats(int id) async {
    if (_beats.containsKey(id)) return;
    try {
      final dir = await ref.read(djWaveDirProvider.future);
      if (dir == null || _disposed) return;
      final wave = await readWaveFile(djWavePath(dir, id));
      if (wave != null && !_disposed) {
        if (_beats.length > 8) _beats.remove(_beats.keys.first);
        _beats[id] = wave.beats;
      }
    } on FileSystemException {
      // No beats: the fade starts on the computed instant.
    }
  }

  /// Loads [track] on a deck. A playing deck is never replaced silently:
  /// without [replace] (the confirmation of the screen) it is refused.
  Future<void> load(int index, LibraryItem track, {bool replace = false}) {
    _cancelAuto();
    if (!state.autoSuspended) state = state.copy(clearMessage: true);
    return _run(() async {
      if (replace && state.decks[index].snapshot.isPlaying) {
        await _engines?[index].pause();
      }
      if (state.decks[index].snapshot.isPlaying &&
          _engines?[index].current.isPlaying != false) {
        state = state.copy(message: const DjMessage(DjNotice.pauseDeckFirst));
        return;
      }
      _setPrepared(null);
      await _load(index, track);
      _save();
    });
  }

  Future<void> _ready(int index) async {
    final saved = state.decks[index];
    if (saved.track == null) return;
    await _ensureEngines();
    if (_engines![index].current.source?.uri == Uri.file(saved.track!.path)) {
      return;
    }
    await _load(index, saved.track!);
    final duration = _engines![index].current.duration;
    final target =
        duration > Duration.zero && saved.snapshot.position > duration
        ? duration
        : saved.snapshot.position;
    await _engines![index].seek(target);
    await _engines![index].setSpeed(saved.snapshot.speed);
    _deck(
      index,
      state.decks[index].copy(
        cue: saved.cue,
        volume: saved.volume,
        snapshot: _engines![index].current,
      ),
    );
    await _gains();
  }

  Future<void> toggle(int index) {
    _cancelAuto();
    return _run(() async {
      if (state.decks[index].track == null) return;
      await _ready(index);
      if (state.decks[index].snapshot.isPlaying) {
        await _engines![index].pause();
      } else {
        await _claim();
        await _gains();
        await _engines![index].play();
      }
      _save();
    });
  }

  Future<void> seek(int index, Duration position) {
    _cancelAuto();
    return _run(() async {
      await _ready(index);
      await _engines?[index].seek(position);
      _save();
    });
  }

  void setCue(int index) {
    _deck(
      index,
      state.decks[index].copy(cue: state.decks[index].snapshot.position),
    );
    _save();
  }

  Future<void> cue(int index) => seek(index, state.decks[index].cue);
  Future<void> tempo(int index, double speed) {
    _cancelAuto();
    return _run(() async {
      await _ready(index);
      await _engines?[index].setSpeed(speed.clamp(.94, 1.06));
      _save();
    });
  }

  Future<void> crossfade(double value) {
    _cancelAuto();
    state = state.copy(crossfader: value.clamp(0, 1));
    _save();
    return _run(_gains);
  }

  Future<void> volume(int index, double value) {
    _deck(index, state.decks[index].copy(volume: value.clamp(0, 1)));
    _save();
    return _run(_gains);
  }

  Future<void> master(double value) {
    state = state.copy(master: value.clamp(0, 1));
    _save();
    return _run(_gains);
  }

  Future<void> _gains() async {
    if (_engines == null) return;
    final gains = djDeckGains(state);
    final curve = ref.read(djVolumeCurveProvider);
    for (var i = 0; i < 2; i++) {
      await _engines![i].setVolume(curve(gains[i]));
    }
  }

  void enqueue(LibraryItem track) {
    if (track.missing ||
        state.excluded.contains(track.id) ||
        state.artistExcluded(track)) {
      state = state.copy(
        message: DjMessage(
          track.missing
              ? DjNotice.fileMissing
              : state.artistExcluded(track)
              ? DjNotice.artistExcluded
              : DjNotice.titleExcluded,
        ),
      );
      return;
    }
    state = state.copy(queue: [...state.queue, track]);
    _save();
  }

  void remove(int index) {
    final queue = [...state.queue]..removeAt(index);
    state = state.copy(
      queue: queue,
      lockedNext: index == 0 || queue.isEmpty ? false : null,
    );
    _setPrepared(null);
    _generation++;
    _save();
  }

  /// Reorders the queue. A locked next title keeps its place: nothing is
  /// moved above it; moving it unlocks it.
  void move(int from, int to) {
    final queue = [...state.queue];
    final item = queue.removeAt(from);
    var target = to;
    if (state.lockedNext && from != 0 && target == 0) target = 1;
    queue.insert(target.clamp(0, queue.length), item);
    state = state.copy(
      queue: queue,
      lockedNext: state.lockedNext && from != 0 ? true : false,
    );
    _setPrepared(null);
    _generation++;
    _save();
  }

  /// Locks (or unlocks) the first title of the queue as the next one.
  void lockNext(bool on) {
    if (state.queue.isEmpty) return;
    state = state.copy(lockedNext: on);
    _save();
  }

  void exclude(LibraryItem track) {
    final queue = state.queue.where((t) => t.id != track.id).toList();
    state = state.copy(
      excluded: {...state.excluded, track.id},
      queue: queue,
      lockedNext: state.queue.isNotEmpty && state.queue.first.id == track.id
          ? false
          : null,
    );
    _setPrepared(null);
    _generation++;
    _save();
  }

  /// Sets an artist aside for this session (DJ-14): out of the queue, the
  /// suggestions and Auto DJ; favourites are untouched.
  void excludeArtist(LibraryItem track) {
    final artist = track.artist?.trim().toLowerCase();
    if (artist == null || artist.isEmpty) return;
    final excluded = {...state.excludedArtists, artist};
    bool by(LibraryItem t) => t.artist?.trim().toLowerCase() == artist;
    final queue = state.queue.where((t) => !by(t)).toList();
    state = state.copy(
      excludedArtists: excluded,
      queue: queue,
      lockedNext: state.queue.isNotEmpty && by(state.queue.first)
          ? false
          : null,
    );
    _setPrepared(null);
    _generation++;
    _save();
  }

  void clearHistory() {
    state = state.copy(
      played: {},
      excluded: {},
      excludedArtists: {},
      history: [],
    );
    _save();
  }

  void setDisplay({bool? waves, bool? jogs}) {
    state = state.copy(showWaves: waves, showJogs: jogs);
    _save();
  }

  void complement(bool on) {
    state = state.copy(complement: on);
    _save();
  }

  void fadeLength(double value) {
    state = state.copy(fadeSeconds: value.clamp(2, 20));
    _save();
  }

  LibraryItem? _candidate() {
    final available = state.queue
        .where(
          (track) =>
              !track.missing &&
              !state.excluded.contains(track.id) &&
              !state.artistExcluded(track),
        )
        .toList();
    if (available.length != state.queue.length) {
      final firstKept =
          available.isNotEmpty &&
          state.queue.isNotEmpty &&
          available.first.id == state.queue.first.id;
      state = state.copy(
        queue: available,
        lockedNext: firstKept ? null : false,
      );
      _setPrepared(null);
      _save();
    }
    if (state.queue.isNotEmpty) return state.queue.first;
    if (!state.complement) return null;
    // A suggestion already preloaded stays the next title: on its deck it
    // has left the suggestions, and choosing again would swap it at every
    // tick.
    final waiting = state.decks[1 - state.lead].track;
    if (waiting != null &&
        waiting.id == _preparedId &&
        !waiting.missing &&
        !state.excluded.contains(waiting.id) &&
        !state.artistExcluded(waiting) &&
        !state.played.contains(waiting.id)) {
      return waiting;
    }
    final choices = djSuggestions(state);
    return choices.isEmpty ? null : choices.first.track;
  }

  Future<void> auto(bool on) {
    if (!on) {
      _cancelAuto(manual: false);
      return Future.value();
    }
    state = state.copy(autoSuspended: false, clearMessage: true);
    // An empty queue would end the evening with this track: the
    // suggestions take over, and the banner says so (switch back with
    // RESPECTER MA FILE).
    final nothingQueued = state.queue.every(
      (t) =>
          t.missing || state.excluded.contains(t.id) || state.artistExcluded(t),
    );
    if (nothingQueued && !state.complement) {
      state = state.copy(
        complement: true,
        message: const DjMessage(DjNotice.queueEmptyCompleting),
      );
      _save();
    }
    final generation = _generation;
    return _run(() async {
      await _ensureEngines();
      if (state.transitioning) return;
      final lead = state.lead;
      await _ready(lead);
      if (state.decks[lead].track == null) {
        final track = _candidate();
        if (track == null) {
          state = state.copy(message: const DjMessage(DjNotice.addToQueue));
          return;
        }
        await _load(lead, track);
        if (generation != _generation) return;
        _consume(track);
      }
      await _claim();
      if (generation != _generation) return;
      // Resume from a stable single-deck mix, not an abandoned half-fade.
      await _engines![1 - lead].pause();
      state = state.copy(auto: true, crossfader: lead.toDouble());
      await _gains();
      await _engines![lead].play();
    });
  }

  void _consume(LibraryItem track) {
    final queue = [...state.queue];
    var first = false;
    if (queue.isNotEmpty && queue.first.id == track.id) {
      queue.removeAt(0);
      first = true;
    }
    state = state.copy(queue: queue, lockedNext: first ? false : null);
    _save();
  }

  Future<void> _tick() async {
    if (!state.auto || _engines == null || _paused) return;
    final tickGeneration = _generation;
    final lead = state.lead;
    if (_fadeStart != null) {
      final progress =
          DateTime.now().difference(_fadeStart!).inMilliseconds /
          (_fadeLength * 1000);
      final x = progress.clamp(0.0, 1.0);
      state = state.copy(crossfader: _fadeFrom == 0 ? x : 1 - x);
      await _gains();
      if (tickGeneration != _generation || !state.auto) return;
      if (x >= 1) {
        await _engines![_fadeFrom].pause();
        final previous = state.decks[_fadeFrom].track;
        if (previous != null && !_counted[_fadeFrom]) {
          _counted[_fadeFrom] = true;
          _mark(_fadeFrom, previous.id, DjHistoryStatus.played);
        }
        state = state.copy(
          transitioning: false,
          clearTransitionSeconds: true,
          played: {...state.played, if (previous != null) previous.id},
        );
        _fadeStart = null;
        _setPrepared(null);
        _save();
      }
      return;
    }
    final snapshot = state.decks[lead].snapshot;
    if (!snapshot.isPlaying && snapshot.status != PlaybackStatus.ended) return;
    final track = _candidate();
    if (track == null) {
      if (snapshot.status == PlaybackStatus.ended) {
        _cancelAuto(manual: false);
        state = state.copy(message: const DjMessage(DjNotice.endOfSelection));
      }
      return;
    }
    if (_preparedId != track.id) {
      final generation = _generation;
      try {
        await _load(1 - lead, track);
        if (generation != _generation || !state.auto) return;
        _setPrepared(track.id);
        _mark(1 - lead, track.id, DjHistoryStatus.preloaded);
      } catch (_) {
        _mark(1 - lead, track.id, DjHistoryStatus.error);
        _consume(track);
        state = state.copy(
          excluded: {...state.excluded, track.id},
          message: DjMessage(DjNotice.unavailableSkipped, track.title),
        );
        _save();
        return;
      }
    }
    if (snapshot.duration <= Duration.zero) return;
    final analysis = state.analyses[state.decks[lead].track?.id];
    final duration = snapshot.duration.inMilliseconds / 1000;
    final position = snapshot.position.inMilliseconds / 1000;
    final speed = snapshot.speed.clamp(.1, 4);
    var mixOut = djMixOutAt(
      duration: duration,
      fade: state.fadeSeconds,
      endAt: analysis?.endAt,
      outroAt: analysis?.outroAt,
    );
    // A reliable tempo: start on a beat that opens a group of four.
    final beats = _beats[state.decks[lead].track?.id];
    if (beats != null &&
        analysis != null &&
        analysis.confidence >= djReliableConfidence) {
      mixOut = djSnapMixOut(mixOut, beats, startAt: analysis.startAt ?? 0);
    }
    if (position >= mixOut || snapshot.status == PlaybackStatus.ended) {
      // Never longer than what is left to hear.
      final end = math.min(analysis?.endAt ?? duration, duration);
      final left = (end - position) / speed;
      await _startTransition(
        lead,
        track,
        math.max(.25, math.min(state.fadeSeconds, left)),
      );
    }
  }

  Future<void> _startTransition(
    int from,
    LibraryItem track,
    double length,
  ) async {
    final generation = _generation;
    await _claim();
    if (generation != _generation) return;
    await _engines![1 - from].play();
    if (generation != _generation) {
      await _engines![1 - from].pause();
      return;
    }
    _consume(track);
    _fadeFrom = from;
    _fadeLength = length;
    _fadeStart = DateTime.now();
    state = state.copy(
      auto: true,
      transitioning: true,
      transitionSeconds: length,
    );
  }

  @override
  Future<void> next() {
    final generation = _generation;
    return _run(() async {
      if (state.transitioning) return;
      final track = _candidate();
      if (track == null) {
        state = state.copy(message: const DjMessage(DjNotice.queueIsEmpty));
        return;
      }
      final from = state.lead;
      if (state.decks[1 - from].snapshot.isPlaying) {
        state = state.copy(message: const DjMessage(DjNotice.nextDeckPlaying));
        return;
      }
      await _load(1 - from, track);
      if (generation != _generation) return;
      await _startTransition(from, track, state.fadeSeconds);
    });
  }

  /// General pause (DJ-17): both decks stop; Auto DJ and a running
  /// transition wait and go on from there on resume. Starts still in
  /// progress are abandoned.
  @override
  Future<void> pauseAll() {
    _generation++;
    if (state.auto) {
      _paused = true;
      final start = _fadeStart;
      if (start != null) {
        _fadeElapsed = DateTime.now().difference(start).inMilliseconds / 1000;
      }
    }
    return _run(() async {
      _resume.clear();
      for (var i = 0; i < (_engines?.length ?? 0); i++) {
        if (state.decks[i].snapshot.isPlaying) _resume.add(i);
        await _engines![i].pause();
      }
      if (_resume.isNotEmpty || _paused) {
        state = state.copy(
          sessionPaused: true,
          autoSuspended: false,
          message: DjMessage(_paused ? DjNotice.pausedAuto : DjNotice.paused),
        );
      }
      _save();
    });
  }

  @override
  Future<void> toggleSession() async {
    if (state.playing) {
      await pauseAll();
      return;
    }
    await _run(() async {
      if (state.decks.every((deck) => deck.track == null)) return;
      final indices = _resume.isEmpty ? {state.lead} : {..._resume};
      for (final i in indices) {
        await _ready(i);
      }
      await _claim();
      await _gains();
      for (final i in indices) {
        if (state.decks[i].track != null) await _engines![i].play();
      }
      _resume.clear();
      if (_paused) {
        // The fade goes on from where it stopped.
        _paused = false;
        final elapsed = _fadeElapsed;
        if (elapsed != null && _fadeStart != null) {
          _fadeStart = DateTime.now().subtract(
            Duration(milliseconds: (elapsed * 1000).round()),
          );
        }
        _fadeElapsed = null;
      }
      state = state.copy(sessionPaused: false, clearMessage: true);
    });
  }

  @override
  Future<void> release() async {
    await pauseAll();
    if (_disposed) return;
    _cancelAuto(manual: false);
    state = state.copy(sessionPaused: false, clearMessage: true);
    ref.read(djAudioOwnerProvider.notifier).set(null);
    await ref.read(djPlatformSessionProvider)?.release();
    _save();
  }

  /// The session covers only [folder] (null: all the music), from now on.
  Future<void> setAnalysisScope(String? folder) async {
    state = state.copy(
      analysisScope: folder,
      clearAnalysisScope: folder == null,
    );
    _save();
    await _restartAnalysis();
  }

  /// Stops the running pass at once and starts a new one.
  Future<void> _restartAnalysis() async {
    _analysisGeneration++;
    _cancel();
    while (_analysisRunning && !_disposed) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!_disposed) await analyseLibrary();
  }

  void _cancel() {
    final c = _cancelCurrent;
    if (c != null && !c.isCompleted) c.complete();
  }

  /// Analyses [track] again, before anything else (DJ-09).
  Future<void> reanalyse(LibraryItem track) async {
    final store = ref.read(settingsStoreProvider);
    await store.write('dj.analysis.${track.id}', null);
    final dir = await ref.read(djWaveDirProvider.future);
    if (dir != null) {
      try {
        await File(djWavePath(dir, track.id)).delete();
      } on FileSystemException {
        // Already gone.
      }
    }
    if (_disposed) return;
    _beats.remove(track.id);
    state = state.copy(
      analyses: {...state.analyses}..remove(track.id),
      analysisErrors: {...state.analysisErrors}..remove(track.id),
    );
    ref.invalidate(djWaveProvider(track.id));
    _priority
      ..remove(track.id)
      ..insert(0, track.id);
    _done.remove(track.id);
    if (!_analysisRunning) unawaited(analyseLibrary());
  }

  /// Forgets every analysis (fine waves and records) and starts again; the
  /// library and the BPM corrections stay (§7.3).
  Future<void> clearAnalysisCache() async {
    _analysisGeneration++;
    _cancel();
    while (_analysisRunning && !_disposed) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (_disposed) return;
    // A new epoch outdates every record without touching them one by one.
    _epoch++;
    _beats.clear();
    state = state.copy(analyses: {}, analysisErrors: {});
    final dir = await ref.read(djWaveDirProvider.future);
    if (dir != null) await trimWaveCache(dir, 0);
    await _writeNow();
    if (!_disposed) await analyseLibrary();
  }

  void setBackgroundAnalysis(bool on) {
    state = state.copy(backgroundAnalysis: on);
    _save();
  }

  void cancelAnalysis() {
    _analysisGeneration++;
    _cancel();
    state = state.copy(
      analysing: false,
      message: const DjMessage(DjNotice.analysisSuspended),
    );
  }

  /// The next title to analyse (§7.3): the decks, a re-analysis asked, the
  /// locked next title and the queue, the suggestions on screen, then the
  /// session's scope.
  LibraryItem? _nextToAnalyse() {
    final byId = {for (final t in state.library) t.id: t};
    bool fresh(LibraryItem? t) =>
        t != null && !t.isVideo && !_done.contains(t.id);
    for (final d in state.decks) {
      final t = byId[d.track?.id];
      if (fresh(t)) return t;
    }
    for (final id in _priority) {
      if (fresh(byId[id])) return byId[id];
    }
    for (final q in state.queue) {
      final t = byId[q.id];
      if (fresh(t)) return t;
    }
    // Suggestions may predate the library: the library's own entry only.
    for (final s in djLastSuggestions()) {
      final t = byId[s.track.id];
      if (fresh(t)) return t;
    }
    for (final t in state.analysisTracks) {
      if (fresh(t)) return t;
    }
    return null;
  }

  bool _analysisRunning = false;
  Future<void> analyseLibrary() async {
    if (_analysisRunning || _disposed) return;
    _analysisRunning = true;
    final generation = ++_analysisGeneration;
    try {
      final decoder = await ref.read(djDecoderProvider.future);
      if (_disposed || generation != _analysisGeneration) return;
      if (decoder == null) {
        state = state.copy(message: const DjMessage(DjNotice.ffmpegMissing));
        return;
      }
      final store = ref.read(settingsStoreProvider);
      final waveDir = await ref.read(djWaveDirProvider.future);
      final analyse = ref.read(djAnalyserProvider);
      _done.clear();
      int total() => {
        for (final d in state.decks)
          if (d.track != null) d.track!.id,
        ..._priority,
        for (final t in state.queue) t.id,
        for (final t in state.analysisTracks)
          if (!t.isVideo) t.id,
      }.length;
      state = state.copy(analysing: true, analysed: 0, analysisTotal: total());
      while (true) {
        if (_disposed || generation != _analysisGeneration) break;
        // Chosen again for each file: what became urgent goes first.
        final track = _nextToAnalyse();
        if (track == null) break;
        _done.add(track.id);
        _priority.remove(track.id);
        try {
          final stat = await File(track.path).stat();
          if (stat.type != FileSystemEntityType.file) {
            throw const FileSystemException('Fichier absent');
          }
          final fingerprint =
              '${track.path}|${stat.size}|${stat.modified.millisecondsSinceEpoch}|$djAnalysisVersion${_epoch == 0 ? '' : '.$_epoch'}';
          final raw = await store.read('dj.analysis.${track.id}');
          final wavePath = waveDir == null
              ? null
              : djWavePath(waveDir, track.id);
          DjAnalysis analysis;
          if (raw is Map &&
              raw['fingerprint'] == fingerprint &&
              raw['data'] is Map &&
              (wavePath == null || await File(wavePath).exists())) {
            analysis = DjAnalysis.fromJson(raw['data'] as Map);
          } else {
            final cancel = _cancelCurrent = Completer<void>();
            final result = await analyse(
              decoder,
              track.path,
              cancel: cancel.future,
            );
            analysis = result.analysis;
            if (_disposed || generation != _analysisGeneration) break;
            // The wave first: a record never points to a missing wave.
            if (wavePath != null) {
              try {
                await writeWaveFile(wavePath, result.wave);
                ref.invalidate(djWaveProvider(track.id));
                // A title loaded before its analysis gets its beats now.
                _beats.remove(track.id);
                if (state.decks.any((d) => d.track?.id == track.id)) {
                  unawaited(_readBeats(track.id));
                }
              } on FileSystemException {
                // No cache: the decks show the overview instead.
              }
            }
            await store.write('dj.analysis.${track.id}', {
              'fingerprint': fingerprint,
              'data': analysis.toJson(),
            });
          }
          if (_disposed || generation != _analysisGeneration) break;
          state = state.copy(
            analyses: {...state.analyses, track.id: analysis},
            analysisErrors: {...state.analysisErrors}..remove(track.id),
          );
        } catch (_) {
          if (_disposed || generation != _analysisGeneration) break;
          state = state.copy(
            analysisErrors: {
              ...state.analysisErrors,
              track.id: 'Analyse indisponible',
            },
          );
        }
        if (!_disposed && generation == _analysisGeneration) {
          state = state.copy(
            analysed: state.analysed + 1,
            analysisTotal: math.max(total(), state.analysed + 1),
          );
        }
      }
    } finally {
      _analysisRunning = false;
      if (!_disposed && generation == _analysisGeneration) {
        state = state.copy(analysing: false);
      }
      final dir = _disposed
          ? null
          : await ref.read(djWaveDirProvider.future).catchError((_) => null);
      if (dir != null) {
        unawaited(trimWaveCache(dir, djWaveCacheBytes).catchError((_) {}));
      }
    }
  }
}

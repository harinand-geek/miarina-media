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
import 'dj_analysis.dart';
import 'dj_model.dart';

final djSupportedProvider = Provider<bool>((ref) => Platform.isWindows);
final djEngineFactoryProvider = Provider<MediaEngine Function()>(
  (ref) => MpvEngine.new,
);
final djDecoderProvider = FutureProvider<String?>(
  (ref) => findDjDecoder(toolsDir()),
);

/// Folder of the fine waves (derived data, safe to clear): the local, not
/// roaming, application data on Windows. Null where there is none.
final djWaveDirProvider = FutureProvider<String?>((ref) async {
  final local = Platform.isWindows
      ? Platform.environment['LOCALAPPDATA']
      : null;
  if (local == null || local.isEmpty) return null;
  final sep = Platform.pathSeparator;
  return '$local$sep$appId${sep}dj-waves';
});

/// Decodes and analyses one file (FFmpeg in an isolate); tests answer it.
final djAnalyserProvider =
    Provider<
      Future<({DjAnalysis analysis, DjWave wave})> Function(
        String decoder,
        String path,
      )
    >((ref) => analyseFile);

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
  static const sessionKey = 'dj.session.v1';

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
      final raw = await ref.read(settingsStoreProvider).read(sessionKey);
      final corrections = await ref
          .read(settingsStoreProvider)
          .read('dj.bpmOverrides.v1');
      if (_disposed) return;
      if (_restored) {
        state = state.copy(library: tracks, busy: false);
        unawaited(analyseLibrary());
        return;
      }
      _restored = true;
      final byId = {for (final t in tracks) t.id: t};
      List<LibraryItem> items(Object? ids) => ids is List
          ? [
              for (final id in ids)
                if (byId[id] != null) byId[id]!,
            ]
          : [];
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
        decks: [
          for (var i = 0; i < 2; i++)
            _restoreDeck(
              raw is Map &&
                      raw['decks'] is List &&
                      (raw['decks'] as List).length > i
                  ? (raw['decks'] as List)[i]
                  : null,
              byId,
            ),
        ],
        crossfader: raw is Map ? _number(raw['crossfader'], 0, 0, 1) : 0,
        busy: false,
        queue: raw is Map ? items(raw['queue']) : [],
        played: raw is Map && raw['played'] is List
            ? (raw['played'] as List).cast<int>().toSet()
            : {},
        excluded: raw is Map && raw['excluded'] is List
            ? (raw['excluded'] as List).cast<int>().toSet()
            : {},
        master: raw is Map
            ? ((raw['master'] as num?)?.toDouble() ?? .8).clamp(0, 1)
            : .8,
        complement: raw is Map && raw['complement'] == true,
        analysisScope: raw is Map && raw['analysisScope'] is String
            ? raw['analysisScope'] as String
            : null,
        backgroundAnalysis: !(raw is Map && raw['backgroundAnalysis'] == false),
        fadeSeconds: raw is Map
            ? ((raw['fade'] as num?)?.toDouble() ?? 8).clamp(2, 20)
            : 8,
      );
      // Analysis starts automatically on authorised library files; no audio plays.
      unawaited(analyseLibrary());
    } catch (_) {
      if (!_disposed) {
        state = state.copy(
          busy: false,
          message:
              'Impossible de charger la bibliothèque ou la session. Réessayez.',
        );
      }
    }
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
            state = state.copy(
              message: 'La correction BPM n’a pas pu être sauvegardée.',
            );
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
    _saveTimer = Timer(const Duration(milliseconds: 250), () {
      final store = ref.read(settingsStoreProvider);
      final data = {
        'queue': state.queue.map((t) => t.id).toList(),
        'played': state.played.toList(),
        'excluded': state.excluded.toList(),
        'master': state.master,
        'complement': state.complement,
        'analysisScope': state.analysisScope,
        'backgroundAnalysis': state.backgroundAnalysis,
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
          .then((_) => store.write(sessionKey, data))
          .then((_) {
            if (!_disposed) state = state.copy(savedAt: DateTime.now());
          })
          .catchError((Object e) {
            if (!_disposed) {
              state = state.copy(
                message: 'La session n’a pas pu être sauvegardée.',
              );
            }
          });
    });
  }

  Future<void> _run(Future<void> Function() command) {
    final task = _commands.then((_) async {
      if (!_disposed) await command();
    });
    _commands = task.catchError((Object e) {
      if (!_disposed) {
        _cancelAuto();
        state = state.copy(message: 'Action impossible : $e');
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
          _deck(index, state.decks[index].copy(snapshot: snapshot));
          final track = state.decks[index].track;
          if (track != null &&
              snapshot.isPlaying &&
              snapshot.volume > .01 &&
              snapshot.position >= const Duration(seconds: 10) &&
              !state.played.contains(track.id)) {
            state = state.copy(played: {...state.played, track.id});
            _save();
          }
          if (snapshot.error != null) {
            _cancelAuto();
            state = state.copy(
              message: 'Erreur audio sur la platine ${index == 0 ? 'A' : 'B'}.',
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
    final suspended = manual && state.auto;
    state = state.copy(
      auto: false,
      transitioning: false,
      autoSuspended: suspended ? true : null,
      message: suspended
          ? 'Auto DJ suspendu : vous avez repris la main.'
          : null,
    );
  }

  /// The banner's close button.
  void dismissMessage() =>
      state = state.copy(clearMessage: true, autoSuspended: false);

  void _setPrepared(int? id) {
    _preparedId = id;
    if (state.prepared != id) {
      state = state.copy(prepared: id, clearPrepared: id == null);
    }
  }

  Future<void> _claim() async {
    ref.read(djAudioOwnerProvider.notifier).set(this);
    final ordinary = ref.read(mediaEngineProvider);
    await ordinary?.prepareNext(null);
    await ordinary?.pause();
  }

  Future<void> _load(int index, LibraryItem track) async {
    await _ensureEngines();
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

  /// Loads [track] on a deck. A playing deck is never replaced silently:
  /// without [replace] (the confirmation of the screen) it is refused.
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

  Future<void> load(int index, LibraryItem track, {bool replace = false}) {
    _cancelAuto();
    if (!state.autoSuspended) state = state.copy(clearMessage: true);
    return _run(() async {
      if (replace && state.decks[index].snapshot.isPlaying) {
        await _engines?[index].pause();
      }
      if (state.decks[index].snapshot.isPlaying &&
          _engines?[index].current.isPlaying != false) {
        state = state.copy(
          message:
              'Mettez cette platine en pause avant de remplacer son morceau.',
        );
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
    for (var i = 0; i < 2; i++) {
      await _engines![i].setVolume(djVolumeForGain(gains[i]));
    }
  }

  void enqueue(LibraryItem track) {
    if (track.missing || state.excluded.contains(track.id)) {
      state = state.copy(
        message: track.missing
            ? 'Ce fichier est manquant.'
            : 'Ce morceau est exclu de cette soirée.',
      );
      return;
    }
    state = state.copy(queue: [...state.queue, track]);
    _save();
  }

  void remove(int index) {
    final queue = [...state.queue]..removeAt(index);
    state = state.copy(queue: queue);
    _setPrepared(null);
    _generation++;
    _save();
  }

  void move(int from, int to) {
    final queue = [...state.queue];
    final item = queue.removeAt(from);
    queue.insert(to.clamp(0, queue.length), item);
    state = state.copy(queue: queue);
    _setPrepared(null);
    _generation++;
    _save();
  }

  void exclude(LibraryItem track) {
    state = state.copy(
      excluded: {...state.excluded, track.id},
      queue: state.queue.where((t) => t.id != track.id).toList(),
    );
    _setPrepared(null);
    _generation++;
    _save();
  }

  void clearHistory() {
    state = state.copy(played: {}, excluded: {});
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
        .where((track) => !track.missing && !state.excluded.contains(track.id))
        .toList();
    if (available.length != state.queue.length) {
      state = state.copy(queue: available);
      _setPrepared(null);
      _save();
    }
    if (state.queue.isNotEmpty) return state.queue.first;
    if (!state.complement) return null;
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
      (t) => t.missing || state.excluded.contains(t.id),
    );
    if (nothingQueued && !state.complement) {
      state = state.copy(
        complement: true,
        message: 'File vide : Auto DJ continue avec les suggestions (COMPLÉTER AUTO).',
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
          state = state.copy(message: 'Ajoutez des morceaux à la file.');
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
    if (queue.isNotEmpty && queue.first.id == track.id) queue.removeAt(0);
    state = state.copy(queue: queue);
    _save();
  }

  Future<void> _tick() async {
    if (!state.auto || _engines == null) return;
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
        state = state.copy(
          transitioning: false,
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
        state = state.copy(
          message: 'Fin de la sélection : Auto DJ repasse en manuel.',
        );
      }
      return;
    }
    if (_preparedId != track.id) {
      final generation = _generation;
      try {
        await _load(1 - lead, track);
        if (generation != _generation || !state.auto) return;
        _setPrepared(track.id);
      } catch (_) {
        _consume(track);
        state = state.copy(
          excluded: {...state.excluded, track.id},
          message: 'Morceau indisponible ignoré : ${track.title}',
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
    state = state.copy(auto: true, transitioning: true);
  }

  @override
  Future<void> next() {
    final generation = _generation;
    return _run(() async {
      if (state.transitioning) return;
      final track = _candidate();
      if (track == null) {
        state = state.copy(message: 'La file est vide.');
        return;
      }
      final from = state.lead;
      if (state.decks[1 - from].snapshot.isPlaying) {
        state = state.copy(
          message: 'La platine suivante joue déjà. Utilisez le crossfader.',
        );
        return;
      }
      await _load(1 - from, track);
      if (generation != _generation) return;
      await _startTransition(from, track, state.fadeSeconds);
    });
  }

  @override
  Future<void> pauseAll() {
    _cancelAuto();
    return _run(() async {
      _resume.clear();
      for (var i = 0; i < (_engines?.length ?? 0); i++) {
        if (state.decks[i].snapshot.isPlaying) _resume.add(i);
        await _engines![i].pause();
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
    });
  }

  @override
  Future<void> release() async {
    await pauseAll();
    if (!_disposed) ref.read(djAudioOwnerProvider.notifier).set(null);
    _save();
  }

  /// Analyses only [folder] (null: all the music), from now on.
  Future<void> setAnalysisScope(String? folder) async {
    state = state.copy(
      analysisScope: folder,
      clearAnalysisScope: folder == null,
    );
    _save();
    _analysisGeneration++;
    // The running pass stops after its file; the new one starts after it.
    while (_analysisRunning && !_disposed) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!_disposed) await analyseLibrary();
  }

  void setBackgroundAnalysis(bool on) {
    state = state.copy(backgroundAnalysis: on);
    _save();
  }

  void cancelAnalysis() {
    _analysisGeneration++;
    state = state.copy(
      analysing: false,
      message: 'Analyse suspendue. Le fichier en cours finit en arrière-plan.',
    );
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
        state = state.copy(
          message: 'Analyse BPM indisponible : FFmpeg manque dans les outils Miarina.',
        );
        return;
      }
      final store = ref.read(settingsStoreProvider);
      final waveDir = await ref.read(djWaveDirProvider.future);
      final analyse = ref.read(djAnalyserProvider);
      // The decks and the queue first, then the chosen scope.
      final tracks = {
        for (final t in [
          for (final d in state.decks)
            if (d.track != null) d.track!,
          ...state.queue,
          ...state.analysisTracks,
        ])
          t.id: t,
      }.values.where((t) => !t.isVideo).toList();
      state = state.copy(
        analysing: true,
        analysed: 0,
        analysisTotal: tracks.length,
      );
      for (final track in tracks) {
        if (_disposed || generation != _analysisGeneration) break;
        try {
          final stat = await File(track.path).stat();
          if (stat.type != FileSystemEntityType.file) {
            throw const FileSystemException('Fichier absent');
          }
          final fingerprint =
              '${track.path}|${stat.size}|${stat.modified.millisecondsSinceEpoch}|$djAnalysisVersion';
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
            final result = await analyse(decoder, track.path);
            analysis = result.analysis;
            if (_disposed || generation != _analysisGeneration) break;
            // The wave first: a record never points to a missing wave.
            if (wavePath != null) {
              try {
                await writeWaveFile(wavePath, result.wave);
                ref.invalidate(djWaveProvider(track.id));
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
          state = state.copy(analysed: state.analysed + 1);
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

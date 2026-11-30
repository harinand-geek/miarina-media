import 'dart:math' as math;

import '../../engine/media_engine.dart';
import '../../src/rust/api/library.dart';
import 'dj_analysis.dart';

class DjDeck {
  const DjDeck({
    this.track,
    this.snapshot = const PlaybackSnapshot(),
    this.volume = 1,
    this.cue = Duration.zero,
    this.loading = false,
  });
  final LibraryItem? track;
  final PlaybackSnapshot snapshot;
  final double volume;
  final Duration cue;
  final bool loading;
  DjDeck copy({
    LibraryItem? track,
    PlaybackSnapshot? snapshot,
    double? volume,
    Duration? cue,
    bool? loading,
  }) => DjDeck(
    track: track ?? this.track,
    snapshot: snapshot ?? this.snapshot,
    volume: volume ?? this.volume,
    cue: cue ?? this.cue,
    loading: loading ?? this.loading,
  );
}

class DjState {
  const DjState({
    this.decks = const [DjDeck(), DjDeck()],
    this.queue = const [],
    this.library = const [],
    this.analyses = const {},
    this.bpmOverrides = const {},
    this.analysisErrors = const {},
    this.played = const {},
    this.excluded = const {},
    this.crossfader = 0,
    this.master = 0.8,
    this.auto = false,
    this.complement = false,
    this.transitioning = false,
    this.busy = true,
    this.analysing = false,
    this.analysed = 0,
    this.analysisTotal = 0,
    this.fadeSeconds = 8,
    this.message,
    this.prepared,
    this.autoSuspended = false,
    this.savedAt,
    this.analysisScope,
    this.backgroundAnalysis = true,
    this.lockedNext = false,
    this.history = const [],
    this.excludedArtists = const {},
    this.sessionId = djDefaultSession,
    this.sessionName = '',
    this.sessions = const [],
    this.showWaves = true,
    this.showJogs = true,
    this.transitionSeconds,
    this.sessionPaused = false,
  });
  final List<DjDeck> decks;
  final List<LibraryItem> queue, library;
  final Map<int, DjAnalysis> analyses;
  final Map<int, double> bpmOverrides;
  double? effectiveBpm(int? id) => bpmOverrides[id] ?? analyses[id]?.bpm;
  final Map<int, String> analysisErrors;
  final Set<int> played, excluded;
  final double crossfader, master, fadeSeconds;
  final bool auto, complement, transitioning, busy, analysing;
  final int analysed, analysisTotal;

  /// The banner's message, translated by the screen.
  final DjMessage? message;

  /// The track loaded, silent, on the free deck for the next transition.
  final int? prepared;

  /// Auto DJ stopped by a manual action (DJ-12): the banner offers to
  /// resume it.
  final bool autoSuspended;

  /// Last successful save of the session (status bar, DJ-15).
  final DateTime? savedAt;

  /// The session's scope: a folder (a USB stick, a party folder) or a
  /// genre (`genre:<name>`); null: all the music. The analysis covers it
  /// (the decks and the queue always first) and the suggestions stay in it.
  final String? analysisScope;

  /// Analyse in the background after the app starts, DJ screen or not.
  final bool backgroundAnalysis;

  /// The first title of the queue is locked as the next one (DJ-08): no
  /// suggestion or reordering takes its place.
  final bool lockedNext;

  /// What happened to each title of the evening, newest last (DJ-13).
  final List<DjHistoryEntry> history;

  /// Artists set aside for this session (DJ-14), lower case.
  final Set<String> excludedArtists;

  /// The current named session and the saved ones (DJ-15).
  final String sessionId, sessionName;
  final List<DjSessionInfo> sessions;

  /// Display preferences of the mockup: waveform band and jogs.
  final bool showWaves, showJogs;

  /// Length of the running transition (seconds), null outside one.
  final double? transitionSeconds;

  /// General pause (DJ-17): both decks and the transition wait.
  final bool sessionPaused;

  /// A transition shorter than the chosen fade (short track, late
  /// preparation): « enchaînement court » (§9.3).
  bool get shortTransition =>
      transitionSeconds != null && transitionSeconds! < fadeSeconds - .5;

  bool artistExcluded(LibraryItem t) {
    final a = t.artist?.trim().toLowerCase();
    return a != null && a.isNotEmpty && excludedArtists.contains(a);
  }

  /// The library titles the analysis covers.
  Iterable<LibraryItem> get analysisTracks => analysisScope == null
      ? library
      : library.where((t) => djInScope(t, analysisScope!));
  int get lead => crossfader < .5 ? 0 : 1;
  bool get playing => decks.any((d) => d.snapshot.isPlaying);

  /// What the track lists show: not the decks' positions, which change ten
  /// times a second while music plays. Lists select this and rebuild only
  /// when a title's state, analysis or the leading tempo changes.
  Object get listView => (
    library,
    analyses,
    analysisErrors,
    bpmOverrides,
    played,
    excluded,
    excludedArtists,
    queue,
    lockedNext,
    complement,
    history,
    decks[0].track?.id,
    decks[1].track?.id,
    lead,
    analysisScope,
  );
  DjState copy({
    List<DjDeck>? decks,
    List<LibraryItem>? queue,
    List<LibraryItem>? library,
    Map<int, DjAnalysis>? analyses,
    Map<int, double>? bpmOverrides,
    Map<int, String>? analysisErrors,
    Set<int>? played,
    Set<int>? excluded,
    double? crossfader,
    double? master,
    double? fadeSeconds,
    bool? auto,
    bool? complement,
    bool? transitioning,
    bool? busy,
    bool? analysing,
    int? analysed,
    int? analysisTotal,
    DjMessage? message,
    bool clearMessage = false,
    int? prepared,
    bool clearPrepared = false,
    bool? autoSuspended,
    DateTime? savedAt,
    String? analysisScope,
    bool clearAnalysisScope = false,
    bool? backgroundAnalysis,
    bool? lockedNext,
    List<DjHistoryEntry>? history,
    Set<String>? excludedArtists,
    String? sessionId,
    String? sessionName,
    List<DjSessionInfo>? sessions,
    bool? showWaves,
    bool? showJogs,
    double? transitionSeconds,
    bool clearTransitionSeconds = false,
    bool? sessionPaused,
  }) => DjState(
    decks: decks ?? this.decks,
    queue: queue ?? this.queue,
    library: library ?? this.library,
    analyses: analyses ?? this.analyses,
    bpmOverrides: bpmOverrides ?? this.bpmOverrides,
    analysisErrors: analysisErrors ?? this.analysisErrors,
    played: played ?? this.played,
    excluded: excluded ?? this.excluded,
    crossfader: crossfader ?? this.crossfader,
    master: master ?? this.master,
    fadeSeconds: fadeSeconds ?? this.fadeSeconds,
    auto: auto ?? this.auto,
    complement: complement ?? this.complement,
    transitioning: transitioning ?? this.transitioning,
    busy: busy ?? this.busy,
    analysing: analysing ?? this.analysing,
    analysed: analysed ?? this.analysed,
    analysisTotal: analysisTotal ?? this.analysisTotal,
    message: clearMessage ? null : message ?? this.message,
    prepared: clearPrepared ? null : prepared ?? this.prepared,
    autoSuspended: autoSuspended ?? this.autoSuspended,
    savedAt: savedAt ?? this.savedAt,
    analysisScope: clearAnalysisScope
        ? null
        : analysisScope ?? this.analysisScope,
    backgroundAnalysis: backgroundAnalysis ?? this.backgroundAnalysis,
    lockedNext: lockedNext ?? this.lockedNext,
    history: history ?? this.history,
    excludedArtists: excludedArtists ?? this.excludedArtists,
    sessionId: sessionId ?? this.sessionId,
    sessionName: sessionName ?? this.sessionName,
    sessions: sessions ?? this.sessions,
    showWaves: showWaves ?? this.showWaves,
    showJogs: showJogs ?? this.showJogs,
    transitionSeconds: clearTransitionSeconds
        ? null
        : transitionSeconds ?? this.transitionSeconds,
    sessionPaused: sessionPaused ?? this.sessionPaused,
  );
}

/// The session saved before named sessions existed keeps its record.
const djDefaultSession = 'default';

/// What became of a title in the evening (DJ-13): preloaded silently (never
/// counted as heard), played (audible 10 s), skipped (prepared, then not
/// played) or in error.
enum DjHistoryStatus { preloaded, played, skipped, error }

/// One occurrence of a title in the evening: the same title played twice
/// has two entries.
class DjHistoryEntry {
  const DjHistoryEntry({
    required this.id,
    required this.trackId,
    required this.at,
    required this.status,
    this.deck,
  });
  final int id, trackId;
  final int? deck;
  final DateTime at;
  final DjHistoryStatus status;

  DjHistoryEntry withStatus(DjHistoryStatus s) =>
      DjHistoryEntry(id: id, trackId: trackId, at: at, status: s, deck: deck);

  Map<String, Object?> toJson() => {
    'id': id,
    'track': trackId,
    'at': at.millisecondsSinceEpoch,
    'status': status.name,
    'deck': deck,
  };

  static DjHistoryEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], track = raw['track'], at = raw['at'];
    final status = DjHistoryStatus.values
        .where((s) => s.name == raw['status'])
        .firstOrNull;
    if (id is! int || track is! int || at is! int || status == null) {
      return null;
    }
    final deck = raw['deck'];
    return DjHistoryEntry(
      id: id,
      trackId: track,
      at: DateTime.fromMillisecondsSinceEpoch(at),
      status: status,
      deck: deck is int && (deck == 0 || deck == 1) ? deck : null,
    );
  }
}

/// A named session in the list (DJ-15).
class DjSessionInfo {
  const DjSessionInfo({
    required this.id,
    required this.name,
    required this.updated,
  });
  final String id, name;
  final DateTime updated;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'updated': updated.millisecondsSinceEpoch,
  };

  static DjSessionInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], name = raw['name'], updated = raw['updated'];
    if (id is! String || id.isEmpty || name is! String) return null;
    return DjSessionInfo(
      id: id,
      name: name.trim(),
      updated: DateTime.fromMillisecondsSinceEpoch(
        updated is int ? updated : 0,
      ),
    );
  }
}

class DjSuggestion {
  const DjSuggestion(this.track, this.score, this.reasons);
  final LibraryItem track;

  /// 0–100.
  final double score;

  /// Why (the criteria that weighed most, at most three), translated by the
  /// screen.
  final List<DjReason> reasons;
}

/// What a banner says; [detail] is a title, a deck letter or an error.
enum DjNotice {
  libraryFailed,
  bpmNotSaved,
  sessionNotSaved,
  actionFailed,
  audioError,
  autoSuspended,
  pauseDeckFirst,
  fileMissing,
  artistExcluded,
  titleExcluded,
  queueEmptyCompleting,
  addToQueue,
  endOfSelection,
  unavailableSkipped,
  queueIsEmpty,
  nextDeckPlaying,
  pausedAuto,
  paused,
  analysisSuspended,
  ffmpegMissing,
  focusRefused,
  interrupted,
  headphones,
}

class DjMessage {
  const DjMessage(this.notice, [this.detail]);
  final DjNotice notice;
  final String? detail;
}

enum DjReasonKind {
  tempoClose,
  tempoNear,
  halfDouble,
  fadeAdvised,
  bpmOnly,
  uncertain,
  unknownTempo,
  sameEnergy,
  energyUp,
  calmer,
  artistHeard,
  favorite,
  oftenPlayed,
  notPlayed,
}

/// One reason of a suggestion; [bpm], [percent] and [corrected] for the
/// tempo ones.
class DjReason {
  const DjReason(this.kind, {this.bpm, this.percent, this.corrected = false});
  final DjReasonKind kind;
  final int? bpm, percent;
  final bool corrected;
}

/// Genre as shown and compared: trimmed; null when empty or a placeholder
/// some taggers write (« Other », « Genre inconnu »…).
String? djGenre(LibraryItem t) {
  final g = t.genre?.trim();
  if (g == null || g.isEmpty) return null;
  return _placeholderGenres.contains(g.toLowerCase()) ? null : g;
}

const _placeholderGenres = {
  'other',
  'others',
  'autre',
  'autres',
  'unknown',
  'inconnu',
  'genre',
  'genre inconnu',
  'unknown genre',
  'music',
  'musique',
  'none',
  'misc',
  'default',
};

/// Scope of a session (analysis and suggestions): `genre:<name>` or a
/// folder path.
const djGenreScope = 'genre:';

bool djInScope(LibraryItem t, String scope) {
  if (scope.startsWith(djGenreScope)) {
    final g = djGenre(t);
    return g != null &&
        g.toLowerCase() == scope.substring(djGenreScope.length).toLowerCase();
  }
  return djInFolder(t.path, scope);
}

/// Energy level 1–5 of each analysed track: its rank among the analysed
/// tracks (relative to this library, not an absolute loudness).
Map<int, int> djEnergyLevels(Map<int, DjAnalysis> analyses) {
  if (identical(analyses, _energyFor)) return _energyCache;
  final sorted = analyses.entries.toList()
    ..sort((a, b) => a.value.energy.compareTo(b.value.energy));
  final levels = <int, int>{};
  for (var i = 0; i < sorted.length; i++) {
    levels[sorted[i].key] = 1 + (i * 5 ~/ math.max(1, sorted.length));
  }
  _energyFor = analyses;
  return _energyCache = levels;
}

Map<int, DjAnalysis>? _energyFor;
Map<int, int> _energyCache = const {};

/// Tempo of [candidate] close to [reference] (±6 %, or half/double).
bool djTempoClose(double? reference, double? candidate) {
  if (reference == null || candidate == null || reference <= 0) return false;
  final r = candidate / reference;
  return [r, r * 2, r / 2].any((v) => (v - 1).abs() <= .06);
}

/// Weights of the criteria (sum 1): tempo, intensity, variety, preference.
const _wTempo = .40, _wEnergy = .25, _wVariety = .20, _wPreference = .15;

/// What the next track is compared with.
class _Reference {
  _Reference({
    required this.bpm,
    required this.confidence,
    required this.energy,
    required this.track,
    required this.recentArtists,
  });
  final double? bpm, confidence, energy;
  final LibraryItem? track;

  /// Artists of the current and the last three played tracks.
  final Set<String> recentArtists;
}

/// One candidate's criteria (each 0–1) and the words explaining them.
({double total, List<(double, DjReason)> reasons}) _score(
  DjState s,
  _Reference ref,
  LibraryItem t, {
  required int played,
}) {
  final reasons = <(double, DjReason)>[];
  final analysis = s.analyses[t.id];
  final corrected = s.bpmOverrides.containsKey(t.id);
  final bpm = s.effectiveBpm(t.id);

  // Tempo: best within the ±6 % a deck can adjust; half or double accepted
  // but lower; an uncertain analysis leans towards neutral.
  var tempo = .5;
  if (bpm != null && ref.bpm != null && ref.bpm! > 0) {
    double near(double d) => math.exp(-.5 * (d / .05) * (d / .05));
    final r = bpm / ref.bpm!;
    final direct = near((r - 1).abs());
    final octave =
        .75 * math.max(near((r * 2 - 1).abs()), near((r / 2 - 1).abs()));
    final raw = math.max(direct, octave);
    final c = math.min(
      corrected ? 1.0 : (analysis?.confidence ?? 0),
      ref.confidence ?? 0,
    );
    tempo = c * raw + (1 - c) * .5;
    final pct = ((r - 1) * 100).round();
    DjReason tempoReason(DjReasonKind k) =>
        DjReason(k, bpm: bpm.round(), percent: pct, corrected: corrected);
    if (octave > direct) {
      reasons.add((raw * c, tempoReason(DjReasonKind.halfDouble)));
    } else if (pct.abs() <= 1) {
      reasons.add((raw * c + .1, tempoReason(DjReasonKind.tempoClose)));
    } else if (pct.abs() <= 6) {
      reasons.add((raw * c, tempoReason(DjReasonKind.tempoNear)));
    } else {
      reasons.add((.05, tempoReason(DjReasonKind.fadeAdvised)));
    }
    if (c < djReliableConfidence) {
      reasons.add((.15, const DjReason(DjReasonKind.uncertain)));
    }
  } else {
    reasons.add((
      .2,
      bpm == null
          ? const DjReason(DjReasonKind.unknownTempo)
          : DjReason(
              DjReasonKind.bpmOnly,
              bpm: bpm.round(),
              corrected: corrected,
            ),
    ));
  }

  // Intensity (measured, 0–1): the party's curve. A gentle rise for the
  // first tracks, then a pull towards lively (0.7), small steps.
  var energy = .5;
  final e = analysis?.energy;
  if (e != null && ref.energy != null) {
    final target = played < 4
        ? ref.energy! + .05
        : ref.energy! + .25 * (.7 - ref.energy!);
    energy = (1 - (e - target).abs() / .3).clamp(0.0, 1.0);
    final step = e - ref.energy!;
    reasons.add((
      energy * .8,
      DjReason(
        step.abs() <= .05
            ? DjReasonKind.sameEnergy
            : step > 0
            ? DjReasonKind.energyUp
            : DjReasonKind.calmer,
      ),
    ));
  }

  // Variety: no artist heard among the last tracks, nor the same album.
  var variety = 1.0;
  final artist = t.artist?.trim().toLowerCase();
  if (artist != null && artist.isNotEmpty) {
    if (ref.recentArtists.contains(artist)) {
      variety = .1;
      reasons.add((.6, const DjReason(DjReasonKind.artistHeard)));
    }
  }
  final current = ref.track;
  if (variety > .1 &&
      current != null &&
      t.album != null &&
      t.album == current.album) {
    variety = .5;
  }

  // Preferences: favourites and often played.
  final plays = math.min(1.0, math.log(1 + t.plays) / math.log(20));
  final preference = .5 + .3 * (t.favorite ? 1 : 0) + .2 * plays;
  if (t.favorite) reasons.add((.5, const DjReason(DjReasonKind.favorite)));
  if (t.plays >= 5 && !t.favorite) {
    reasons.add((.3, const DjReason(DjReasonKind.oftenPlayed)));
  }

  final total =
      _wTempo * tempo +
      _wEnergy * energy +
      _wVariety * variety +
      _wPreference * preference;
  return (total: total, reasons: reasons);
}

_Reference _referenceOf(DjState s, LibraryItem? track, List<int> history) {
  final byId = {for (final t in s.library) t.id: t};
  final artists = <String>{
    for (final id in history.reversed.take(3))
      if (byId[id]?.artist case final a? when a.trim().isNotEmpty)
        a.trim().toLowerCase(),
    if (track?.artist case final a? when a.trim().isNotEmpty)
      a.trim().toLowerCase(),
  };
  return _Reference(
    bpm: s.effectiveBpm(track?.id),
    confidence: s.bpmOverrides.containsKey(track?.id)
        ? 1
        : s.analyses[track?.id]?.confidence,
    energy: s.analyses[track?.id]?.energy,
    track: track,
    recentArtists: artists,
  );
}

List<DjSuggestion>? _lastSuggestions;

/// The suggestions last computed (the screen's), without computing them
/// again: the analysis looks at them first.
List<DjSuggestion> djLastSuggestions() => _lastSuggestions ?? const [];
List<Object?> _lastInputs = const [];

/// The next tracks, best first (8 at most). Hard rules first (§8.1): the
/// session scope, nothing missing, excluded, loaded, queued or already
/// played. Then a score out of 100: tempo 40 %, intensity 25 % (the
/// party's curve), variety 20 %, preferences 15 %; and one track ahead: a
/// candidate that leaves good follow-ups gets a bonus, so the evening does
/// not paint itself into a corner. Weights are starting values, to tune by
/// ear.
List<DjSuggestion> djSuggestions(DjState state) {
  final current = state.decks[state.lead].track;
  final inputs = [
    state.library,
    state.analyses,
    state.bpmOverrides,
    state.played,
    state.excluded,
    state.excludedArtists,
    state.queue,
    current?.id,
    state.decks[1 - state.lead].track?.id,
    state.analysisScope,
  ];
  if (_lastSuggestions != null &&
      inputs.length == _lastInputs.length &&
      [
        for (var i = 0; i < inputs.length; i++)
          identical(inputs[i], _lastInputs[i]) || inputs[i] == _lastInputs[i],
      ].every((same) => same)) {
    return _lastSuggestions!;
  }

  final loaded = state.decks.map((d) => d.track?.id).toSet();
  final queued = {for (final q in state.queue) q.id};
  final scope = state.analysisScope;
  final candidates = [
    for (final t in state.library)
      if (!t.isVideo &&
          !t.missing &&
          !loaded.contains(t.id) &&
          !state.played.contains(t.id) &&
          !state.excluded.contains(t.id) &&
          !state.artistExcluded(t) &&
          !queued.contains(t.id) &&
          (scope == null || djInScope(t, scope)))
        t,
  ];
  final history = state.played.toList();
  final played = history.length;
  final ref = _referenceOf(state, current, history);
  final scored = [
    for (final t in candidates)
      (track: t, s: _score(state, ref, t, played: played)),
  ]..sort((a, b) => b.s.total.compareTo(a.s.total));

  // One track ahead for the best candidates.
  final top = scored.take(12).toList();
  final results = <DjSuggestion>[];
  for (final c in top) {
    var ahead = 0.0;
    final next = _referenceOf(state, c.track, [
      ...history,
      if (current != null) current.id,
    ]);
    for (final o in scored.take(60)) {
      if (o.track.id == c.track.id) continue;
      final f = _score(state, next, o.track, played: played + 1).total;
      if (f > ahead) ahead = f;
    }
    final total = (c.s.total * .85 + ahead * .15) * 100;
    final words = [...c.s.reasons]..sort((a, b) => b.$1.compareTo(a.$1));
    final reasons = [for (final w in words.take(3)) w.$2];
    results.add(
      DjSuggestion(
        c.track,
        total,
        reasons.isEmpty ? const [DjReason(DjReasonKind.notPlayed)] : reasons,
      ),
    );
  }
  results.sort((a, b) {
    final order = b.score.compareTo(a.score);
    return order == 0 ? a.track.id.compareTo(b.track.id) : order;
  });
  _lastInputs = inputs;
  return _lastSuggestions = results.take(8).toList();
}

/// Amplitude gains of decks A and B for crossfader [x] (0 = A, 1 = B):
/// constant power (cos/sin, §9.3), with a margin in the middle (−1.4 dB
/// at x = 0.5) so two loud tracks do not add up to clipping. Before the
/// deck volumes and the general volume.
(double, double) djCrossfadeGains(double x) {
  final v = x.clamp(0.0, 1.0);
  final margin = 1 - .15 * math.sin(math.pi * v);
  return (
    math.cos(math.pi * v / 2) * margin,
    math.sin(math.pi * v / 2) * margin,
  );
}

/// Engine volume giving the amplitude [gain]: mpv's volume is cubic
/// (gain = (volume/100)³), so a linear value would sink a crossfade's
/// middle to about −18 dB per deck.
double djVolumeForGain(double gain) =>
    math.pow(gain.clamp(0.0, 1.0), 1 / 3).toDouble();

/// Amplitude of each deck in the mix: crossfader × deck volume × general
/// volume × the track's loudness correction (−14 LUFS).
List<double> djDeckGains(DjState s) {
  final (a, b) = djCrossfadeGains(s.crossfader);
  double level(int i) => s.analyses[s.decks[i].track?.id]?.loudnessGain ?? 1;
  return [
    a * s.decks[0].volume * s.master * level(0),
    b * s.decks[1].volume * s.master * level(1),
  ];
}

/// When the fade out of a track starts (seconds of the track): it ends with
/// the last sound ([endAt], not the file's end), or, when a quiet ending
/// ([outroAt]) lasts longer than the fade, it starts halfway into it so the
/// next track takes over as this one fades.
double djMixOutAt({
  required double duration,
  required double fade,
  double? endAt,
  double? outroAt,
}) {
  final end = math.min(endAt ?? duration, duration);
  final outro = math.min(outroAt ?? end, end);
  final at = end - outro > fade ? outro - fade / 2 : end - fade;
  return math.max(0, at);
}

/// [path] lies in [folder] (any depth), whatever the separators and, on
/// Windows, the case.
bool djInFolder(String path, String folder) {
  String norm(String p) {
    var v = p.replaceAll(r'\', '/');
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v.toLowerCase();
  }

  final f = norm(folder);
  return f.isNotEmpty && norm(path).startsWith('$f/');
}

/// Analysis confidence from which a tempo counts as reliable (scale of
/// [DjAnalysis.confidence], measured on real tracks).
const djReliableConfidence = .5;

/// [mixOut] moved back onto the beat that starts a group of four (counted
/// from the first beat of the music, at [startAt]), at most eight beats
/// earlier; unchanged without such a beat. No promise of a musical bar: a
/// cleaner start than a random instant.
double djSnapMixOut(double mixOut, List<int> beatsMs, {double startAt = 0}) {
  final beats = [
    for (final b in beatsMs)
      if (b / 1000 >= startAt - .05) b / 1000,
  ];
  if (beats.length < 8) return mixOut;
  final gaps = [for (var i = 1; i < beats.length; i++) beats[i] - beats[i - 1]]
    ..sort();
  final period = gaps[gaps.length ~/ 2];
  double? best;
  for (var i = 0; i < beats.length; i += 4) {
    final t = beats[i];
    if (t > mixOut) break;
    if (mixOut - t <= period * 8 + 1e-9) best = t;
  }
  return best ?? mixOut;
}

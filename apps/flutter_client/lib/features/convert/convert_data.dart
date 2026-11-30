import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../src/rust/api/converter.dart';
import '../../src/rust/frb_generated.dart' show RustLib;
import '../playback/settings_store.dart';

export '../../src/rust/api/converter.dart'
    show ConvertJob, ConvertOptions, SourceInfo;

/// Convertir in the core (FFmpeg queue); tests use an in-memory one.
abstract interface class ConvertApi {
  Future<List<ConvertJob>> add(
    String category,
    String target,
    List<String> inputs,
    ConvertOptions options,
  );
  Future<List<ConvertJob>> jobs();
  Future<void> start({required bool multi});
  Future<void> stop();
  Future<void> remove(String id);
  Future<void> clear();
  Stream<ConvertJob> events();
  String defaultDir();
}

class RustConvertApi implements ConvertApi {
  @override
  Future<List<ConvertJob>> add(
    String category,
    String target,
    List<String> inputs,
    ConvertOptions options,
  ) => converterAdd(
    category: category,
    target: target,
    inputs: inputs,
    options: options,
  );

  @override
  Future<List<ConvertJob>> jobs() => converterJobs();

  @override
  Future<void> start({required bool multi}) => converterStart(multi: multi);

  @override
  Future<void> stop() => converterStop();

  @override
  Future<void> remove(String id) => converterRemove(id: id);

  @override
  Future<void> clear() => converterClear();

  @override
  Stream<ConvertJob> events() => converterEvents();

  @override
  String defaultDir() => converterDefaultDir();
}

final convertApiProvider = Provider<ConvertApi?>(
  (_) => Platform.isWindows && RustLib.instance.initialized
      ? RustConvertApi()
      : null,
);

/// The catalogue of the handoff: per category, formats then tools.
enum ConvertCategory { video, audio, image }

@immutable
class ConvertChoice {
  const ConvertChoice(this.category, this.target, {this.tool = false});

  final ConvertCategory category;

  /// A format ("mp4") or a tool ("join").
  final String target;
  final bool tool;

  /// Several files make one output.
  bool get joins => target == 'join';

  @override
  bool operator ==(Object other) =>
      other is ConvertChoice &&
      other.category == category &&
      other.target == target;

  @override
  int get hashCode => Object.hash(category, target);
}

/// Files sent from elsewhere (a recording's « Convertir »): the next
/// format or tool dialog starts with them.
final convertPendingProvider = NotifierProvider<_Pending, List<String>>(
  _Pending.new,
);

class _Pending extends Notifier<List<String>> {
  @override
  List<String> build() => const [];

  void set(List<String> files) => state = files;
}

const convertCatalog = {
  ConvertCategory.video: [
    ConvertChoice(ConvertCategory.video, 'mp4'),
    ConvertChoice(ConvertCategory.video, 'mkv'),
    ConvertChoice(ConvertCategory.video, 'webm'),
    ConvertChoice(ConvertCategory.video, 'avi'),
    ConvertChoice(ConvertCategory.video, 'mov'),
    ConvertChoice(ConvertCategory.video, '3gp'),
    ConvertChoice(ConvertCategory.video, 'gif'),
    ConvertChoice(ConvertCategory.video, 'join', tool: true),
    ConvertChoice(ConvertCategory.video, 'cut', tool: true),
    ConvertChoice(ConvertCategory.video, 'crop', tool: true),
    ConvertChoice(ConvertCategory.video, 'compress', tool: true),
    ConvertChoice(ConvertCategory.video, 'frames', tool: true),
    // Opens Outils PC › Enregistrer l'écran.
    ConvertChoice(ConvertCategory.video, 'record', tool: true),
  ],
  ConvertCategory.audio: [
    ConvertChoice(ConvertCategory.audio, 'mp3'),
    ConvertChoice(ConvertCategory.audio, 'm4a'),
    ConvertChoice(ConvertCategory.audio, 'flac'),
    ConvertChoice(ConvertCategory.audio, 'wav'),
    ConvertChoice(ConvertCategory.audio, 'ogg'),
    ConvertChoice(ConvertCategory.audio, 'opus'),
    ConvertChoice(ConvertCategory.audio, 'extract', tool: true),
    ConvertChoice(ConvertCategory.audio, 'cut', tool: true),
    ConvertChoice(ConvertCategory.audio, 'join', tool: true),
  ],
  ConvertCategory.image: [
    ConvertChoice(ConvertCategory.image, 'png'),
    ConvertChoice(ConvertCategory.image, 'jpg'),
    ConvertChoice(ConvertCategory.image, 'webp'),
    ConvertChoice(ConvertCategory.image, 'ico'),
    ConvertChoice(ConvertCategory.image, 'bmp'),
    ConvertChoice(ConvertCategory.image, 'resize', tool: true),
  ],
};

/// Files each category's picker offers.
const convertExtensions = {
  ConvertCategory.video: [
    'mp4',
    'mkv',
    'webm',
    'avi',
    'mov',
    'm4v',
    'wmv',
    'flv',
    'ts',
    'mts',
    'm2ts',
    'mpg',
    'mpeg',
    '3gp',
    'ogv',
    'gif',
  ],
  ConvertCategory.audio: [
    'mp3',
    'm4a',
    'aac',
    'flac',
    'wav',
    'ogg',
    'oga',
    'opus',
    'wma',
    'aif',
    'aiff',
    'mka',
    'mp4',
    'mkv',
    'webm',
    'mov',
    'avi',
  ],
  ConvertCategory.image: [
    'png',
    'jpg',
    'jpeg',
    'webp',
    'bmp',
    'gif',
    'tif',
    'tiff',
    'ico',
    'heic',
  ],
};

/// The extension a file chosen for [category] must have.
bool convertAccepts(ConvertCategory category, String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0) return false;
  return convertExtensions[category]!.contains(
    path.substring(dot + 1).toLowerCase(),
  );
}

/// The kind of a file, from its extension (videos first: an MP4 is a
/// video); null when no tool takes it.
ConvertCategory? convertKindOf(String path) {
  for (final c in ConvertCategory.values) {
    if (convertAccepts(c, path)) return c;
  }
  return null;
}

/// A preset of a format (Outils PC, proposition B): the options it sets.
@immutable
class ConvertPreset {
  const ConvertPreset(
    this.id, {
    this.quality = 'source',
    this.height = 0,
    this.kbps = 0,
  });
  final String id;
  final String quality;
  final int height;
  final int kbps;
}

const _videoPresets = [
  ConvertPreset('source'),
  ConvertPreset('1080', quality: 'high', height: 1080),
  ConvertPreset('720', quality: 'high', height: 720),
  ConvertPreset('480', quality: 'medium', height: 480),
];

/// The presets [target] offers, best first.
List<ConvertPreset> convertPresets(String target) => switch (target) {
  'mp4' || 'mkv' || 'webm' || 'avi' || 'mov' => _videoPresets,
  // 3GP: small phones' sizes (480p at most).
  '3gp' => const [
    ConvertPreset('p480', quality: 'medium'),
    ConvertPreset('360', quality: 'medium', height: 360),
    ConvertPreset('240', quality: 'medium', height: 240),
    ConvertPreset('144', quality: 'medium', height: 144),
  ],
  'gif' => const [
    ConvertPreset('source'),
    ConvertPreset('720', height: 720),
    ConvertPreset('480', height: 480),
  ],
  'flac' || 'wav' => const [ConvertPreset('lossless', kbps: 192)],
  'mp3' || 'm4a' || 'ogg' || 'opus' => const [
    ConvertPreset('320', kbps: 320),
    ConvertPreset('256', kbps: 256),
    ConvertPreset('192', kbps: 192),
    ConvertPreset('128', kbps: 128),
  ],
  'jpg' || 'webp' => const [
    ConvertPreset('source'),
    ConvertPreset('high', quality: 'high'),
    ConvertPreset('medium', quality: 'medium'),
  ],
  _ => const [ConvertPreset('source')],
};

/// A file's output in the queue: a format and one of its presets, or a
/// device (a format and preset chosen for it).
@immutable
class ConvertPick {
  const ConvertPick(this.choice, this.preset, {this.device});
  final ConvertChoice choice;
  final ConvertPreset preset;

  /// 'phone', 'tv', 'share', 'old' when chosen in Appareils.
  final String? device;

  ConvertCategory get category => choice.category;

  @override
  bool operator ==(Object other) =>
      other is ConvertPick &&
      other.choice == choice &&
      other.preset.id == preset.id &&
      other.device == device;

  @override
  int get hashCode => Object.hash(choice, preset.id, device);
}

ConvertPreset _preset(String target, String id) =>
    convertPresets(target).firstWhere((p) => p.id == id);

/// Appareils: what a device plays well.
final convertDevices = [
  ConvertPick(
    const ConvertChoice(ConvertCategory.video, 'mp4'),
    _preset('mp4', '720'),
    device: 'phone',
  ),
  ConvertPick(
    const ConvertChoice(ConvertCategory.video, 'mp4'),
    _preset('mp4', '1080'),
    device: 'tv',
  ),
  const ConvertPick(
    ConvertChoice(ConvertCategory.video, 'mp4'),
    ConvertPreset('480', quality: 'small', height: 480),
    device: 'share',
  ),
  ConvertPick(
    const ConvertChoice(ConvertCategory.video, '3gp'),
    _preset('3gp', '240'),
    device: 'old',
  ),
];

/// Each kind's output until one is chosen.
final convertDefaults = {
  ConvertCategory.video: ConvertPick(
    const ConvertChoice(ConvertCategory.video, 'mp4'),
    _preset('mp4', 'source'),
  ),
  ConvertCategory.audio: ConvertPick(
    const ConvertChoice(ConvertCategory.audio, 'mp3'),
    _preset('mp3', '320'),
  ),
  ConvertCategory.image: ConvertPick(
    const ConvertChoice(ConvertCategory.image, 'png'),
    _preset('png', 'source'),
  ),
};

/// The tool chosen in the workspace's rail; null: Convertir (formats).
final convertToolProvider =
    NotifierProvider<ConvertToolNotifier, ConvertChoice?>(
      ConvertToolNotifier.new,
    );

class ConvertToolNotifier extends Notifier<ConvertChoice?> {
  @override
  ConvertChoice? build() => null;
  void set(ConvertChoice? choice) => state = choice;
}

@immutable
class ConvertState {
  const ConvertState({
    this.jobs = const [],
    this.selected,
    this.running = false,
    this.multi = true,
    this.shutdown = false,
    this.notify = true,
    this.elapsed = Duration.zero,
    this.outDir = '',
    this.last,
    this.lastOptions,
    this.picks = const {},
    this.defaults = const {},
    this.recents = const [],
  });

  final List<ConvertJob> jobs;
  final String? selected;
  final bool running;
  final bool multi;
  final bool shutdown;
  final bool notify;
  final Duration elapsed;
  final String outDir;

  /// The last format or tool chosen, for files dropped on the queue.
  final ConvertChoice? last;
  final ConvertOptions? lastOptions;

  /// The output chosen for each job (format and preset); jobs of an
  /// earlier session have none, their target alone.
  final Map<String, ConvertPick> picks;

  /// Each kind's output for new files (« Tout convertir en »).
  final Map<ConvertCategory, ConvertPick> defaults;

  /// The latest outputs chosen, newest first (Récents).
  final List<ConvertPick> recents;

  ConvertPick defaultFor(ConvertCategory c) =>
      defaults[c] ?? convertDefaults[c]!;

  bool get hasWork =>
      jobs.any((j) => j.state == 'waiting' || j.state == 'stopped');

  ConvertState copyWith({
    List<ConvertJob>? jobs,
    Object? selected = _keep,
    bool? running,
    bool? multi,
    bool? shutdown,
    bool? notify,
    Duration? elapsed,
    String? outDir,
    ConvertChoice? last,
    ConvertOptions? lastOptions,
    Map<String, ConvertPick>? picks,
    Map<ConvertCategory, ConvertPick>? defaults,
    List<ConvertPick>? recents,
  }) => ConvertState(
    jobs: jobs ?? this.jobs,
    selected: identical(selected, _keep) ? this.selected : selected as String?,
    running: running ?? this.running,
    multi: multi ?? this.multi,
    shutdown: shutdown ?? this.shutdown,
    notify: notify ?? this.notify,
    elapsed: elapsed ?? this.elapsed,
    outDir: outDir ?? this.outDir,
    last: last ?? this.last,
    lastOptions: lastOptions ?? this.lastOptions,
    picks: picks ?? this.picks,
    defaults: defaults ?? this.defaults,
    recents: recents ?? this.recents,
  );
}

const _keep = Object();

/// Why the queue ended, for the screen (toast, shutdown dialog).
enum ConvertEnd { finished, none }

final convertProvider = NotifierProvider<ConvertController, ConvertState>(
  ConvertController.new,
);

class ConvertController extends Notifier<ConvertState> {
  StreamSubscription<ConvertJob>? _events;
  Timer? _clock;
  DateTime? _since;
  Duration _before = Duration.zero;

  /// The screen shows the end of a run (toast, shutdown countdown).
  final _ended = StreamController<ConvertEnd>.broadcast();
  Stream<ConvertEnd> get ended => _ended.stream;

  ConvertApi? get _api => ref.read(convertApiProvider);

  @override
  ConvertState build() {
    final api = ref.watch(convertApiProvider);
    ref.onDispose(() {
      _events?.cancel();
      _clock?.cancel();
    });
    if (api == null) return const ConvertState();
    _events = api.events().listen(_onJob);
    unawaited(_load(api));
    return ConvertState(outDir: api.defaultDir());
  }

  Future<void> _load(ConvertApi api) async {
    final saved = await ref.read(settingsStoreProvider).read('convertDir');
    final jobs = await api.jobs();
    state = state.copyWith(
      jobs: jobs,
      outDir: saved is String && saved.isNotEmpty ? saved : null,
    );
  }

  void _onJob(ConvertJob job) {
    final jobs = [for (final j in state.jobs) j.id == job.id ? job : j];
    state = state.copyWith(jobs: jobs);
    final busy = jobs.any(
      (j) => j.state == 'converting' || j.state == 'waiting',
    );
    if (state.running && !busy) _finished();
  }

  void _finished() {
    _stopClock();
    state = state.copyWith(running: false);
    final done = state.jobs.any((j) => j.state == 'done');
    _ended.add(done ? ConvertEnd.finished : ConvertEnd.none);
  }

  void _startClock() {
    _since = DateTime.now();
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      state = state.copyWith(
        elapsed: _before + DateTime.now().difference(_since!),
      );
    });
  }

  void _stopClock() {
    if (_since != null) _before += DateTime.now().difference(_since!);
    _since = null;
    _clock?.cancel();
    _clock = null;
  }

  ConvertOptions optionsFor({
    String quality = 'source',
    int height = 0,
    int audioKbps = 0,
    int fromMs = 0,
    int toMs = 0,
    String crop = '',
    int frameEvery = 0,
    int width = 0,
    String codec = 'av1',
    int targetMb = 0,
  }) => ConvertOptions(
    quality: quality,
    height: height,
    audioKbps: audioKbps,
    fromMs: BigInt.from(fromMs),
    toMs: BigInt.from(toMs),
    crop: crop,
    frameEvery: frameEvery,
    width: width,
    codec: codec,
    targetMb: targetMb,
    outDir: state.outDir,
  );

  /// Adds files with a format or tool; they wait for "Démarrer".
  Future<void> add(
    ConvertChoice choice,
    List<String> files,
    ConvertOptions options,
  ) async {
    final api = _api;
    if (api == null || files.isEmpty) return;
    final added = await api.add(
      choice.category.name,
      choice.target,
      files,
      options,
    );
    state = state.copyWith(
      jobs: [...state.jobs, ...added],
      last: choice,
      lastOptions: options,
      selected: added.isEmpty ? state.selected : added.last.id,
    );
  }

  /// Files dropped on the queue: with the last format or tool, those of
  /// its category only. False when nothing was chosen yet.
  Future<bool> addDropped(List<String> files) async {
    final choice = state.last;
    final options = state.lastOptions;
    if (choice == null || options == null) return false;
    final fit = files.where((f) => convertAccepts(choice.category, f)).toList();
    if (fit.isEmpty) return true;
    if (choice.joins && fit.length < 2) return true;
    await add(choice, fit, options);
    return true;
  }

  ConvertOptions _optionsOf(ConvertPick pick) => optionsFor(
    quality: pick.preset.quality,
    height: pick.preset.height,
    audioKbps: pick.preset.kbps == 0 ? 192 : pick.preset.kbps,
  );

  void _remember(ConvertPick pick) {
    state = state.copyWith(
      recents: [
        pick,
        for (final r in state.recents)
          if (r != pick) r,
      ].take(6).toList(),
    );
  }

  /// Files added in Convertir: each with its kind's output. Returns how
  /// many no tool takes (left out).
  Future<int> addFiles(List<String> files) async {
    final api = _api;
    if (api == null || files.isEmpty) return 0;
    final groups = <ConvertCategory, List<String>>{};
    var skipped = 0;
    for (final f in files) {
      final kind = convertKindOf(f);
      if (kind == null) {
        skipped++;
      } else {
        (groups[kind] ??= []).add(f);
      }
    }
    for (final MapEntry(key: kind, value: paths) in groups.entries) {
      final pick = state.defaultFor(kind);
      final added = await api.add(
        pick.category.name,
        pick.choice.target,
        paths,
        _optionsOf(pick),
      );
      state = state.copyWith(
        jobs: [...state.jobs, ...added],
        picks: {...state.picks, for (final j in added) j.id: pick},
        selected: added.isEmpty ? state.selected : added.first.id,
      );
    }
    return skipped;
  }

  /// A job's output changed: the core has no update, so the job is
  /// replaced where it stood. A running job keeps its output.
  Future<void> retarget(String id, ConvertPick pick) async {
    final api = _api;
    final at = state.jobs.indexWhere((j) => j.id == id);
    if (api == null || at < 0) return;
    final job = state.jobs[at];
    if (job.state == 'converting') return;
    await api.remove(id);
    final added = await api.add(
      pick.category.name,
      pick.choice.target,
      job.inputs,
      _optionsOf(pick),
    );
    final jobs = [...state.jobs]..removeWhere((j) => j.id == id);
    jobs.insertAll(at.clamp(0, jobs.length), added);
    final picks = {...state.picks}..remove(id);
    state = state.copyWith(
      jobs: jobs,
      picks: {...picks, for (final j in added) j.id: pick},
      selected: state.selected == id && added.isNotEmpty
          ? added.first.id
          : state.selected,
    );
    _remember(pick);
  }

  /// « Tout convertir en »: the output of new files of [kinds] (the pick's
  /// own kind by default), and of those waiting in the queue; tools' jobs
  /// and finished ones keep theirs.
  Future<void> applyAll(ConvertPick pick, {Set<ConvertCategory>? kinds}) async {
    final targets = kinds ?? {pick.category};
    state = state.copyWith(
      defaults: {...state.defaults, for (final k in targets) k: pick},
    );
    _remember(pick);
    for (final job in List.of(state.jobs)) {
      if (job.state == 'converting' || job.state == 'done') continue;
      if (!state.picks.containsKey(job.id)) continue;
      if (!targets.contains(convertKindOf(job.inputs.first))) continue;
      if (state.picks[job.id] == pick) continue;
      await retarget(job.id, pick);
    }
  }

  Future<void> start() async {
    final api = _api;
    if (api == null || !state.hasWork) return;
    await api.start(multi: state.multi);
    state = state.copyWith(running: true);
    _startClock();
  }

  Future<void> stop() async {
    await _api?.stop();
  }

  Future<void> remove(String id) async {
    await _api?.remove(id);
    state = state.copyWith(
      jobs: [
        for (final j in state.jobs)
          if (j.id != id) j,
      ],
      selected: state.selected == id ? null : state.selected,
    );
  }

  /// Stops everything, empties the list and the elapsed time.
  Future<void> clear() async {
    await _api?.clear();
    _stopClock();
    _before = Duration.zero;
    state = state.copyWith(
      jobs: const [],
      selected: null,
      running: false,
      elapsed: Duration.zero,
    );
  }

  void select(String? id) => state = state.copyWith(selected: id);

  void setMulti(bool v) => state = state.copyWith(multi: v);
  void setShutdown(bool v) => state = state.copyWith(shutdown: v);
  void setNotify(bool v) => state = state.copyWith(notify: v);

  Future<void> setOutDir(String dir) async {
    state = state.copyWith(outDir: dir);
    await ref.read(settingsStoreProvider).write('convertDir', dir);
  }
}

/// Files dropped on the window from the Explorer (Windows runner).
final droppedFilesProvider = StreamProvider<List<String>>((ref) {
  final controller = StreamController<List<String>>();
  const channel = MethodChannel('org.miarina.media/drop');
  channel.setMethodCallHandler((call) async {
    if (call.method == 'files' && call.arguments is List) {
      controller.add([
        for (final f in call.arguments as List)
          if (f is String) f,
      ]);
    }
  });
  ref.onDispose(() {
    channel.setMethodCallHandler(null);
    controller.close();
  });
  return controller.stream;
});

/// Windows' own shutdown, with its 60 s warning; [cancelShutdown] stops it.
Future<void> shutdownPc() => Process.run('shutdown', [
  '/s',
  '/t',
  '60',
  '/c',
  'Miarina Media : conversions terminées.',
]);

Future<void> cancelShutdown() => Process.run('shutdown', ['/a']);

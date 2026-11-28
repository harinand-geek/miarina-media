import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../src/rust/api/online.dart' show OnlineTrack;
import 'native_online.dart';
import 'online_data.dart' show OnlineFailure, OnlineFailureKind;

/// Windows: NewPipeExtractor in a small Java process shipped with the app
/// (tools/online, tool/online_helper/OnlineHelper.java; decision 0013),
/// about twice as fast as a yt-dlp run per stream. Started at the first
/// use, stopped after [idle] without requests; one JSON request per line.
class HelperOnline implements NativeOnline {
  HelperOnline(
    this.java,
    this.classPath, {
    this.idle = const Duration(minutes: 10),
  });

  /// tools/online next to the app, when it was shipped (not in a dev
  /// build).
  static HelperOnline? find() {
    final app = File(Platform.resolvedExecutable).parent;
    final root = Directory('${app.path}\\tools\\online');
    final java = File('${root.path}\\runtime\\bin\\javaw.exe');
    final lib = Directory('${root.path}\\lib');
    if (!java.existsSync() || !lib.existsSync()) return null;
    final jars = [
      for (final f in lib.listSync())
        if (f is File && f.path.toLowerCase().endsWith('.jar')) f.path,
    ];
    if (!jars.any((j) => j.endsWith('online-helper.jar'))) return null;
    return HelperOnline(java.path, jars.join(';'));
  }

  final String java;
  final String classPath;
  final Duration idle;

  Process? _process;
  Future<Process>? _starting;
  final _pending = <int, Completer<Map<String, Object?>>>{};
  var _nextId = 1;
  Timer? _idleTimer;

  Future<Process> _start() async {
    final lang = Platform.localeName.split(RegExp('[_-]')).first;
    final p = await Process.start(java, [
      // Small and quiet: a bounded heap, no shared archive warnings.
      '-Xmx192m',
      '-XX:+UseSerialGC',
      '-Xshare:auto',
      '-cp',
      classPath,
      'OnlineHelper',
      lang.isEmpty ? 'fr' : lang,
      'FR',
    ]);
    p.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_onLine, onDone: () => _onExit(p));
    // The library's messages: drained, never shown.
    p.stderr.drain<void>();
    unawaited(p.exitCode.then((_) => _onExit(p)));
    return p;
  }

  void _onLine(String line) {
    try {
      final json = jsonDecode(line);
      if (json is! Map<String, Object?>) return;
      final id = json['id'];
      if (id is int) _pending.remove(id)?.complete(json);
    } catch (_) {}
  }

  void _onExit(Process p) {
    if (!identical(_process, p)) return;
    _process = null;
    _starting = null;
    final waiting = Map.of(_pending);
    _pending.clear();
    for (final c in waiting.values) {
      if (!c.isCompleted) {
        c.completeError(
          const OnlineFailure(OnlineFailureKind.other, 'helper stopped'),
        );
      }
    }
  }

  Future<Map<String, Object?>> _ask(
    Map<String, Object?> request,
    Duration timeout,
  ) async {
    var p = _process;
    if (p == null) {
      _starting ??= _start();
      try {
        p = _process = await _starting!;
      } catch (e) {
        _starting = null;
        throw OnlineFailure(OnlineFailureKind.tools, '$e');
      }
    }
    _idleTimer?.cancel();
    final id = _nextId++;
    final done = Completer<Map<String, Object?>>();
    _pending[id] = done;
    p.stdin.writeln(jsonEncode({...request, 'id': id}));
    try {
      final res = await done.future.timeout(timeout);
      if (res['ok'] == true) return res;
      final kind = OnlineFailureKind.values.firstWhere(
        (k) => k.name == res['code'],
        orElse: () => OnlineFailureKind.other,
      );
      throw OnlineFailure(kind, '${res['detail'] ?? ''}');
    } on TimeoutException {
      _pending.remove(id);
      throw const OnlineFailure(
        OnlineFailureKind.slow,
        'YouTube took too long',
      );
    } finally {
      _armIdle();
    }
  }

  /// Nothing asked for a while: the process goes, its memory with it.
  void _armIdle() {
    _idleTimer?.cancel();
    if (_pending.isNotEmpty) return;
    _idleTimer = Timer(idle, () {
      if (_pending.isEmpty) {
        _process?.kill();
        _process = null;
        _starting = null;
      }
    });
  }

  @override
  Future<List<OnlineTrack>> search(String query, {int limit = 20}) async {
    final res = await _ask({
      'op': 'search',
      'query': query,
      'limit': limit,
    }, const Duration(seconds: 30));
    final tracks = res['tracks'];
    return [
      if (tracks is List)
        for (final r in tracks)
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
  }

  @override
  Future<NativeStream> resolve(
    String videoId, {
    bool clip = false,
    bool fresh = false,
  }) async {
    final res = await _ask({
      'op': 'resolve',
      'videoId': videoId,
      'clip': clip,
      'fresh': fresh,
    }, const Duration(seconds: 60));
    final url = res['url'];
    if (url is! String || !url.startsWith('https://')) {
      throw const OnlineFailure(OnlineFailureKind.unavailable, 'no stream');
    }
    return NativeStream(Uri.parse(url), res['mime'] as String?);
  }

  @visibleForTesting
  int get waiting => _pending.length;
}

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../playback/settings_store.dart';
import 'dj_controller.dart';

/// Background analysis runs on Windows, never in widget tests.
final djBackgroundAnalysisProvider = Provider<bool>(
  (ref) =>
      Platform.isWindows && !Platform.environment.containsKey('FLUTTER_TEST'),
);

/// Starts the DJ analysis 45 s after launch (the app has settled), unless
/// it is switched off in DJ familial: the session wakes up silently (no
/// engine, no sound) and analyses its scope one file at a time.
class DjBackgroundAnalysis extends ConsumerStatefulWidget {
  const DjBackgroundAnalysis({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<DjBackgroundAnalysis> createState() =>
      _DjBackgroundAnalysisState();
}

class _DjBackgroundAnalysisState extends ConsumerState<DjBackgroundAnalysis> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (ref.read(djBackgroundAnalysisProvider) &&
        ref.read(djSupportedProvider)) {
      _timer = Timer(const Duration(seconds: 45), _start);
    }
  }

  Future<void> _start() async {
    final store = ref.read(settingsStoreProvider);
    // The app's DJ choices; the first session held this one before.
    final prefs = await store.read(DjController.prefsKey);
    final raw = prefs is Map
        ? prefs
        : await store.read(DjController.sessionKey);
    if (!mounted) return;
    if (raw is Map && raw['backgroundAnalysis'] == false) return;
    ref.read(djProvider);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

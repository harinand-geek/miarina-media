import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../design/theme.dart';
import '../design/tokens.dart';
import '../features/browser/browser_screen.dart';
import '../features/cinema/cinema_screen.dart';
import '../features/cinema/personal_videos_screen.dart';
import '../features/cinema/series_screen.dart';
import '../features/cinema/watch_screen.dart';
import '../features/focus/focus_player.dart';
import '../features/focus/focus_screen.dart';
import '../features/get/get_history_screen.dart';
import '../features/convert/convert_screen.dart';
import '../features/get/get_screens.dart';
import '../features/health/health_screens.dart';
import '../features/history/history_screen.dart';
import '../features/alarm/alarm_screen.dart';
import '../features/dj/dj_screen.dart';
import '../features/home/mix_screen.dart';
import '../features/home/month_recap.dart';
import '../features/import/welcome_screen.dart';
import '../features/playlists/playlists_screen.dart';
import '../features/online/online_screen.dart';
import '../features/search/search_screen.dart';
import '../features/recorder/recorder_screen.dart';
import '../features/tools/screenshot_tool.dart';
import '../features/settings/settings_screen.dart';
import '../features/torrents/torrents_screen.dart';
import '../features/home/listen_home_screen.dart';
import '../features/library/albums_screen.dart';
import '../features/library/group_screen.dart';
import '../features/library/library_data.dart';
import '../features/library/tracks_screen.dart';
import '../features/now_playing/mobile_player.dart';
import '../features/now_playing/now_playing_screen.dart';
import '../features/shell/desktop_shell.dart';
import '../features/shell/mobile_shell.dart';

/// Route paths, one per screen ID of the handoff (Handoff §05).
abstract final class Routes {
  static const listenHome = '/listen';
  static const welcome = '/welcome';
  static const history = '/listen/history';
  static const recap = '/listen/recap';
  static const mix = '/listen/mix';
  static const alarm = '/listen/alarm';
  static const dj = '/listen/dj';
  static const alarmRinging = '/alarm';
  static const search = '/listen/search';

  /// Online listening (decision 0011): YouTube search, `?q=`.
  static const online = '/listen/online';
  static const albums = '/listen/music/albums';
  static const album = '/listen/music/albums/album';
  static const artists = '/listen/music/artists';
  static const artist = '/listen/music/artists/artist';
  static const tracks = '/listen/music/tracks';
  static const playlists = '/listen/music/playlists';
  static const playlist = '/listen/music/playlists/playlist';
  static const favorites = '/listen/music/favorites';
  static const cinema = '/listen/cinema';
  static const series = '/listen/cinema/series';
  static const watch = '/listen/cinema/watch';
  static const personalVideos = '/listen/cinema/personal';
  static const focus = '/listen/focus';
  static const focusProgram = '/listen/focus/program';
  static const focusPlayer = '/listen/focus/player';
  static const audiobooks = '/listen/focus/books';
  static const missing = '/listen/library/missing';
  static const duplicates = '/listen/library/duplicates';
  static const get = '/get';
  static const getAnalysis = '/get/analysis';
  static const getDownloads = '/get/downloads';
  static const getBatch = '/get/batch';

  /// Outils PC (Windows): Convertir, Enregistrer l'écran.
  static const convert = '/get/convert';
  static const recorder = '/get/recorder';

  /// Outils PC › Capture d'écran: its settings and shortcuts in the
  /// workspace.
  static const screenshot = '/get/screenshot';
  static const getBrowser = '/get/browser';
  static const getTorrents = '/get/torrents';
  static const getHistory = '/get/history';
  static const settings = '/settings';
  static const now = '/now';
  static const player = '/player';
}

/// Windows gets the sidebar shell, Android the tab shell (tablets included:
/// they get a navigation rail in a later lot). Overridden in tests.
final desktopShellProvider = Provider<bool>((ref) => !Platform.isAndroid);

// Development hook for automated screenshots (no input injection): the
// screen to start on, e.g. --dart-define=MM_START_ROUTE=/now?tab=queue.
// Development builds (those pointed at a scratch MM_DATA_DIR) also read it
// from the environment, so one build can be captured on several screens.
const _startRoute = String.fromEnvironment('MM_START_ROUTE');
const _devData = String.fromEnvironment('MM_DATA_DIR');

String _devStartRoute() {
  if (_startRoute.isNotEmpty || _devData.isEmpty) return _startRoute;
  return Platform.environment['MM_START_ROUTE'] ?? '';
}

/// True when the app was started to open a file ("Ouvrir avec Miarina
/// Media", a double-click): the file plays first, the welcome screens wait
/// for the next launch. Overridden in main.
final launchedWithMediaProvider = Provider<bool>((ref) => false);

/// First screen: the Listen home (handoff D1). Overridden in tests.
final initialRouteProvider = Provider<String>((ref) {
  final dev = _devStartRoute();
  return dev.isEmpty ? Routes.listenHome : dev;
});

final routerProvider = Provider<GoRouter>((ref) {
  final desktop = ref.watch(desktopShellProvider);
  GoRoute screen(String path, Widget Function() build) => GoRoute(
    path: path,
    pageBuilder: (context, state) =>
        _ScreenPage(key: state.pageKey, child: build()),
  );
  return GoRouter(
    initialLocation: ref.watch(initialRouteProvider),
    routes: [
      // The music alarm rings, above everything (decision 0013).
      GoRoute(
        path: Routes.alarmRinging,
        pageBuilder: (context, state) => NoTransitionPage(
          key: state.pageKey,
          child: const AlarmRingingScreen(),
        ),
      ),
      // A-03, above the tab shell.
      GoRoute(
        path: Routes.player,
        pageBuilder: (context, state) => PlayerPage(key: state.pageKey),
      ),
      // A-04: the Android video page covers the tabs; Windows keeps the
      // sidebar (W-C3), so the route sits in the shell there.
      // A-F2: the Android long-format player also covers the tabs.
      if (!desktop)
        GoRoute(
          path: Routes.focusPlayer,
          pageBuilder: (context, state) =>
              _ScreenPage(key: state.pageKey, child: const FocusPlayerScreen()),
        ),
      if (!desktop)
        GoRoute(
          path: Routes.watch,
          pageBuilder: (context, state) => _ScreenPage(
            key: state.pageKey,
            child: const _DarkPlayer(child: WatchScreen()),
          ),
        ),
      ShellRoute(
        builder: (context, state, child) => desktop
            ? DesktopShell(
                location: state.uri.path,
                uri: state.uri.toString(),
                child: child,
              )
            : MobileShell(location: state.uri.path, child: child),
        routes: [
          screen(Routes.listenHome, () => const ListenHomeScreen()),
          screen(Routes.dj, () => const DjScreen()),
          screen(
            Routes.albums,
            () => const GroupsScreen(kind: GroupKind.album),
          ),
          screen(
            Routes.artists,
            () => const GroupsScreen(kind: GroupKind.artist),
          ),
          GoRoute(
            path: Routes.mix,
            pageBuilder: (context, state) => _ScreenPage(
              key: state.pageKey,
              child: MixScreen(
                kind:
                    MixKind.values
                        .asNameMap()[state.uri.queryParameters['kind']] ??
                    MixKind.moment,
              ),
            ),
          ),
          GoRoute(
            path: Routes.album,
            pageBuilder: (context, state) => _ScreenPage(
              key: state.pageKey,
              child: GroupScreen(
                kind: GroupKind.album,
                name: state.uri.queryParameters['name'] ?? '',
              ),
            ),
          ),
          GoRoute(
            path: Routes.artist,
            pageBuilder: (context, state) => _ScreenPage(
              key: state.pageKey,
              child: GroupScreen(
                kind: GroupKind.artist,
                name: state.uri.queryParameters['name'] ?? '',
              ),
            ),
          ),
          screen(Routes.tracks, () => const TracksScreen()),
          GoRoute(
            path: Routes.now,
            pageBuilder: (context, state) => _ScreenPage(
              key: state.pageKey,
              // Always on the dark veil over the cover (W-M3), so it keeps
              // the dark palette in the light theme too.
              child: _DarkPlayer(
                child: NowPlayingScreen(
                  tab:
                      NowTab.values
                          .asNameMap()[state.uri.queryParameters['tab']] ??
                      NowTab.lyrics,
                ),
              ),
            ),
          ),
          GoRoute(
            path: Routes.playlists,
            pageBuilder: (context, state) => _ScreenPage(
              key: const ValueKey('playlists'),
              child: PlaylistsScreen(
                selected: int.tryParse(state.uri.queryParameters['id'] ?? ''),
              ),
            ),
          ),
          GoRoute(
            path: Routes.playlist,
            pageBuilder: (context, state) => _ScreenPage(
              key: state.pageKey,
              child: PlaylistPage(
                id: int.tryParse(state.uri.queryParameters['id'] ?? '') ?? -1,
              ),
            ),
          ),
          screen(Routes.favorites, () => const TracksScreen(favorites: true)),
          screen(Routes.history, () => const HistoryScreen()),
          screen(Routes.recap, () => const MonthRecapScreen()),
          screen(Routes.alarm, () => const AlarmScreen()),
          screen(Routes.missing, () => const MissingScreen()),
          screen(Routes.duplicates, () => const DuplicatesScreen()),
          screen(Routes.welcome, () => const WelcomeScreen()),
          GoRoute(
            path: Routes.search,
            // Same page while typing: only the results change.
            pageBuilder: (context, state) => _ScreenPage(
              key: const ValueKey('search'),
              child: SearchScreen(query: state.uri.queryParameters['q'] ?? ''),
            ),
          ),
          GoRoute(
            path: Routes.online,
            // Same page while typing, as for the search.
            pageBuilder: (context, state) => _ScreenPage(
              key: const ValueKey('online'),
              child: OnlineScreen(query: state.uri.queryParameters['q'] ?? ''),
            ),
          ),
          screen(Routes.cinema, () => const CinemaScreen()),
          GoRoute(
            path: Routes.series,
            pageBuilder: (context, state) => _ScreenPage(
              key: state.pageKey,
              child: SeriesScreen(
                name: state.uri.queryParameters['name'] ?? '',
              ),
            ),
          ),
          if (desktop)
            screen(Routes.watch, () => const _DarkPlayer(child: WatchScreen())),
          screen(Routes.personalVideos, () => const PersonalVideosScreen()),
          screen(Routes.focus, () => const FocusScreen()),
          screen(
            Routes.audiobooks,
            () => const FocusScreen(initial: FocusFilter.books),
          ),
          GoRoute(
            path: Routes.focusProgram,
            pageBuilder: (context, state) => _ScreenPage(
              key: state.pageKey,
              child: FocusProgramScreen(
                name: state.uri.queryParameters['name'] ?? '',
              ),
            ),
          ),
          if (desktop)
            screen(Routes.focusPlayer, () => const FocusPlayerScreen()),
          screen(Routes.get, () => const GetHomeScreen()),
          GoRoute(
            path: Routes.getAnalysis,
            pageBuilder: (context, state) => _ScreenPage(
              key: state.pageKey,
              child: GetAnalysisScreen(
                key: ValueKey(state.uri.toString()),
                url: state.uri.queryParameters['url'] ?? '',
                tab: state.uri.queryParameters['tab'] ?? 'video',
              ),
            ),
          ),
          screen(Routes.getBatch, () => const GetBatchScreen()),
          if (desktop && Platform.isWindows)
            screen(Routes.convert, () => const ConvertScreen()),
          if (desktop && Platform.isWindows)
            screen(Routes.recorder, () => const RecorderScreen()),
          if (desktop && Platform.isWindows)
            screen(Routes.screenshot, () => const ScreenshotToolScreen()),
          GoRoute(
            path: Routes.getDownloads,
            pageBuilder: (context, state) => _ScreenPage(
              key: state.pageKey,
              child: DownloadsScreen(
                key: ValueKey(state.uri.toString()),
                tab: state.uri.queryParameters['tab'] ?? 'active',
              ),
            ),
          ),
          // Not ported yet from the Tauri app: said so, nothing simulated.
          screen(Routes.getBrowser, () => const BrowserScreen()),
          screen(Routes.getTorrents, () => const TorrentsScreen()),
          screen(Routes.getHistory, () => const GetHistoryScreen()),
          screen(Routes.settings, () => const SettingsScreen()),
          GoRoute(
            path: '${Routes.settings}/:section',
            pageBuilder: (context, state) => _ScreenPage(
              key: state.pageKey,
              child: SettingsScreen(
                section: SettingsSection.values
                    .asNameMap()[state.pathParameters['section']],
              ),
            ),
          ),
        ],
      ),
    ],
  );
});

/// The video player stays dark in both themes: its controls sit on the
/// picture.
class _DarkPlayer extends StatelessWidget {
  const _DarkPlayer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Theme(data: buildMmTheme(MmColors.dark), child: child);
}

/// Screen change (handoff §03). Windows: content fades in and rises 8 px
/// in 160 ms; navigation chrome does not move. Android: a fade through —
/// the page leaving fades out quickly, the page coming in (opaque, so the
/// two never show through each other) fades in a moment later while it
/// grows from 97 %, as Android apps do. Only transforms and opacity are
/// animated (no rebuild per frame). Reduced motion: a short fade only.
class _ScreenPage extends CustomTransitionPage<void> {
  _ScreenPage({super.key, required super.child})
    : super(
        transitionDuration: Duration(milliseconds: _android ? 260 : 200),
        reverseTransitionDuration: Duration(milliseconds: _android ? 140 : 120),
        transitionsBuilder: (context, animation, secondary, child) {
          final motion = MmMotion.of(context);
          if (_android) {
            // Opaque page, and the text style pages above the tab shell
            // (player, video, Focus) have no Scaffold to give.
            child = Material(color: MmColors.of(context).bg, child: child);
            final fade = CurvedAnimation(
              parent: animation,
              curve: const Interval(0.3, 1, curve: Curves.easeOut),
              reverseCurve: Curves.easeIn,
            );
            if (motion.reduced) {
              return FadeTransition(opacity: fade, child: child);
            }
            return FadeTransition(
              opacity: fade,
              child: ScaleTransition(
                scale: Tween(begin: 0.97, end: 1.0).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: MmMotion.standard,
                    reverseCurve: Curves.easeIn,
                  ),
                ),
                child: child,
              ),
            );
          }
          // Fade-through: the page is opaque, so the old one fades out
          // under it instead of showing through it (two pages of text on
          // top of each other); it waits a fifth of the time, then rises.
          final fade = CurvedAnimation(
            parent: animation,
            curve: const Interval(0.2, 1, curve: Curves.easeOut),
            reverseCurve: Curves.easeIn,
          );
          final curved = CurvedAnimation(
            parent: animation,
            curve: MmMotion.standard,
          );
          child = Material(color: MmColors.of(context).bg, child: child);
          if (motion.reduced) {
            return FadeTransition(opacity: fade, child: child);
          }
          return FadeTransition(
            opacity: fade,
            child: SlideTransition(
              position: Tween(
                begin: Offset(0, motion.screenRise / 800),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      );

  static final _android = Platform.isAndroid;
}

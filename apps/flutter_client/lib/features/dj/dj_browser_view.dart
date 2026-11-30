import 'dart:io' show Directory;

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/widgets/toast.dart';
import '../../src/rust/api/library.dart';
import '../import/import_data.dart'
    show FolderKind, WatchedFolder, libraryFoldersProvider;
import '../import/welcome_screen.dart' show pickFolder, scanFolders;
import '../playlists/playlists_data.dart';
import '../../l10n/app_localizations.dart';
import 'dj_controller.dart';
import 'dj_model.dart';
import 'dj_style.dart';
import 'dj_texts.dart';

/// Loads a track on a deck (the screen asks before replacing an audible
/// one) and opens the tempo correction.
typedef DjLoad = void Function(int deck, LibraryItem track);
typedef DjTrackAction = void Function(LibraryItem track);

/// Where the table's titles come from.
sealed class _Source {
  const _Source();
}

class _All extends _Source {
  const _All();
  @override
  bool operator ==(Object other) => other is _All;
  @override
  int get hashCode => 0;
}

class _Playlist extends _Source {
  const _Playlist(this.id);
  final int id;
  @override
  bool operator ==(Object other) => other is _Playlist && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

class _Genre extends _Source {
  const _Genre(this.name);
  final String name;
  @override
  bool operator ==(Object other) =>
      other is _Genre && other.name.toLowerCase() == name.toLowerCase();
  @override
  int get hashCode => name.toLowerCase().hashCode;
}

class _Folder extends _Source {
  const _Folder(this.path);
  final String path;
  @override
  bool operator ==(Object other) => other is _Folder && other.path == path;
  @override
  int get hashCode => path.hashCode;
}

String _folderLabel(String folder) {
  final parts = folder.replaceAll(r'\', '/').split('/')
    ..removeWhere((p) => p.isEmpty);
  // A drive root (a USB stick): « E: ».
  if (parts.length == 1 && parts.single.endsWith(':')) return parts.single;
  if (parts.length < 2) return parts.isEmpty ? folder : parts.last;
  return '${parts[parts.length - 2]} › ${parts.last}';
}

/// Sources, table and side panel (bottom of the screen).
class DjBrowserView extends ConsumerStatefulWidget {
  const DjBrowserView({
    super.key,
    required this.onLoad,
    required this.onCorrectBpm,
  });
  final DjLoad onLoad;
  final DjTrackAction onCorrectBpm;

  @override
  ConsumerState<DjBrowserView> createState() => _DjBrowserViewState();
}

class _DjBrowserViewState extends ConsumerState<DjBrowserView> {
  _Source _source = const _All();
  String _search = '';
  bool _close = false, _unplayed = false, _analysed = false;
  bool _adding = false;

  /// A folder (a USB stick…) joins the library like in Réglages, is
  /// scanned, then shown and analysed.
  Future<void> _addFolder() async {
    final path = await pickFolder(ref, FolderKind.music);
    if (path == null || !mounted) return;
    setState(() => _adding = true);
    try {
      await scanFolders(ref);
      await ref.read(djProvider.notifier).refreshLibrary();
    } finally {
      if (mounted) {
        final count = ref
            .read(djProvider)
            .library
            .where((t) => !t.isVideo && djInFolder(t.path, path))
            .length;
        setState(() {
          _adding = false;
          _source = _Folder(path);
        });
        showMmToast(
          context,
          count == 0
              ? L10n.of(context).djFolderNone(_folderLabel(path))
              : L10n.of(context).djFolderAdded(count, _folderLabel(path)),
          icon: Icons.folder_open_rounded,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(djProvider.select((s) => s.library));
    final playlists = ref.watch(playlistsProvider).value ?? const [];
    final watched =
        ref.watch(libraryFoldersProvider).value ?? const <WatchedFolder>[];
    final byId = {for (final t in library) t.id: t};
    // Genres from the tags, grouped whatever the case, most common first.
    final genreCount = <String, (String, int)>{};
    for (final t in library) {
      if (t.isVideo) continue;
      final g = djGenre(t);
      if (g == null) continue;
      final key = g.toLowerCase();
      final seen = genreCount[key];
      genreCount[key] = (seen?.$1 ?? g, (seen?.$2 ?? 0) + 1);
    }
    final genres = genreCount.values.toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final folders = <_FolderRow>[
      for (final f in watched)
        if (f.kind == FolderKind.music ||
            library.any((t) => !t.isVideo && djInFolder(t.path, f.path)))
          (
            path: f.path,
            label: _folderLabel(f.path),
            count: library
                .where((t) => !t.isVideo && djInFolder(t.path, f.path))
                .length,
            online: Directory(f.path).existsSync(),
          ),
    ];

    final source = _source;
    List<LibraryItem> base = switch (source) {
      _All() => library,
      _Playlist(:final id) => [
        for (final item
            in ref.watch(playlistProvider(id)).value?.items ??
                const <LibraryItem>[])
          if (byId[item.id] != null) byId[item.id]!,
      ],
      _Folder(:final path) =>
        library.where((t) => djInFolder(t.path, path)).toList(),
      _Genre(:final name) =>
        library.where((t) => djInScope(t, '$djGenreScope$name')).toList(),
    };

    return Container(
      color: DjPro.row,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 200,
            child: _Sources(
              selected: source,
              total: library.length,
              playlists: [
                for (final p in playlists) (p.id.toInt(), p.name, p.count),
              ],
              folders: folders,
              genres: genres.take(12).toList(),
              onSelect: (s) => setState(() => _source = s),
              onAddFolder: _addFolder,
              adding: _adding,
            ),
          ),
          Container(width: 1, color: DjPro.seam),
          Expanded(
            child: _Table(
              base: base,
              search: _search,
              close: _close,
              unplayed: _unplayed,
              analysed: _analysed,
              onSearch: (v) => setState(() => _search = v),
              onFilters: (close, unplayed, analysed) => setState(() {
                _close = close;
                _unplayed = unplayed;
                _analysed = analysed;
              }),
              onLoad: widget.onLoad,
              onCorrectBpm: widget.onCorrectBpm,
            ),
          ),
          Container(width: 1, color: DjPro.seam),
          SizedBox(width: 360, child: _SidePanel(onLoad: widget.onLoad)),
        ],
      ),
    );
  }
}

// ── Sources ──────────────────────────────────────────────────────────────

/// A followed folder of the library, as the sources show it.
typedef _FolderRow = ({String path, String label, int count, bool online});

class _Sources extends ConsumerWidget {
  const _Sources({
    required this.selected,
    required this.total,
    required this.playlists,
    required this.folders,
    required this.genres,
    required this.onSelect,
    required this.onAddFolder,
    required this.adding,
  });
  final _Source selected;
  final int total;
  final List<(int, String, int)> playlists;
  final List<_FolderRow> folders;

  /// Genre names and their number of titles.
  final List<(String, int)> genres;
  final ValueChanged<_Source> onSelect;
  final VoidCallback onAddFolder;
  final bool adding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Text(text, style: DjPro.cap()),
    );
    Widget row(_Source source, String label, int count, {bool online = true}) =>
        _SourceRow(
          label: label,
          count: count,
          selected: source == selected,
          offline: !online,
          onTap: () => onSelect(source),
        );

    // Progress over the analysis scope.
    final scope = s.analysisTracks.where((t) => !t.isVideo).toList();
    final done = scope.where((t) => s.analyses.containsKey(t.id)).length;
    final finished = scope.isNotEmpty && done >= scope.length;
    final progress = s.analysing && s.analysisTotal > 0
        ? (s.analysed / s.analysisTotal).clamp(0.0, 1.0)
        : scope.isEmpty
        ? 0.0
        : (done / scope.length).clamp(0.0, 1.0);
    final key = s.analysisScope;
    final scopeLabel = key == null
        ? L10n.of(context).djAllMusic
        : key.startsWith(djGenreScope)
        ? L10n.of(context).djGenreScope(key.substring(djGenreScope.length))
        : _folderLabel(key);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 8),
            children: [
              heading(L10n.of(context).djLibraryCaps),
              row(const _All(), L10n.of(context).djAllMusic, total),
              if (playlists.isNotEmpty)
                heading(L10n.of(context).djPlaylistsCaps),
              for (final (id, name, count) in playlists)
                row(_Playlist(id), name, count),
              heading(L10n.of(context).djFoldersCaps),
              for (final f in folders)
                row(_Folder(f.path), f.label, f.count, online: f.online),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                child: DjFlatButton(
                  label: adding
                      ? L10n.of(context).djAddingFolder
                      : L10n.of(context).djAddFolder,
                  height: 24,
                  fontSize: 10,
                  muted: true,
                  expand: true,
                  semanticLabel: L10n.of(context).djAddFolderHint,
                  onTap: adding ? null : onAddFolder,
                ),
              ),
              if (genres.isNotEmpty) heading(L10n.of(context).djGenresCaps),
              for (final (name, count) in genres)
                row(_Genre(name), name, count),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: DjPro.line)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      L10n.of(context).djLocalAnalysis,
                      style: DjPro.cap(),
                    ),
                  ),
                  Text(
                    '$done/${scope.length}',
                    style: DjPro.mono(10, c: DjPro.fg2),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Semantics(
                label: L10n.of(context).djLocalAnalysisLabel,
                value: L10n.of(context).djAnalysedOf(done, scope.length),
                child: Container(
                  height: 3,
                  color: DjPro.slot,
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: progress,
                    child: Container(color: DjPro.fg2),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _ScopePicker(
                label: scopeLabel,
                folders: folders,
                genres: genres,
                selected: s.analysisScope,
                onChanged: dj.setAnalysisScope,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.analysing
                          ? L10n.of(context).djAnalysisRunning
                          : finished
                          ? L10n.of(context).djAnalysisDone
                          : L10n.of(context).djAnalysisPaused,
                      style: DjPro.text(11, c: DjPro.fg2),
                    ),
                  ),
                  DjFlatButton(
                    label: s.analysing
                        ? L10n.of(context).djSuspend
                        : finished
                        ? L10n.of(context).djRestart
                        : L10n.of(context).djResume,
                    height: 22,
                    fontSize: 10,
                    semanticLabel: s.analysing
                        ? L10n.of(context).djSuspendAnalysis
                        : L10n.of(context).djAnalyseNew,
                    onTap: s.analysing ? dj.cancelAnalysis : dj.analyseLibrary,
                  ),
                  const SizedBox(width: 4),
                  DjMiniButton(
                    icon: Icons.restart_alt_rounded,
                    tooltip: L10n.of(context).djClearCacheHint,
                    onTap: () => _confirmClear(context, dj),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Tooltip(
                message: L10n.of(context).djBackgroundHint,
                child: _Toggle(
                  label: L10n.of(context).djBackground,
                  on: s.backgroundAnalysis,
                  onTap: () => dj.setBackgroundAnalysis(!s.backgroundAnalysis),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> _confirmClear(BuildContext context, DjController dj) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: DjPro.mixer,
      title: Text(
        L10n.of(context).djClearCacheQ,
        style: DjPro.text(15, weight: 700, c: DjPro.white),
      ),
      content: Text(
        L10n.of(context).djClearCacheBody,
        style: DjPro.text(12.5, c: DjPro.fg2),
      ),
      actions: [
        DjFlatButton(
          label: L10n.of(context).cancel.toUpperCase(),
          height: 28,
          muted: true,
          onTap: () => Navigator.pop(context, false),
        ),
        DjFlatButton(
          label: L10n.of(context).djClearCacheGo,
          height: 28,
          onTap: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  if (ok == true) await dj.clearAnalysisCache();
}

/// « Portée » of the session: all the music, a followed folder or a genre
/// (analysis and suggestions).
class _ScopePicker extends StatelessWidget {
  const _ScopePicker({
    required this.label,
    required this.folders,
    required this.genres,
    required this.selected,
    required this.onChanged,
  });
  final String label;
  final List<_FolderRow> folders;
  final List<(String, int)> genres;
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: L10n.of(context).djScopeHint,
    color: DjPro.mixer,
    onSelected: (v) => onChanged(v.isEmpty ? null : v),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: '',
        height: 30,
        child: Text(L10n.of(context).djAllMusic, style: DjPro.text(12)),
      ),
      for (final f in folders)
        PopupMenuItem(
          value: f.path,
          height: 30,
          child: Text(
            '${f.label}${f.online ? '' : ' (${L10n.of(context).djNotConnected})'}',
            style: DjPro.text(12, c: f.online ? DjPro.fg : DjPro.off),
          ),
        ),
      if (genres.isNotEmpty) const PopupMenuDivider(),
      for (final (name, count) in genres)
        PopupMenuItem(
          value: '$djGenreScope$name',
          height: 30,
          child: Text(
            L10n.of(context).djGenreScopeCount(name, count),
            style: DjPro.text(12),
          ),
        ),
    ],
    child: Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1C),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: DjPro.border),
      ),
      child: Row(
        children: [
          Text(L10n.of(context).djScope, style: DjPro.cap()),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DjPro.text(11, weight: 600, c: DjPro.fg),
            ),
          ),
          const Icon(Icons.expand_more_rounded, size: 14, color: DjPro.label),
        ],
      ),
    ),
  );
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.offline = false,
  });
  final String label;
  final int count;
  final bool selected, offline;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label:
        '${L10n.of(context).djSourceRow(label, count)}${offline ? ', ${L10n.of(context).djNotConnected}' : ''}',
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      hoverColor: DjPro.rowAlt,
      child: Container(
        height: 26,
        padding: const EdgeInsets.only(left: 12, right: 10),
        decoration: BoxDecoration(
          color: selected ? DjPro.button : null,
          border: Border(
            left: BorderSide(
              color: selected ? DjPro.fg2 : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                offline ? '$label · ${L10n.of(context).djNotConnected}' : label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DjPro.text(
                  12,
                  weight: selected ? 700 : 500,
                  c: offline
                      ? DjPro.off
                      : selected
                      ? DjPro.white
                      : DjPro.fg,
                ),
              ),
            ),
            Text('$count', style: DjPro.mono(10, c: DjPro.label)),
          ],
        ),
      ),
    ),
  );
}

// ── Table ────────────────────────────────────────────────────────────────

const _cols = <double>[22, -1.4, -1, 56, 104, 62, 48, 84, 98];

class _Table extends ConsumerWidget {
  const _Table({
    required this.base,
    required this.search,
    required this.close,
    required this.unplayed,
    required this.analysed,
    required this.onSearch,
    required this.onFilters,
    required this.onLoad,
    required this.onCorrectBpm,
  });
  final List<LibraryItem> base;
  final String search;
  final bool close, unplayed, analysed;
  final ValueChanged<String> onSearch;
  final void Function(bool close, bool unplayed, bool analysed) onFilters;
  final DjLoad onLoad;
  final DjTrackAction onCorrectBpm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final leadBpm = s.effectiveBpm(s.decks[s.lead].track?.id);
    final needle = search.trim().toLowerCase();
    final rows = [
      for (final t in base)
        if (!t.isVideo &&
            (needle.isEmpty ||
                '${t.title} ${t.artist ?? ''}'.toLowerCase().contains(
                  needle,
                )) &&
            (!unplayed || !s.played.contains(t.id)) &&
            (!analysed || s.analyses.containsKey(t.id)) &&
            (!close || djTempoClose(leadBpm, s.effectiveBpm(t.id))))
          t,
    ];
    final energy = djEnergyLevels(s.analyses);
    final onA = s.decks[0].track?.id, onB = s.decks[1].track?.id;
    final queued = {for (final q in s.queue) q.id};

    Widget filter(String label, bool on, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(left: 6),
      child: _Toggle(label: label, on: on, onTap: onTap),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          color: DjPro.row,
          child: Row(
            children: [
              SizedBox(width: 280, child: _SearchField(onChanged: onSearch)),
              const SizedBox(width: 4),
              filter(
                L10n.of(context).djTempoClose,
                close,
                () => onFilters(!close, unplayed, analysed),
              ),
              filter(
                L10n.of(context).djUnplayed,
                unplayed,
                () => onFilters(close, !unplayed, analysed),
              ),
              filter(
                L10n.of(context).djAnalysed,
                analysed,
                () => onFilters(close, unplayed, !analysed),
              ),
              const Spacer(),
              Text(
                L10n.of(context).djTrackCount(rows.length),
                style: DjPro.mono(10, c: DjPro.label),
              ),
            ],
          ),
        ),
        Container(
          height: 24,
          color: DjPro.mixer,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: _Cells(
            cells: [
              const SizedBox(),
              for (final (h, right) in [
                (L10n.of(context).djColTitle, false),
                (L10n.of(context).djColArtist, false),
                ('BPM', true),
                (L10n.of(context).djColAnalysis, false),
                (L10n.of(context).djColEnergy, false),
                (L10n.of(context).djColDuration, true),
                (L10n.of(context).djColState, false),
                (L10n.of(context).djColLoad, true),
              ])
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: right
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Text(h, maxLines: 1, style: DjPro.cap()),
                ),
            ],
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Text(
                    s.library.isEmpty
                        ? L10n.of(context).djNoTracks
                        : L10n.of(context).djNoMatch,
                    style: DjPro.text(12, c: DjPro.fg2),
                  ),
                )
              : ListView.builder(
                  itemExtent: 28,
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final t = rows[i];
                    final a = s.analyses[t.id];
                    final error = s.analysisErrors[t.id];
                    final bpm = s.effectiveBpm(t.id);
                    final (state, stateColor) = t.missing
                        ? (L10n.of(context).djRowMissing, DjPro.danger)
                        : t.id == onA
                        ? (L10n.of(context).djRowOnDeck('A'), DjPro.deckAStrong)
                        : t.id == onB
                        ? (L10n.of(context).djRowOnDeck('B'), DjPro.deckBStrong)
                        : queued.contains(t.id)
                        ? (L10n.of(context).djRowQueued, DjPro.fg)
                        : s.excluded.contains(t.id) || s.artistExcluded(t)
                        ? (L10n.of(context).djRowExcluded, DjPro.off)
                        : s.played.contains(t.id)
                        ? (L10n.of(context).djRowPlayed, DjPro.fg2)
                        : error != null
                        ? (L10n.of(context).djRowError, DjPro.danger)
                        : ('', DjPro.off);
                    final (
                      analysisText,
                      analysisColor,
                    ) = s.bpmOverrides.containsKey(t.id)
                        ? (L10n.of(context).djAnaCorrected, DjPro.label)
                        : error != null
                        ? (L10n.of(context).djAnaUnavailable, DjPro.danger)
                        : a == null
                        ? (L10n.of(context).djAnaPending, DjPro.off)
                        : a.bpm == null || a.confidence < djReliableConfidence
                        ? (L10n.of(context).djAnaUncertain, DjPro.warn)
                        : (L10n.of(context).djAnaReliable, DjPro.label);
                    return _TrackRow(
                      track: t,
                      number: i + 1,
                      alt: i.isOdd,
                      bpm: bpm,
                      analysis: (analysisText, analysisColor),
                      energy: energy[t.id],
                      state: (state, stateColor),
                      onLoad: onLoad,
                      onCorrectBpm: onCorrectBpm,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _Cells extends StatelessWidget {
  const _Cells({required this.cells});
  final List<Widget> cells;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < cells.length; i++)
        if (_cols[i] < 0)
          Expanded(
            flex: (-_cols[i] * 10).round(),
            child: Padding(
              padding: const EdgeInsets.only(left: 8, right: 4),
              child: Align(alignment: Alignment.centerLeft, child: cells[i]),
            ),
          )
        else
          SizedBox(
            width: _cols[i],
            child: Padding(
              padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
              child: cells[i],
            ),
          ),
    ],
  );
}

class _TrackRow extends ConsumerStatefulWidget {
  const _TrackRow({
    required this.track,
    required this.number,
    required this.alt,
    required this.bpm,
    required this.analysis,
    required this.energy,
    required this.state,
    required this.onLoad,
    required this.onCorrectBpm,
  });
  final LibraryItem track;
  final int number;
  final bool alt;
  final double? bpm;
  final (String, Color) analysis, state;
  final int? energy;
  final DjLoad onLoad;
  final DjTrackAction onCorrectBpm;

  @override
  ConsumerState<_TrackRow> createState() => _TrackRowState();
}

class _TrackRowState extends ConsumerState<_TrackRow> {
  bool _hover = false;

  Future<void> _menu(Offset at) async {
    final dj = ref.read(djProvider.notifier);
    final t = widget.track;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      color: DjPro.mixer,
      position: RelativeRect.fromRect(
        at & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        for (final (value, label) in [
          ('A', L10n.of(context).djLoadOn('A')),
          ('B', L10n.of(context).djLoadOn('B')),
          ('queue', L10n.of(context).djAddToQueue),
          ('bpm', L10n.of(context).djFixBpm),
          ('reanalyse', L10n.of(context).djReanalyse),
          ('exclude', L10n.of(context).djExcludeTitle),
          if (t.artist?.trim().isNotEmpty ?? false)
            ('artist', L10n.of(context).djExcludeArtist),
        ])
          PopupMenuItem(
            value: value,
            height: 32,
            child: Text(label, style: DjPro.text(12)),
          ),
      ],
    );
    switch (choice) {
      case 'A':
        widget.onLoad(0, t);
      case 'B':
        widget.onLoad(1, t);
      case 'queue':
        dj.enqueue(t);
      case 'bpm':
        widget.onCorrectBpm(t);
      case 'reanalyse':
        await dj.reanalyse(t);
      case 'exclude':
        dj.exclude(t);
      case 'artist':
        dj.excludeArtist(t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dj = ref.read(djProvider.notifier);
    final t = widget.track;
    final (analysisText, analysisColor) = widget.analysis;
    final (state, stateColor) = widget.state;
    final secs = t.durationSecs ?? 0;
    final duration = Duration(milliseconds: (secs * 1000).round());
    final row = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onSecondaryTapDown: (d) => _menu(d.globalPosition),
        onLongPressStart: (d) => _menu(d.globalPosition),
        child: Container(
          color: _hover
              ? DjPro.button
              : widget.alt
              ? DjPro.rowAlt
              : DjPro.row,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: _Cells(
            cells: [
              Text(
                '${widget.number}',
                style: DjPro.mono(9.5, c: DjPro.off),
                textAlign: TextAlign.right,
              ),
              Text(
                t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DjPro.text(12, weight: 700, c: DjPro.white),
              ),
              Text(
                t.artist ?? '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DjPro.text(12, c: DjPro.fg2),
              ),
              Text(
                widget.bpm?.toStringAsFixed(1) ?? '—',
                textAlign: TextAlign.right,
                style: DjPro.mono(11, c: DjPro.fg),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  analysisText,
                  style: DjPro.text(11, weight: 600, c: analysisColor),
                ),
              ),
              _EnergyBars(level: widget.energy),
              Text(
                secs > 0 ? djTime(duration) : '—',
                textAlign: TextAlign.right,
                style: DjPro.mono(11, c: DjPro.fg2),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    state,
                    maxLines: 1,
                    style: DjPro.text(10.5, weight: 700, c: stateColor),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  DjMiniButton(
                    text: 'A',
                    tooltip: L10n.of(context).djLoadOn('A'),
                    color: DjPro.deckAStrong,
                    onTap: t.missing ? null : () => widget.onLoad(0, t),
                  ),
                  const SizedBox(width: 4),
                  DjMiniButton(
                    text: 'B',
                    tooltip: L10n.of(context).djLoadOn('B'),
                    color: DjPro.deckBStrong,
                    onTap: t.missing ? null : () => widget.onLoad(1, t),
                  ),
                  const SizedBox(width: 4),
                  DjMiniButton(
                    text: '+',
                    tooltip: L10n.of(context).djAddToQueue,
                    onTap: () => dj.enqueue(t),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      label:
          '${L10n.of(context).djRowLabel(t.title, t.artist ?? L10n.of(context).unknownArtist, widget.bpm == null ? L10n.of(context).djUnknownTempo : '${widget.bpm!.round()} BPM', analysisText)}${state.isEmpty ? '' : ', $state'}',
      customSemanticsActions: {
        CustomSemanticsAction(label: L10n.of(context).djFixBpm): () =>
            widget.onCorrectBpm(t),
        CustomSemanticsAction(label: L10n.of(context).djExcludeTitle): () =>
            dj.exclude(t),
        CustomSemanticsAction(label: L10n.of(context).djReanalyse): () =>
            dj.reanalyse(t),
        if (t.artist?.trim().isNotEmpty ?? false)
          CustomSemanticsAction(label: L10n.of(context).djExcludeArtist): () =>
              dj.excludeArtist(t),
      },
      child: Draggable<LibraryItem>(
        data: t,
        maxSimultaneousDrags: t.missing ? 0 : 1,
        feedback: _DragChip(track: t),
        child: row,
      ),
    );
  }
}

class _EnergyBars extends StatelessWidget {
  const _EnergyBars({required this.level});
  final int? level;
  @override
  Widget build(BuildContext context) => Semantics(
    label: level == null
        ? L10n.of(context).djEnergyUnknown
        : L10n.of(context).djEnergyOf(level!),
    excludeSemantics: true,
    child: Row(
      children: [
        for (var k = 1; k <= 5; k++) ...[
          Container(
            width: 8,
            height: 8,
            color: level != null && k <= level!
                ? DjPro.fg2
                : const Color(0xFF333333),
          ),
          if (k < 5) const SizedBox(width: 2),
        ],
      ],
    ),
  );
}

class _DragChip extends StatelessWidget {
  const _DragChip({required this.track});
  final LibraryItem track;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: DjPro.mixer,
        border: Border.all(color: DjPro.fg2),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        track.title,
        style: DjPro.text(12, weight: 700, c: DjPro.white),
      ),
    ),
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    toggled: on,
    label: label,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? DjPro.lineStrong : const Color(0xFF1C1C1C),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: on ? DjPro.fg2 : DjPro.border),
        ),
        child: Text(
          label,
          style: DjPro.text(
            10.5,
            weight: 700,
            tracking: .04,
            c: on ? DjPro.white : DjPro.fg2,
          ),
        ),
      ),
    ),
  );
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.onChanged});
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 24,
    child: TextField(
      onChanged: onChanged,
      style: DjPro.text(12),
      cursorColor: DjPro.fg,
      decoration: InputDecoration(
        isDense: true,
        hintText: L10n.of(context).djSearchHint,
        hintStyle: DjPro.text(12, c: DjPro.off),
        prefixIcon: const Icon(Icons.search_rounded, size: 15),
        prefixIconColor: DjPro.label,
        prefixIconConstraints: const BoxConstraints(minWidth: 28),
        contentPadding: const EdgeInsets.symmetric(vertical: 5),
        filled: true,
        fillColor: DjPro.strip,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: const BorderSide(color: DjPro.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: const BorderSide(color: DjPro.fg2),
        ),
      ),
    ),
  );
}

// ── Side panel: queue, suggestions, history ──────────────────────────────

class _SidePanel extends ConsumerStatefulWidget {
  const _SidePanel({required this.onLoad});
  final DjLoad onLoad;
  @override
  ConsumerState<_SidePanel> createState() => _SidePanelState();
}

class _SidePanelState extends ConsumerState<_SidePanel> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(djProvider);
    final labels = [
      L10n.of(context).djTabQueue(s.queue.length),
      L10n.of(context).djTabSuggestions,
      L10n.of(context).djTabHistory,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 34,
          color: DjPro.row,
          child: Row(
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: _tab == i,
                    label: labels[i],
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () => setState(() => _tab = i),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _tab == i ? DjPro.tabActive : null,
                          border: Border(
                            bottom: BorderSide(
                              color: _tab == i ? DjPro.fg : DjPro.line,
                              width: _tab == i ? 2 : 1,
                            ),
                          ),
                        ),
                        child: Text(
                          labels[i],
                          style: DjPro.text(
                            10.5,
                            weight: 700,
                            tracking: .04,
                            c: _tab == i ? DjPro.white : DjPro.fg2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (_tab) {
            0 => _QueueTab(onLoad: widget.onLoad),
            1 => const _SuggestionsTab(),
            _ => const _HistoryTab(),
          },
        ),
      ],
    );
  }
}

class _QueueTab extends ConsumerWidget {
  const _QueueTab({required this.onLoad});
  final DjLoad onLoad;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    return DragTarget<LibraryItem>(
      onAcceptWithDetails: (d) => dj.enqueue(d.data),
      builder: (context, candidates, _) => Container(
        foregroundDecoration: candidates.isEmpty
            ? null
            : BoxDecoration(border: Border.all(color: DjPro.fg2, width: 2)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: DjSegment(
                labels: [
                  L10n.of(context).djKeepQueue,
                  L10n.of(context).djCompleteAuto,
                ],
                selected: s.complement ? 1 : 0,
                expand: true,
                fontSize: 10.5,
                onChanged: (i) => dj.complement(i == 1),
              ),
            ),
            Expanded(
              child: s.queue.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        L10n.of(context).djQueueEmpty,
                        textAlign: TextAlign.center,
                        style: DjPro.text(12, c: DjPro.fg2),
                      ),
                    )
                  : ListView.builder(
                      itemExtent: 38,
                      itemCount: s.queue.length,
                      itemBuilder: (context, i) {
                        final t = s.queue[i];
                        final bpm = s.effectiveBpm(t.id);
                        final row = Container(
                          padding: const EdgeInsets.only(left: 8, right: 6),
                          decoration: BoxDecoration(
                            color: i == 0 ? DjPro.tabActive : null,
                            border: const Border(
                              bottom: BorderSide(color: DjPro.line),
                            ),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 18,
                                child: Text(
                                  '${i + 1}',
                                  style: DjPro.mono(10, c: DjPro.label),
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: DjPro.text(
                                        12,
                                        weight: 700,
                                        c: DjPro.white,
                                      ),
                                    ),
                                    Text(
                                      i == 0
                                          ? '${t.artist ?? '—'}, ${s.lockedNext ? L10n.of(context).djNextLocked : L10n.of(context).djNextTrack}'
                                          : t.artist ?? '—',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: DjPro.text(10.5, c: DjPro.fg2),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                bpm?.toStringAsFixed(1) ?? '—',
                                style: DjPro.mono(10.5, c: DjPro.fg),
                              ),
                              const SizedBox(width: 6),
                              if (i == 0)
                                DjMiniButton(
                                  icon: s.lockedNext
                                      ? Icons.lock_rounded
                                      : Icons.lock_open_rounded,
                                  color: s.lockedNext ? DjPro.fg : null,
                                  tooltip: s.lockedNext
                                      ? L10n.of(context).djUnlockNext
                                      : L10n.of(context).djLockNext,
                                  onTap: () => dj.lockNext(!s.lockedNext),
                                )
                              else
                                DjMiniButton(
                                  icon: Icons.arrow_upward_rounded,
                                  tooltip: L10n.of(context).djMoveUp,
                                  onTap: s.lockedNext && i == 1
                                      ? null
                                      : () => dj.move(i, i - 1),
                                ),
                              DjMiniButton(
                                icon: Icons.close_rounded,
                                tooltip: L10n.of(context).djRemoveFromQueue,
                                onTap: () => dj.remove(i),
                              ),
                            ],
                          ),
                        );
                        return Draggable<LibraryItem>(
                          data: t,
                          feedback: _DragChip(track: t),
                          child: row,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestionsTab extends ConsumerWidget {
  const _SuggestionsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    final suggestions = djSuggestions(s);
    final lead = s.decks[s.lead].track;
    final bpm = s.effectiveBpm(lead?.id);
    final energy = djEnergyLevels(s.analyses)[lead?.id];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.centerLeft,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: DjPro.line)),
          ),
          child: Text(
            lead == null
                ? L10n.of(context).djReferenceNone
                : L10n.of(context).djReference(
                    DjPro.letter(s.lead),
                    bpm == null ? '—' : '${bpm.round()} BPM',
                    '${energy ?? '—'}',
                  ),
            style: DjPro.mono(10, c: DjPro.label),
          ),
        ),
        Expanded(
          child: suggestions.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    L10n.of(context).djSuggestionsEmpty,
                    textAlign: TextAlign.center,
                    style: DjPro.text(12, c: DjPro.fg2),
                  ),
                )
              : ListView.builder(
                  itemExtent: 44,
                  itemCount: suggestions.length,
                  itemBuilder: (context, i) {
                    final sug = suggestions[i];
                    final b = s.effectiveBpm(sug.track.id);
                    return Draggable<LibraryItem>(
                      data: sug.track,
                      feedback: _DragChip(track: sug.track),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: DjPro.line)),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 44,
                              child: Text(
                                b == null ? '—' : b.toStringAsFixed(0),
                                style: DjPro.mono(12, c: DjPro.fg, bold: true),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    sug.track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: DjPro.text(
                                      12,
                                      weight: 700,
                                      c: DjPro.white,
                                    ),
                                  ),
                                  Text(
                                    djReasonsText(
                                      L10n.of(context),
                                      sug.reasons,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: DjPro.text(10.5, c: DjPro.fg2),
                                  ),
                                ],
                              ),
                            ),
                            DjMiniButton(
                              text: '+',
                              tooltip: L10n.of(context).djAddSuggestion,
                              onTap: () => dj.enqueue(sug.track),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(djProvider);
    final dj = ref.read(djProvider.notifier);
    final byId = {for (final t in s.library) t.id: t};
    String two(int v) => v.toString().padLeft(2, '0');
    // The newest first; the occurrence now on an audible deck is « en
    // cours ».
    final rows = [
      for (final h in s.history.reversed)
        if (byId[h.trackId] != null) (h, byId[h.trackId]!),
    ];
    bool current(DjHistoryEntry h) {
      final d = h.deck;
      return d != null &&
          s.decks[d].track?.id == h.trackId &&
          s.decks[d].snapshot.isPlaying &&
          h.status == DjHistoryStatus.played &&
          s.history.lastWhere((x) => x.deck == d).id == h.id;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    L10n.of(context).djHistoryEmpty,
                    textAlign: TextAlign.center,
                    style: DjPro.text(12, c: DjPro.fg2),
                  ),
                )
              : ListView.builder(
                  itemExtent: 38,
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final (h, t) = rows[i];
                    final (status, color) = current(h)
                        ? (L10n.of(context).djHistNow, DjPro.fg)
                        : switch (h.status) {
                            DjHistoryStatus.played => (
                              L10n.of(context).djRowPlayed,
                              DjPro.fg2,
                            ),
                            DjHistoryStatus.preloaded => (
                              L10n.of(context).djHistPreloaded,
                              DjPro.off,
                            ),
                            DjHistoryStatus.skipped => (
                              L10n.of(context).djHistSkipped,
                              DjPro.off,
                            ),
                            DjHistoryStatus.error => (
                              L10n.of(context).djRowError,
                              DjPro.danger,
                            ),
                          };
                    final deck = h.deck == null
                        ? ''
                        : L10n.of(context).djHistDeck(DjPro.letter(h.deck!));
                    return Semantics(
                      label: L10n.of(context).djHistRowLabel(
                        '${two(h.at.hour)}:${two(h.at.minute)}',
                        t.title,
                        deck,
                        status,
                      ),
                      excludeSemantics: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: DjPro.line)),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 42,
                              child: Text(
                                '${two(h.at.hour)}:${two(h.at.minute)}',
                                style: DjPro.mono(10.5, c: DjPro.label),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: DjPro.text(
                                      12,
                                      weight: 700,
                                      c: DjPro.white,
                                    ),
                                  ),
                                  Text(
                                    '${t.artist ?? '—'}$deck',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: DjPro.text(10.5, c: DjPro.fg2),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              status,
                              style: DjPro.text(10.5, weight: 700, c: color),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (s.excludedArtists.isNotEmpty || s.excluded.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
            child: Text(
              [
                if (s.excluded.isNotEmpty)
                  L10n.of(context).djTitlesExcluded(s.excluded.length),
                if (s.excludedArtists.isNotEmpty)
                  L10n.of(context)
                      .djArtistsExcluded(s.excludedArtists.join(', ')),
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: DjPro.text(10.5, c: DjPro.label),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: DjFlatButton(
            label: L10n.of(context).djResetHistory,
            height: 26,
            fontSize: 10,
            expand: true,
            onTap:
                s.history.isEmpty &&
                    s.played.isEmpty &&
                    s.excluded.isEmpty &&
                    s.excludedArtists.isEmpty
                ? null
                : dj.clearHistory,
          ),
        ),
      ],
    );
  }
}

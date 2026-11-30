import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/mm_icons.g.dart';
import '../../design/tokens.dart';
import '../../design/widgets/pressable.dart';
import '../../l10n/app_localizations.dart';
import '../cinema/cinema_widgets.dart' show PillSegment;
import '../get/get_screens.dart' show bytes;
import '../tools/tools_style.dart';
import 'convert_data.dart';
import 'convert_picker.dart';

// Outils PC › Convertir. Functions from design_handoff_outils_pc (screen
// 4); the look is proposition B (design/proposition-convertir-pro,
// chosen by the owner on 2026-11-30), in the Outils PC workspace.

/// "Ajouter des fichiers": the files chosen (tests answer it).
final convertFilePickerProvider =
    Provider<Future<List<String>> Function(String label, List<String> ext)>(
      (_) =>
          (label, ext) async => [
            for (final f in await openFiles(
              acceptedTypeGroups: [XTypeGroup(label: label, extensions: ext)],
            ))
              f.path,
          ],
    );

String _clock(Duration d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

String choiceLabel(L10n t, ConvertChoice c) => switch (c.target) {
  'join' => t.toolJoin,
  'cut' => t.toolCut,
  'crop' => t.toolCrop,
  'compress' => t.toolCompress,
  'frames' => t.toolFrames,
  'record' => t.toolRecord,
  'extract' => t.toolExtract,
  'resize' => t.toolResize,
  final f => '→ ${f.toUpperCase()}',
};

String choiceHelp(L10n t, ConvertChoice c) => switch (c.target) {
  'mp4' => t.fmtHelpMp4,
  'mkv' => t.fmtHelpMkv,
  'webm' => t.fmtHelpWebm,
  'avi' => t.fmtHelpAvi,
  '3gp' => t.fmtHelp3gp,
  'mov' => t.fmtHelpMov,
  'gif' => t.fmtHelpGif,
  'mp3' => t.fmtHelpMp3,
  'm4a' => t.fmtHelpM4a,
  'flac' => t.fmtHelpFlac,
  'wav' => t.fmtHelpWav,
  'ogg' => t.fmtHelpOgg,
  'opus' => t.fmtHelpOpus,
  'png' => t.fmtHelpPng,
  'jpg' => t.fmtHelpJpg,
  'webp' => t.fmtHelpWebp,
  'ico' => t.fmtHelpIco,
  'bmp' => t.fmtHelpBmp,
  'join' =>
    c.category == ConvertCategory.video
        ? t.toolHelpJoinVideo
        : t.toolHelpJoinAudio,
  'cut' => t.toolHelpCut,
  'crop' => t.toolHelpCrop,
  'compress' => t.toolHelpCompress,
  'frames' => t.toolHelpFrames,
  'record' => t.toolHelpRecord,
  'extract' => t.toolHelpExtract,
  _ => t.toolHelpResize,
};

IconData _toolIcon(String target) => switch (target) {
  'join' => PhosphorRegular.arrowsMerge,
  'cut' => PhosphorRegular.scissors,
  'crop' => PhosphorRegular.crop,
  'compress' => PhosphorRegular.fileZip,
  'frames' => PhosphorRegular.images,
  'record' => PhosphorRegular.record,
  'extract' => PhosphorRegular.waveform,
  _ => PhosphorRegular.arrowsOutSimple,
};

IconData _categoryIcon(ConvertCategory c) => switch (c) {
  ConvertCategory.video => PhosphorRegular.filmStrip,
  ConvertCategory.audio => PhosphorRegular.musicNote,
  ConvertCategory.image => PhosphorRegular.image,
};

String _categoryLabel(L10n t, ConvertCategory c) => switch (c) {
  ConvertCategory.video => t.catVideo,
  ConvertCategory.audio => t.catAudio,
  ConvertCategory.image => t.catImage,
};

/// The handoff's category tints (text, ground).
(Color, Color) _tint(MmColors c, ConvertCategory cat) {
  final dark = c.brightness == Brightness.dark;
  return switch (cat) {
    ConvertCategory.video => (c.chipText, c.accentSubtle),
    ConvertCategory.audio =>
      dark
          ? (const Color(0xFF8FB3D9), const Color(0xFF242424))
          : (const Color(0xFF2F5F8F), const Color(0xFFE3EDF7)),
    ConvertCategory.image =>
      dark
          ? (const Color(0xFFE8B04B), const Color(0xFF2B2616))
          : (const Color(0xFF8A5D00), const Color(0xFFFBF0D9)),
  };
}

ConvertCategory _categoryOf(String name) =>
    ConvertCategory.values.asNameMap()[name] ?? ConvertCategory.video;

/// Outils PC › Convertir, proposition B: the queue as a table, the selected
/// file in an inspector, the output and the folder below. In the rail's
/// tools (Compresser, Découper…), files go through the tool's settings.
class ConvertScreen extends ConsumerStatefulWidget {
  const ConvertScreen({super.key});

  @override
  ConsumerState<ConvertScreen> createState() => _ConvertScreenState();
}

class _ConvertScreenState extends ConsumerState<ConvertScreen> {
  StreamSubscription<ConvertEnd>? _ended;

  @override
  void initState() {
    super.initState();
    _ended = ref.read(convertProvider.notifier).ended.listen(_onEnd);
    // A recording sent here: it joins the queue (or the tool's settings).
    final pending = ref.read(convertPendingProvider);
    if (pending.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final tool = ref.read(convertToolProvider);
        if (tool != null) {
          await _openTool(tool);
        } else {
          ref.read(convertPendingProvider.notifier).set(const []);
          await _addFiles(pending);
        }
      });
    }
  }

  @override
  void dispose() {
    _ended?.cancel();
    super.dispose();
  }

  void _toast(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          // Informative: leaves on its own even with its button.
          persist: false,
          action: action,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
  }

  Future<void> _onEnd(ConvertEnd end) async {
    if (!mounted || end != ConvertEnd.finished) return;
    final t = L10n.of(context);
    final s = ref.read(convertProvider);
    if (s.notify) {
      _toast(
        t.convDone,
        action: SnackBarAction(
          label: t.convOpenFolder,
          onPressed: () => Process.run('explorer.exe', [s.outDir]),
        ),
      );
    }
    if (s.shutdown) {
      await shutdownPc();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) {
          final c = MmColors.of(ctx);
          return AlertDialog(
            backgroundColor: c.surface2,
            title: Text(
              t.convShutdownTitle,
              style: MmType.title.copyWith(color: c.fg),
            ),
            content: Text(
              t.convShutdownBody,
              style: MmType.body.copyWith(color: c.fgSoft),
            ),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: c.accent,
                  foregroundColor: const Color(0xFF062320),
                ),
                onPressed: () {
                  cancelShutdown();
                  ref.read(convertProvider.notifier).setShutdown(false);
                  Navigator.of(ctx).pop();
                },
                child: Text(t.convShutdownCancel, style: MmType.labelStrong),
              ),
            ],
          );
        },
      );
    }
  }

  /// Files for Convertir: each kind takes its output; others are said.
  Future<void> _addFiles(List<String> files) async {
    final skipped = await ref.read(convertProvider.notifier).addFiles(files);
    if (skipped > 0 && mounted) _toast(L10n.of(context).tkSkipped(skipped));
  }

  /// A tool's settings, with the files waiting for it.
  Future<void> _openTool(ConvertChoice tool, {List<String>? files}) async {
    if (files != null) {
      ref.read(convertPendingProvider.notifier).set([
        for (final f in files)
          if (convertAccepts(tool.category, f)) f,
      ]);
    }
    await showDialog<void>(
      context: context,
      builder: (_) => Theme(
        data: Theme.of(context),
        child: _ChoiceDialog(choice: tool),
      ),
    );
  }

  Future<void> _pickFiles() async {
    final t = L10n.of(context);
    final tool = ref.read(convertToolProvider);
    final files = await ref.read(convertFilePickerProvider)(
      tool == null ? t.navConvert : _categoryLabel(t, tool.category),
      tool == null
          ? {for (final c in ConvertCategory.values) ...convertExtensions[c]!}
                .toList()
          : convertExtensions[tool.category]!,
    );
    if (files.isEmpty || !mounted) return;
    await _take(files);
  }

  Future<void> _pickFolder() async {
    final dir = await getDirectoryPath();
    if (dir == null) return;
    final found = <String>[];
    try {
      await for (final e in Directory(dir).list()) {
        if (e is File && convertKindOf(e.path) != null) found.add(e.path);
        if (found.length > 500) break;
      }
    } catch (_) {}
    found.sort();
    if (found.isEmpty || !mounted) return;
    await _take(found);
  }

  /// Files chosen or dropped: to the queue, or to the tool's settings.
  Future<void> _take(List<String> files) async {
    final tool = ref.read(convertToolProvider);
    if (tool == null) {
      await _addFiles(files);
    } else {
      await _openTool(tool, files: files);
    }
  }

  Future<void> _remove() async {
    final t = L10n.of(context);
    final s = ref.read(convertProvider);
    final job = s.jobs.where((j) => j.id == s.selected).firstOrNull;
    if (job == null) return;
    if (job.state == 'converting') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          final c = MmColors.of(ctx);
          return AlertDialog(
            backgroundColor: c.surface2,
            content: Text(
              t.convRemoveRunning(job.name),
              style: MmType.body.copyWith(color: c.fgSoft),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(t.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(t.convRemove, style: TextStyle(color: c.danger)),
              ),
            ],
          );
        },
      );
      if (ok != true) return;
    }
    await ref.read(convertProvider.notifier).remove(job.id);
  }

  /// The output of [job] (null: « Tout convertir en »), chosen under the
  /// widget of [anchor].
  Future<void> _chooseOutput(BuildContext anchor, ConvertJob? job) async {
    final box = anchor.findRenderObject() as RenderBox?;
    if (box == null) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final s = ref.read(convertProvider);
    final ctl = ref.read(convertProvider.notifier);
    final kind = job == null ? null : convertKindOf(job.inputs.first);
    final kinds = switch (kind) {
      null => ConvertCategory.values.toSet(),
      // A video can also become sound.
      ConvertCategory.video => {ConvertCategory.video, ConvertCategory.audio},
      final k => {k},
    };
    final same = [
      for (final j in s.jobs)
        if (s.picks.containsKey(j.id) &&
            j.state != 'converting' &&
            j.state != 'done' &&
            convertKindOf(j.inputs.first) == kind)
          j,
    ];
    final result = await showConvertPicker(
      context,
      anchor: rect,
      kinds: kinds,
      current: job == null
          ? s.defaultFor(ConvertCategory.video)
          : s.picks[job.id],
      recents: s.recents,
      applyCount: job == null ? 0 : same.length,
    );
    if (result == null || !mounted) return;
    final (pick, all) = result;
    if (job == null) {
      // A sound output takes the videos too (their soundtrack).
      await ctl.applyAll(
        pick,
        kinds: pick.category == ConvertCategory.audio
            ? {ConvertCategory.audio, ConvertCategory.video}
            : {pick.category},
      );
    } else if (all) {
      await ctl.applyAll(pick, kinds: {kind!});
    } else {
      await ctl.retarget(job.id, pick);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final s = ref.watch(convertProvider);
    final tool = ref.watch(convertToolProvider);
    final ctl = ref.read(convertProvider.notifier);
    final available = ref.watch(convertApiProvider) != null;
    ref.listen(droppedFilesProvider, (_, next) async {
      final files = next.value;
      if (files == null || files.isEmpty) return;
      await _take(files);
    });
    final selected = s.jobs.where((j) => j.id == s.selected).firstOrNull;

    final toolbar = Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Tk.hair)),
      ),
      child: Row(
        children: [
          TkButton(
            label: t.convAddFiles,
            icon: PhosphorRegular.plus,
            onTap: available ? _pickFiles : null,
          ),
          const SizedBox(width: 4),
          TkButton(
            label: t.convAddFolder,
            icon: PhosphorRegular.folderPlus,
            quiet: true,
            onTap: available ? _pickFolder : null,
          ),
          Container(
            width: 1,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            color: Tk.line,
          ),
          TkButton(
            label: t.convRemove,
            icon: PhosphorRegular.minusCircle,
            quiet: true,
            onTap: s.selected == null ? null : _remove,
          ),
          TkButton(
            label: t.tkClear,
            icon: PhosphorRegular.broom,
            quiet: true,
            onTap: s.jobs.isEmpty ? null : ctl.clear,
          ),
        ],
      ),
    );

    final center = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        toolbar,
        if (tool != null) _ToolStrip(tool: tool),
        if (!available)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              t.convToolsMissing,
              style: Tk.text(12.5, c: MmColors.graphite.warning),
            ),
          ),
        Expanded(
          child: s.jobs.isEmpty
              ? _Empty(tool: tool, onAdd: available ? _pickFiles : null)
              : _Table(
                  jobs: s.jobs,
                  selected: s.selected,
                  picks: s.picks,
                  onOutput: _chooseOutput,
                ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: center),
                // Narrow windows keep the queue whole.
                if (box.maxWidth >= 1000)
                  _Inspector(
                    job: selected,
                    pick: selected == null ? null : s.picks[selected.id],
                    onOutput: _chooseOutput,
                  ),
              ],
            ),
          ),
        ),
        _Footer(
          state: s,
          tool: tool,
          available: available,
          onOutput: (anchor) => _chooseOutput(anchor, null),
        ),
      ],
    );
  }
}

/// The rail's tool: what it does; video or sound where it serves both.
class _ToolStrip extends ConsumerWidget {
  const _ToolStrip({required this.tool});
  final ConvertChoice tool;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final both = tool.target == 'cut' || tool.target == 'join';
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Tk.panel,
        border: Border(bottom: BorderSide(color: Tk.hair)),
      ),
      child: Row(
        children: [
          Icon(_toolIcon(tool.target), size: 17, color: Tk.fg2),
          const SizedBox(width: 10),
          Text(
            choiceLabel(t, tool),
            style: Tk.text(13, weight: FontWeight.w600),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              choiceHelp(t, tool),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Tk.text(12.5, c: Tk.fg3),
            ),
          ),
          if (both)
            for (final c in const [
              ConvertCategory.video,
              ConvertCategory.audio,
            ])
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: TkButton(
                  label: _categoryLabel(t, c),
                  height: 28,
                  quiet: tool.category != c,
                  onTap: () => ref
                      .read(convertToolProvider.notifier)
                      .set(ConvertChoice(c, tool.target, tool: true)),
                ),
              ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.tool, required this.onAdd});
  final ConvertChoice? tool;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              tool == null
                  ? PhosphorRegular.arrowsClockwise
                  : _toolIcon(tool!.target),
              size: 34,
              color: Tk.fg4,
            ),
            const SizedBox(height: 14),
            Text(t.convEmptyTitle, style: Tk.text(15, weight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(
              tool == null ? t.tkEmptyBody : t.tkToolEmptyBody,
              textAlign: TextAlign.center,
              style: Tk.text(12.5, c: Tk.fg3, height: 1.45),
            ),
            const SizedBox(height: 18),
            TkButton(
              label: t.convAddFiles,
              icon: PhosphorRegular.plus,
              primary: true,
              height: 34,
              onTap: onAdd,
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ table

/// What a job gives: its output format.
String _outFormat(ConvertJob job) {
  final cat = _categoryOf(job.category);
  final ext = job.inputs.first.split('.').last.toLowerCase();
  return switch (job.target) {
    'frames' => 'jpg',
    'join' || 'compress' when cat == ConvertCategory.video => 'mp4',
    'join' || 'extract' when cat == ConvertCategory.audio => 'mp3',
    'cut' || 'crop' || 'resize' => ext,
    final f => f,
  };
}

String _metaOf(BuildContext context, ConvertJob job) {
  final src = job.source;
  return [
    job.inputs.first.split('.').last.toUpperCase(),
    if (src.width > 0) '${src.width} × ${src.height}',
    if (src.kbps > 0) '${src.kbps} kbit/s',
  ].join(' · ');
}

class _Table extends StatelessWidget {
  const _Table({
    required this.jobs,
    required this.selected,
    required this.picks,
    required this.onOutput,
  });

  final List<ConvertJob> jobs;
  final String? selected;
  final Map<String, ConvertPick> picks;
  final Future<void> Function(BuildContext, ConvertJob?) onOutput;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        // Narrow: the measures leave first.
        final wide = box.maxWidth >= 760;
        Widget head(String text, {double? width, bool right = false}) {
          final label = Text(
            text,
            textAlign: right ? TextAlign.right : TextAlign.left,
            style: Tk.text(11.5, c: Tk.fg4),
          );
          return width == null
              ? Expanded(child: label)
              : SizedBox(width: width, child: label);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Tk.hair)),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 100),
                  head(t.tkColName),
                  if (wide) ...[
                    head(t.tkColDuration, width: 64, right: true),
                    const SizedBox(width: 12),
                    head(t.tkColSize, width: 72, right: true),
                  ],
                  const SizedBox(width: 16),
                  head(t.tkColOutput, width: 214),
                  const SizedBox(width: 12),
                  head(t.tkColState, width: 150),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final job in jobs)
                    _JobRow(
                      job: job,
                      wide: wide,
                      selected: job.id == selected,
                      pick: picks[job.id],
                      onOutput: onOutput,
                    ),
                  Container(
                    height: 40,
                    margin: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Tk.line),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          PhosphorRegular.fileArrowUp,
                          size: 15,
                          color: Tk.fg4,
                        ),
                        const SizedBox(width: 8),
                        Text(t.tkDrop, style: Tk.text(12.5, c: Tk.fg4)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _JobRow extends ConsumerWidget {
  const _JobRow({
    required this.job,
    required this.wide,
    required this.selected,
    required this.pick,
    required this.onOutput,
  });

  final ConvertJob job;
  final bool wide, selected;
  final ConvertPick? pick;
  final Future<void> Function(BuildContext, ConvertJob?) onOutput;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final cat = _categoryOf(job.category);
    final src = job.source;
    final kind = convertKindOf(job.inputs.first) ?? cat;
    final title = job.inputs.length > 1
        ? '${job.name} + ${job.inputs.length - 1}'
        : job.name;
    final duration = src.durationSecs > 0
        ? _short(Duration(milliseconds: (src.durationSecs * 1000).round()))
        : '—';
    final size = src.size > BigInt.zero
        ? bytes(context, src.size.toInt())
        : '—';
    // A format job can change its output until it runs.
    final editable =
        pick != null && job.state != 'converting' && job.state != 'done';
    final choice = ConvertChoice(cat, job.target);
    final outTitle = pick != null
        ? pickTitle(t, pick!)
        : choice.target == _outFormat(job)
        ? job.target.toUpperCase()
        : choiceLabel(t, choice);
    final outSub = pick != null
        ? pickSub(t, pick!)
        : choice.target == _outFormat(job)
        ? ''
        : '→ ${_outFormat(job).toUpperCase()}';

    return Pressable(
      onTap: () => ref.read(convertProvider.notifier).select(job.id),
      semanticLabel: '$title, ${_stateText(t, job.state)}',
      selected: selected,
      hoverColor: Tk.rowHover,
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: selected ? Tk.sel : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: selected ? Tk.accent : Colors.transparent,
              width: 2,
            ),
            bottom: const BorderSide(color: Tk.hair),
          ),
        ),
        child: Row(
          children: [
            _Thumb(
              kind: kind,
              duration: src.durationSecs > 0 ? duration : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tk.text(13, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _metaOf(context, job),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tk.text(12, c: Tk.fg3),
                  ),
                ],
              ),
            ),
            if (wide) ...[
              SizedBox(
                width: 64,
                child: Text(
                  duration,
                  textAlign: TextAlign.right,
                  style: Tk.text(12.5, c: Tk.fg2),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 72,
                child: Text(
                  size,
                  textAlign: TextAlign.right,
                  style: Tk.text(12.5, c: Tk.fg2),
                ),
              ),
            ],
            const SizedBox(width: 16),
            SizedBox(
              width: 214,
              child: Builder(
                builder: (anchor) => _OutputCell(
                  format: _outFormat(job),
                  kind: tkKindOf(
                    pick?.category ??
                        (job.target == 'frames' ? ConvertCategory.image : cat),
                  ),
                  title: outTitle,
                  sub: outSub,
                  onTap: editable ? () => onOutput(anchor, job) : null,
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(width: 150, child: _StateCell(job: job)),
          ],
        ),
      ),
    );
  }
}

String _short(Duration d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return d.inHours > 0
      ? '${d.inHours}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}'
      : '${two(d.inMinutes)}:${two(d.inSeconds % 60)}';
}

String _stateText(L10n t, String state) => switch (state) {
  'converting' => t.stConverting,
  'done' => t.stDone,
  'stopped' => t.stStopped,
  'failed' => t.stFailed,
  _ => t.stWaiting,
};

class _Thumb extends StatelessWidget {
  const _Thumb({required this.kind, required this.duration});
  final ConvertCategory kind;
  final String? duration;

  @override
  Widget build(BuildContext context) => Container(
    width: 88,
    height: 50,
    decoration: BoxDecoration(
      color: const Color(0xFF232427),
      borderRadius: BorderRadius.circular(3),
      border: Border.all(color: Tk.hair),
    ),
    child: Stack(
      children: [
        Center(child: Icon(_categoryIcon(kind), size: 20, color: Tk.fg4)),
        if (duration != null && kind == ConvertCategory.video)
          Positioned(
            right: 3,
            bottom: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: const Color(0xB3000000),
                borderRadius: BorderRadius.circular(2),
              ),
              child: Text(
                duration!,
                style: Tk.text(10, c: const Color(0xFFDDDDDD)),
              ),
            ),
          ),
      ],
    ),
  );
}

class _OutputCell extends StatefulWidget {
  const _OutputCell({
    required this.format,
    required this.kind,
    required this.title,
    required this.sub,
    required this.onTap,
  });

  final String format, title, sub;
  final TkKind kind;
  final VoidCallback? onTap;

  @override
  State<_OutputCell> createState() => _OutputCellState();
}

class _OutputCellState extends State<_OutputCell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final open = widget.onTap != null;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Pressable(
        onTap: widget.onTap,
        tooltip: open ? t.tkColOutput : null,
        semanticLabel: '${t.tkColOutput} ${widget.title}',
        borderRadius: BorderRadius.circular(5),
        child: Container(
          height: 42,
          padding: const EdgeInsets.only(left: 6, right: 8),
          decoration: BoxDecoration(
            color: open && _hover ? Tk.raised : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: open && _hover ? Tk.line : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              TkFormatIcon(format: widget.format, kind: widget.kind),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Tk.text(12.5, weight: FontWeight.w600),
                    ),
                    if (widget.sub.isNotEmpty)
                      Text(
                        widget.sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Tk.text(11.5, c: Tk.fg3),
                      ),
                  ],
                ),
              ),
              if (open)
                const Icon(PhosphorRegular.caretDown, size: 13, color: Tk.fg4),
            ],
          ),
        ),
      ),
    );
  }
}

class _StateCell extends StatelessWidget {
  const _StateCell({required this.job});
  final ConvertJob job;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final text = _stateText(t, job.state);
    return switch (job.state) {
      'converting' => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(text, style: Tk.text(12, c: Tk.fg2)),
              ),
              Text('${job.percent.round()}%', style: Tk.text(12, c: Tk.fg2)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: (job.percent / 100).clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 900),
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 3,
                backgroundColor: const Color(0xFF2E3033),
                color: Tk.accent,
              ),
            ),
          ),
        ],
      ),
      'done' => Row(
        children: [
          const Icon(PhosphorFill.checkCircle, size: 14, color: Tk.ok),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              job.outSize == null
                  ? text
                  : '$text · ${bytes(context, job.outSize!.toInt())}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Tk.text(12, c: Tk.ok),
            ),
          ),
        ],
      ),
      'failed' => Tooltip(
        message: job.error ?? '',
        child: Row(
          children: [
            const Icon(
              PhosphorRegular.warningCircle,
              size: 14,
              color: Tk.danger,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Tk.text(12, c: Tk.danger),
              ),
            ),
          ],
        ),
      ),
      _ => Text(text, style: Tk.text(12, c: Tk.fg3)),
    };
  }
}

// -------------------------------------------------------------- inspector

class _Inspector extends StatelessWidget {
  const _Inspector({
    required this.job,
    required this.pick,
    required this.onOutput,
  });

  final ConvertJob? job;
  final ConvertPick? pick;
  final Future<void> Function(BuildContext, ConvertJob?) onOutput;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final j = job;
    return Container(
      width: 300,
      decoration: const BoxDecoration(
        color: Tk.panel,
        border: Border(left: BorderSide(color: Tk.hair)),
      ),
      child: j == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  t.tkNoSelection,
                  textAlign: TextAlign.center,
                  style: Tk.text(12.5, c: Tk.fg3, height: 1.45),
                ),
              ),
            )
          : _details(context, t, j),
    );
  }

  Widget _details(BuildContext context, L10n t, ConvertJob j) {
    final src = j.source;
    final cat = _categoryOf(j.category);
    final kind = convertKindOf(j.inputs.first) ?? cat;
    Widget kv(String k, String v) => Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(k, style: Tk.text(12.5, c: Tk.fg3)),
          ),
          Expanded(
            child: Text(v, style: Tk.text(12.5, c: Tk.fg2)),
          ),
        ],
      ),
    );
    Widget caption(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Text(
        text,
        style: Tk.text(11.5, weight: FontWeight.w600, c: Tk.fg4),
      ),
    );
    final editable =
        pick != null && j.state != 'converting' && j.state != 'done';
    final choice = ConvertChoice(cat, j.target);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 52,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Tk.hair)),
          ),
          child: Text(
            j.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Tk.text(13, weight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF232427),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: Tk.hair),
                  ),
                  child: Center(
                    child: TkFormatIcon(
                      format: j.inputs.first.split('.').last,
                      kind: tkKindOf(kind),
                      large: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              caption(t.tkSource),
              kv(t.tkFormat, j.inputs.first.split('.').last.toUpperCase()),
              if (src.width > 0)
                kv(t.tkPictureCol, '${src.width} × ${src.height}'),
              if (src.kbps > 0) kv(t.tkBitrateCol, '${src.kbps} kbit/s'),
              if (src.durationSecs > 0)
                kv(
                  t.tkColDuration,
                  _short(
                    Duration(milliseconds: (src.durationSecs * 1000).round()),
                  ),
                ),
              if (src.size > BigInt.zero)
                kv(t.tkColSize, bytes(context, src.size.toInt())),
              const SizedBox(height: 12),
              caption(t.tkColOutput),
              if (pick != null)
                Builder(
                  builder: (anchor) => TkSelectBox(
                    height: 44,
                    leading: TkFormatIcon(
                      format: pick!.choice.target,
                      kind: tkKindOf(pick!.category),
                    ),
                    label: pickTitle(t, pick!),
                    sub: pickSub(t, pick!),
                    onTap: editable ? () => onOutput(anchor, j) : null,
                  ),
                )
              else ...[
                kv(t.tkFormat, _outFormat(j).toUpperCase()),
                if (choice.target != _outFormat(j))
                  Text(
                    t.tkToolOf(choiceLabel(t, choice)),
                    style: Tk.text(12.5, c: Tk.fg2),
                  ),
              ],
              if (j.state == 'done' && j.outPath != null) ...[
                const SizedBox(height: 16),
                caption(t.tkResult),
                Text(
                  j.outPath!.split(RegExp(r'[\\/]')).last,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Tk.text(12.5, c: Tk.fg2),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TkButton(
                    label: t.convOpenFolder,
                    icon: PhosphorRegular.folderOpen,
                    onTap: () =>
                        Process.run('explorer.exe', ['/select,', j.outPath!]),
                  ),
                ),
              ],
              if (j.state == 'failed' && j.error != null) ...[
                const SizedBox(height: 16),
                Text(j.error!, style: Tk.text(12, c: Tk.danger)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------- footer

class _Footer extends ConsumerWidget {
  const _Footer({
    required this.state,
    required this.tool,
    required this.available,
    required this.onOutput,
  });

  final ConvertState state;
  final ConvertChoice? tool;
  final bool available;
  final void Function(BuildContext anchor) onOutput;

  Future<void> _changeDir(WidgetRef ref) async {
    final dir = await getDirectoryPath(
      initialDirectory: ref.read(convertProvider).outDir,
    );
    if (dir != null) await ref.read(convertProvider.notifier).setOutDir(dir);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = L10n.of(context);
    final ctl = ref.read(convertProvider.notifier);
    final s = state;
    final total = s.jobs.fold<int>(0, (n, j) => n + j.source.size.toInt());
    final pick = s.defaultFor(ConvertCategory.video);
    final folder = s.outDir.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty);
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Tk.bar,
        border: Border(top: BorderSide(color: Color(0xFF0C0C0D))),
      ),
      // A narrow window keeps the choices and the button; the words go.
      child: LayoutBuilder(
        builder: (context, box) {
          final roomy = box.maxWidth >= 1150;
          return Row(
            children: [
              if (tool == null) ...[
                if (roomy) ...[
                  Text(t.tkConvertAllTo, style: Tk.text(12.5, c: Tk.fg3)),
                  const SizedBox(width: 10),
                ],
                Builder(
                  builder: (anchor) => TkSelectBox(
                    width: 210,
                    ground: Tk.raised,
                    leading: TkFormatIcon(
                      format: pick.choice.target,
                      kind: tkKindOf(pick.category),
                    ),
                    label: pickTitle(t, pick),
                    semanticLabel: '${t.tkConvertAllTo} ${pickTitle(t, pick)}',
                    onTap: available ? () => onOutput(anchor) : null,
                  ),
                ),
                const SizedBox(width: 18),
              ],
              if (roomy) ...[
                Text(t.tkFolder, style: Tk.text(12.5, c: Tk.fg3)),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: Tooltip(
                    message: s.outDir,
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.only(left: 10, right: 4),
                      decoration: BoxDecoration(
                        color: Tk.input,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: Tk.hair),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            PhosphorRegular.folder,
                            size: 15,
                            color: Tk.fg3,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              folder.length > 2
                                  ? folder.skip(folder.length - 2).join(' › ')
                                  : s.outDir,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Tk.text(12.5, c: Tk.fg2),
                            ),
                          ),
                          Pressable(
                            onTap: () => _changeDir(ref),
                            semanticLabel: t.getChange,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: Text(
                                t.getChange,
                                style: Tk.text(
                                  12.5,
                                  weight: FontWeight.w600,
                                  c: Tk.accent,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: t.tkOptions,
                color: Tk.pop,
                onSelected: (v) => switch (v) {
                  'multi' => ctl.setMulti(!s.multi),
                  'shutdown' => ctl.setShutdown(!s.shutdown),
                  _ => ctl.setNotify(!s.notify),
                },
                itemBuilder: (_) => [
                  for (final (key, label, on) in [
                    ('multi', t.convMulti, s.multi),
                    ('shutdown', t.convShutdown, s.shutdown),
                    ('notify', t.convNotify, s.notify),
                  ])
                    CheckedPopupMenuItem(
                      value: key,
                      checked: on,
                      child: Text(label, style: Tk.text(13)),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        PhosphorRegular.slidersHorizontal,
                        size: 15,
                        color: Tk.fg3,
                      ),
                      if (roomy) ...[
                        const SizedBox(width: 6),
                        Text(t.tkOptions, style: Tk.text(12.5, c: Tk.fg2)),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  [
                    if (s.jobs.isNotEmpty)
                      t.tkSummary(s.jobs.length, bytes(context, total)),
                    if (s.running || s.elapsed > Duration.zero)
                      '${t.convElapsed} ${_clock(s.elapsed)}',
                  ].join('  ·  '),
                  maxLines: 1,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: Tk.text(12.5, c: Tk.fg3),
                ),
              ),
              const SizedBox(width: 14),
              if (s.running)
                TkButton(
                  label: t.convStop,
                  icon: PhosphorFill.stop,
                  height: 36,
                  danger: true,
                  onTap: ctl.stop,
                )
              else
                TkButton(
                  label: t.tkGo,
                  icon: PhosphorFill.play,
                  primary: true,
                  height: 36,
                  onTap: available && s.hasWork ? ctl.start : null,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final c = MmColors.of(context);
    final fg = primary ? const Color(0xFF062320) : c.fg;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      borderRadius: BorderRadius.circular(MmRadius.sm),
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Container(
          height: primary ? 40 : 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: primary ? c.accent : c.surface2,
            borderRadius: BorderRadius.circular(MmRadius.sm),
            border: primary ? null : Border.all(color: c.lineStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 8),
              Text(
                label,
                style: MmType.labelStrong.copyWith(fontSize: 13.5, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- dialog

class _ChoiceDialog extends ConsumerStatefulWidget {
  const _ChoiceDialog({required this.choice});

  final ConvertChoice choice;

  @override
  ConsumerState<_ChoiceDialog> createState() => _ChoiceDialogState();
}

class _ChoiceDialogState extends ConsumerState<_ChoiceDialog> {
  final _files = <String>[];
  String _quality = 'source';
  int _height = 0;
  int _kbps = 192;
  String _crop = '16:9';
  int _every = 10;
  int _width = 1280;
  // Compresser: AV1 by quality unless asked otherwise.
  String _codec = 'av1';
  bool _bySize = false;
  final _targetSize = TextEditingController();
  final _from = TextEditingController(text: '00:00:00');
  final _to = TextEditingController();
  bool _adding = false;

  ConvertChoice get _c => widget.choice;

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _targetSize.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (_c.target == 'compress') _quality = 'medium';
    // A recording sent here: it waits in this dialog.
    final pending = ref.read(convertPendingProvider);
    for (final p in pending) {
      if (convertAccepts(_c.category, p) && !_files.contains(p)) _files.add(p);
    }
    // Taken once (not while the dialog is being built).
    if (pending.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => ref.read(convertPendingProvider.notifier).set(const []),
      );
    }
  }

  void _addFiles(Iterable<String> paths) {
    setState(() {
      for (final p in paths) {
        if (convertAccepts(_c.category, p) && !_files.contains(p)) {
          _files.add(p);
        }
      }
    });
  }

  Future<void> _pickFiles() async {
    final files = await ref.read(convertFilePickerProvider)(
      _categoryLabel(L10n.of(context), _c.category),
      convertExtensions[_c.category]!,
    );
    _addFiles(files);
  }

  Future<void> _pickFolder() async {
    final dir = await getDirectoryPath();
    if (dir == null) return;
    final found = <String>[];
    try {
      await for (final e in Directory(dir).list()) {
        if (e is File) found.add(e.path);
        if (found.length > 500) break;
      }
    } catch (_) {}
    found.sort();
    _addFiles(found);
  }

  Future<void> _changeDir() async {
    final dir = await getDirectoryPath(
      initialDirectory: ref.read(convertProvider).outDir,
    );
    if (dir != null) await ref.read(convertProvider.notifier).setOutDir(dir);
  }

  /// "hh:mm:ss" (or "mm:ss", "ss") in ms; null when unreadable.
  static int? _parse(String text) {
    final parts = text.trim().split(':');
    if (text.trim().isEmpty || parts.length > 3) return null;
    var total = 0.0;
    for (final p in parts) {
      final v = double.tryParse(p.replaceAll(',', '.'));
      if (v == null || v < 0) return null;
      total = total * 60 + v;
    }
    return (total * 1000).round();
  }

  Future<void> _add() async {
    final t = L10n.of(context);
    if (_files.isEmpty || _adding) return;
    if (_c.joins && _files.length < 2) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(t.convJoinNeedsTwo)));
      return;
    }
    var from = 0;
    var to = 0;
    if (_c.target == 'cut') {
      from = _parse(_from.text) ?? 0;
      to = _to.text.trim().isEmpty ? 0 : (_parse(_to.text) ?? 0);
      if (to != 0 && to <= from) to = 0;
    }
    final ctl = ref.read(convertProvider.notifier);
    final options = ctl.optionsFor(
      quality: _quality,
      height: _height,
      audioKbps: _kbps,
      fromMs: from,
      toMs: to,
      crop: _c.target == 'crop' ? _crop : '',
      frameEvery: _c.target == 'frames' ? _every : 0,
      width: _c.target == 'resize' ? _width : 0,
      codec: _codec,
      targetMb: _c.target == 'compress' && _bySize
          ? (int.tryParse(_targetSize.text.trim()) ?? 0).clamp(0, 100000)
          : 0,
    );
    setState(() => _adding = true);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ctl.add(_c, List.of(_files), options);
      nav.pop();
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(t.convFailed('$e'))));
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = MmColors.of(context);
    final t = L10n.of(context);
    final (tint, ground) = _tint(c, _c.category);
    final outDir = ref.watch(convertProvider).outDir;
    final video = _c.category == ConvertCategory.video;
    final audio = _c.category == ConvertCategory.audio;
    final lossless = ['flac', 'wav'].contains(_c.target);

    Widget row(String label, Widget control) => Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: MmType.labelStrong.copyWith(fontSize: 13.5, color: c.fg),
            ),
          ),
          control,
        ],
      ),
    );
    Widget time(TextEditingController ctl, String hint, Key key) => SizedBox(
      width: 100,
      height: 36,
      child: TextField(
        key: key,
        controller: ctl,
        style: MmType.monoStyle(size: 12.5, color: c.fg),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9:.,]')),
        ],
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: MmType.monoStyle(size: 12.5, color: c.faint),
          filled: true,
          fillColor: c.bg,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(MmRadius.sm),
            borderSide: BorderSide(color: c.line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(MmRadius.sm),
            borderSide: BorderSide(color: c.line),
          ),
        ),
      ),
    );

    final options = <Widget>[
      if (video &&
          [
            'mp4',
            'mkv',
            'webm',
            'avi',
            'mov',
            '3gp',
            'join',
            'crop',
          ].contains(_c.target))
        row(
          t.optQuality,
          PillSegment<String>(
            values: [
              ('source', t.optSource),
              ('high', t.optHigh),
              ('medium', t.optMedium),
              ('small', t.optSmall),
            ],
            selected: _quality,
            onChanged: (v) => setState(() => _quality = v),
          ),
        ),
      if (_c.target == 'compress') ...[
        row(
          t.optCodec,
          PillSegment<String>(
            values: [('av1', t.optCodecAv1), ('h264', t.optCodecH264)],
            selected: _codec,
            onChanged: (v) => setState(() => _codec = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            _codec == 'av1' ? t.optCodecAv1Note : t.optCodecH264Note,
            style: MmType.caption.copyWith(fontSize: 12, color: c.muted),
          ),
        ),
        row(
          t.optGoal,
          PillSegment<bool>(
            values: [(false, t.optGoalQuality), (true, t.optGoalSize)],
            selected: _bySize,
            onChanged: (v) => setState(() => _bySize = v),
          ),
        ),
        if (_bySize)
          row(
            t.optTargetMb,
            SizedBox(
              width: 120,
              child: TextField(
                key: const ValueKey('compress-size'),
                controller: _targetSize,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '200',
                  suffixText: t.optMb,
                ),
              ),
            ),
          )
        else
          row(
            t.optQuality,
            PillSegment<String>(
              values: [
                ('high', t.optHigh),
                ('medium', t.optBalanced),
                ('small', t.optSmall),
              ],
              selected: _quality,
              onChanged: (v) => setState(() => _quality = v),
            ),
          ),
      ],
      if (video && !['cut', 'crop'].contains(_c.target))
        row(
          t.optResolution,
          PillSegment<int>(
            // 3GP: small phones' sizes (480p at most).
            values: _c.target == '3gp'
                ? const [
                    (0, '480p'),
                    (360, '360p'),
                    (240, '240p'),
                    (144, '144p'),
                  ]
                : [
                    (0, t.optSource),
                    (1080, '1080p'),
                    (720, '720p'),
                    (480, '480p'),
                  ],
            selected: _height,
            onChanged: (v) => setState(() => _height = v),
          ),
        ),
      if (_c.target == 'crop')
        row(
          t.optCrop,
          PillSegment<String>(
            values: const [
              ('16:9', '16:9'),
              ('4:3', '4:3'),
              ('1:1', '1:1'),
              ('9:16', '9:16'),
            ],
            selected: _crop,
            onChanged: (v) => setState(() => _crop = v),
          ),
        ),
      if (_c.target == 'frames')
        row(
          t.optEvery,
          PillSegment<int>(
            values: [
              for (final s in const [1, 5, 10, 30]) (s, t.optSeconds(s)),
            ],
            selected: _every,
            onChanged: (v) => setState(() => _every = v),
          ),
        ),
      if (audio && !lossless && _c.target != 'cut')
        row(
          '${t.optBitrate} (kbit/s)',
          PillSegment<int>(
            values: const [
              (128, '128'),
              (192, '192'),
              (256, '256'),
              (320, '320'),
            ],
            selected: _kbps,
            onChanged: (v) => setState(() => _kbps = v),
          ),
        ),
      if (_c.category == ConvertCategory.image &&
          ['jpg', 'webp'].contains(_c.target))
        row(
          t.optQuality,
          PillSegment<String>(
            values: [
              ('source', t.optSource),
              ('high', t.optHigh),
              ('medium', t.optMedium),
            ],
            selected: _quality,
            onChanged: (v) => setState(() => _quality = v),
          ),
        ),
      if (_c.target == 'resize')
        row(
          t.optWidth,
          PillSegment<int>(
            values: const [
              (1920, '1920'),
              (1280, '1280'),
              (800, '800'),
              (400, '400'),
            ],
            selected: _width,
            onChanged: (v) => setState(() => _width = v),
          ),
        ),
      if (_c.target == 'cut')
        row(
          t.optKeep,
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              time(_from, '00:00:00', const ValueKey('cut-from')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  PhosphorRegular.arrowRight,
                  size: 16,
                  color: c.muted,
                ),
              ),
              time(_to, '00:00:30', const ValueKey('cut-to')),
            ],
          ),
        ),
      row(
        t.optOutDir,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Tooltip(
                message: outDir,
                child: Text(
                  outDir,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MmType.monoStyle(size: 12, color: c.muted),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Pressable(
              onTap: _changeDir,
              semanticLabel: t.getChange,
              child: Text(
                t.getChange,
                style: MmType.labelStrong.copyWith(
                  fontSize: 13,
                  color: c.accentStrong,
                ),
              ),
            ),
          ],
        ),
      ),
    ];

    final title = _c.tool
        ? choiceLabel(t, _c)
        : t.convTo(_c.target.toUpperCase());

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MmRadius.xl),
        side: BorderSide(color: c.overlayBorder),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    height: 36,
                    constraints: const BoxConstraints(minWidth: 52),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: ground,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: _c.tool
                        ? Icon(_toolIcon(_c.target), size: 20, color: tint)
                        : Text(
                            _c.target.toUpperCase(),
                            style: MmType.monoStyle(
                              size: 12.5,
                              color: tint,
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: MmType.title.copyWith(color: c.fg)),
                        Text(
                          choiceHelp(t, _c),
                          style: MmType.bodySm.copyWith(
                            fontSize: 12.5,
                            color: c.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Pressable(
                    onTap: () => Navigator.of(context).pop(),
                    semanticLabel: t.close,
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: Icon(PhosphorRegular.x, size: 20, color: c.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: c.bg,
                          borderRadius: BorderRadius.circular(MmRadius.lg),
                          border: Border.all(color: c.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_files.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(
                                  t.convNoFiles,
                                  style: MmType.bodySm.copyWith(color: c.muted),
                                ),
                              ),
                            for (final f in _files)
                              SizedBox(
                                height: 44,
                                child: Row(
                                  children: [
                                    const SizedBox(width: 6),
                                    Icon(
                                      _categoryIcon(_c.category),
                                      size: 18,
                                      color: tint,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        f.split(RegExp(r'[\\/]')).last,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: MmType.labelStrong.copyWith(
                                          fontSize: 13,
                                          color: c.fg,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      _size(context, f),
                                      style: MmType.monoStyle(
                                        size: 11.5,
                                        color: c.muted,
                                      ),
                                    ),
                                    Pressable(
                                      onTap: () =>
                                          setState(() => _files.remove(f)),
                                      semanticLabel: t.convRemove,
                                      child: SizedBox(
                                        width: 32,
                                        height: 32,
                                        child: Icon(
                                          PhosphorRegular.x,
                                          size: 16,
                                          color: c.muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              children: [
                                _ToolButton(
                                  label: t.convAddFiles,
                                  icon: PhosphorRegular.plus,
                                  onTap: _pickFiles,
                                ),
                                _ToolButton(
                                  label: t.convAddFolder,
                                  icon: PhosphorRegular.folderPlus,
                                  onTap: _pickFolder,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...options,
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _ToolButton(
                    label: t.cancel,
                    icon: PhosphorRegular.x,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  _ToolButton(
                    label: t.convAddToList(_files.length),
                    icon: PhosphorRegular.listPlus,
                    primary: true,
                    onTap: _files.isEmpty || _adding ? null : _add,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _size(BuildContext context, String path) {
    try {
      return bytes(context, File(path).lengthSync());
    } catch (_) {
      return '';
    }
  }
}

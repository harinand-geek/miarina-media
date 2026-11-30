import 'package:material_ui/material_ui.dart';

import '../../design/mm_icons.g.dart';
import '../../design/widgets/pressable.dart';
import '../../l10n/app_localizations.dart';
import '../tools/tools_style.dart';
import 'convert_data.dart';
import 'convert_screen.dart' show choiceHelp;

// Outils PC › Convertir, proposition B: the output chooser. Tabs (Récents,
// Vidéo, Audio, Image, Appareils) and a search; the formats on the left,
// the chosen format's presets on the right. Only what the converter does.

TkKind tkKindOf(ConvertCategory c) => switch (c) {
  ConvertCategory.video => TkKind.video,
  ConvertCategory.audio => TkKind.audio,
  ConvertCategory.image => TkKind.image,
};

/// A preset's name: « HD 1080p », « Haute qualité »…
String presetName(L10n t, String target, ConvertPreset p) => switch (p.id) {
  'source' => t.tkPSource,
  '1080' => 'HD 1080p',
  '720' => 'HD 720p',
  '480' => target == 'gif' ? '480p' : 'SD 480p',
  'p480' => '480p',
  '360' || '240' || '144' => '${p.id}p',
  '320' => t.tkAHigh,
  '256' => t.tkAVeryGood,
  '192' => t.tkAStandard,
  '128' => t.tkALight,
  'lossless' => t.tkLossless,
  'high' => t.tkAHigh,
  'medium' => t.tkIMedium,
  _ => p.id,
};

/// What the preset is for, under its name.
String presetNote(L10n t, ConvertPreset p) => switch (p.id) {
  'source' => t.tkPSourceSub,
  '1080' || '320' => t.tkPRecommended,
  '720' || '192' => t.tkPBalanced,
  '480' || '128' || 'medium' => t.tkPLight,
  'p480' || '360' || '240' || '144' => t.tkPSmallPhones,
  'lossless' => t.tkLosslessSub,
  _ => '',
};

/// The preset's measure: a picture size or a bitrate.
String presetSpec(L10n t, String target, ConvertPreset p) => switch (p.id) {
  'source' || 'lossless' || 'high' => '—',
  '1080' => '1920 × 1080',
  '720' => '1280 × 720',
  '480' || 'p480' => '854 × 480',
  '360' => '640 × 360',
  '240' => '426 × 240',
  '144' => '256 × 144',
  'medium' => '—',
  _ => '${p.kbps} kbit/s',
};

String deviceName(L10n t, String id) => switch (id) {
  'phone' => t.tkDPhone,
  'tv' => t.tkDTv,
  'share' => t.tkDShare,
  _ => t.tkDOld,
};

IconData deviceIcon(String id) => switch (id) {
  'phone' => PhosphorRegular.phone,
  'tv' => PhosphorRegular.monitor,
  'share' => PhosphorRegular.export,
  _ => PhosphorRegular.deviceRotate,
};

/// « MP4 · 1080p », « MP3 · Haute qualité », or a device's name.
String pickTitle(L10n t, ConvertPick p) {
  if (p.device != null) return deviceName(t, p.device!);
  final f = p.choice.target.toUpperCase();
  return switch (p.preset.id) {
    'source' => '$f · ${t.optSource}',
    '1080' ||
    '720' ||
    '480' ||
    'p480' ||
    '360' ||
    '240' ||
    '144' => '$f · ${p.preset.id == 'p480' ? '480' : p.preset.id}p',
    'lossless' => f,
    _ => '$f · ${presetName(t, p.choice.target, p.preset)}',
  };
}

/// The line under [pickTitle]: the device's format, a bitrate, a size.
String pickSub(L10n t, ConvertPick p) {
  if (p.device != null) {
    return '${p.choice.target.toUpperCase()} · '
        '${presetSpec(t, p.choice.target, p.preset)}';
  }
  final spec = presetSpec(t, p.choice.target, p.preset);
  return spec == '—' ? presetNote(t, p.preset) : spec;
}

/// Opens the chooser under [anchor]. [kinds]: the outputs the files allow
/// (a video can become audio). With [applyCount], « Appliquer aux n
/// fichiers » is offered. Returns the output and whether to apply it to
/// every file.
Future<(ConvertPick, bool)?> showConvertPicker(
  BuildContext context, {
  required Rect anchor,
  required Set<ConvertCategory> kinds,
  required ConvertPick? current,
  required List<ConvertPick> recents,
  int applyCount = 0,
}) => showGeneralDialog<(ConvertPick, bool)>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: const Color(0x47000000),
  transitionDuration: const Duration(milliseconds: 120),
  transitionBuilder: (context, a, _, child) =>
      FadeTransition(opacity: a, child: child),
  pageBuilder: (context, _, _) => LayoutBuilder(
    builder: (context, box) {
      const w = 620.0, h = 430.0;
      final left = (anchor.left - 24).clamp(8.0, box.maxWidth - w - 8);
      var top = anchor.bottom + 6;
      if (top + h > box.maxHeight - 8) top = anchor.top - h - 6;
      top = top.clamp(8.0, box.maxHeight - h - 8);
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: w,
            height: h,
            child: _Picker(
              kinds: kinds,
              current: current,
              recents: [
                for (final r in recents)
                  if (kinds.contains(r.category)) r,
              ],
              applyCount: applyCount,
            ),
          ),
        ],
      );
    },
  ),
);

class _Picker extends StatefulWidget {
  const _Picker({
    required this.kinds,
    required this.current,
    required this.recents,
    required this.applyCount,
  });

  final Set<ConvertCategory> kinds;
  final ConvertPick? current;
  final List<ConvertPick> recents;
  final int applyCount;

  @override
  State<_Picker> createState() => _PickerState();
}

/// 0 Récents, 1–3 the kinds, 4 Appareils.
class _PickerState extends State<_Picker> {
  late int _tab;
  late String _format;
  String _search = '';
  bool _all = false;

  static const _kinds = [
    ConvertCategory.video,
    ConvertCategory.audio,
    ConvertCategory.image,
  ];

  bool _allowed(int tab) => switch (tab) {
    0 => widget.recents.isNotEmpty,
    4 => widget.kinds.contains(ConvertCategory.video),
    _ => widget.kinds.contains(_kinds[tab - 1]),
  };

  List<ConvertChoice> _formats(ConvertCategory c) => [
    for (final f in convertCatalog[c]!)
      if (!f.tool) f,
  ];

  @override
  void initState() {
    super.initState();
    final cur = widget.current;
    if (cur?.device != null) {
      _tab = 4;
    } else if (cur != null && widget.kinds.contains(cur.category)) {
      _tab = _kinds.indexOf(cur.category) + 1;
    } else {
      _tab = [1, 2, 3].firstWhere(_allowed, orElse: () => 1);
    }
    _format = cur != null && cur.device == null
        ? cur.choice.target
        : _formats(_kinds[(_tab.clamp(1, 3)) - 1]).first.target;
  }

  void _openTab(int tab) {
    if (!_allowed(tab)) return;
    setState(() {
      _tab = tab;
      if (tab >= 1 && tab <= 3) {
        final list = _formats(_kinds[tab - 1]);
        if (!list.any((f) => f.target == _format)) _format = list.first.target;
      }
    });
  }

  void _choose(ConvertPick pick) => Navigator.of(context).pop((pick, _all));

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final tabs = [t.tkRecent, t.catVideo, t.catAudio, t.catImage, t.tkDevices];
    final needle = _search.trim().toLowerCase();

    Widget body;
    if (needle.isNotEmpty) {
      // A search looks through every format the files allow.
      final found = [
        for (final c in _kinds)
          if (widget.kinds.contains(c))
            for (final f in _formats(c))
              if (f.target.contains(needle) ||
                  choiceHelp(t, f).toLowerCase().contains(needle))
                f,
      ];
      body = found.isEmpty
          ? Center(
              child: Text(t.tkNoMatch, style: Tk.text(13, c: Tk.fg3)),
            )
          : _formatsAndPresets(t, found);
    } else if (_tab == 0) {
      body = _List(
        children: [
          if (widget.recents.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(t.tkNoRecent, style: Tk.text(13, c: Tk.fg3)),
            ),
          for (final r in widget.recents)
            _PickRow(
              leading: TkFormatIcon(
                format: r.choice.target,
                kind: tkKindOf(r.category),
                large: true,
              ),
              title: pickTitle(t, r),
              note: pickSub(t, r),
              selected: r == widget.current,
              onTap: () => _choose(r),
            ),
        ],
      );
    } else if (_tab == 4) {
      body = _List(
        children: [
          for (final d in convertDevices)
            _PickRow(
              leading: SizedBox(
                width: 32,
                child: Icon(deviceIcon(d.device!), size: 20, color: Tk.fg2),
              ),
              title: deviceName(t, d.device!),
              note: pickSub(t, d),
              selected: d == widget.current,
              onTap: () => _choose(d),
            ),
        ],
      );
    } else {
      body = _formatsAndPresets(t, _formats(_kinds[_tab - 1]));
    }

    return Material(
      color: Tk.pop,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: Color(0xFF3A3B40)),
      ),
      shadowColor: Colors.black,
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Color(0x8C000000),
              blurRadius: 48,
              offset: Offset(0, 18),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Tk.popLine)),
              ),
              child: Row(
                children: [
                  // The tabs scroll rather than push the search out.
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (var i = 0; i < tabs.length; i++)
                            _Tab(
                              label: tabs[i],
                              selected: needle.isEmpty && _tab == i,
                              enabled: _allowed(i),
                              onTap: () => _openTab(i),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 90,
                      maxWidth: 170,
                    ),
                    child: SizedBox(
                      height: 28,
                      child: TextField(
                        autofocus: false,
                        onChanged: (v) => setState(() => _search = v),
                        style: Tk.text(12.5),
                        cursorColor: Tk.fg,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: t.tkSearch,
                          hintStyle: Tk.text(12.5, c: Tk.fg4),
                          prefixIcon: const Icon(
                            PhosphorRegular.magnifyingGlass,
                            size: 14,
                            color: Tk.fg4,
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 28,
                          ),
                          filled: true,
                          fillColor: const Color(0xFF202124),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 7,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(5),
                            borderSide: const BorderSide(color: Tk.popLine),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(5),
                            borderSide: const BorderSide(color: Tk.strong),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: body),
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Tk.popLine)),
              ),
              child: Row(
                children: [
                  if (widget.applyCount > 1)
                    TkCheck(
                      label: t.tkApplyAll(widget.applyCount),
                      value: _all,
                      onChanged: (v) => setState(() => _all = v),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _tab >= 1 && _tab <= 3 || needle.isNotEmpty
                          ? choiceHelp(t, _choiceOf(_format))
                          : '',
                      maxLines: 1,
                      textAlign: TextAlign.right,
                      overflow: TextOverflow.ellipsis,
                      style: Tk.text(12, c: Tk.fg3),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  ConvertChoice _choiceOf(String target) {
    for (final c in _kinds) {
      for (final f in _formats(c)) {
        if (f.target == target) return f;
      }
    }
    return const ConvertChoice(ConvertCategory.video, 'mp4');
  }

  Widget _formatsAndPresets(L10n t, List<ConvertChoice> formats) {
    final selected = formats.any((f) => f.target == _format)
        ? _choiceOf(_format)
        : formats.first;
    final presets = convertPresets(selected.target);
    final audio = selected.category == ConvertCategory.audio;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 190,
          decoration: const BoxDecoration(
            border: Border(right: BorderSide(color: Tk.popLine)),
          ),
          child: ListView(
            padding: const EdgeInsets.all(6),
            children: [
              for (final f in formats)
                _FormatRow(
                  choice: f,
                  selected: f.target == selected.target,
                  onTap: () => setState(() => _format = f.target),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(6),
            children: [
              SizedBox(
                height: 30,
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        t.tkPresetCol,
                        style: Tk.text(11.5, c: Tk.fg4),
                      ),
                    ),
                    SizedBox(
                      width: 120,
                      child: Text(
                        audio ? t.tkBitrateCol : t.tkPictureCol,
                        style: Tk.text(11.5, c: Tk.fg4),
                      ),
                    ),
                    const SizedBox(width: 32),
                  ],
                ),
              ),
              for (final p in presets)
                () {
                  final pick = ConvertPick(selected, p);
                  return _PickRow(
                    title: presetName(t, selected.target, p),
                    note: presetNote(t, p),
                    spec: presetSpec(t, selected.target, p),
                    selected: pick == widget.current,
                    onTap: () => _choose(pick),
                  );
                }(),
            ],
          ),
        ),
      ],
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected, enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: enabled ? onTap : null,
    semanticLabel: label,
    selected: selected,
    child: Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: selected ? Tk.fg : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: Tk.text(
          13,
          weight: selected ? FontWeight.w600 : FontWeight.w400,
          c: !enabled
              ? Tk.fg4.withValues(alpha: .5)
              : selected
              ? Tk.fg
              : Tk.fg3,
        ),
      ),
    ),
  );
}

class _List extends StatelessWidget {
  const _List({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(6), children: children);
}

class _FormatRow extends StatelessWidget {
  const _FormatRow({
    required this.choice,
    required this.selected,
    required this.onTap,
  });

  final ConvertChoice choice;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: choice.target.toUpperCase(),
    selected: selected,
    hoverColor: Tk.popHover,
    borderRadius: BorderRadius.circular(5),
    child: Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: selected ? Tk.popItem : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          TkFormatIcon(
            format: choice.target,
            kind: tkKindOf(choice.category),
            large: true,
          ),
          const SizedBox(width: 11),
          Text(
            choice.target == 'webm' ? 'WebM' : choice.target.toUpperCase(),
            style: Tk.text(13, weight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.title,
    required this.note,
    required this.selected,
    required this.onTap,
    this.spec,
    this.leading,
  });

  final String title, note;
  final String? spec;
  final Widget? leading;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: '$title, $note',
    selected: selected,
    hoverColor: Tk.popHover,
    borderRadius: BorderRadius.circular(5),
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: selected ? Tk.popItem : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: Tk.text(13, weight: FontWeight.w600)),
                if (note.isNotEmpty)
                  Text(note, style: Tk.text(11.5, c: Tk.fg3)),
              ],
            ),
          ),
          if (spec != null)
            SizedBox(
              width: 120,
              child: Text(spec!, style: Tk.text(12.5, c: Tk.fg2)),
            ),
          SizedBox(
            width: 20,
            child: selected
                ? const Icon(PhosphorRegular.check, size: 15, color: Tk.accent)
                : null,
          ),
        ],
      ),
    ),
  );
}

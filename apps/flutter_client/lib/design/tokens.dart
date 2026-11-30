// Miarina design tokens, transcribed from apps/client/src/styles/theme.css
// (the shipped app) and design/design_handoff_lecture_ecouter (README,
// Design System §03–§05). Values are the source of truth there; change them
// there first.
import 'package:material_ui/material_ui.dart';

@immutable
class MmColors extends ThemeExtension<MmColors> {
  const MmColors({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.sidebar,
    required this.playerChrome,
    required this.line,
    required this.lineStrong,
    required this.divider,
    required this.cardHover,
    required this.selected,
    required this.overlayBorder,
    required this.fg,
    required this.fgSoft,
    required this.muted,
    required this.faint,
    required this.faintIcon,
    required this.accent,
    required this.accentStrong,
    required this.accentSubtle,
    required this.chipText,
    required this.chipBorder,
    required this.coral,
    required this.coralHover,
    required this.coralPress,
    required this.coralInk,
    required this.coralStrong,
    required this.coralSubtle,
    required this.coralChipBorder,
    required this.warning,
    required this.warningSubtle,
    required this.warningBorder,
    required this.warningInk,
    required this.danger,
    required this.video,
    required this.scrim,
    required this.hatchA,
    required this.hatchB,
  });

  final Brightness brightness;
  final Color bg;
  final Color surface;
  final Color surface2;
  final Color sidebar;
  final Color playerChrome;
  final Color line;
  final Color lineStrong;
  final Color divider;
  final Color cardHover;
  final Color selected;
  final Color overlayBorder;
  final Color fg;

  /// Secondary text on dark grounds in the mockups (#C7D0DB).
  final Color fgSoft;
  final Color muted;
  final Color faint;
  final Color faintIcon;

  /// Teal: get, selection, focus ring.
  final Color accent;
  final Color accentStrong;
  final Color accentSubtle;
  final Color chipText;
  final Color chipBorder;

  /// Coral: play.
  final Color coral;
  final Color coralHover;
  final Color coralPress;
  final Color coralInk;
  final Color coralStrong;
  final Color coralSubtle;
  final Color coralChipBorder;
  final Color warning;
  final Color warningSubtle;
  final Color warningBorder;
  final Color warningInk;
  final Color danger;
  final Color video;
  final Color scrim;

  /// Placeholder tones for covers that have no picture (hatchA is used).
  final Color hatchA;
  final Color hatchB;

  // Neutral dark (owner's choice, 2026-11-26): the greys of most apps'
  // dark themes, without the former blue cast (#101820…), so the app sits
  // with the pages and videos it shows. Accents are unchanged.
  static const dark = MmColors(
    brightness: Brightness.dark,
    bg: Color(0xFF121212),
    surface: Color(0xFF1C1C1C),
    surface2: Color(0xFF242424),
    sidebar: Color(0xFF0E0E0E),
    playerChrome: Color(0xFF0B0B0B),
    line: Color(0xFF2E2E2E),
    lineStrong: Color(0xFF363636),
    divider: Color(0xFF222222),
    cardHover: Color(0xFF232323),
    selected: Color(0xFF14302D),
    overlayBorder: Color(0xFF3A3A3A),
    fg: Color(0xFFF1F1F1),
    fgSoft: Color(0xFFCFCFCF),
    muted: Color(0xFFA0A0A0),
    faint: Color(0xFF717171),
    faintIcon: Color(0xFF3D3D3D),
    accent: Color(0xFF35C9BD),
    accentStrong: Color(0xFF35C9BD),
    accentSubtle: Color(0xFF1F3A3C),
    chipText: Color(0xFF5FE0D5),
    chipBorder: Color(0xFF2E6A68),
    coral: Color(0xFFFF7A45),
    coralHover: Color(0xFFFF9166),
    coralPress: Color(0xFFE8642E),
    coralInk: Color(0xFF1F0C03),
    coralStrong: Color(0xFFFF9166),
    coralSubtle: Color(0xFF3A2620),
    coralChipBorder: Color(0xFF7A4330),
    warning: Color(0xFFE8B04B),
    warningSubtle: Color(0xFF2B2616),
    warningBorder: Color(0xFF4A3F1F),
    warningInk: Color(0xFF1A1204),
    danger: Color(0xFFF07070),
    video: Color(0xFF080808),
    scrim: Color(0x9E000000),
    hatchA: Color(0xFF2A2A2A),
    hatchB: Color(0xFF242424),
  );

  /// Outils PC (owner's choice B, 2026-11-30): graphite greys, one accent
  /// kept for the main action, the selection and progress. Always dark,
  /// like DJ familial.
  static const graphite = MmColors(
    brightness: Brightness.dark,
    bg: Color(0xFF18191B),
    surface: Color(0xFF1E1F22),
    surface2: Color(0xFF242528),
    sidebar: Color(0xFF131416),
    playerChrome: Color(0xFF131416),
    line: Color(0xFF333438),
    lineStrong: Color(0xFF404146),
    divider: Color(0xFF2A2B2E),
    cardHover: Color(0xFF26282B),
    selected: Color(0xFF1B2928),
    overlayBorder: Color(0xFF3A3B40),
    fg: Color(0xFFECEDEE),
    fgSoft: Color(0xFFB4B6BB),
    muted: Color(0xFF8A8D93),
    faint: Color(0xFF62656B),
    faintIcon: Color(0xFF45474C),
    // One accent: the coral of play becomes it too (switches…).
    accent: Color(0xFF35C9BD),
    accentStrong: Color(0xFF35C9BD),
    accentSubtle: Color(0xFF1F3A3C),
    chipText: Color(0xFF5FE0D5),
    chipBorder: Color(0xFF2E6A68),
    coral: Color(0xFF35C9BD),
    coralHover: Color(0xFF5FE0D5),
    coralPress: Color(0xFF2BB3A8),
    coralInk: Color(0xFF062320),
    coralStrong: Color(0xFF5FE0D5),
    coralSubtle: Color(0xFF1F3A3C),
    coralChipBorder: Color(0xFF2E6A68),
    warning: Color(0xFFE2B358),
    warningSubtle: Color(0xFF2B2616),
    warningBorder: Color(0xFF4A3F1F),
    warningInk: Color(0xFF1A1204),
    danger: Color(0xFFF07070),
    video: Color(0xFF080808),
    scrim: Color(0x8A000000),
    hatchA: Color(0xFF2A2C2F),
    hatchB: Color(0xFF242528),
  );

  // Light values are the shipped [data-theme='light'] ones; those marked
  // "derived" in theme.css are still pending design review.
  static const light = MmColors(
    brightness: Brightness.light,
    bg: Color(0xFFF6F8FA),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEEF2F5),
    sidebar: Color(0xFFEDF1F4),
    playerChrome: Color(0xFFEDF1F4),
    line: Color(0xFFDDE3E9),
    lineStrong: Color(0xFFC9D2DB),
    divider: Color(0xFFE3E8ED),
    cardHover: Color(0xFFF3F6F8),
    selected: Color(0xFFE8F8F6),
    overlayBorder: Color(0xFFC9D2DB),
    fg: Color(0xFF101820),
    fgSoft: Color(0xFF3A4757),
    muted: Color(0xFF526072),
    faint: Color(0xFF707D8C),
    faintIcon: Color(0xFFB5C0CB),
    accent: Color(0xFF35C9BD),
    accentStrong: Color(0xFF0F8579),
    accentSubtle: Color(0xFFDDF5F2),
    chipText: Color(0xFF0F8579),
    chipBorder: Color(0xFF9ADCD5),
    coral: Color(0xFFFF7A45),
    coralHover: Color(0xFFFF9166),
    coralPress: Color(0xFFE8642E),
    coralInk: Color(0xFF1F0C03),
    coralStrong: Color(0xFFC2410C),
    coralSubtle: Color(0xFFFFE8DE),
    coralChipBorder: Color(0xFFF2B8A0),
    warning: Color(0xFFA86F0A),
    warningSubtle: Color(0xFFFBF1DC),
    warningBorder: Color(0xFFF0DDB0),
    warningInk: Color(0xFFFBF1DC),
    danger: Color(0xFFC93C3C),
    video: Color(0xFF070B0F),
    scrim: Color(0x9E05090D),
    hatchA: Color(0xFFE4E9EE),
    hatchB: Color(0xFFEEF2F5),
  );

  static MmColors of(BuildContext context) =>
      Theme.of(context).extension<MmColors>()!;

  @override
  MmColors copyWith() => this;

  /// The play colours of Settings › Appearance (handoff Système).
  static const playColors = {
    'coral': Color(0xFFFF7A45),
    'rose': Color(0xFFF2668B),
    'amber': Color(0xFFE8B04B),
    'blue': Color(0xFF6E9CF7),
  };

  /// The coral family (play buttons, Écouter) made from another play
  /// colour; coral itself keeps its designed values.
  MmColors withPlayColor(String name) {
    final base = playColors[name];
    if (base == null || base == playColors['coral']) return this;
    final dark = brightness == Brightness.dark;
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    const white = Color(0xFFFFFFFF);
    const black = Color(0xFF000000);
    return MmColors(
      brightness: brightness,
      bg: bg,
      surface: surface,
      surface2: surface2,
      sidebar: sidebar,
      playerChrome: playerChrome,
      line: line,
      lineStrong: lineStrong,
      divider: divider,
      cardHover: cardHover,
      selected: selected,
      overlayBorder: overlayBorder,
      fg: fg,
      fgSoft: fgSoft,
      muted: muted,
      faint: faint,
      faintIcon: faintIcon,
      accent: accent,
      accentStrong: accentStrong,
      accentSubtle: accentSubtle,
      chipText: chipText,
      chipBorder: chipBorder,
      warning: warning,
      warningSubtle: warningSubtle,
      warningBorder: warningBorder,
      warningInk: warningInk,
      danger: danger,
      video: video,
      scrim: scrim,
      hatchA: hatchA,
      hatchB: hatchB,
      coral: base,
      coralHover: mix(base, white, 0.15),
      coralPress: mix(base, black, 0.12),
      coralInk: mix(base, black, 0.88),
      coralStrong: dark ? mix(base, white, 0.15) : mix(base, black, 0.35),
      coralSubtle: dark ? mix(bg, base, 0.16) : mix(white, base, 0.13),
      coralChipBorder: dark ? mix(bg, base, 0.45) : mix(white, base, 0.37),
    );
  }

  @override
  MmColors lerp(MmColors? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

/// Manrope for text, JetBrains Mono (tabular) for times, formats and paths.
/// Both are variable fonts: the weight axis is set explicitly so every
/// platform renders the designed weight.
abstract final class MmType {
  static const sans = 'Manrope';
  static const mono = 'JetBrainsMono';

  static TextStyle _s(
    double size,
    double height,
    int weight, {
    double tracking = 0,
  }) => TextStyle(
    fontFamily: sans,
    fontSize: size,
    height: height / size,
    fontWeight: FontWeight.values[(weight ~/ 100) - 1],
    fontVariations: [FontVariation.weight(weight.toDouble())],
    letterSpacing: tracking * size,
  );

  static final displayXl = _s(40, 46, 800, tracking: -0.03);
  static final display = _s(28, 34, 800, tracking: -0.02);
  static final titleLg = _s(24, 30, 800, tracking: -0.02);
  static final title = _s(18, 24, 700);
  static final heading = _s(14, 20, 700);
  static final body = _s(14, 21, 500);
  static final bodySm = _s(13, 19, 500);
  static final label = _s(13.5, 18, 600);
  static final labelStrong = _s(13.5, 18, 700);
  static final caption = _s(12, 16, 500);
  static final captionStrong = _s(12, 16, 700);
  static final overline = _s(11, 16, 700, tracking: 0.06);

  static TextStyle monoStyle({
    double size = 11.5,
    int weight = 500,
    Color? color,
  }) => TextStyle(
    fontFamily: mono,
    color: color,
    fontSize: size,
    height: 1.4,
    fontWeight: FontWeight.values[(weight ~/ 100) - 1],
    fontVariations: [FontVariation.weight(weight.toDouble())],
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

abstract final class MmRadius {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 14.0;
  static const card = 16.0;
  static const xl = 18.0;
  static const sheet = 20.0;
  static const xxl = 24.0;
  static const pill = 999.0;
}

abstract final class MmShadows {
  static const card = [
    BoxShadow(color: Color(0x4D000000), blurRadius: 24, offset: Offset(0, 10)),
  ];
  static const menu = [
    BoxShadow(color: Color(0x66000000), blurRadius: 32, offset: Offset(0, 12)),
  ];
  static const dialog = [
    BoxShadow(color: Color(0x80000000), blurRadius: 64, offset: Offset(0, 24)),
  ];
  static const floating = [
    BoxShadow(color: Color(0x73000000), blurRadius: 30, offset: Offset(0, 12)),
  ];
  static const cover = [
    BoxShadow(color: Color(0x59000000), blurRadius: 16, offset: Offset(0, 6)),
  ];

  /// Halo of the coral play button.
  static const playHalo = [
    BoxShadow(color: Color(0x4DFF7A45), blurRadius: 18, offset: Offset(0, 6)),
  ];
}

/// Durations and curves of the handoff (§03). [MmMotion.of] swaps every
/// movement for a 120 ms fade when the system asks for reduced motion.
@immutable
class MmMotion {
  const MmMotion._(this.reduced);

  final bool reduced;

  static const standard = Cubic(0.2, 0, 0, 1);
  static const exit = Cubic(0.3, 0, 1, 1);

  /// Expressive phone design: a light overshoot, like a fast spring
  /// (button shapes, widths, cards settling).
  static const spring = Cubic(0.34, 1.32, 0.64, 1);
  static const _fade = Duration(milliseconds: 120);

  static MmMotion of(BuildContext context) =>
      MmMotion._(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  Duration _d(int ms) => reduced ? _fade : Duration(milliseconds: ms);

  Duration get hover => const Duration(milliseconds: 80);
  Duration get state => _d(120);
  Duration get screen => _d(160);
  Duration get favorite => _d(180);
  Duration get dialog => _d(220);
  Duration get album => _d(240);
  Duration get sheetSettle => _d(240);
  Duration get video => _d(280);
  Duration get player => _d(320);

  /// Distance a screen rises while fading in (0 when motion is reduced).
  double get screenRise => reduced ? 0 : 8;
}

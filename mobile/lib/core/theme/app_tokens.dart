import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/utils/life_area.dart';

/// 4-dp grid. Read as `context.tokens.space.md`; never typed in a widget.
final class AppSpacing {
  const AppSpacing({
    this.xs = 4,
    this.sm = 8,
    this.md = 12,
    this.lg = 16,
    this.xl = 24,
    this.xxl = 32,
  });
  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double xxl;
}

/// One pastel per life area: [of] is the strong tone (icons, progress
/// fill, marks; ≥ 3:1 on its tint and on a card), [tint] the soft circle
/// and track behind it. Area colours code areas only.
@immutable
final class AreaColors {
  const AreaColors({
    required this.work,
    required this.course,
    required this.gym,
    required this.nutrition,
    required this.personal,
    required this.workTint,
    required this.courseTint,
    required this.gymTint,
    required this.nutritionTint,
    required this.personalTint,
    this.deepBadge = false,
  });

  static const light = AreaColors(
    work: Color(0xFF3D6FE0),
    course: Color(0xFFA87400),
    gym: Color(0xFFD9582F),
    nutrition: Color(0xFF238A50),
    personal: Color(0xFF8466D6),
    workTint: Color(0xFFE4ECFC),
    courseTint: Color(0xFFFBF0D6),
    gymTint: Color(0xFFFDE7DC),
    nutritionTint: Color(0xFFE0F3E7),
    personalTint: Color(0xFFECE6FA),
  );

  static const dark = AreaColors(
    work: Color(0xFF8AACF7),
    course: Color(0xFFF2C14E),
    gym: Color(0xFFF4A07E),
    nutrition: Color(0xFF6CCB8E),
    personal: Color(0xFFBBA7F2),
    workTint: Color(0x338AACF7),
    courseTint: Color(0x33F2C14E),
    gymTint: Color(0x33F4A07E),
    nutritionTint: Color(0x336CCB8E),
    personalTint: Color(0x33BBA7F2),
    deepBadge: true,
  );

  final Color work;
  final Color course;
  final Color gym;
  final Color nutrition;
  final Color personal;
  final Color workTint;
  final Color courseTint;
  final Color gymTint;
  final Color nutritionTint;
  final Color personalTint;

  /// Badges take the light set's saturated tones (dark mode), so a white
  /// glyph keeps its contrast and the colour keeps its life.
  final bool deepBadge;

  Color of(LifeArea a) => switch (a) {
    LifeArea.work => work,
    LifeArea.course => course,
    LifeArea.gym => gym,
    LifeArea.nutrition => nutrition,
    LifeArea.personal => personal,
  };

  Color _badgeTone(LifeArea a) => deepBadge ? light.of(a) : of(a);

  /// The badge fill: the saturated tone lit from the top left.
  Gradient badge(LifeArea a) {
    final c = _badgeTone(a);
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: deepBadge
          ? [Color.lerp(c, _white, 0.12)!, Color.lerp(c, _black, 0.12)!]
          : [Color.lerp(c, _white, 0.3)!, c],
    );
  }

  /// The badge's soft drop shadow in its own colour.
  List<BoxShadow> badgeShadow(LifeArea a) => [
    BoxShadow(
      color: _badgeTone(a).withValues(alpha: deepBadge ? 0.35 : 0.28),
      blurRadius: 10,
      offset: const Offset(0, 4),
    ),
  ];

  /// The glyph on a [badge].
  Color get onBadge => _white;

  static const _white = Color(0xFFFFFFFF);
  static const _black = Color(0xFF000000);

  Color tint(LifeArea a) => switch (a) {
    LifeArea.work => workTint,
    LifeArea.course => courseTint,
    LifeArea.gym => gymTint,
    LifeArea.nutrition => nutritionTint,
    LifeArea.personal => personalTint,
  };
}

/// The glass world's fixed colours: the backdrop glow, the dark hero card
/// and the floating tab bar.
@immutable
final class ChromeColors {
  const ChromeColors({
    required this.glow,
    required this.cardEdge,
    required this.heroTop,
    required this.heroBottom,
    required this.heroEdge,
    required this.onHero,
    required this.onHeroMuted,
    required this.heroChip,
    required this.bar,
    required this.barEdge,
    required this.selected,
    required this.onSelected,
    required this.idle,
    required this.selectedGlow,
    required this.barShadow,
    required this.chartTrack,
  });

  static const light = ChromeColors(
    glow: Color(0x80FF4B32),
    cardEdge: Color(0xB3FFFFFF),
    heroTop: Color(0xFF26262B),
    heroBottom: Color(0xFF141417),
    heroEdge: Color(0x00000000),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xFFABABB2),
    heroChip: Color(0x1FFFFFFF),
    bar: Color(0xB8FFFFFF),
    barEdge: Color(0xCCFFFFFF),
    selected: Color(0x1AFF4B32),
    onSelected: Color(0xFFFF4B32),
    idle: Color(0xFF7C7C82),
    selectedGlow: Color(0x2EFF4B32),
    barShadow: Color(0x1A17171A),
    chartTrack: Color(0x1417171A),
  );

  static const dark = ChromeColors(
    glow: Color(0xF2FF4B32),
    cardEdge: Color(0x14FFFFFF),
    heroTop: Color(0xFF34343B),
    heroBottom: Color(0xFF232328),
    heroEdge: Color(0x1FFFFFFF),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xFFB4B4BB),
    heroChip: Color(0x1FFFFFFF),
    bar: Color(0xA618181C),
    barEdge: Color(0x1FFFFFFF),
    selected: Color(0x29FF4B32),
    onSelected: Color(0xFFFF5A42),
    idle: Color(0xFF8E8E95),
    selectedGlow: Color(0x59FF4B32),
    barShadow: Color(0x59000000),
    chartTrack: Color(0x1FFFFFFF),
  );

  /// Altek vermilion (#FF4B32, altekcs.com) glowing from the top right
  /// corner and fading into the ground: orange to black in dark.
  final Color glow;

  /// The light hairline that gives a glass card its edge.
  final Color cardEdge;
  final Color heroTop;
  final Color heroBottom;
  final Color heroEdge;
  final Color onHero;
  final Color onHeroMuted;
  final Color heroChip;
  final Color bar;
  final Color barEdge;

  /// Tab bar: the frosted pill's fill and edge are [bar] and [barEdge]; the
  /// selected destination sits in a sliding lens of faint Altek vermilion
  /// ([selected]) with a soft bloom ([selectedGlow]), its glyph vermilion
  /// ([onSelected]); idle glyphs are a quiet grey ([idle]).
  final Color selected;
  final Color onSelected;
  final Color idle;
  final Color selectedGlow;

  /// The tab bar pill's soft drop shadow.
  final Color barShadow;

  /// The unfilled part of a chart that is not an area's (the week plan).
  final Color chartTrack;
}

/// Semantic tokens that do NOT change with the design style.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.success,
    required this.warning,
    this.areas = AreaColors.light,
    this.chrome = ChromeColors.light,
    this.space = const AppSpacing(),
    this.iconSm = 16,
    this.iconMd = 24,
    this.iconLg = 48,
    this.minTapTarget = 48,
    this.contentMaxWidth = 640,
  });

  factory AppTokens.of(ColorScheme s) {
    final dark = s.brightness == Brightness.dark;
    return AppTokens(
      success: dark ? const Color(0xFF6CCB8E) : const Color(0xFF1F7A47),
      warning: dark ? const Color(0xFFF5C451) : const Color(0xFF9A6700),
      areas: dark ? AreaColors.dark : AreaColors.light,
      chrome: dark ? ChromeColors.dark : ChromeColors.light,
    );
  }

  final AppSpacing space;
  final AreaColors areas;
  final ChromeColors chrome;
  final Color success;
  final Color warning;
  final double iconSm;
  final double iconMd;
  final double iconLg;
  final double minTapTarget;
  final double contentMaxWidth;

  /// Side insets of page content.
  EdgeInsets get pageInsets => EdgeInsets.symmetric(horizontal: space.lg);

  /// Padding of a full-width block (forms, empty states).
  EdgeInsets get blockInsets => EdgeInsets.all(space.lg);

  /// Vertical gap between sections.
  EdgeInsets get sectionGap => EdgeInsets.only(top: space.xl);

  /// Inside a glass card and the dark hero card.
  EdgeInsets get cardInsets => EdgeInsets.all(space.lg + space.xs);

  /// Soft icon circle (area rows, header button) and its glyph.
  double get iconCircle => 44;
  double get iconGlyph => 20;

  /// An area's duotone glyph inside its [iconCircle].
  double get areaGlyph => 26;

  /// An area's badge: a rounded square in the area's colour with a white
  /// line glyph ([areaBadgeGlyph]), its corner, and the larger one heading
  /// an area sheet.
  double get areaBadgeGlyph => 22;
  double get areaBadgeRadius => 14;
  double get areaBadgeLarge => 56;

  /// The brand mark's square: beside Bugün's greeting and above the
  /// sign-in form.
  double get logoSmall => 44;
  double get logoLarge => 96;

  /// The small progress ring on an area tile and its stroke.
  double get areaRing => 30;
  double get areaRingStroke => 4;

  /// Text scale from which two-up tiles stack into one column.
  double get stackTextScale => 1.3;

  /// Small dot naming an area (chips, non-actionable rows).
  double get areaDot => 8;

  /// Thin progress bar under an area row.
  double get progressHeight => 5;

  /// The hero's ok pill.
  double get heroAction => 50;

  /// Goal charts: arc and ring stroke, the gap between arc segments, the
  /// line chart's stroke and end dot, and each chart's size.
  double get chartStroke => 12;
  double get gaugeStroke => 18;
  double get chartGap => 4;
  double get chartLine => 2.5;
  double get chartDot => 10;
  double get gaugeDiameter => 236;
  double get ringChart => 104;
  double get segmentRing => 92;
  double get columnChartHeight => 88;
  double get lineChartHeight => 64;

  /// Floating tab bar: pill height, a destination's height and width (the
  /// lens slides slot to slot), and the frosted glass blur.
  double get tabBarHeight => 64;
  double get tabItem => 48;
  double get tabSlot => 56;
  double get tabBarBlur => 24;

  /// The selected lens's bloom: vermilion light, blurred, never offset.
  List<BoxShadow> get tabLensGlow => [
    BoxShadow(color: chrome.selectedGlow, blurRadius: 18, spreadRadius: -2),
  ];

  List<BoxShadow> get tabBarShadow => [
    BoxShadow(
      color: chrome.barShadow,
      blurRadius: 30,
      offset: const Offset(0, 10),
    ),
  ];

  Gradient get heroFill => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [chrome.heroTop, chrome.heroBottom],
  );

  @override
  AppTokens copyWith({Color? success, Color? warning}) => AppTokens(
    success: success ?? this.success,
    warning: warning ?? this.warning,
    areas: areas,
    chrome: chrome,
    space: space,
    iconSm: iconSm,
    iconMd: iconMd,
    iconLg: iconLg,
    minTapTarget: minTapTarget,
    contentMaxWidth: contentMaxWidth,
  );

  @override
  AppTokens lerp(AppTokens? other, double t) {
    if (other == null) return this;
    return AppTokens(
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      areas: t < 0.5 ? areas : other.areas,
      chrome: t < 0.5 ? chrome : other.chrome,
      space: space,
      iconSm: lerpDouble(iconSm, other.iconSm, t)!,
      iconMd: lerpDouble(iconMd, other.iconMd, t)!,
      iconLg: lerpDouble(iconLg, other.iconLg, t)!,
      minTapTarget: minTapTarget,
      contentMaxWidth: contentMaxWidth,
    );
  }
}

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

/// Competition-plate colours, one per life area (IWF: 20 kg blue, 15 kg
/// yellow, 25 kg red, 10 kg green, 5 kg white). They code areas only.
@immutable
final class AreaColors {
  const AreaColors({
    required this.work,
    required this.course,
    required this.gym,
    required this.nutrition,
    required this.personal,
    required this.onLight,
    required this.onDark,
    required this.courseStroke,
  });

  static const light = AreaColors(
    work: Color(0xFF1E5BD8),
    course: Color(0xFFE9B500),
    gym: Color(0xFFD72630),
    nutrition: Color(0xFF1B7F41),
    personal: Color(0xFF6B6E73),
    onLight: Color(0xFF1A1500),
    onDark: Color(0xFFFFFFFF),
    courseStroke: Color(0xFFAD8200),
  );

  static const dark = AreaColors(
    work: Color(0xFF2F6BEA),
    course: Color(0xFFF4C21B),
    gym: Color(0xFFD72630), // brighter reds fail white text (4.5:1)
    nutrition: Color(0xFF23934D),
    personal: Color(0xFFE6E6E3),
    onLight: Color(0xFF1A1500),
    onDark: Color(0xFFFFFFFF),
    courseStroke: Color(0xFFF4C21B),
  );

  final Color work;
  final Color course;
  final Color gym;
  final Color nutrition;
  final Color personal;

  /// Yellow strong enough (≥ 3:1) for lines and marks on a card.
  final Color courseStroke;

  /// Text on a light plate (yellow, chalk) / on a dark plate.
  final Color onLight;
  final Color onDark;

  Color of(LifeArea a) => switch (a) {
    LifeArea.work => work,
    LifeArea.course => course,
    LifeArea.gym => gym,
    LifeArea.nutrition => nutrition,
    LifeArea.personal => personal,
  };

  /// The area colour for strokes and small marks on a card surface.
  Color stroke(LifeArea a) => a == LifeArea.course ? courseStroke : of(a);

  /// Foreground for text placed ON the area colour.
  Color on(LifeArea a) =>
      ThemeData.estimateBrightnessForColor(of(a)) == Brightness.light
      ? onLight
      : onDark;
}

/// Semantic tokens that do NOT change with the design style.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.success,
    required this.warning,
    this.areas = AreaColors.light,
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
      success: dark ? const Color(0xFF81C784) : const Color(0xFF2E7D32),
      warning: dark ? const Color(0xFFF5C451) : const Color(0xFF9A6700),
      areas: dark ? AreaColors.dark : AreaColors.light,
    );
  }

  final AppSpacing space;
  final AreaColors areas;
  final Color success;
  final Color warning;
  final double iconSm;
  final double iconMd;
  final double iconLg;
  final double minTapTarget;
  final double contentMaxWidth;

  /// Side insets of inset-grouped content.
  EdgeInsets get pageInsets => EdgeInsets.symmetric(horizontal: space.lg);

  /// Padding of a full-width block (forms, empty states).
  EdgeInsets get blockInsets => EdgeInsets.all(space.lg);

  /// Vertical gap between sections.
  EdgeInsets get sectionGap => EdgeInsets.only(top: space.xl);

  /// Bugün plate geometry: a tucked card's edge height, how much narrower
  /// each deeper edge gets, the area dot, the hero ok button.
  double get stackEdge => 7;
  double get stackEdgeStep => space.sm;
  double get areaDot => 10;
  double get heroAction => 52;

  /// iOS nav bar height, and the large-title line under it (scale the
  /// latter with the text scaler: bar = navBar + scale(largeTitle)).
  double get navBar => 44;
  double get largeTitle => 52;

  /// Inside a Bugün card.
  EdgeInsets get cardInsets =>
      EdgeInsets.symmetric(horizontal: space.lg, vertical: space.md);

  /// Inside the filled Sıradaki block.
  EdgeInsets get heroInsets =>
      EdgeInsets.fromLTRB(space.lg + 2, space.lg, space.lg, space.lg + 2);

  @override
  AppTokens copyWith({Color? success, Color? warning}) => AppTokens(
    success: success ?? this.success,
    warning: warning ?? this.warning,
    areas: areas,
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
      space: space,
      iconSm: lerpDouble(iconSm, other.iconSm, t)!,
      iconMd: lerpDouble(iconMd, other.iconMd, t)!,
      iconLg: lerpDouble(iconLg, other.iconLg, t)!,
      minTapTarget: minTapTarget,
      contentMaxWidth: contentMaxWidth,
    );
  }
}

import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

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

/// Semantic tokens that do NOT change with the design style.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.success,
    required this.warning,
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
    );
  }

  final AppSpacing space;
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

  @override
  AppTokens copyWith({Color? success, Color? warning}) => AppTokens(
    success: success ?? this.success,
    warning: warning ?? this.warning,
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
      space: space,
      iconSm: lerpDouble(iconSm, other.iconSm, t)!,
      iconMd: lerpDouble(iconMd, other.iconMd, t)!,
      iconLg: lerpDouble(iconLg, other.iconLg, t)!,
      minTapTarget: minTapTarget,
      contentMaxWidth: contentMaxWidth,
    );
  }
}

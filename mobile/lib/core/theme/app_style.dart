import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// The style-pack slot set (standards/design-tokens.md); values come from
/// `style_pack.dart` only.
@immutable
class AppStyle extends ThemeExtension<AppStyle> {
  const AppStyle({
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.surfaceOverlay,
    required this.borderWidth,
    required this.borderColor,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusXl,
    required this.shadow3,
    this.displayFont,
    this.bodyFont,
    this.blurSigma = 0,
    this.motionMultiplier = 1.0,
  });

  final Color surface1;
  final Color surface2;
  final Color surface3;
  final Color surfaceOverlay;
  final double borderWidth;
  final Color borderColor;
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
  final double radiusXl;
  final List<BoxShadow> shadow3;

  /// Null = platform font (San Francisco on iOS, Roboto on Android).
  final String? displayFont;
  final String? bodyFont;
  final double blurSigma;
  final double motionMultiplier;

  BorderRadius get cardRadius => BorderRadius.circular(radiusLg);
  BorderRadius get sheetRadius =>
      BorderRadius.vertical(top: Radius.circular(radiusXl));
  BorderSide get separator =>
      BorderSide(color: borderColor, width: borderWidth);

  @override
  AppStyle copyWith({Color? surface1, Color? surface2}) => AppStyle(
    surface1: surface1 ?? this.surface1,
    surface2: surface2 ?? this.surface2,
    surface3: surface3,
    surfaceOverlay: surfaceOverlay,
    borderWidth: borderWidth,
    borderColor: borderColor,
    radiusSm: radiusSm,
    radiusMd: radiusMd,
    radiusLg: radiusLg,
    radiusXl: radiusXl,
    shadow3: shadow3,
    displayFont: displayFont,
    bodyFont: bodyFont,
    blurSigma: blurSigma,
    motionMultiplier: motionMultiplier,
  );

  @override
  AppStyle lerp(AppStyle? o, double t) {
    if (o == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    double d(double a, double b) => lerpDouble(a, b, t)!;
    return AppStyle(
      surface1: c(surface1, o.surface1),
      surface2: c(surface2, o.surface2),
      surface3: c(surface3, o.surface3),
      surfaceOverlay: c(surfaceOverlay, o.surfaceOverlay),
      borderWidth: d(borderWidth, o.borderWidth),
      borderColor: c(borderColor, o.borderColor),
      radiusSm: d(radiusSm, o.radiusSm),
      radiusMd: d(radiusMd, o.radiusMd),
      radiusLg: d(radiusLg, o.radiusLg),
      radiusXl: d(radiusXl, o.radiusXl),
      shadow3: BoxShadow.lerpList(shadow3, o.shadow3, t)!,
      displayFont: t < 0.5 ? displayFont : o.displayFont,
      bodyFont: t < 0.5 ? bodyFont : o.bodyFont,
      blurSigma: d(blurSigma, o.blurSigma),
      motionMultiplier: d(motionMultiplier, o.motionMultiplier),
    );
  }
}

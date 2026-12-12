import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_style.dart';

/// The only file that constructs `TextStyle`.
abstract final class AppTypography {
  static TextTheme build(TextTheme base, AppStyle style) {
    final body = base.apply(fontFamily: style.bodyFont);
    return body.copyWith(
      headlineMedium: body.headlineMedium?.copyWith(
        fontFamily: style.displayFont,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.25,
      ),
      labelLarge: body.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );
  }

  /// Tabular numerals for counts and dates.
  static const tabular = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

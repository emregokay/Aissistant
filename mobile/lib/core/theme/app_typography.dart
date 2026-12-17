import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_style.dart';

/// The only file that constructs `TextStyle`.
///
/// Plaka type: SF carries words; numbers are "stamped" — heavy, tabular,
/// tight. `headlineMedium` large title, `titleLarge` bar title; Bugün uses
/// `displayMedium` hero time, `headlineSmall` stack counts, `headlineLarge`
/// hero title, `titleSmall` card titles, `labelMedium` stack labels,
/// `labelSmall` tab labels.
abstract final class AppTypography {
  static TextTheme build(TextTheme base, AppStyle style) {
    final body = base.apply(fontFamily: style.bodyFont);
    return body.copyWith(
      headlineMedium: body.headlineMedium?.copyWith(
        fontFamily: style.displayFont,
        fontSize: 32,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      displayMedium: body.displayMedium?.copyWith(
        fontSize: 56,
        height: 1,
        fontWeight: FontWeight.w800,
        letterSpacing: -2,
        fontFeatures: _tabular,
      ),
      headlineSmall: body.headlineSmall?.copyWith(
        fontSize: 24,
        height: 1.1,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
        fontFeatures: _tabular,
      ),
      headlineLarge: body.headlineLarge?.copyWith(
        fontSize: 20,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleLarge: body.titleLarge?.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleSmall: body.titleSmall?.copyWith(
        fontSize: 16,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      labelSmall: body.labelSmall?.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.1,
      ),
      labelMedium: body.labelMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      labelLarge: body.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );
  }

  static const _tabular = [FontFeature.tabularFigures()];

  /// Tabular numerals for counts and dates.
  static const tabular = TextStyle(fontFeatures: _tabular);

  /// A struck-through title (skipped block, `atlandı`).
  static const struck = TextStyle(decoration: TextDecoration.lineThrough);
}

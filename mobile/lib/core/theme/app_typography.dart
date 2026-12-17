import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_style.dart';

/// The only file that constructs `TextStyle`.
///
/// Pastel glass type: San Francisco throughout; values are bold and
/// tabular, labels small and grey above them. Slots: `displayMedium` hero
/// time, `headlineMedium` screen titles, `headlineSmall` big values,
/// `titleLarge` hero title, `titleMedium` section titles and the header
/// date, `titleSmall` row titles, `labelMedium` labels above values,
/// `labelSmall` chips.
abstract final class AppTypography {
  static TextTheme build(TextTheme base, AppStyle style) {
    final body = base.apply(fontFamily: style.bodyFont);
    return body.copyWith(
      displayMedium: body.displayMedium?.copyWith(
        fontFamily: style.displayFont,
        fontSize: 44,
        height: 1.05,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.4,
        fontFeatures: _tabular,
      ),
      headlineMedium: body.headlineMedium?.copyWith(
        fontFamily: style.displayFont,
        fontSize: 30,
        height: 1.15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
      ),
      headlineSmall: body.headlineSmall?.copyWith(
        fontSize: 22,
        height: 1.15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        fontFeatures: _tabular,
      ),
      titleLarge: body.titleLarge?.copyWith(
        fontSize: 19,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
      titleMedium: body.titleMedium?.copyWith(
        fontSize: 17,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleSmall: body.titleSmall?.copyWith(
        fontSize: 15,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
      ),
      bodyLarge: body.bodyLarge?.copyWith(fontSize: 16, letterSpacing: -0.1),
      bodyMedium: body.bodyMedium?.copyWith(fontSize: 15, letterSpacing: 0),
      bodySmall: body.bodySmall?.copyWith(
        fontSize: 13,
        height: 1.3,
        letterSpacing: 0,
      ),
      labelLarge: body.labelLarge?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      labelMedium: body.labelMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
      ),
      labelSmall: body.labelSmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        fontFeatures: _tabular,
      ),
    );
  }

  static const _tabular = [FontFeature.tabularFigures()];

  /// Tabular figures for times, counts and amounts in any role.
  static const tabular = TextStyle(fontFeatures: _tabular);

  /// A skipped item's title.
  static const struck = TextStyle(decoration: TextDecoration.lineThrough);
}

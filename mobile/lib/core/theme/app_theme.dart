import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_tokens.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/style_pack.dart';

/// `ThemeData` is the single token source.
abstract final class AppTheme {
  static ThemeData build({required Brightness brightness}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: brandSeed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );
    final style = stylePack(scheme);
    final base = ThemeData(colorScheme: scheme, brightness: brightness);
    final text = AppTypography.build(base.textTheme, style);
    return base.copyWith(
      scaffoldBackgroundColor: style.surface1,
      textTheme: text,
      extensions: [AppTokens.of(scheme), style],
      appBarTheme: AppBarTheme(
        backgroundColor: style.surface1,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: text.titleMedium?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: style.surface2,
        indicatorColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => text.labelSmall?.copyWith(
            color: s.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(style.radiusMd),
          ),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: InputBorder.none,
        isDense: true,
      ),
      dividerTheme: DividerThemeData(
        color: style.borderColor,
        thickness: style.borderWidth,
        space: style.borderWidth,
      ),
      listTileTheme: ListTileThemeData(
        tileColor: style.surface2,
        minTileHeight: 48,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

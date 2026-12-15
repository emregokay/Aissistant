import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_tokens.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/style_pack.dart';

/// `ThemeData` is the single token source.
abstract final class AppTheme {
  static ThemeData build({required Brightness brightness}) {
    final dark = brightness == Brightness.dark;
    // Monochrome chrome; the tint is ink (light) / chalk (dark).
    final scheme =
        ColorScheme.fromSeed(
          seedColor: ink,
          brightness: brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
        ).copyWith(
          primary: dark ? chalk : ink,
          onPrimary: dark ? ink : chalk,
          onSurface: dark ? chalk : ink,
          onSurfaceVariant: dark
              ? const Color(0xFFA3A5A8)
              : const Color(0xFF5E6064),
          error: dark ? const Color(0xFFFF8A80) : const Color(0xFFC4302B),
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
        foregroundColor: scheme.onSurface,
        // No titleTextStyle: it would override the large title. Small bars
        // use `titleLarge` (17 semibold), large ones `headlineMedium`.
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

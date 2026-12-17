import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:planlayici/core/theme/app_tokens.dart';
import 'package:planlayici/core/theme/app_typography.dart';
import 'package:planlayici/core/theme/style_pack.dart';

/// `ThemeData` is the single token source.
abstract final class AppTheme {
  static ThemeData build({required Brightness brightness}) {
    final dark = brightness == Brightness.dark;
    // Ink selection on pastel glass; colour comes from the areas.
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
              ? const Color(0xFF9C9CA3)
              : const Color(0xFF5C5C61),
          error: dark ? const Color(0xFFFF8F87) : const Color(0xFFBF3A32),
        );
    final style = stylePack(scheme);
    final tokens = AppTokens.of(scheme);
    final base = ThemeData(colorScheme: scheme, brightness: brightness);
    final text = AppTypography.build(base.textTheme, style);
    final pill = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(style.radiusXl),
    );
    return base.copyWith(
      // Screens paint the ground and its colour blobs (AppBackdrop).
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: style.surfaceOverlay,
      textTheme: text,
      extensions: [tokens, style],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        // Transparent bar: the status bar follows the theme, not the fill.
        systemOverlayStyle: dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        centerTitle: false,
        foregroundColor: scheme.onSurface,
        titleTextStyle: text.headlineMedium?.copyWith(color: scheme.onSurface),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: Size.fromHeight(tokens.heroAction),
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          textStyle: text.labelLarge,
          shape: pill,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.onSurface,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: scheme.onSurface),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: style.surface2,
        selectedColor: scheme.primary,
        labelStyle: text.labelMedium?.copyWith(color: scheme.onSurface),
        secondaryLabelStyle: text.labelMedium?.copyWith(
          color: scheme.onPrimary,
        ),
        checkmarkColor: scheme.onPrimary,
        side: BorderSide(color: style.borderColor),
        shape: pill,
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        side: BorderSide(color: scheme.onSurfaceVariant, width: 1.5),
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? scheme.primary
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(scheme.onPrimary),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? scheme.primary : null,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: style.surface2,
          selectedBackgroundColor: scheme.primary,
          selectedForegroundColor: scheme.onPrimary,
          side: BorderSide(color: style.borderColor),
          shape: pill,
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
        tileColor: Colors.transparent,
        minTileHeight: 56,
        contentPadding: EdgeInsets.symmetric(horizontal: tokens.space.lg),
        titleTextStyle: text.titleSmall?.copyWith(color: scheme.onSurface),
        subtitleTextStyle: text.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: style.surfaceOverlay,
        shape: RoundedRectangleBorder(borderRadius: style.sheetRadius),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: style.surfaceOverlay,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(style.radiusLg),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? chalk : ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: dark ? ink : chalk),
        actionTextColor: dark ? ink : chalk,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(style.radiusMd),
        ),
      ),
    );
  }
}

# Example: Theme and Tokens — `AppTheme.build()` end to end

The complete `lib/core/theme/` of a project (the `enterprise-clean` pack is the sample; the `{{DESIGN_STYLE}}` values are in [standards/design-language.md](standards/design-language.md)): the two `ThemeExtension`s, the pack value
file, the `TextTheme` builder, the component themes, the context extensions and the `MaterialApp.router`
wiring with dynamic color and `{{THEME_MODE}}`. Rules live in
[standards/design-tokens.md](standards/design-tokens.md); this file shows them compiling together.

## `lib/core/theme/app_tokens.dart`

```dart
import 'dart:ui' show lerpDouble;
import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';

/// 4-dp grid. Read as `context.tokens.space.md`; never typed as a number in a widget.
final class AppSpacing {
  const AppSpacing({this.xs = 4, this.sm = 8, this.md = 12, this.lg = 16, this.xl = 24, this.xxl = 32});
  final double xs, sm, md, lg, xl, xxl;
}

/// Semantic tokens that do NOT change with the design style.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.space, required this.success, required this.onSuccess, required this.successContainer,
    required this.warning, required this.onWarning, required this.warningContainer,
    required this.info, required this.onInfo, required this.infoContainer,
    this.iconSm = 16, this.iconMd = 24, this.iconLg = 32, this.minTapTarget = 48,
    this.contentMaxWidth = 840, this.dialogMaxWidth = 560,
  });

  /// Semantic hues harmonized toward the (possibly dynamic) primary so they sit inside the palette.
  factory AppTokens.of(ColorScheme s) {
    final dark = s.brightness == .dark;
    Color tone(int light, int darkTone) => Color(dark ? darkTone : light).harmonizeWith(s.primary);
    return AppTokens(
      space: const AppSpacing(),
      success: tone(0xFF2E7D32, 0xFF81C784), onSuccess: tone(0xFFFFFFFF, 0xFF003910), successContainer: tone(0xFFC8E6C9, 0xFF1B5E20),
      warning: tone(0xFF9A6700, 0xFFF5C451), onWarning: tone(0xFFFFFFFF, 0xFF3F2E00), warningContainer: tone(0xFFFFE7A3, 0xFF5C4300),
      info: tone(0xFF00639B, 0xFF8FCDFF), onInfo: tone(0xFFFFFFFF, 0xFF003352), infoContainer: tone(0xFFCDE5FF, 0xFF004A75),
    );
  }

  final AppSpacing space;
  final Color success, onSuccess, successContainer, warning, onWarning, warningContainer, info, onInfo, infoContainer;
  final double iconSm, iconMd, iconLg, minTapTarget, contentMaxWidth, dialogMaxWidth;

  @override
  AppTokens copyWith({AppSpacing? space, Color? success, Color? warning, Color? info}) => AppTokens(
        space: space ?? this.space,
        success: success ?? this.success, onSuccess: onSuccess, successContainer: successContainer,
        warning: warning ?? this.warning, onWarning: onWarning, warningContainer: warningContainer,
        info: info ?? this.info, onInfo: onInfo, infoContainer: infoContainer,
        iconSm: iconSm, iconMd: iconMd, iconLg: iconLg, minTapTarget: minTapTarget,
        contentMaxWidth: contentMaxWidth, dialogMaxWidth: dialogMaxWidth,
      );

  @override
  AppTokens lerp(AppTokens? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppTokens(
      space: space,
      success: c(success, other.success), onSuccess: c(onSuccess, other.onSuccess), successContainer: c(successContainer, other.successContainer),
      warning: c(warning, other.warning), onWarning: c(onWarning, other.onWarning), warningContainer: c(warningContainer, other.warningContainer),
      info: c(info, other.info), onInfo: c(onInfo, other.onInfo), infoContainer: c(infoContainer, other.infoContainer),
      iconSm: lerpDouble(iconSm, other.iconSm, t)!, iconMd: lerpDouble(iconMd, other.iconMd, t)!, iconLg: lerpDouble(iconLg, other.iconLg, t)!,
      minTapTarget: minTapTarget, contentMaxWidth: contentMaxWidth, dialogMaxWidth: dialogMaxWidth,
    );
  }
}
```

## `lib/core/theme/app_style.dart` — the slot class (pack-independent)

```dart
import 'dart:ui' show lerpDouble;
import 'package:material_ui/material_ui.dart';

@immutable
class AppStyle extends ThemeExtension<AppStyle> {
  const AppStyle({
    required this.surface1, required this.surface2, required this.surface3, required this.surfaceOverlay,
    required this.blurSigma, required this.borderWidth, required this.borderColor,
    required this.radiusSm, required this.radiusMd, required this.radiusLg, required this.radiusXl,
    required this.shadow1, required this.shadow2, required this.shadow3,
    required this.displayFont, required this.bodyFont, required this.monoFont,
    this.textureAsset, this.motionMultiplier = 1.0, this.extras = const {},
  });

  final Color surface1, surface2, surface3, surfaceOverlay;
  final double blurSigma;
  final double borderWidth; final Color borderColor;
  final double radiusSm, radiusMd, radiusLg, radiusXl;
  final List<BoxShadow> shadow1, shadow2, shadow3;
  final String? textureAsset;
  final String displayFont, bodyFont, monoFont;
  final double motionMultiplier;
  final Map<String, Object> extras;

  BorderRadius get cardRadius => BorderRadius.circular(radiusLg);
  BorderRadius get sheetRadius => BorderRadius.vertical(top: Radius.circular(radiusXl));
  bool get isGlass => blurSigma > 0;

  /// Every slot is overridable: packs build `quietStylePack` as `stylePack(s).copyWith(...)`.
  @override
  AppStyle copyWith({
    Color? surface1, Color? surface2, Color? surface3, Color? surfaceOverlay, double? blurSigma,
    double? borderWidth, Color? borderColor, double? radiusSm, double? radiusMd, double? radiusLg, double? radiusXl,
    List<BoxShadow>? shadow1, List<BoxShadow>? shadow2, List<BoxShadow>? shadow3, String? textureAsset,
    String? displayFont, String? bodyFont, String? monoFont, double? motionMultiplier, Map<String, Object>? extras,
  }) => AppStyle(
        surface1: surface1 ?? this.surface1, surface2: surface2 ?? this.surface2, surface3: surface3 ?? this.surface3,
        surfaceOverlay: surfaceOverlay ?? this.surfaceOverlay, blurSigma: blurSigma ?? this.blurSigma,
        borderWidth: borderWidth ?? this.borderWidth, borderColor: borderColor ?? this.borderColor,
        radiusSm: radiusSm ?? this.radiusSm, radiusMd: radiusMd ?? this.radiusMd, radiusLg: radiusLg ?? this.radiusLg, radiusXl: radiusXl ?? this.radiusXl,
        shadow1: shadow1 ?? this.shadow1, shadow2: shadow2 ?? this.shadow2, shadow3: shadow3 ?? this.shadow3,
        textureAsset: textureAsset ?? this.textureAsset, // a quiet recipe that needs null here builds its own AppStyle instead
        displayFont: displayFont ?? this.displayFont, bodyFont: bodyFont ?? this.bodyFont, monoFont: monoFont ?? this.monoFont,
        motionMultiplier: motionMultiplier ?? this.motionMultiplier, extras: extras ?? this.extras,
      );

  @override
  AppStyle lerp(AppStyle? o, double t) {
    if (o == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    double d(double a, double b) => lerpDouble(a, b, t)!;
    return AppStyle(
      surface1: c(surface1, o.surface1), surface2: c(surface2, o.surface2), surface3: c(surface3, o.surface3),
      surfaceOverlay: c(surfaceOverlay, o.surfaceOverlay), blurSigma: d(blurSigma, o.blurSigma),
      borderWidth: d(borderWidth, o.borderWidth), borderColor: c(borderColor, o.borderColor),
      radiusSm: d(radiusSm, o.radiusSm), radiusMd: d(radiusMd, o.radiusMd), radiusLg: d(radiusLg, o.radiusLg), radiusXl: d(radiusXl, o.radiusXl),
      shadow1: BoxShadow.lerpList(shadow1, o.shadow1, t)!, shadow2: BoxShadow.lerpList(shadow2, o.shadow2, t)!, shadow3: BoxShadow.lerpList(shadow3, o.shadow3, t)!,
      textureAsset: t < 0.5 ? textureAsset : o.textureAsset,
      displayFont: t < 0.5 ? displayFont : o.displayFont, bodyFont: t < 0.5 ? bodyFont : o.bodyFont, monoFont: t < 0.5 ? monoFont : o.monoFont,
      motionMultiplier: d(motionMultiplier, o.motionMultiplier), extras: t < 0.5 ? extras : o.extras,
    );
  }
}
```

## `lib/core/theme/style_pack.dart` — the ONLY file a style pack edits (`enterprise-clean` shown)

```dart
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

/// Values copied from standards/design-language.md §Token recipe. Light and dark derive from the scheme's
/// tonal surfaces so dynamic color and high contrast flow through without a second palette.
AppStyle stylePack(ColorScheme s) {
  final dark = s.brightness == .dark;
  final shadowColor = s.shadow.withValues(alpha: dark ? 0.35 : 0.08);
  return AppStyle(
    surface1: s.surfaceContainerLowest, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer,
    surfaceOverlay: s.surfaceContainerHigh,
    blurSigma: 0,
    borderWidth: 1, borderColor: s.outlineVariant,
    radiusSm: 6, radiusMd: 8, radiusLg: 12, radiusXl: 16,
    shadow1: [BoxShadow(color: shadowColor, blurRadius: 2, offset: const Offset(0, 1))],
    shadow2: [BoxShadow(color: shadowColor, blurRadius: 8, offset: const Offset(0, 2))],
    shadow3: [BoxShadow(color: shadowColor, blurRadius: 24, offset: const Offset(0, 8))],
    textureAsset: null,
    displayFont: 'InterTight', bodyFont: 'Inter', monoFont: 'JetBrainsMono', // pairing "Technical", bundled under assets/fonts/
    motionMultiplier: 1.0,
  );
}
```

## `lib/core/theme/app_typography.dart`

```dart
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

/// The only file that constructs TextStyle. M3 roles keep their default sizes; only faces and tracking change.
abstract final class AppTypography {
  static TextTheme build(TextTheme base, AppStyle style) {
    final body = base.apply(fontFamily: style.bodyFont);
    TextStyle? display(TextStyle? s, double tracking) => s?.copyWith(fontFamily: style.displayFont, letterSpacing: tracking);
    return body.copyWith(
      displayLarge: display(body.displayLarge, -0.5), displayMedium: display(body.displayMedium, -0.5), displaySmall: display(body.displaySmall, -0.25),
      headlineLarge: display(body.headlineLarge, -0.25), headlineMedium: display(body.headlineMedium, -0.25), headlineSmall: display(body.headlineSmall, -0.25),
      labelLarge: body.labelLarge?.copyWith(fontWeight: .w600),
    );
  }

  /// Tabular numerals for KPIs, prices and columns; applied on top of a role, never with a size.
  static const tabular = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);
}
```

## `lib/core/theme/app_theme.dart`

```dart
import 'package:animations/animations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_tokens.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_typography.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/style_pack.dart';

abstract final class AppTheme {
  static const seed = Color(0xFF6D28D9); // {{BRAND_COLOR}} as 0xFFRRGGBB — the only brand literal in lib/

  static ThemeData build({required Brightness brightness, ColorScheme? dynamicScheme, bool highContrast = false}) {
    final scheme = dynamicScheme ??
        ColorScheme.fromSeed(seedColor: seed, brightness: brightness, dynamicSchemeVariant: .tonalSpot, contrastLevel: highContrast ? 0.5 : 0.0);
    final tokens = AppTokens.of(scheme);
    final style = stylePack(scheme);
    final base = ThemeData(colorScheme: scheme);
    final text = AppTypography.build(base.textTheme, style);
    final sp = tokens.space;

    return base.copyWith(
      textTheme: text,
      extensions: [tokens, style],
      scaffoldBackgroundColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      iconTheme: IconThemeData(size: tokens.iconMd, weight: 400, opticalSize: 24, fill: 0, color: scheme.onSurfaceVariant),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeThroughPageTransitionsBuilder(), // package:animations (version unverified)
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
      appBarTheme: AppBarTheme(backgroundColor: scheme.surface, surfaceTintColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
          centerTitle: false, titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface)),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
          minimumSize: Size(tokens.minTapTarget, tokens.minTapTarget), padding: EdgeInsets.symmetric(horizontal: sp.xl, vertical: sp.md),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(style.radiusMd)), textStyle: text.labelLarge)),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
          minimumSize: Size(tokens.minTapTarget, tokens.minTapTarget), side: BorderSide(width: style.borderWidth, color: style.borderColor),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(style.radiusMd)))),
      cardTheme: CardThemeData(color: style.surface1, elevation: 0, margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: style.cardRadius, side: BorderSide(width: style.borderWidth, color: style.borderColor))),
      inputDecorationTheme: InputDecorationThemeData(filled: true, fillColor: style.surface1, isDense: false,
          contentPadding: EdgeInsets.symmetric(horizontal: sp.lg, vertical: sp.md),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(style.radiusSm), borderSide: BorderSide(width: style.borderWidth, color: style.borderColor)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(style.radiusSm), borderSide: BorderSide(width: 2, color: scheme.primary))),
      chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(style.radiusSm)), side: BorderSide(color: style.borderColor)),
      listTileTheme: ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: sp.lg), minVerticalPadding: sp.sm, iconColor: scheme.onSurfaceVariant),
      dividerTheme: DividerThemeData(color: style.borderColor, thickness: style.borderWidth, space: style.borderWidth),
      navigationBarTheme: NavigationBarThemeData(backgroundColor: style.surface1, indicatorColor: scheme.secondaryContainer, height: 80,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: style.surfaceOverlay, showDragHandle: true, shape: RoundedRectangleBorder(borderRadius: style.sheetRadius)),
      dialogTheme: DialogThemeData(backgroundColor: style.surfaceOverlay, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(style.radiusXl))),
      snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(style.radiusMd))),
    );
  }
}
```

## `lib/core/theme/theme_context.dart`

```dart
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_tokens.dart';

extension ThemeContext on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  AppTokens get tokens => Theme.of(this).extension<AppTokens>()!;
  AppStyle get style => Theme.of(this).extension<AppStyle>()!;
}
```

## `lib/app/app.dart` — dynamic color, high contrast and `{{THEME_MODE}}`

```dart
import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_theme.dart';

class App extends StatelessWidget {
  const App({super.key, required this.router, required this.themeMode});
  final RouterConfig<Object> router;
  final ThemeMode themeMode; // from the theme-mode view model; persisted under StorageKeys.themeMode; default .system

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    return DynamicColorBuilder(
      builder: (light, dark) => MaterialApp.router(
        routerConfig: router,
        theme: AppTheme.build(brightness: .light, dynamicScheme: light, highContrast: highContrast),
        darkTheme: AppTheme.build(brightness: .dark, dynamicScheme: dark, highContrast: highContrast),
        themeMode: themeMode,
        themeAnimationDuration: Durations.medium2, // AppStyle.lerp + AppTokens.lerp make the switch tween, not snap
      ),
    );
  }
}
```

A widget then reads `context.tokens.space.lg`, `context.style.cardRadius`, `context.style.shadow1` and
`context.text.headlineMedium?.merge(AppTypography.tabular)` — no literal anywhere.

## Test that keeps the contract honest

```dart
// test/core/theme/app_theme_test.dart
void main() {
  for (final b in Brightness.values) {
    test('theme $b exposes both extensions and the pack radii', () {
      final theme = AppTheme.build(brightness: b);
      final style = theme.extension<AppStyle>()!;
      expect(theme.extension<AppTokens>(), isNotNull);
      expect(style.radiusSm <= style.radiusMd && style.radiusMd <= style.radiusLg && style.radiusLg <= style.radiusXl, isTrue);
      expect(style.blurSigma, inInclusiveRange(0, 20));
      expect(theme.textTheme.bodyLarge?.fontFamily, style.bodyFont);
    });
  }
}
```

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-language.md](standards/design-language.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

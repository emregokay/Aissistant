# Design Tokens — ThemeData as the Single Source of Truth

Every color, space, radius, shadow, blur, type role and motion character a widget needs is read from
`Theme.of(context)`: the M3 `ColorScheme`, the `TextTheme`, and two `ThemeExtension`s — `AppTokens`
(semantic, style-independent) and `AppStyle` (the style-pack slot set). Features own no design values.

## Where tokens live

| File | Holds | Consumed by |
|---|---|---|
| `lib/core/theme/app_theme.dart` | `AppTheme.build()`: `ColorScheme.fromSeed`, component themes, `extensions: [tokens, style]` | `lib/app/app.dart` only |
| `lib/core/theme/app_tokens.dart` | `AppTokens` + `AppSpacing` (semantic tokens, never styled by a pack) | everything via `context.tokens` |
| `lib/core/theme/app_style.dart` | `AppStyle` slot class — pack-independent | everything via `context.style` |
| `lib/core/theme/style_pack.dart` | `stylePack(ColorScheme)` — the concrete slot VALUES of `cupertino-native` | `AppTheme.build()` only |
| `lib/core/theme/app_typography.dart` | `AppTypography.build(style)` → `TextTheme` with the pack's faces | `AppTheme.build()` only |
| `lib/core/theme/theme_context.dart` | `context.colors` / `.text` / `.tokens` / `.style` extensions | widgets |

Widgets import `package:material_ui/material_ui.dart` (material_ui 1.5.0, 2026-09; `cupertino_ui` 1.1.1,
2026-09). `package:flutter/material.dart` still compiles on Flutter 3.47 but is scheduled for formal
deprecation in the Nov 2026 stable (unverified until shipped); migrate with
`dart fix --apply --code=migrate_design_widgets`. `useMaterial3` is never written (default `true`).

HARD RULE: no raw design value in `lib/features/` or `lib/core/widgets/`: `Color(0x…)`, `Colors.*` (except `Colors.transparent`), `EdgeInsets.*(<literal>)`, `BorderRadius.circular(<literal>)`, `Duration(…)`, `fontSize:`, `fontFamily:`, `BoxShadow(` appear ONLY under `lib/core/theme/`. CI gate: `grep -rnE "Color\(0x|Colors\.|EdgeInsets\.\w+\([0-9]|BorderRadius\.circular\([0-9]|Duration\(|fontSize:|fontFamily:|BoxShadow\(" lib/features lib/core/widgets | grep -v "Colors.transparent"` returns 0 lines.
HARD RULE: `ThemeData(` and `ColorScheme.fromSeed(` are constructed only in `lib/core/theme/app_theme.dart`; a feature never builds a local `Theme(data: …)` to change a value — it extends a component theme or asks for a token.

## Color — one seed, generated roles

```dart
// lib/core/theme/app_theme.dart — contract; full build in examples/theme-and-tokens.md
abstract final class AppTheme {
  static const seed = Color(0xFF6D28D9); // #2E7D7A written as 0xFFRRGGBB

  static ThemeData build({
    required Brightness brightness,
    ColorScheme? dynamicScheme,          // from DynamicColorBuilder; null on iOS and Android < 12
    bool highContrast = false,           // MediaQuery.highContrastOf(context)
  }) {
    final scheme = dynamicScheme ??
        ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
          contrastLevel: highContrast ? 0.5 : 0.0,
        );
    final style = stylePack(scheme);
    return ThemeData(colorScheme: scheme, extensions: [AppTokens.of(scheme), style], /* component themes */);
  }
}
```

| Decision | Rule |
|---|---|
| Seed | exactly ONE `fromSeed` per brightness; both read `AppTheme.seed`. Light and dark are generated separately, never inverted by hand. |
| Variant | `tonalSpot` default. `fidelity` / `content` only when the brand primary must be hue-exact; `vibrant` / `expressive` allowed for consumer packs; `monochrome` / `neutral` for editorial or minimal packs; `rainbow` / `fruitSalad` forbidden (the seed hue never appears). |
| Dynamic color | `DynamicColorBuilder` (dynamic_color 2.1.0, 2026-08) wraps `MaterialApp.router`; the `fromSeed` fallback is mandatory because the builder yields `null` on iOS and Android < 12. Enterprise packs may ignore dynamic color (`dynamicScheme: null`) — stated in `standards/design-language.md`. |
| Semantic colors | `success` / `warning` / `info` live in `AppTokens`, each `harmonizeWith(scheme.primary)`; `error` stays the M3 role. |
| Role usage | text on a surface uses its `on*` pair (`surface` → `onSurface`, `primaryContainer` → `onPrimaryContainer`). Mixed pairs lose the generated contrast guarantee and fail `textContrastGuideline`. |
| Overrides | any `scheme.copyWith(...)` in a pack re-runs the contrast test in light and dark ([accessibility.md](accessibility.md)). |

## `AppTokens` — semantic tokens a style pack never touches

```dart
// lib/core/theme/app_tokens.dart
class AppTokens extends ThemeExtension<AppTokens> {
  final AppSpacing space;      // xs 4 · sm 8 · md 12 · lg 16 · xl 24 · xxl 32 (dp)
  final Color success, onSuccess, successContainer, warning, onWarning, warningContainer, info, onInfo, infoContainer;
  final double iconSm, iconMd, iconLg;          // 16 · 24 · 32
  final double minTapTarget;                    // 48
  final double contentMaxWidth, dialogMaxWidth; // 840 · 560
  final AreaColors areas;  // life-area pastels (light/dark pair): of (strong) / tint (soft) by LifeArea
  final ChromeColors chrome; // backdrop blobs, card edge, dark hero card, tab bar (light/dark pair)
  // tab bar: tabBarHeight 64 · tabCenter 56 · tabCenterSlot 76 · tabBarShadow · tabCenterShadow · signalFill
  // geometry getters: stackEdge 7 · stackEdgeStep · areaDot 10 · heroAction 52 · navBar 44 · largeTitle 52 (scaled)
  // copyWith / lerp per ThemeExtension contract
}
```

Spacing is a 4-dp grid read as `context.tokens.space.md`; the rhythm rules (which step where) are owned by
[design-craft.md](design-craft.md). `contentMaxWidth` / `dialogMaxWidth` are consumed by
the window-size rules in [responsive-and-adaptive.md](responsive-and-adaptive.md).

## `AppStyle` — the style-pack slot contract (normative home)

A design style ([design-language.md](design-language.md)) is installed by filling
EXACTLY these fields inside `lib/core/theme/style_pack.dart`:

```dart
// lib/core/theme/app_style.dart — a design style fills ONLY these fields
class AppStyle extends ThemeExtension<AppStyle> {
  final Color surface1, surface2, surface3, surfaceOverlay; // base → raised → top; overlay fill for sheets/dialogs
  final double blurSigma;                                   // 0 in flat styles; ≤ 20 (glass packs only)
  final double borderWidth; final Color borderColor;        // hairline contract
  final double radiusSm, radiusMd, radiusLg, radiusXl;      // chips/inputs · buttons · cards · sheets
  final List<BoxShadow> shadow1, shadow2, shadow3;          // elevation tiers
  final String? textureAsset;                               // grain/noise asset or null
  final String displayFont, bodyFont, monoFont;             // bundled family names
  final double motionMultiplier;                            // 1.0 default; AppMotion multiplies Durations.* by it
  final Map<String, Object> extras;                         // rare style-specific extras, keys 'sp.*'
  // derived, never slots: BorderRadius get cardRadius (radiusLg) · sheetRadius (top radiusXl) · bool get isGlass (blurSigma > 0)
}
```

| Slot group | Consumed by | Rule |
|---|---|---|
| `surface1..3`, `surfaceOverlay` | `AppCard`, `AppSheet`, `AppDialog`, `AppScaffold` | elevation order 1 < 2 < 3; dark packs derive tiers from `surfaceContainerLow…Highest`, never pure `#000000` unless the pack is OLED by design |
| `blurSigma` | `AppSheet`, `AppDialog`, navigation shell when `> 0` (`AppCard`, inputs, buttons stay opaque — [component-system.md](component-system.md)) | `0` disables every `BackdropFilter`; per-screen caps and the high-contrast / reduced-motion / low-end fallback are the pack's rules |
| `borderWidth`, `borderColor` | catalog outlines, dividers | widgets never restyle borders ad hoc |
| `radiusSm/Md/Lg/Xl` | chips + inputs · buttons · cards · sheets | fixed per component type, read from `context.style`, never per screen |
| `shadow1..3` | `AppCard`, FAB, overlays | tier = surface tier; ≤ 1 blurred shadow per list item |
| `displayFont`, `bodyFont`, `monoFont` | `AppTypography.build` | the pack names its 3 pairings; one is chosen at setup and recorded in `style_pack.dart` |
| `motionMultiplier` | `AppMotion` | values and usage: [motion-and-haptics.md](motion-and-haptics.md) |
| `textureAsset`, `extras` | `AppScaffold` background, pack-specific details | `textureAsset` is ONLY a low-opacity grain / noise tile (2–4 %, [design-craft.md](design-craft.md)); large decorative backdrops live in `extras` (`sp.backdropAsset`, `sp.auroraAsset`). `extras` keys are namespaced `sp.*`; a widget reads an extra with a default, never requires it |

HARD RULE: a style pack edits ONLY `lib/core/theme/style_pack.dart` and the `scheme.copyWith` it may apply there. It never adds fields to `AppStyle`, never touches `AppTokens`, `TextTheme` roles or widget code.
HARD RULE: widgets never branch on a style name — no `if (styleName == 'glass')`, no `Glass*` / `Brutal*` widget forks. Swapping the pack restyles the app with zero widget diffs ([../examples/style-pack-swap.md](../examples/style-pack-swap.md)). A need the slots cannot express extends `AppStyle` for EVERY pack first.

## Access from widgets

```dart
// lib/core/theme/theme_context.dart
extension ThemeContext on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  AppTokens get tokens => Theme.of(this).extension<AppTokens>()!;
  AppStyle get style => Theme.of(this).extension<AppStyle>()!;
}
// Padding(padding: EdgeInsets.all(context.tokens.space.lg), child: Text(title, style: context.text.titleMedium))
```

`Theme.of(context).extension<…>()!` is written once, here; features use the four getters.

## Component themes before widget styling

Every repeated visual decision is a `ThemeData` component theme in `app_theme.dart` (`FilledButtonThemeData`,
`CardThemeData`, `InputDecorationThemeData`, `NavigationBarThemeData`, `SnackBarThemeData`, `BottomSheetThemeData`,
`DialogThemeData`, `ChipThemeData`, `ListTileThemeData`, `IconThemeData`), built from `scheme`, `tokens`, `style`.
The `App*` catalog ([component-system.md](component-system.md)) passes variants, not
`ButtonStyle`s; `style:` / `decoration:` arguments inside `lib/features/` fail review.

## Typography

- Text uses M3 `TextTheme` roles only: `displayLarge … labelSmall` (57 → 11 dp). Role selection per surface:
  [design-craft.md](design-craft.md).
- Faces come from `style.displayFont / bodyFont / monoFont` and are BUNDLED under `assets/fonts/` with their
  `pubspec.yaml` `fonts:` entries; google_fonts 9.0.0 (2026) is allowed only with
  `GoogleFonts.config.allowRuntimeFetching = false` and the licence registered in `LicenseRegistry`
  ([images-and-assets.md](images-and-assets.md)). The app makes zero font requests.
- `copyWith(fontWeight:, color:)` on a role is allowed; `copyWith(fontSize:)` is not — pick a different role.
- Text scaling (`TextScaler`, 2.0× support, clamps) is owned by [responsive-and-adaptive.md](responsive-and-adaptive.md).

HARD RULE: `fontSize:` and `TextStyle(` constructors appear only in `lib/core/theme/app_typography.dart`.

## Dark mode (both)

- `MaterialApp.router(theme: light, darkTheme: dark, themeMode: …)`; default `ThemeMode.system`, the user
  override is persisted as `StorageKeys.themeMode` and exposed by the app-level theme-mode view model ([../architecture/state-management.md](../architecture/state-management.md)).
- Dark elevation is tonal (`surface1..3` from `surfaceContainer*` tiers), shadows fade (`shadow1..3` alpha ≤ 0.4).
- `SystemUiOverlayStyle` follows `scheme.brightness`; one `AnnotatedRegion` in `AppScaffold`, never per screen.
- Every screen golden runs light + dark ([../development/testing.md](../development/testing.md)); a widget that
  reads `Theme.of(context).brightness` to pick a color is a defect — the pair already exists in `scheme`.

## Brand discipline

`scheme.primary` appears ONLY on: the one primary action per screen, the selected / active indicator
(navigation, tabs, chips), focus and progress, and at most one deliberate accent per screen. Success states use
`tokens.success`, never `primary`, even when the hues coincide. Full-bleed brand washes, brand-tinted body text
and brand gradients behind content are forbidden; decorative gradients are a pack decision inside `AppStyle`.

## Anti-patterns

- `Color(0x`, `Colors.white`, `Colors.grey`, `Colors.black` inside `lib/features/` or `lib/core/widgets/`.
- `EdgeInsets.all(13)`, `SizedBox(height: 10)`, `BorderRadius.circular(14)`, `Duration(milliseconds: 280)` — off-token literals.
- `fontSize: 15`, `TextStyle(` outside `app_typography.dart`; `GoogleFonts.inter()` with runtime fetching.
- `Theme.of(context).brightness == Brightness.dark ? a : b` — the scheme already holds the pair.
- `useMaterial3: false`; `import 'package:flutter/material.dart'` in new code.
- `Theme(data: Theme.of(context).copyWith(...))` wrapped around one widget to change a color.
- `if (style.extras['sp.name'] == 'glass')` or any `Glass*` / `Brutal*` widget class.
- A second `ThemeExtension` beside `AppTokens` / `AppStyle` created to hold per-feature colors.
- `DynamicSchemeVariant.rainbow` / `.fruitSalad` for a brand palette.

See also: [design-language.md](design-language.md) · [design-craft.md](design-craft.md) · [component-system.md](component-system.md) · [motion-and-haptics.md](motion-and-haptics.md) · [responsive-and-adaptive.md](responsive-and-adaptive.md) · [accessibility.md](accessibility.md) · [../examples/theme-and-tokens.md](../examples/theme-and-tokens.md) · [../examples/style-pack-swap.md](../examples/style-pack-swap.md)

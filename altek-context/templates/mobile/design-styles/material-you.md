# Style Pack: Material You

Instantiated as `standards/design-language.md`. Fills the `AppStyle` slot set owned by
[standards/design-tokens.md](standards/design-tokens.md) through `lib/core/theme/style_pack.dart`; widgets never branch on it.

## Identity

- Era: Material 3 "Material You" (2021+) as shipped by material_ui 1.5.0 (2026-09) — Google's tonal product language.
- Feel: friendly, tonal, weightless — color does the work shadows used to do; shapes are soft, CTAs are pills.
- Communicates: approachable consumer software that still behaves precisely on every Android and iOS device.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Consumer apps, Android-first or equal platform weight — the consumer DEFAULT | Brand demands luxury, editorial gravitas or iOS-native chrome |
| Onboarding-heavy funnels, settings-rich utilities | Operator fleets that must look identical on every device (use `enterprise-clean`) |
| The team wants framework defaults with zero custom chrome | Depth or glass metaphors are the product (use `liquid-glass`) |

## Palette strategy

Seed `{{BRAND_COLOR}}`, `DynamicSchemeVariant.tonalSpot`. Dynamic color is HONORED: `DynamicColorBuilder` (dynamic_color 2.1.0,
2026-08) supplies the wallpaper scheme on Android 12+, `fromSeed` is the mandatory fallback (iOS, Android < 12). Semantic
colors are `harmonizeWith(primary)`. No `scheme.copyWith`. Elevation is tonal: `surfaceContainerLow → Container → High`.

HARD RULE: elevation is expressed by surface TINT, never by shadow depth — `shadow1` is empty, `shadow2` ≤ 1 dp blur 3, `shadow3` (FAB, menus) ≤ 6 dp blur 12.
HARD RULE: token NAMES never change when the dynamic scheme replaces the seed — a widget that reads `AppTheme.seed` directly fails review.

## Token recipe

```dart
// lib/core/theme/style_pack.dart — Material You (seed {{BRAND_COLOR}}, mode {{THEME_MODE}})
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

List<BoxShadow> _sh(Color c, double blur, double y) => [BoxShadow(color: c, blurRadius: blur, offset: Offset(0, y))];

AppStyle stylePack(ColorScheme s) => switch (s.brightness) {
<!-- IF:theme.dark -->
      .dark => _dark(s),
<!-- /IF -->
      _ => _light(s) }; // light — and the only arm when the dark recipe is not generated

AppStyle _light(ColorScheme s) {
  final ink = s.shadow.withValues(alpha: 0.15);
  return AppStyle(
    surface1: s.surfaceContainerLow, surface2: s.surfaceContainer, surface3: s.surfaceContainerHigh,
    surfaceOverlay: s.surfaceContainerLow, // M3 bottom-sheet default tier
    blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant, // outlined tier only
    radiusSm: 8, radiusMd: 100, radiusLg: 12, radiusXl: 28, // chips/inputs · pill buttons · cards · sheets
    shadow1: const [], shadow2: _sh(ink, 3, 1), shadow3: _sh(ink, 12, 6),
    displayFont: 'RobotoFlex', bodyFont: 'RobotoFlex', monoFont: 'RobotoMono',
    motionMultiplier: 1.0,
    extras: const {'sp.stateLayerHover': 0.08, 'sp.stateLayerPress': 0.12},
  );
}
<!-- IF:theme.dark -->
AppStyle _dark(ColorScheme s) {
  final ink = s.shadow.withValues(alpha: 0.40);
  return AppStyle(
    surface1: s.surfaceContainerLow, surface2: s.surfaceContainer, surface3: s.surfaceContainerHigh,
    surfaceOverlay: s.surfaceContainerLow, // same roles — fromSeed(brightness: dark) supplies the dark tiers
    blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant,
    radiusSm: 8, radiusMd: 100, radiusLg: 12, radiusXl: 28,
    shadow1: const [], shadow2: _sh(ink, 3, 1), shadow3: _sh(ink, 12, 6),
    displayFont: 'RobotoFlex', bodyFont: 'RobotoFlex', monoFont: 'RobotoMono',
    motionMultiplier: 1.0,
    extras: const {'sp.stateLayerHover': 0.08, 'sp.stateLayerPress': 0.12},
  );
}
<!-- /IF -->

AppStyle quietStylePack(ColorScheme s) => stylePack(s).copyWith(
      surface1: s.surfaceContainerLowest, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer,
      radiusLg: 8, radiusXl: 16, shadow2: const [],
    );
```

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | RobotoFlex | RobotoFlex | RobotoMono | Google-native; `opsz` axis gives display weight for free |
| B | Manrope | Manrope | IBMPlexMono | neutral grotesk, slightly warmer |
| C | Outfit | Figtree | JetBrainsMono | geometric display, humanist body |

Roles only (`displayLarge … labelSmall`); faces bundled under `assets/fonts/` with licenses registered. Scale and rhythm: [standards/design-craft.md](standards/design-craft.md).

## Motion character

`motionMultiplier: 1.0` — M3 tokens unmodified through `AppMotion` ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)).
Enter uses `emphasizedDecelerate`, exit `emphasizedAccelerate`; container transform for list → detail. State layers (`sp.stateLayerHover` 8 %, `sp.stateLayerPress` 12 %) replace ripples as the primary press feedback.

## Component treatments

| Component | Treatment |
|---|---|
| Button | 4 tiers: filled (`primary` / `onPrimary`) · tonal (`secondaryContainer`) · outlined (`borderColor`) · text; all pill (`radiusMd` 100); min height 40 dp, tap target 48 |
| Card | tint elevation: `surface1` at rest, `surface3` when pressed/selected, `shadow2` only while dragged; `radiusLg` 12 |
| Input | ONE variant app-wide: filled on `surface2` with 2 dp `primary` bottom accent on focus, or outlined — never both |
| Sheet | `surfaceOverlay`, `radiusXl` 28 top corners, 32×4 dp drag handle, scrim `scrim` 0.32; `shadow3` on `AppDialog` only |
| Nav | `NavigationBar` on `surface2`; active = `secondaryContainer` indicator pill + `onSurface` label; ≤ 5 destinations, always labelled |

## Quiet variant

`quietStylePack`: forms ≥ 6 fields, lists/tables and settings drop the tonal play — everything sits on `surfaceContainerLowest`, cards clamp to `radiusLg` 8 with no shadow, inputs switch to the outlined tier. State layers
stay (feedback, not decoration). Dynamic color still applies — only tiers and shapes quiet down.

## A11y & performance warnings

- Tonal contrast is THE failure mode: `onSecondaryContainer` on `secondaryContainer` passes; `primary` on `primaryContainer` does NOT — use the generated `on*` pair only; dynamic schemes are re-tested with `textContrastGuideline` at `contrastLevel 0.0` and 0.5.
- Cap total state-layer overlay at 12 % so text never falls below 4.5:1 mid-press.
- Pill buttons: labels never wrap — `AppButton` truncates with ellipsis at text scale 2.0 before a second line appears.
- Palette generation runs once at startup inside `DynamicColorBuilder`; never per frame, never in `build`.

## Anti-patterns

- `BoxShadow` beyond `shadow3`, or any shadow on `AppCard` at rest — elevation is tint.
- Hardcoded Material hex tables (`Color(0xFF6750A4)`) instead of roles from the seed.
- Mixing filled and outlined `AppTextField` variants across screens.
- `Theme.of(context).brightness` branches to pick a tonal tier — the scheme already holds the pair.
- Ripple libraries or widgets mutating fill color for press state.

## Suitability

Consumer: **default, excellent**. Enterprise: fine with `quietStylePack` as the default surface mode and dynamic color
disabled for fleets. Pairs-with: `minimalism` (clamp to tiers 1–2), `bento-modernism` (tonal tiles on home).
Never-mix: `neubrutalism`, `cupertino-native`, `liquid-glass`, `claymorphism`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

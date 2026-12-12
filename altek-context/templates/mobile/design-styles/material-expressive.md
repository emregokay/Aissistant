# Style Pack: Material Expressive

Instantiated as `standards/design-language.md`. Fills the `AppStyle` slot set owned by
[standards/design-tokens.md](standards/design-tokens.md) through `lib/core/theme/style_pack.dart`; widgets never branch on it.

## Identity

- Era: Material 3 Expressive (announced 2025) — bolder shapes, vibrant palettes, springy motion, emphasized type.
- Feel: energetic and tactile — big rounded containers, pill groups, shapes that morph on press.
- Communicates: a confident consumer brand that enjoys being touched.

Availability (2026-10): M3 Expressive is NOT implemented in the Flutter framework nor in material_ui 1.5.0 (2026-09) — the Flutter team
paused Expressive work on 2025-05-14 and moved all future work to `material_ui` (2025-07-29). This pack EMULATES the look with tokens (vibrant
variant, large shape scale, `motionMultiplier`, a shape-morph extra); when `material_ui` ships Expressive components, replace the emulation in
component themes — widgets stay untouched. The community `material_3_expressive` package is (unverified) and not adopted.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Android-first consumer apps: media, fitness, social, youth brands | Enterprise, field or forms-dominant products |
| Brand adjectives playful / bold / warm | Calm, trustworthy, premium — use `material-you`, `minimalism`, `liquid-glass` |
| Product has ≤ 4 primary actions per screen to dramatize | Dense lists/tables where large shapes waste rows |

## Palette strategy

Seed `{{BRAND_COLOR}}`, `DynamicSchemeVariant.vibrant` (max primary chroma; `.expressive` when the brand hue may drift). Dynamic color HONORED via `DynamicColorBuilder` (dynamic_color 2.1.0, 2026-08) with `fromSeed` fallback. No `scheme.copyWith`;
drama comes from using `primaryContainer` / `tertiaryContainer` as CARD fills (`surface2`, `surface3`), not from new roles.

HARD RULE: body text sits on `surface1` or on an `*Container` role with its generated `on*Container` pair — never on `primary` fills except button labels.
HARD RULE: the shape scale is `radiusSm 16 · radiusMd 100 · radiusLg 28 · radiusXl 32`; a screen never introduces a fifth radius.

## Token recipe

```dart
// lib/core/theme/style_pack.dart — Material Expressive (emulated; seed {{BRAND_COLOR}}, mode {{THEME_MODE}})
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

List<BoxShadow> _sh(Color c, double blur, double y) => [BoxShadow(color: c, blurRadius: blur, offset: Offset(0, y))];
const _extras = {'sp.shapeMorphOnPress': true, 'sp.pressedRadius': 16.0, 'sp.stateLayerPress': 0.12};

AppStyle stylePack(ColorScheme s) => switch (s.brightness) {
<!-- IF:theme.dark -->
      .dark => _dark(s),
<!-- /IF -->
      _ => _light(s) }; // light — and the only arm when the dark recipe is not generated

AppStyle _light(ColorScheme s) {
  final ink = s.shadow.withValues(alpha: 0.12);
  return AppStyle(
    surface1: s.surfaceContainerLow, surface2: s.primaryContainer, surface3: s.tertiaryContainer, surfaceOverlay: s.surfaceContainerHigh,
    blurSigma: 0, borderWidth: 0, borderColor: Colors.transparent, // shapes, not lines
    radiusSm: 16, radiusMd: 100, radiusLg: 28, radiusXl: 32,
    shadow1: const [], shadow2: _sh(ink, 4, 2), shadow3: _sh(ink, 16, 8),
    displayFont: 'RobotoFlex', bodyFont: 'RobotoFlex', monoFont: 'RobotoMono',
    motionMultiplier: 1.1, extras: _extras,
  );
}
<!-- IF:theme.dark -->
AppStyle _dark(ColorScheme s) {
  final ink = s.shadow.withValues(alpha: 0.45);
  return AppStyle(
    surface1: s.surfaceContainerLow, surface2: s.primaryContainer, surface3: s.tertiaryContainer, surfaceOverlay: s.surfaceContainerHigh, // tonal — never pure #000000
    blurSigma: 0, borderWidth: 0, borderColor: Colors.transparent,
    radiusSm: 16, radiusMd: 100, radiusLg: 28, radiusXl: 32,
    shadow1: const [], shadow2: _sh(ink, 4, 2), shadow3: _sh(ink, 16, 8),
    displayFont: 'RobotoFlex', bodyFont: 'RobotoFlex', monoFont: 'RobotoMono',
    motionMultiplier: 1.1, extras: _extras,
  );
}
<!-- /IF -->

AppStyle quietStylePack(ColorScheme s) => stylePack(s).copyWith(
      surface2: s.surfaceContainer, surface3: s.surfaceContainerHigh, borderWidth: 1, borderColor: s.outlineVariant,
      radiusLg: 16, radiusXl: 28, motionMultiplier: 1.0, extras: const {'sp.shapeMorphOnPress': false},
    );
```

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | RobotoFlex | RobotoFlex | RobotoMono | emphasized display via `wght` 700–800 + `wdth` 110 axes |
| B | Outfit | Figtree | JetBrainsMono | geometric headlines, humanist body |
| C | PlusJakartaSans | PlusJakartaSans | IBMPlexMono | rounder, warmer brands |

Emphasis is weight/width on `displaySmall` / `headlineMedium` roles, never a larger `fontSize` ([standards/design-craft.md](standards/design-craft.md)); faces bundled under `assets/fonts/`.

## Motion character

`motionMultiplier: 1.1` through `AppMotion` ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)): enters and container transforms linger 10 %; exits stay at the token. Shape morph: `AppButton`/`AppCard` read `sp.shapeMorphOnPress` and tween `radiusMd → sp.pressedRadius`
over `Durations.short4` with `Easing.emphasizedDecelerate` — purely a radius animation, no scale transform, disabled when `disableAnimationsOf` is true.

## Component treatments

| Component | Treatment |
|---|---|
| Button | filled pill (`radiusMd` 100) morphing to 16 on press; tonal = `secondaryContainer`; grouped actions sit in one `AppSegmentedControl` with 8 dp gaps; height 48 dp |
| Card | `surface2` (`primaryContainer`) or `surface3` (`tertiaryContainer`) fills, `radiusLg` 28, no border, `shadow2` only when dragged; one accent card per screen |
| Input | filled on `surfaceContainerHighest`, `radiusSm` 16 all corners, 2 dp `primary` outline on focus; no underline variant |
| Sheet | `surfaceOverlay`, `radiusXl` 32 top corners, drag handle, scrim 0.32; FAB on `shadow3` is the only shadowed surface at rest |
| Nav | `NavigationBar` height 64, active = `primaryContainer` indicator pill with `onPrimaryContainer` icon, label always shown |

## Quiet variant

`quietStylePack`: forms ≥ 6 fields, lists/tables and settings return to tonal neutrals (`surfaceContainer*`), hairlines return (1 dp), `radiusLg` 16 / `radiusXl` 28, motion at 1.0, shape morph OFF. The vibrant palette stays; shapes and motion calm down so a 12-field form does not bounce.

## A11y & performance warnings

- Vibrant pairs: `onPrimaryContainer` on `primaryContainer` passes by generation; any text on `primary` other than button labels is re-tested with `textContrastGuideline` light + dark; `contrastLevel 0.5` when `highContrastOf` is true.
- Large shapes eat rows: at text scale 2.0 a 28 dp-radius card with two lines of `bodyLarge` must GROW, never clip — goldens at 2.0 are mandatory ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).
- Shape morph is one `AnimatedContainer`-class tween per pressed widget — never on list items while scrolling, never on more than one widget at a time.
- `motionMultiplier 1.1` must still keep container transforms ≤ 550 ms; `disableAnimationsOf` collapses everything to zero.
- `blurSigma 0`, ≤ 1 blurred shadow at rest per screen (the FAB) — frame budget stays `enterprise-clean`-cheap.

## Anti-patterns

- `Transform.scale` bounce on press, spring physics libraries, or `motionMultiplier > 1.2`.
- Text on `primary` fills outside `FilledButton` labels; brand gradients behind body text.
- A fifth radius value, or `radiusLg` below 16 outside the quiet variant.
- `material_3_expressive`-style community widgets imported into `lib/core/widgets/`.
- Shape morph firing inside `ListView` items or during scroll.

## Suitability

Consumer: **excellent** for Android-first media/fitness/social; good on iOS when the brand is loud by design. Enterprise: poor.
Pairs-with: `material-you` (quiet zones), `bento-modernism` (home grid). Never-mix: `enterprise-clean`, `cupertino-native`, `minimalism`, `editorial-big-type`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

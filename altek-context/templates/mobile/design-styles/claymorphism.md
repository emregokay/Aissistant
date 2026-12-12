# Style Pack: Claymorphism

Instantiated as `standards/design-language.md`. Fills the `AppStyle` slot set owned by
[standards/design-tokens.md](standards/design-tokens.md) through `lib/core/theme/style_pack.dart`; widgets never branch on it.

## Identity

- Era: 2021–2023 playful wave — edu apps, kids products, onboarding with 3D mascots, translated to the phone.
- Feel: soft inflated clay — pastel slabs with a highlight edge and a tinted drop shadow; everything looks squeezable.
- Communicates: friendliness and zero intimidation; "this will be easy".

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Kids, education, onboarding-heavy or mascot-led consumer apps | Enterprise, field, regulated or data-dense products (`enterprise-clean`) |
| Few, large, decisive controls per screen (≤ 6 interactive elements visible) | Lists and forms dominate — the shadow budget below forbids it |
| Illustration budget exists (clay frames 2D/3D art) | `{{THEME_MODE}}` = `dark`: clay degrades worst in dark (highlights vanish) |

HARD RULE: refuse this pack for the `enterprise` profile and for any product whose home screen is a list or a table.

## Palette strategy

Pastel over cream. Seed `{{BRAND_COLOR}}`, `DynamicSchemeVariant.tonalSpot`: pastels are the generated `*Container` roles (tone 90
light) used as hero-card fills with their `on*Container` text; cream = `surfaceContainerLowest`; the ONE saturated pop is `primary`
on the primary action. Shadows are tinted with `primary`, never gray. Dynamic color IGNORED (wallpaper hues would recolor every shadow). No `scheme.copyWith`.

HARD RULE: the pack never lightens a text color — body is `onSurface` / `on*Container` exactly as generated; pastel text on pastel fill is the #1 clay failure.

## Token recipe

```dart
// lib/core/theme/style_pack.dart — Claymorphism (seed {{BRAND_COLOR}}, mode {{THEME_MODE}})
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

BoxShadow _drop(Color c, double blur, double y) => BoxShadow(color: c, blurRadius: blur, offset: Offset(0, y));
BoxShadow _edge(Color c) => BoxShadow(color: c, blurRadius: 8, offset: const Offset(-4, -4)); // inflated highlight edge
const _extras = {'sp.pressScale': 0.96, 'sp.navInset': 16.0, 'sp.cardPadding': 24.0};

AppStyle stylePack(ColorScheme s) => switch (s.brightness) {
<!-- IF:theme.dark -->
      .dark => _dark(s),
<!-- /IF -->
      _ => _light(s) }; // light — and the only arm when the dark recipe is not generated

AppStyle _light(ColorScheme s) {
  final tint = s.primary.withValues(alpha: 0.22), hi = s.surfaceContainerLowest.withValues(alpha: 0.9);
  return AppStyle(
    surface1: s.surfaceContainerLowest, surface2: s.surfaceContainerLow, surface3: s.surfaceContainerHigh, // cream · slab · well
    surfaceOverlay: s.surfaceContainerLowest, blurSigma: 0, borderWidth: 0, borderColor: Colors.transparent, // no outlines
    radiusSm: 24, radiusMd: 28, radiusLg: 32, radiusXl: 40,
    shadow1: [_drop(tint, 16, 8)],                                                  // 1 blur — buttons, standalone cards
    shadow2: [_edge(hi), _drop(tint, 24, 12)], shadow3: [_edge(hi), _drop(tint, 40, 20)], // 2 blurs — the clay pair: hero cards · one overlay
    displayFont: 'Baloo2', bodyFont: 'Nunito', monoFont: 'JetBrainsMono', motionMultiplier: 1.1, extras: _extras,
  );
}
<!-- IF:theme.dark -->
AppStyle _dark(ColorScheme s) {
  final ink = s.shadow.withValues(alpha: 0.45), hi = s.onSurface.withValues(alpha: 0.06); // edge reads flat in dark
  return AppStyle(
    surface1: s.surfaceContainerLow, surface2: s.surfaceContainer, surface3: s.surfaceContainerHighest, // never #000000
    surfaceOverlay: s.surfaceContainer, blurSigma: 0, borderWidth: 0, borderColor: Colors.transparent,
    radiusSm: 24, radiusMd: 28, radiusLg: 32, radiusXl: 40,
    shadow1: [_drop(ink, 16, 8)], shadow2: [_edge(hi), _drop(ink, 24, 12)], shadow3: [_edge(hi), _drop(ink, 40, 20)],
    displayFont: 'Baloo2', bodyFont: 'Nunito', monoFont: 'JetBrainsMono', motionMultiplier: 1.1, extras: _extras,
  );
}
<!-- /IF -->

AppStyle quietStylePack(ColorScheme s) => stylePack(s).copyWith(
      radiusSm: 12, radiusMd: 16, radiusLg: 16, radiusXl: 28, shadow1: const [], shadow2: [_drop(s.primary.withValues(alpha: 0.16), 16, 8)],
      motionMultiplier: 1.0, extras: const {'sp.pressScale': 1.0, 'sp.navInset': 0.0, 'sp.cardPadding': 16.0},
    );
```

HARD RULE: shadow budget per screen at rest — ≤ 4 `shadow1` surfaces + ≤ 2 `shadow2` surfaces + 1 `shadow3` overlay (≤ 10 blurred `BoxShadow` entries — each is one Gaussian pass per frame under Impeller). Items inside `ListView.builder` / `SliverList` / `GridView` carry `const []` shadows — a list of clay cards is a frame-budget defect ([standards/performance-budgets.md](standards/performance-budgets.md)).

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Baloo2 | Nunito | JetBrainsMono | chunky rounded display matches the inflated radii |
| B | Quicksand | Nunito | JetBrainsMono | lighter, grown-up playful |
| C | Fredoka | AtkinsonHyperlegible | SourceCodePro | kids / early readers — maximum legibility body |

Display weight ≥ 600 always (`copyWith(fontWeight:)` on the role) — thin strokes read as cracked clay. Faces bundled under `assets/fonts/`; google_fonts 9.0.0 (2026) only with runtime fetching off ([standards/design-tokens.md](standards/design-tokens.md)).

## Motion character

`motionMultiplier: 1.1` through `AppMotion` ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)) — enters linger 10 %. Squash press is the signature: `AppButton` / tappable `AppCard` run `Transform.scale(sp.pressScale)` with `Easing.emphasizedDecelerate` and swap `shadow2 → shadow1` on press. No spring library, no bounce past 1.0; `disableAnimationsOf` collapses the squash to a 12 % `onSurface` overlay.

HARD RULE: `BoxShadow` lists are swapped, never tweened — a blur tween re-rasterises every frame; `AnimatedContainer` on a `decoration` carrying `shadow2` fails review.

## Component treatments

| Component | Treatment |
|---|---|
| Button | Fat pill: min height 56 dp, 28 dp horizontal padding, `radiusMd` 28, `primary` fill + `onPrimary` label, `shadow1`; squash press above; tonal = `secondaryContainer`, no shadow |
| Card | Puffed slab: `surface2` or a `*Container` pastel fill, `shadow2`, `radiusLg` 32, `sp.cardPadding` 24, illustration slot on top; ≤ 2 per screen (budget) |
| Input | Pressed-in well: `surface3` fill, no border, `radiusSm` 24, min height 56 dp; focus = 2 dp `primary` outline (never pastel); error = 2 dp `error` |
| Sheet | Clay sheet: `surfaceOverlay` + `shadow3`, `radiusXl` 40 top corners, 48 dp drag handle, scrim `scrim` at 0.32 |
| Nav | Floating pill `NavigationBar` inset `sp.navInset` 16 dp from the edges on `surface1` + `shadow2`, `radiusXl`; active = `primaryContainer` blob with `onPrimaryContainer` icon; bottom inset adds `MediaQuery.paddingOf(context).bottom` |

## Quiet variant

`quietStylePack`: forms, data lists, tables and settings drop the highlight edge (`shadow1` empty, `shadow2` one soft drop), radii 12 / 16 / 16 / 28, padding 16, nav docks flat, squash OFF. Rows separate by `surface1` / `surface2` alternation, never by borders.

HARD RULE: data-dense screens render this quiet variant through `AppScaffold(quiet: true)` (which screens: [standards/component-system.md](standards/component-system.md)); a pressed-in well or a blurred drop on a 40-row list is a defect.

## A11y & performance warnings

- Pastel contrast trap: `onPrimaryContainer` on `primaryContainer` passes by generation; any hand-mixed pair (e.g. `onSurfaceVariant` on `tertiaryContainer`) re-runs `textContrastGuideline` light + dark ([standards/accessibility.md](standards/accessibility.md)).
- Tap targets ≥ 56 dp for kids and early readers (above the 48 dp minimum); at text scale 2.0 a 56 dp pill grows to two lines and keeps its 28 dp radius — never clips, never shrinks the label ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).
- Multi-shadow cost on mobile: the shadow budget above is the gate; profile every screen on a mid-tier Android at 60 Hz and wrap each `shadow2` card in a `RepaintBoundary` so scrolling never re-blurs a static slab.
- Dark mode: the highlight edge drops to 6 % alpha and reads flat; when dark is the primary theme, choose another pack.

## Anti-patterns

- `shadow1..3` on `ListView` / `SliverList` / `GridView` items; a third blurred entry in any shadow list; `blurSigma > 0`.
- `borderWidth > 0` or hairlines "for definition" (clay is defined by shadow, never outline); `onSurface.withValues(alpha: < 1.0)` or any lightened text on pastel fills.
- `radiusLg < 24` outside the quiet variant; a drop shadow without the highlight edge on hero cards (reads as a flat sticker).
- Tweening `BoxShadow`, `Transform.scale` below 0.94, spring physics packages, `motionMultiplier > 1.2`.

## Suitability

Consumer: **good** for kids, education, onboarding and mascot-led apps; poor for commerce, finance and content. Enterprise: refuse. Pairs-with: flat 2D/3D illustration systems; `bento-modernism` layout bones on the home grid.
Never-mix: `enterprise-clean`, `editorial-big-type`, `neubrutalism`, `glassmorphism`, `liquid-glass`, `minimalism`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

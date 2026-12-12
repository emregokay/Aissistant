# Style Pack: Neubrutalism

Instantiated as `standards/design-language.md`. Fills the `AppStyle` slot set owned by
[standards/design-tokens.md](standards/design-tokens.md) through `lib/core/theme/style_pack.dart`; widgets never branch on it.

## Identity

- Era: 2021+ revival of 1960s brutalist print, translated to the phone — flat ink, hard offsets, color at full volume.
- Feel: loud and physical — every surface is a stamped card with a 2 dp ink border and a zero-blur offset shadow.
- Communicates: personality and indie confidence; "we have nothing to hide".

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Dev tools with attitude, youth and creator brands, bold campaign or event apps | Enterprise trust surfaces: fintech, health, gov, field tools (`enterprise-clean`) |
| Few, large, decisive controls per screen (≤ 6 interactive elements visible) | Forms ≥ 6 fields, tables or long settings lists dominate — borders eat density |
| The brand shouts by design and ships both platforms with one look | Any brand that whispers (`minimalism`, `cupertino-native`) |

HARD RULE: refuse this pack for the `enterprise` profile; internal team toys are the only exception, stated in the brief.

## Palette strategy

Flat saturated fills over paper neutrals; ink does ALL structural work. Seed `{{BRAND_COLOR}}`, `DynamicSchemeVariant.fidelity`
(accent 1 = `primary`, hue-exact); accents 2–3 = `secondary` / `tertiary` at full strength with their generated `on*` pairs; `*Container`
roles are never fills — a color is full-strength or absent. Ink = `onSurface` (near-black light, bone dark). Dynamic color IGNORED. No `scheme.copyWith`.

HARD RULE: every fill is flat — gradients, blurred or translucent shadows and `blurSigma > 0` do not exist in this pack.
HARD RULE: text on an accent fill uses the generated pair (`onPrimary` on `primary`); hand-picked white or ink labels on accents fail review unless `textContrastGuideline` passes light + dark.

## Token recipe

```dart
// lib/core/theme/style_pack.dart — Neubrutalism (seed {{BRAND_COLOR}}, mode {{THEME_MODE}})
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

// Hard offset, zero blur, full alpha — the signature. blurRadius is ALWAYS 0.
List<BoxShadow> _hard(Color ink, double o) => [BoxShadow(color: ink, blurRadius: 0, offset: Offset(o, o))];
const _extras = {'sp.pressOffset': 4.0, 'sp.focusRingOffset': 2.0, 'sp.pressedOverlayAlpha': 0.12};

AppStyle stylePack(ColorScheme s) => switch (s.brightness) {
<!-- IF:theme.dark -->
      .dark => _dark(s),
<!-- /IF -->
      _ => _light(s) }; // light — and the only arm when the dark recipe is not generated

AppStyle _light(ColorScheme s) => AppStyle(
      surface1: s.surfaceContainerLowest, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer, // paper
      surfaceOverlay: s.surfaceContainerLowest,
      blurSigma: 0, borderWidth: 2, borderColor: s.onSurface, // ink border on every interactive surface
      radiusSm: 0, radiusMd: 2, radiusLg: 4, radiusXl: 4, // 4 is the ceiling — no pills
      shadow1: _hard(s.onSurface, 2), shadow2: _hard(s.onSurface, 4), shadow3: _hard(s.onSurface, 6), // rest · card · overlay
      displayFont: 'ArchivoBlack', bodyFont: 'Inter', monoFont: 'IBMPlexMono',
      motionMultiplier: 0.6, extras: _extras,
    );
<!-- IF:theme.dark -->
AppStyle _dark(ColorScheme s) => AppStyle(
      surface1: s.surfaceContainerLow, surface2: s.surfaceContainer, surface3: s.surfaceContainerHigh, // never #000000
      surfaceOverlay: s.surfaceContainerLow,
      blurSigma: 0, borderWidth: 2, borderColor: s.onSurface, // ink inverts to bone — borders + shadows stay hard
      radiusSm: 0, radiusMd: 2, radiusLg: 4, radiusXl: 4,
      shadow1: _hard(s.onSurface, 2), shadow2: _hard(s.onSurface, 4), shadow3: _hard(s.onSurface, 6),
      displayFont: 'ArchivoBlack', bodyFont: 'Inter', monoFont: 'IBMPlexMono',
      motionMultiplier: 0.6, extras: _extras,
    );
<!-- /IF -->

AppStyle quietStylePack(ColorScheme s) => stylePack(s).copyWith(
      borderWidth: 1, shadow1: const [], shadow2: _hard(s.onSurface, 2), extras: const {'sp.pressOffset': 0.0, 'sp.pressedOverlayAlpha': 0.12},
    );
```

`sp.pressOffset` is read by `AppButton` and tappable `AppCard`: pressed = `Transform.translate(Offset(4, 4))` + shadow swapped to `const []` — the push into the page. `AppCard` reserves the shadow offset as outer margin so a parent `ClipRect` never cuts it; every extra has a default.

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | ArchivoBlack | Inter | IBMPlexMono | maximum chunk, clean reading |
| B | SpaceGrotesk | SpaceGrotesk | JetBrainsMono | one family (700 display / 400 body), techier |
| C | LexendMega | PublicSans | IBMPlexMono | widest, poster-like headers — `headlineMedium` ceiling on compact |

Display face serves `headlineSmall` and above plus the nav wordmark; body never uses it. Faces bundled under `assets/fonts/`; google_fonts 9.0.0 (2026) only with runtime fetching off ([standards/design-tokens.md](standards/design-tokens.md)).

## Motion character

`motionMultiplier: 0.6` — the floor of the allowed range; everything lands fast and hard through `AppMotion`
([standards/motion-and-haptics.md](standards/motion-and-haptics.md)). `Easing.linear` is ALLOWED for the press translate (the one
pack-level exception: a stamp, not a spring). No springs, bounce, stagger or scroll reveals. When `disableAnimationsOf` is true the press swaps to a 12 % `onSurface` overlay (`sp.pressedOverlayAlpha`).

## Component treatments

| Component | Treatment |
|---|---|
| Button | `primary` fill + `onPrimary` label, 2 dp ink border, `shadow2`, `radiusSm` 0; press physics above; min height 48 dp, grows to 2 lines at scale 2.0 |
| Card | `surface1` fill, 2 dp border, `shadow2`, `radiusLg` 4; tappable cards take the press physics; 16 dp padding; one accent-filled card per screen max |
| Input | `surfaceOverlay` fill, 2 dp ink border, `radiusSm` 0; focus = border AND label turn `primary` plus a 2 dp outer ring at `sp.focusRingOffset`; error swaps border to `error` at the same 2 dp |
| Sheet | `surfaceOverlay`, 2 dp top border, `radiusXl` 4, solid scrim `scrim` at 0.5 — no blur; enters as a 0.6× fade + slide |
| Nav | Flat `surface1` bar with 2 dp top border; active = `primary` block behind icon + label (`onPrimary`), 2 dp bordered, rectangular indicator shape; no pill tween |

## Quiet variant

`quietStylePack`: forms, data lists, tables and settings use 1 dp ink hairlines, `shadow1` empty, `shadow2` at a 2 dp offset for the table frame only, press translate OFF. Accents retreat to the primary action and status; typography and radii stay; rows never carry the 2 dp border.

HARD RULE: data-dense screens render this quiet variant through `AppScaffold(quiet: true)` (which screens: [standards/component-system.md](standards/component-system.md)); 2 dp borders on 40 rows are a density defect.

## A11y & performance warnings

- Contrast is strong by construction (ink on paper) but every accent pair is audited: `onPrimary`/`onSecondary`/`onTertiary`
  pass by generation with `fidelity`; the 2 dp ink border on an accent fill must reach 3:1 against the fill (non-text contrast) — re-run in dark where ink is bone.
- Borders at text scale 2.0 on 360 dp phones: a bordered 48 dp button whose label doubles wraps to 2 lines and GROWS — borders never
  clip; nesting depth ≤ 2 bordered containers (card → input) because each level costs 4 dp of ink plus 4 dp of shadow slack per side; goldens at 2.0 are mandatory ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).
- Focus must differ from decoration: a black border alone NEVER signals focus — focus = `primary` border + outer ring ([standards/accessibility.md](standards/accessibility.md)).
- Cheapest pack after `enterprise-clean`: `blurRadius 0` shadows are solid fills, no `saveLayer`; the 4 dp press translate is real movement — keep it off drag handles, swipe-to-dismiss rows and `ReorderableListView` items.

## Anti-patterns

- `BoxShadow(blurRadius: > 0)`, alpha < 1.0 on `shadow1..3`, or `blurSigma > 0` anywhere.
- `radius* > 4`, pill buttons, `*Container` roles as fills, gradients, accent-on-accent stacking.
- Borders thinner than 2 dp on interactive elements outside the quiet variant; a third bordered nesting level.
- `Easing.emphasized*` or `motionMultiplier > 0.6` on the press; staggered reveals; rotated "sticker" chips on data surfaces.

## Suitability

Consumer: **good** for dev tools, youth and creator brands, campaign apps; poor for commerce checkout and fintech.
Enterprise: refuse. Pairs-with: none — diluted neubrutalism reads as costume; run it alone.
Never-mix: `glassmorphism`, `liquid-glass`, `claymorphism`, `enterprise-clean`, `minimalism`, `cupertino-native`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

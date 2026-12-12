# Style Pack: Editorial Big Type

Instantiated as `standards/design-language.md`. Fills the `AppStyle` slot set owned by
[standards/design-tokens.md](standards/design-tokens.md) through `lib/core/theme/style_pack.dart`; widgets never branch on it.

## Identity

- Era: print magazine tradition revived by 2020s editorial apps (culture, news, long-form docs, reading apps).
- Feel: ink on paper — flat, ruled, literary; typography IS the design and nothing else decorates.
- Communicates: authority and taste; the reader trusts the words before reading them.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Content, news, docs, newsletters, reading or writing apps — words are the product | Forms, tables, dashboards or filters dominate (`enterprise-clean`) |
| Brand wants gravitas without an illustration budget | Audience expects app-like playfulness (`material-expressive`, `claymorphism`) |
| Screens hold one headline and one column of body per view | Operator or field use (gloves, sunlight, hours-long sessions) |

HARD RULE: refuse this pack for the `enterprise` profile unless the product is a reading or publishing surface; data-dense apps pick `enterprise-clean`.

## Palette strategy

Paper + ink + ONE accent. Seed `{{BRAND_COLOR}}`, `DynamicSchemeVariant.fidelity` (accent hue-exact, neutral ramp takes
only a faint brand cast). Dynamic color IGNORED (`dynamicScheme: null`) — wallpaper hues would add a second accent. No
`scheme.copyWith`. Paper = `surfaceContainerLowest → Low → Container`; ink = `onSurface`; `primary` appears only on links,
the one filled action, the active rule and a drop cap. Dark = inverted paper from the dark scheme, never pure `#000000`.

HARD RULE: `primary` is never a fill larger than one `AppButton` — no tinted cards, headers, banners or washes. A second accent hue does not exist in this pack.

## Token recipe

```dart
// lib/core/theme/style_pack.dart — Editorial Big Type (seed {{BRAND_COLOR}}, mode {{THEME_MODE}})
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

const _extras = {'sp.measureDp': 600.0, 'sp.bodyLineHeight': 1.6, 'sp.displayLineHeight': 1.05, 'sp.ruleFullBleed': true};

AppStyle stylePack(ColorScheme s) => switch (s.brightness) {
<!-- IF:theme.dark -->
      .dark => _dark(s),
<!-- /IF -->
      _ => _light(s) }; // light — and the only arm when the dark recipe is not generated

AppStyle _light(ColorScheme s) => AppStyle(
      surface1: s.surfaceContainerLowest, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer, // paper tiers
      surfaceOverlay: s.surfaceContainerLowest,
      blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant, // the rule — primary separator of the system
      radiusSm: 0, radiusMd: 2, radiusLg: 4, radiusXl: 4, // 4 is the ceiling: the print edge is the identity
      shadow1: const [], shadow2: const [], shadow3: const [], // flat print — overlays separate by rule + scrim
      displayFont: 'Fraunces', bodyFont: 'Inter', monoFont: 'IBMPlexMono',
      motionMultiplier: 0.9, extras: _extras,
    );
<!-- IF:theme.dark -->
AppStyle _dark(ColorScheme s) => AppStyle(
      surface1: s.surfaceContainerLow, surface2: s.surfaceContainer, surface3: s.surfaceContainerHigh, // inverted paper
      surfaceOverlay: s.surfaceContainerHigh,
      blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant.withValues(alpha: 0.7),
      radiusSm: 0, radiusMd: 2, radiusLg: 4, radiusXl: 4,
      shadow1: const [], shadow2: const [], shadow3: const [],
      displayFont: 'Fraunces', bodyFont: 'Inter', monoFont: 'IBMPlexMono',
      motionMultiplier: 0.9, extras: _extras,
    );
<!-- /IF -->

AppStyle quietStylePack(ColorScheme s) => stylePack(s).copyWith(
      extras: const {'sp.measureDp': 840.0, 'sp.bodyLineHeight': 1.4, 'sp.ruleFullBleed': false},
    );
```

`sp.measureDp` caps the reading column (`AppScaffold` centers body at ≤ 600 dp ≈ 65 characters of `bodyLarge`); `sp.*LineHeight` are `height` values `AppTypography.build` applies to body and display roles — sizes stay the M3 role values; every extra has a default.

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Fraunces | Inter | IBMPlexMono | warm literary serif optics + neutral grotesque |
| B | PlayfairDisplay | Inter | IBMPlexMono | high-contrast didone drama; display ≥ `headlineSmall` only |
| C | SourceSerif4 | SourceSans3 | SourceCodePro | contemporary sharp; compact x-height for long body |

Display face serves `displayLarge … headlineSmall` only — a display serif below 24 dp turns to noise. Faces are bundled
under `assets/fonts/`, google_fonts 9.0.0 (2026) only with runtime fetching off ([standards/design-tokens.md](standards/design-tokens.md)).

HARD RULE: `displayLarge` (57 dp) and `displayMedium` (45 dp) render only at window width ≥ 600 dp; compact phones (< 600 dp) cap the hero at `displaySmall` (36 dp) and article titles at `headlineLarge` (32 dp). The role is chosen by width class, never by a text-scale clamp ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).

## Motion character

`motionMultiplier: 0.9` through `AppMotion` ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)). Fades and ≤ 16 dp translates only; no bounce, overshoot or parallax; index stagger 30 ms per item on first mount (≤ 8 items); `Hero` only for the article image.

## Component treatments

| Component | Treatment |
|---|---|
| Button | Rectangular (`radiusSm` 0): filled `AppButton` = `primary` fill + `onPrimary` label (the one accent use); secondary = 1 dp `onSurface` outline; never a shadow; min height 48 dp |
| Card | Ruled block: 1 dp top rule (`borderColor`) + 24 dp padding on `surface1`; siblings separated by rules and 24 dp, never boxed; `shadow*` empty by design |
| Input | Underline field: `UnderlineInputBorder` 1 dp `borderColor`, focus = 2 dp `primary`; label above the field in `labelSmall` + `monoFont` caps; never a filled box |
| Sheet | Paper sheet: `surfaceOverlay` + 1 dp top rule, `radiusXl` 4, scrim `scrim` at 0.4; drag handle only, no title fill; enters as fade + 0.98 scale |
| Nav | Masthead: app-bar title in `displayFont` (`headlineSmall`), full-bleed 1 dp rule beneath; `NavigationBar` flat on `surface1`, no indicator pill — active = `onSurface` + 2 dp `primary` top rule, inactive `onSurfaceVariant` |

## Quiet variant

`quietStylePack`: the measure widens to the 840 dp content cap, body `height` drops to 1.4, rules return between every row (horizontal only — no verticals, no zebra), display type never enters a table, numeric columns use `monoFont`.

HARD RULE: data-dense screens render this quiet variant through `AppScaffold(quiet: true)` (which screens: [standards/component-system.md](standards/component-system.md)); an article measure on a 40-row list is a defect.

## A11y & performance warnings

- Display type scales fast: `displaySmall` 36 dp becomes 72 dp at `TextScaler` 2.0 — three words per line on a 360 dp phone.
  Titles live in flexible slots that wrap to 3+ lines, never in fixed-height app bars or `SliverAppBar.expandedHeight`;
  goldens at 1.0 and 2.0 are mandatory ([standards/accessibility.md](standards/accessibility.md)).
- `primary` as link ink must pass 4.5:1 on `surface1` in BOTH schemes — `fidelity` keeps the hue, not the tone; re-run
  `textContrastGuideline` light + dark after choosing `{{BRAND_COLOR}}`.
- Rules are never the only affordance: links stay underlined, pressed states change fill (`onSurface` 8 % overlay).
- Zero blur, shadow or texture — no `saveLayer` pressure; the cost is glyph count: a 2 000-word article is a `SliverList` of paragraph widgets, never one `Text` ([standards/performance-budgets.md](standards/performance-budgets.md)).

## Anti-patterns

- `shadow1..3` non-empty, `blurSigma > 0`, or `radiusLg/Xl > 4` "to soften it".
- `primary` as a card, header or banner fill; a second accent hue; `tertiary` used anywhere.
- `displayLarge` / `displayMedium` on a compact window, or `MediaQuery.withClampedTextScaling(maxScaleFactor: < 2.0)` to protect a headline; display face on body text; `TextAlign.center` on body copy.
- Springs, overshoot curves or parallax heroes; measure wider than `sp.measureDp` on reading screens.

## Suitability

Consumer: **excellent** for content, news, docs and reading apps; weak for utilities with many controls. Enterprise:
poor — reading/publishing surfaces only. Pairs-with: `minimalism` (app zones), duotone or B/W photography.
Never-mix: `claymorphism`, `neubrutalism`, `glassmorphism`, `liquid-glass`, `material-expressive`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

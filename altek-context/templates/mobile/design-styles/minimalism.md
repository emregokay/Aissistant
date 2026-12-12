# Style Pack: Minimalism

## Identity

Era: timeless — Swiss typography through modern product apps. Feel: whitespace does the layout, type does
the hierarchy, almost nothing else exists on the screen. Communicates: confidence, focus, "we removed
everything that was not the product". Cheapest pack to render alongside `enterprise-clean`.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Reading, writing, focus or single-task flows dominate (notes, finance, health, productivity) | The brand needs ornament, warmth or playfulness (`claymorphism`, `material-expressive`) |
| The product ships on both platforms and must feel native on neither | Most screens are dense data tables — prefer `enterprise-clean` |
| A small team must keep the UI consistent without a designer on every screen | Marketing-led consumer apps that live on imagery and gradients |

## Palette strategy

Near-monochrome: `ColorScheme.fromSeed({{BRAND_COLOR}}, dynamicSchemeVariant: DynamicSchemeVariant.neutral)`
(`monochrome` when the brand colour is black); `AppTheme.build(dynamicScheme: null)` — wallpaper colours would
break the identity. Surface tiers are one M3 tonal step apart so space, not fill, separates blocks. Brand colour
appears only through `scheme.primary` ([standards/design-tokens.md](standards/design-tokens.md)).

HARD RULE: ≤ 2 `scheme.primary` uses per screen (the one filled `AppButton` + the active navigation indicator). A third accent use is a hierarchy defect fixed with type or space, never with colour.

## Token recipe

`{{THEME_MODE}}` — light and dark both derive from the scheme; no hand-inverted values.

```dart
// lib/core/theme/style_pack.dart — Minimalism
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

AppStyle stylePack(ColorScheme s) {
  final dark = s.brightness == .dark;
  // ONE elevation level — overlays separate via scrim, not depth
  final shadow = [BoxShadow(color: s.shadow.withValues(alpha: dark ? 0.45 : 0.06), blurRadius: 8, offset: const Offset(0, 2))];
  return AppStyle(
    surface1: s.surface, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer, // steps nearly invisible
    surfaceOverlay: dark ? s.surfaceContainerHigh : s.surfaceContainerLowest,
    blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant.withValues(alpha: dark ? 0.6 : 0.5), // functional borders only
    radiusSm: 4, radiusMd: 6, radiusLg: 8, radiusXl: 12,
    shadow1: shadow, shadow2: shadow, shadow3: shadow,
    textureAsset: null,
    displayFont: 'Newsreader', bodyFont: 'Inter', monoFont: 'JetBrainsMono',
    motionMultiplier: 0.9,
    extras: const {'sp.blockGap': 24.0, 'sp.sectionGap': 32.0, 'sp.pressedOverlayAlpha': 0.08},
  );
}
```

`sp.blockGap` / `sp.sectionGap` are read by `AppScaffold` and `AppCard` with the 4-dp defaults from
`AppTokens.space` ([standards/design-tokens.md](standards/design-tokens.md)); the dark shadow alpha stays ≤ 0.45
because shadows read poorly on dark — the tonal step carries the elevation.

HARD RULE: `AppCard` renders borderless and shadowless outside the quiet variant — sibling blocks are separated by `sp.blockGap` (24 dp) and a heading, sections by `sp.sectionGap` (32 dp).

## Typography direction (pick ONE at setup, record in `style_pack.dart`)

Type carries the hierarchy: screens use `headlineMedium`/`titleLarge` where other packs use `titleMedium`; weight
range stays narrow (400 / 500 / 600) — size and space differentiate, not boldness. Fonts are bundled assets
(google_fonts 9.0.0 (2026) only with runtime fetching off — [standards/design-tokens.md](standards/design-tokens.md)).

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Newsreader | Inter | JetBrainsMono | editorial serif headings, neutral body |
| B | Fraunces | SourceSans3 | SourceCodePro | warmer, literary |
| C | InstrumentSerif | Geist | GeistMono | sharper, gallery tone |

## Motion character

`motionMultiplier: 0.9` — everything slightly faster than the M3 tokens ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)).
Motion is nearly invisible: fades and ≤ 16 dp translates; no bounce or overshoot curves; stagger only on first
mount of a list (≤ 6 items, 30 ms apart); `Hero` only for the list → detail image.

## Component treatments

| Component | Treatment |
|---|---|
| Button | filled `AppButton` = `scheme.primary` (accent use #1), `radiusMd`; secondary = outlined `AppButton` hairline; `NoSplash.splashFactory` + `onSurface` 8 % pressed overlay (`sp.pressedOverlayAlpha`) so the press state stays visible |
| Card | Borderless, shadowless, same fill as the page (`surface1`) — bounded by `sp.blockGap` and a `titleMedium` heading; `tone: raised` = `surface2` only in the quiet variant |
| Input | Full hairline border (functional), `radiusSm`; focus = 2 dp `primary` outline; label above the field, never floating |
| Sheet | `surfaceOverlay` + the single shadow + scrim `scrim` at 45 %, `radiusXl`; drag handle only — no title bar fill |
| Nav | `NavigationBar` text + icon only: active = `onSurface` + `Symbols` fill 1 and the `primary` indicator (accent use #2); inactive = `onSurfaceVariant`; `NavigationRail` ≥ 600 dp follows the same rule |

## Quiet variant

Data-dense surfaces (forms ≥ 6 fields, tables, settings lists) get structure back: hairline row separators
and field rules return (`borderColor`), `sp.blockGap` / `sp.sectionGap` compress 24 / 32 → 12 / 16 dp, cards
take `surface2`, and the type roles drop one step to the [standards/design-craft.md](standards/design-craft.md)
default. The accent budget still applies. Whitespace-only separation on a 40-row list is unreadable — the
quiet variant is mandatory there, not optional.

## A11y & performance warnings

- Contrast is easy (near-white vs near-black); the risk is **affordance**. Every screen has exactly one obvious
  primary action and interactive elements are identifiable by more than position: links in body text stay
  underlined, icon-only controls keep a visible pressed state and a `tooltip` ([standards/accessibility.md](standards/accessibility.md)).
- `surface1..3` are one tonal step apart: the `textContrastGuideline` gate must pass against `surface3`, the
  lightest (light) / brightest (dark) step; disabled text on `surface3` is the usual failure.
- Large type scales fast: at `TextScaler` 2.0 a `headlineMedium` title wraps to 3 lines — titles live in
  flexible slots, never fixed-height app bars ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).
- Zero blur, zero texture, one shadow — no `saveLayer` pressure; the budget concern is list `const`-ness, not paint.

HARD RULE: primary actions keep a solid `primary` fill — a text-only or outlined primary action fails review ("ghost-everything drift").

## Anti-patterns

- A third `scheme.primary` / `context.colors.primary` use on one screen.
- `AppCard(tone: raised)` or `shadow2` / `shadow3` outside the quiet variant "for definition".
- `TextAlign.center` on body copy; `letterSpacing` on lowercase body text.
- Compensating missing hierarchy with `FontWeight.w700`+ instead of a larger role or more space.
- `AppTheme.build(dynamicScheme: …)` non-null — wallpaper hues on a neutral palette.
- `DynamicSchemeVariant.vibrant` / `.expressive` with this pack.

## Suitability

Consumer: **excellent** for focus, reading, finance, health and productivity apps; weak for imagery-led or
campaign-driven products. Enterprise: good when forms and lists adopt the quiet variant; if every screen is a
table, pick `enterprise-clean`. Pairs-with: `editorial-big-type` (content zones), `glassmorphism` (shell
overlays only, per catalog mixing rule). Never-mix: `neubrutalism`, `claymorphism`, `material-expressive`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

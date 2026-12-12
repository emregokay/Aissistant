# Style Pack: Bento Modernism

Instantiated as `standards/design-language.md` for `{{DESIGN_STYLE}}`. Fills ONLY the `AppStyle` slot set owned by [standards/design-tokens.md](standards/design-tokens.md)
through `lib/core/theme/style_pack.dart`; widgets never branch on the style name ([examples/style-pack-swap.md](examples/style-pack-swap.md)).

## Identity

- Era: 2023+ product modernism — capability grids, finance and health dashboards, "at a glance" home tabs.
- Feel: everything in its box — modular tiles on a calm canvas, scannable with the thumb, quietly confident.
- Communicates: "this app does many things, and each one is finished."

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Home / overview tabs mixing KPIs, mini-charts and shortcuts | Single-task flows (checkout, wizard, chat) — a grid adds noise |
| Enterprise dashboards on phones AND tablets (grid re-flows by window class) | Long-form reading or media feeds (use editorial or minimalism) |
| Heterogeneous content blocks with equal importance | Screens dominated by one list or one form (quiet variant at most) |

## Palette strategy

Neutral canvas, tiles one tonal step lighter (light) or lighter-stepped (dark) so the grid reads as a relief map. Seed `{{BRAND_COLOR}}` with
`DynamicSchemeVariant.tonalSpot`; dynamic color is allowed (consumer) or ignored (enterprise, `dynamicScheme: null`). `scheme.primary` appears inside
tiles only — metric deltas, one sparkline series, ONE featured tile per screen — never as a tile background on two tiles at once. Canvas is flat;
no imagery, no gradient behind the grid (`textureAsset: null`).

## Token recipe

```dart
// lib/core/theme/style_pack.dart — bento-modernism (light + dark from one ColorScheme)
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

AppStyle stylePack(ColorScheme s) {
  final dark = s.brightness == .dark;
  final shadow = s.shadow.withValues(alpha: dark ? 0.35 : 0.06);
  return AppStyle(
    surface1: dark ? s.surface : s.surfaceContainerLow,              // canvas
    surface2: dark ? s.surfaceContainerLow : s.surfaceContainerLowest, // THE tile
    surface3: dark ? s.surfaceContainer : s.surfaceContainerLow,     // tile inset / nested visual
    surfaceOverlay: dark ? s.surfaceContainerHigh : s.surfaceContainerLowest,
    blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant.withValues(alpha: dark ? 0.6 : 1.0),
    radiusSm: 10, radiusMd: 14, radiusLg: 20, radiusXl: 24,           // tiles live in the 20–24 band
    shadow1: [BoxShadow(color: shadow, blurRadius: 2, offset: const Offset(0, 1))],   // tile at rest
    shadow2: [BoxShadow(color: shadow, blurRadius: 8, offset: const Offset(0, 4))],   // featured tile only
    shadow3: [BoxShadow(color: shadow, blurRadius: 24, offset: const Offset(0, 12))], // sheets / dialogs
    textureAsset: null,
    displayFont: 'InterTight', bodyFont: 'Inter', monoFont: 'JetBrainsMono',
    motionMultiplier: 1.0,
    extras: const {'sp.tileGapDp': 10.0, 'sp.staggerStepMs': 30, 'sp.featuredScale': 1.02},
  );
}
```

Grid contract (feature-local layout built from `AppCard(tone: raised)`, never a new catalog widget): spans `1x1 | 2x1 | 2x2` only; ≥ 60 % of
tiles are `1x1`; max one `2x2` per screen; gap is `extras['sp.tileGapDp']` everywhere (band 8–12 dp). Columns by window class
([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)): compact 2 (`2x2` does not exist), medium 3, expanded 4. Width < 360 dp or
`MediaQuery.textScalerOf(context).scale(1) >= 1.3` collapses to ONE column and every span becomes full width. Tile height is content-driven
(`Row` + `IntrinsicHeight` per grid row, or `SliverGrid` with `mainAxisExtent` computed from the text scaler) — never `childAspectRatio`.

HARD RULE: a tile is self-contained — one title plus exactly one visual or metric. Two ideas = two tiles.
HARD RULE: no `childAspectRatio:` and no fixed `height:` on a tile; tiles grow with text and the grid re-flows to one column as stated above (golden at text scale 2.0 proves it).

## Typography direction (pick ONE at setup, bundle the files)

| Pairing | Display | Body | Mono | Character |
|---|---|---|---|---|
| Tech-clean (default) | Inter Tight | Inter | JetBrains Mono | neutral product voice |
| Grotesk | Space Grotesk | Inter | IBM Plex Mono | slightly warmer, techier numerals |
| Geometric | Outfit | DM Sans | DM Mono | rounder, consumer-leaning |

Tile titles are `titleSmall`; the KPI numeral is `headlineMedium` with `FontFeature.tabularFigures()` set once in
`app_typography.dart`; a tile never holds more than two type roles.

## Motion character

`motionMultiplier: 1.0`. Stagger-on-first-mount is the signature: tiles fade + rise 8 dp with `extras['sp.staggerStepMs']` (30 ms) per tile,
total ≤ 400 ms, first mount only — never re-run on refetch, pull-to-refresh or tab return (`StatefulShellRoute` keeps tabs mounted). Tap feedback is
the Material ripple; the featured tile scales to `extras['sp.featuredScale']` on press. Tile → detail uses `Hero` on the tile frame. No idle or
looping motion. Durations and reduced-motion behaviour: [standards/motion-and-haptics.md](standards/motion-and-haptics.md).

## Component treatments

| Component | Treatment |
|---|---|
| Button | filled `AppButton` = `primary` fill, `radiusMd`; tonal variant = `surface3` + hairline; one filled button per screen, usually inside the featured tile |
| Card | THE tile: `surface2`, `radiusLg`, hairline border, `shadow1`; featured tile = `shadow2` + `extras['sp.featuredScale']`; tappable tile = whole-tile hit area + trailing chevron |
| Input | Inset on `surface1`, `radiusSm`, hairline; focus = 2 dp `primary` border; inputs never sit inside a `1x1` tile |
| Sheet | `showAppSheet` renders ONE large tile: `surfaceOverlay`, `radiusXl` top corners, `shadow3`, `blurSigma 0` |
| Nav | Shell is NOT a tile: `NavigationBar` flat on `surface1` with a 1 dp top hairline; the grid starts inside the body with the `lg` gutter |

## Quiet variant (data surfaces)

Lists, forms ≥ 6 fields, settings: single column, no spans, no featured tile, no stagger; `shadow1` suppressed so tiles
separate by the hairline only; a data table or long list is ONE full-width `AppCard` — rows are never sliced into
per-row tiles ([standards/screen-anatomy-and-patterns.md](standards/screen-anatomy-and-patterns.md)).

## A11y & performance warnings

- Reading order = child order: the grid is built from plain `Column` / `Row` / `SliverGrid` children in reading order; `Stack` + `Positioned` tiles and `Semantics(sortKey:)` repairs are forbidden ([standards/accessibility.md](standards/accessibility.md)).
- ≤ 6 mini-visualizations per screen on compact, ≤ 10 on expanded; each chart inside the tile sits in its own `RepaintBoundary`; below-the-fold tiles live in a lazy sliver, never a pre-built `Column`.
- Every tile shows `Skeletonizer` over its REAL layout while loading — a blank tile frame is forbidden ([standards/loading-empty-error-states.md](standards/loading-empty-error-states.md)).
- Shadows: one blurred shadow per tile (`shadow1`); `shadow2` on the featured tile only ([standards/performance-budgets.md](standards/performance-budgets.md)).
<!-- IF:theme.dark -->
- Dark canvas relies on tonal tiers; the hairline at alpha 0.6 carries tile separation, not the shadow.
<!-- /IF -->

## Anti-patterns

- `childAspectRatio:` on the tile grid, `SizedBox(height: 120)` tiles, or `GridView.count` over `SliverGrid` for > 8 tiles.
- Mixed gaps, spans beyond `1x1/2x1/2x2`, or a `2x2` tile at compact width.
- Tile radius outside 20–24 dp (10 reads generic, 32 reads claymorphism).
- A tile with two headings or two visuals; `primary` backgrounds on more than one tile.
- Stagger re-running on refetch; stagger that ignores `MediaQuery.disableAnimationsOf`.
- Rows of a list rendered as individual tiles.

## Suitability

- Consumer: strong for home/overview tabs and finance, health, smart-home dashboards.
- Enterprise: strong for KPI and operations dashboards on phones and tablets; quiet variant for lists, forms, settings.
- Pairs with: minimalism (calms tile chrome), dark-aurora (dark canvas under tiles).
- Never mix: neubrutalism, claymorphism, editorial-big-type.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

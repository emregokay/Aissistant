# Style Pack: Dark Aurora

Instantiated as `standards/design-language.md`. Fills the `AppStyle` slot set owned by
[standards/design-tokens.md](standards/design-tokens.md) through `lib/core/theme/style_pack.dart`; widgets never branch on it.

## Identity

- Era: 2024+ dark-first developer and finance software (Linear / Vercel lineage) brought to the phone.
- Feel: OLED-dark calm with slow color weather — brand-hued light glowing behind sharp, hairline-bordered structure.
- Communicates: technical confidence and focus; "built by people who ship at night".

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| `{{THEME_MODE}}` is `dark` or `both` with dark as the primary theme (catalog S5) | `{{THEME_MODE}}` is `light` — this pack's identity IS the dark theme |
| Developer tools, trading / crypto / monitoring, analytics companions, technical consumer brands | Long-form reading in daylight; print-adjacent or warm brands |
| Enterprise dashboards as a bounded dark zone over `enterprise-clean` | Forms ≥ 6 fields or tables dominate (catalog S3 rule) |

HARD RULE: refuse this pack when `{{THEME_MODE}}` is `light`; the light scheme below is a quiet fallback ramp, never the product.

## Palette strategy

Seed `{{BRAND_COLOR}}`, `DynamicSchemeVariant.vibrant` (the glow needs chroma), `contrastLevel` per [standards/design-tokens.md](standards/design-tokens.md).
Dynamic color IGNORED (`dynamicScheme: null`): the aurora mesh is pre-rendered in brand hues and wallpaper hues cannot re-render it. No `scheme.copyWith`.
Dark tiers rise by getting LIGHTER: `surfaceContainerLowest` (near-black, OLED by design) → `Low` → `Container`; shadows are invisible on near-black, so elevation is lightness + 1 dp hairline; `primary` glow marks the top tier only.

HARD RULE: the aurora renders behind the shell only (scaffold background, app bar zone, navigation) — never behind or inside cards, forms, lists, charts or code.
HARD RULE: elevation = surface lightness step + 1 dp hairline; `shadow1` and `shadow2` are empty in dark — never shadow stacking.

## Token recipe

```dart
// lib/core/theme/style_pack.dart — Dark Aurora (dark-first; seed {{BRAND_COLOR}}, mode {{THEME_MODE}})
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

List<BoxShadow> _sh(Color c, double blur, double y) => [BoxShadow(color: c, blurRadius: blur, offset: Offset(0, y))];

AppStyle stylePack(ColorScheme s) => switch (s.brightness) { .dark => _dark(s), .light => _light(s) };

AppStyle _dark(ColorScheme s, {bool quiet = false}) { // quiet: data surfaces kill the atmosphere, keep the base
  final ring = BoxShadow(color: s.outline.withValues(alpha: 0.5), spreadRadius: 1); // overlay separation ring
  return AppStyle(
    surface1: s.surfaceContainerLowest, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer, // raised = lighter
    surfaceOverlay: s.surfaceContainerHigh, // opaque — no blur in this pack, so no translucency under text
    blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant.withValues(alpha: 0.6),
    radiusSm: 8, radiusMd: 12, radiusLg: 16, radiusXl: 24, // 24 is the ceiling
    shadow1: const [], shadow2: const [], // elevation is lightness, not shadow
    shadow3: [ring, if (!quiet) ..._sh(s.primary.withValues(alpha: 0.30), 32, 0)], // ring + glow (top tier only)
    textureAsset: quiet ? null : 'assets/textures/grain_128.webp', // 128×128 tiled grain, 3 % — kills gradient banding
    displayFont: 'SpaceGrotesk', bodyFont: 'Inter', monoFont: 'IBMPlexMono',
    motionMultiplier: 1.0,
    extras: quiet ? const {} : const {
      'sp.auroraAsset': 'assets/textures/aurora_mesh.webp', // ONE pre-rendered 3-blob mesh, top 40 % of the screen, fades to transparent
      'sp.auroraAlpha': 0.40, 'sp.glowAlpha': 0.30, // AppScaffold paints the aurora; interactive AppCard / AppButton read the glow
    },
  );
}

AppStyle _light(ColorScheme s) { // inverted QUIET fallback: no aurora, no glow, no grain — soft shadows return
  final ink = s.shadow.withValues(alpha: 0.08);
  return AppStyle(
    surface1: s.surfaceContainerLowest, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer, surfaceOverlay: s.surfaceContainerLowest,
    blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant, radiusSm: 8, radiusMd: 12, radiusLg: 16, radiusXl: 24,
    shadow1: _sh(ink, 2, 1), shadow2: _sh(ink, 8, 2), shadow3: _sh(ink, 24, 6),
    displayFont: 'SpaceGrotesk', bodyFont: 'Inter', monoFont: 'IBMPlexMono', motionMultiplier: 1.0,
  );
}

AppStyle quietStylePack(ColorScheme s) => switch (s.brightness) { .light => _light(s), .dark => _dark(s, quiet: true) };
```

HARD RULE: the aurora is a cached WebP `Image.asset` (≤ 200 KB, decoded once at display size) under ONE `RepaintBoundary` at the scaffold root — never a live `BackdropFilter`, never a `ShaderMask`, never per-frame gradient painting.

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | SpaceGrotesk | Inter | IBMPlexMono | the canonical dev-tool voice; tabular figures for numbers |
| B | Geist | Geist | GeistMono | quieter, denser |
| C | InstrumentSans | InstrumentSans | JetBrainsMono | warmer, marketing-leaning |

Body text is `onSurface` (tone 90) — never `Colors.white`, which halates on near-black; secondary text is `onSurfaceVariant`. Faces bundled under `assets/fonts/` (google_fonts 9.0.0 (2026) only with runtime fetching off); roles per [standards/design-craft.md](standards/design-craft.md).

## Motion character

`motionMultiplier: 1.0` — M3 tokens unmodified through `AppMotion` ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)).
The aurora does NOT drift on mobile — ambient motion costs a raster per frame on a full-screen layer; it is weather in a photograph, not a video. Content motion is informational only (sheet enter/exit, list insert/remove, progress).

## Component treatments

| Component | Treatment |
|---|---|
| Button | filled `AppButton` solid `primary` / `onPrimary`, `radiusMd` 12; pressed adds the `sp.glowAlpha` halo for ≤ 200 ms; tonal = `surface2` + hairline |
| Card | `surface2`, 1 dp hairline, `radiusLg` 16, no shadow; interactive cards brighten the hairline to `primary` at `sp.glowAlpha` on press — glow is invitation, never state |
| Input | `surface2` on `surface1`, `radiusSm` 8; focus = 2 dp `primary` outline + hairline brightens; glow is NOT a focus signal |
| Sheet | Opaque `surfaceOverlay`, `shadow3` (ring + glow), `radiusXl` 24 top corners, drag handle, scrim `scrim` at 0.6 |
| Nav | `NavigationBar` transparent over `surface1` with the aurora visible behind it; active = `primary` icon + label + 2 dp top edge bar; inactive `onSurfaceVariant` |

## Quiet variant

`quietStylePack`: forms ≥ 6 fields, lists, tables, code panes and settings drop the atmosphere — no `sp.auroraAsset`, no `sp.glowAlpha`,
no grain; plain `surface1..3` lightness steps with hairlines and the overlay ring. Type, radius and spacing stay identical so the shell and its data never read as two products. Light mode is already the quiet ramp.

## A11y & performance warnings

- Contrast ≥ 4.5:1 is verified against `surface3` (the lightest raised step is the worst case) AND against the header zone with the aurora painted at 0.40 — `textContrastGuideline` runs in the dark golden with `sp.auroraAsset` visible ([standards/accessibility.md](standards/accessibility.md)); light brands (yellow, mint) fail there — lower `sp.auroraAlpha` to 0.25 before touching text color.
- Near-black `surfaceContainerLowest`: long `bodyLarge` paragraphs use `onSurface`, never `Colors.white`; `onSurfaceVariant` for secondary text limits halation.
- Exactly ONE aurora `Image.asset` and ONE grain tile (`ImageRepeat.repeat`, 3 % opacity) per screen, both `ExcludeSemantics`, both under the root `RepaintBoundary` ([standards/images-and-assets.md](standards/images-and-assets.md)); the full-screen layer is the pack's Medium perf cost — prove ≤ 16 ms @60 Hz / ≤ 8 ms @120 Hz on the reference mid-tier Android device ([standards/performance-budgets.md](standards/performance-budgets.md)).
- `blurSigma 0` by design — no blur fallback needed; `highContrastOf` only raises `contrastLevel` and sets `borderColor` to full alpha. Hairlines render 1 physical px on 2×/3× screens; text scale 2.0 wraps 56 dp rows to two lines instead of truncating ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).

HARD RULE: glow never conveys meaning alone — every glowing state pairs with a text, icon, or border-color change; `sp.glowAlpha` is never applied to error, success or focus states.

## Anti-patterns

- Aurora or grain behind `AppCard`, forms, lists, charts or code panes.
- Glow as a focus ring or status channel; `sp.glowAlpha` on `error` / `tokens.success` surfaces.
- `shadow1` / `shadow2` non-empty in dark; shadow stacking for elevation; `Colors.white` body text.
- Animating the mesh (`AnimatedPositioned` drift, `ShaderMask`, live `RadialGradient` repaints); a second aurora layer; `sp.auroraAlpha > 0.40`.
- `blurSigma > 0` or `BackdropFilter` anywhere (that is `glassmorphism`); `DynamicColorBuilder` wiring left active against a baked brand mesh.

## Suitability

Consumer: **good** for developer, finance, crypto and monitoring apps with a dark-primary brand; weak for daylight reading.
Enterprise: **poor** as the primary pack — dashboards only, as a bounded dark zone over `enterprise-clean` (catalog mixing rule).
Pairs-with: `enterprise-clean` (quiet data zones), `glassmorphism` / `liquid-glass` (glass planes over the aurora backdrop). Never-mix: `neubrutalism`, `claymorphism`, `material-expressive`, `cupertino-native`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

# Style Pack: Liquid Glass

Instantiated as `standards/design-language.md`. Fills the `AppStyle` slot set owned by
[standards/design-tokens.md](standards/design-tokens.md) through `lib/core/theme/style_pack.dart`; widgets never branch on it.
**High a11y / performance risk** — the "A11y & performance warnings" section is carried verbatim into the generated doc.

## Identity

- Era: Apple 2025 — the iOS 26 "Liquid Glass" material: lens-like planes, specular edges, concentric squircles.
- Feel: optical and fluid; glass picks up the hue beneath it and reflects light along its rim.
- Communicates: premium consumer polish — hardware-grade craft, expensive by default.

Availability (2026-10): iOS 26 Liquid Glass is NOT available in-framework — not in Flutter 3.47 (2026-08), not in
cupertino_ui 1.1.1 (2026-09); the Flutter team paused Apple '26 Cupertino work on 2025-06-10 and moved it to the standalone
`cupertino_ui` package on 2025-07-29. This pack EMULATES the material with tokens (`blurSigma`, tinted `surfaceOverlay`, a
specular extra, squircle radii). Native glass exists only by wrapping native UIKit views in platform views (community
`cupertino_native_*` packages (unverified)) — not adopted; never promise pixel parity.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Premium consumer product with equal or iOS-first platform weight (media, devices, fintech) | Enterprise profile — the catalog marks this pack Refuse; density and lenses never mix |
| The brand ships rich imagery / gradient backdrops for the glass to tint from | Flat white or gray backdrops (nothing to tint → a dead effect) |
| Recent hardware; GPU headroom proven in profile mode | Low-end or kiosk fleets, battery-critical field apps |

## Palette strategy

Seed `{{BRAND_COLOR}}`, `DynamicSchemeVariant.fidelity` (the tint must stay hue-exact), `contrastLevel` per [standards/design-tokens.md](standards/design-tokens.md).
Dynamic color IGNORED (`dynamicScheme: null`) — the backdrop mesh is pre-rendered in brand hues. No `scheme.copyWith`. The liquid delta over
plain glass is **adaptive tint**: the glass fill is `scheme.surface` blended with `primaryContainer` at `sp.tintAlpha` 0.30 — a design-time hue, never runtime sampling.

HARD RULE: tint lives in the FILL only; text, icons and `borderColor` never derive from the backdrop hue.
HARD RULE: glass exists only where the catalog consumes `surfaceOverlay` with `blurSigma > 0` — `AppSheet`, `AppDialog`, the floating navigation dock; `AppCard` bodies, `AppTextField`, `AppButton` and list rows render on the opaque solid tier `surface1..3`.

## Token recipe

```dart
// lib/core/theme/style_pack.dart — Liquid Glass (emulated; seed {{BRAND_COLOR}}, mode {{THEME_MODE}}; light + dark derive from the scheme)
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

List<BoxShadow> _sh(Color c, double blur, double y) => [BoxShadow(color: c, blurRadius: blur, offset: Offset(0, y))];

AppStyle stylePack(ColorScheme s) {
  final dark = s.brightness == .dark;
  final ink = s.shadow.withValues(alpha: dark ? 0.50 : 0.10);
  final tinted = Color.alphaBlend(s.primaryContainer.withValues(alpha: 0.30), s.surface); // adaptive tint, design-time
  return AppStyle(
    surface1: s.surfaceContainerLow, surface2: s.surfaceContainer, surface3: s.surfaceContainerHigh, // SOLID tier
    surfaceOverlay: tinted.withValues(alpha: dark ? 0.72 : 0.62), // thickest glass in the catalog — text-safe floors
    blurSigma: 20, borderWidth: 1, borderColor: Colors.white.withValues(alpha: dark ? 0.18 : 0.35), // rim edge
    radiusSm: 16, radiusMd: 20, radiusLg: 28, radiusXl: 36, // squircle language — concentric, large
    shadow1: _sh(ink, 8, 2), shadow2: _sh(ink, 24, 8), shadow3: _sh(ink, 64, 24),
    displayFont: 'Inter', bodyFont: 'Inter', monoFont: 'GeistMono',
    motionMultiplier: 1.2,
    extras: {
      'sp.backdropAsset': 'assets/textures/liquid_backdrop.webp', // ONE pre-rendered mesh under the shell — never a live blur
      'sp.specularAlpha': dark ? 0.28 : 0.75, // 1 dp top-left highlight strip painted by AppSheet / the nav dock
      'sp.tintAlpha': 0.30, 'sp.squircle': true, // catalog shapes glass planes with RoundedSuperellipseBorder (unverified on all targets)
    },
  );
}

AppStyle quietStylePack(ColorScheme s) { // near-solid: no blur, no specular, no tint, radii one step down
  final base = stylePack(s);
  return base.copyWith(blurSigma: 0, surfaceOverlay: s.surfaceContainerHigh, borderColor: s.outlineVariant,
      radiusLg: 20, radiusXl: 28, shadow2: base.shadow1, shadow3: base.shadow1, extras: const {});
}
```

HARD RULE: `blurSigma` is 20 — the catalog ceiling; the pack never raises it, and the quiet variant sets it to 0. No refraction or displacement: a `FragmentShader` backdrop filter (`ImageFilter.shader`, Impeller-only (unverified)) is forbidden — the lens is specular + tint.

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Inter | Inter | GeistMono | system-grade; closest open metrics to SF Pro |
| B | InstrumentSans | Inter | JetBrainsMono | slightly warmer, keeps optical neutrality |
| C | Onest | Geist | GeistMono | rounder, matches the squircle radii |

Faces bundled under `assets/fonts/` (google_fonts 9.0.0 (2026) only with runtime fetching off); SF Pro is never bundled (Apple licence). Roles per [standards/design-craft.md](standards/design-craft.md).

## Motion character

`motionMultiplier: 1.2` — the slowest pack; planes glide ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)). Curves stay the M3 `Easing.*` set (no spring libraries); the specular strip may sweep once on sheet enter (translate only, 200 ms × 1.2).

HARD RULE: `blurSigma`, `surfaceOverlay` alpha and shadows are never animated — only transform and opacity move.

## Component treatments

| Component | Treatment |
|---|---|
| Button | filled `AppButton` solid `primary` / `onPrimary`, `radiusMd` 20 pill, fully opaque — never glass; pressed = `onSurface` 12 % state layer, not a glow |
| Card | Body cards opaque `surface1`, hairline, `shadow1`, `radiusLg` 28; ONE lens hero card per screen may be a glass plane (counts toward the budget) |
| Input | Opaque `surface1` field inside glass sheets, `radiusSm` 16; focus = 2 dp `primary` outline OUTSIDE the rim |
| Sheet | Thickest plane: `surfaceOverlay` + `blurSigma` inside `ClipRRect(radiusXl 36)`, `shadow3`, specular strip, scrim `scrim` 0.30; body content on `surface1` |
| Nav | Floating dock: detached glass pill (`radiusXl`), 16 dp from the screen edges + bottom inset, active item = solid `primaryContainer` chip; `NavigationRail` ≥ 600 dp is opaque |

## Quiet variant

`quietStylePack`: forms ≥ 6 fields, lists, tables and settings render near-solid — `blurSigma 0`, opaque `surfaceContainerHigh`
overlay, no tint, no specular, radii 20 / 28, `shadow1` only. Rows are never individually glassed; one quiet panel holds the whole list.

## A11y & performance warnings

HARD RULE: ≤ 3 `BackdropFilter` per screen, each inside a `ClipRRect`, all sharing one `BackdropGroup` (`BackdropFilter.grouped`), sigma ≤ 20, a solid scrim under every text block, and glass auto-disabled (rendered as the opaque quiet surface) when `MediaQuery.highContrastOf(context)` or `MediaQuery.disableAnimationsOf(context)` is true or `DeviceClass.of(context) == .low` (decided once at bootstrap; owner: [standards/performance-budgets.md](standards/performance-budgets.md)).

- Budget of 3 = floating dock + one sheet/dialog + one lens card; the dock is permanent, so screens have 2 planes to spend.
- Tinted fill shifts the contrast base: `textContrastGuideline` runs light + dark against `onSurface` over the TINTED fill over the lightest (dark) / darkest (light) backdrop stop ([standards/accessibility.md](standards/accessibility.md)); a light brand (yellow, mint) fails here — drop `sp.tintAlpha` to 0.15 before touching text color.
- Sigma 20 is the most expensive blur in the catalog: every ungrouped `BackdropFilter` is a `saveLayer` + full-screen readback; prove build + raster ≤ 16 ms @60 Hz / ≤ 8 ms @120 Hz on the reference mid-tier Android device before merge ([standards/performance-budgets.md](standards/performance-budgets.md)).
- The specular strip is a 1 dp gradient paint, not a shadow — zero extra blur passes; the backdrop is ONE `Image.asset` decoded at display size under a `RepaintBoundary` ([standards/images-and-assets.md](standards/images-and-assets.md)).
- Text scale 2.0 and `onSurfaceVariant` secondary text are tested ON glass planes, never assumed; iOS users compare against the real material ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).

## Anti-patterns

- Tinting text, icons or borders with the backdrop hue; `sp.tintAlpha` above 0.30.
- A `FragmentShader` / displacement backdrop filter; `blurSigma > 20`; a `BackdropFilter` without `ClipRRect` or outside the `BackdropGroup`.
- Glass `AppCard` lists, glass inputs, glass buttons; glass stacked on glass; a second floating dock.
- Claiming or advertising iOS 26 Liquid Glass parity; adopting `cupertino_native_*` platform views "for the real thing".
- Using this pack on data-dense enterprise screens because "it looks premium".

## Suitability

Consumer: **good** for premium iOS-adjacent media, device and fintech apps. Enterprise: **refuse**. Pairs-with: `dark-aurora`
(the depth field beneath the glass), `minimalism` (content zones), `cupertino-native` (ONE shell zone, risk stated). Never-mix: `material-you`, `material-expressive`, `neubrutalism`, `claymorphism`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

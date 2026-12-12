# Style Pack: Glassmorphism

Instantiated as `standards/design-language.md`. Fills the `AppStyle` slot set owned by
[standards/design-tokens.md](standards/design-tokens.md) through `lib/core/theme/style_pack.dart`; widgets never branch on it.
**High a11y / performance risk** — the "A11y & performance warnings" section is carried verbatim into the generated doc.

## Identity

- Era: 2020s Apple-lineage translucency (Big Sur → visionOS) translated to the phone through `BackdropFilter`.
- Feel: layered, luminous, weightless — frosted NEUTRAL planes floating over a brand-hued depth field.
- Communicates: polish and modernity; "a designer touched every pixel here".

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Consumer fintech, media or device-companion apps whose SHELL may be expressive while content stays sober | Enterprise profile — the catalog marks this pack Refuse (a glass sheet over another pack is the only use) |
| The brand ships gradient / imagery backdrops for the glass to sit over | Forms ≥ 6 fields, lists or tables dominate (catalog S3 rule) |
| The fleet is recent hardware and the team profiles frames before merge | Low-end Android fleets, kiosk hardware, or user wallpapers as the backdrop |

## Palette strategy

Seed `{{BRAND_COLOR}}`, `DynamicSchemeVariant.tonalSpot`, `contrastLevel` per [standards/design-tokens.md](standards/design-tokens.md).
Dynamic color is IGNORED (`dynamicScheme: null`): the backdrop is a pre-rendered mesh in brand hues (`sp.backdropAsset`)
that wallpaper hues cannot re-render. No `scheme.copyWith`. Two tiers: the SOLID tier (`surface1..3` =
`surfaceContainerLow → Container → High`) carries every piece of body content; the GLASS tier is `surfaceOverlay` alone.

HARD RULE: the glass fill is neutral — `scheme.surface` at alpha 0.55 (light) / 0.65 (dark) — never hue-tinted, never a `primary*` role.
HARD RULE: glass exists only where the catalog consumes `surfaceOverlay` with `blurSigma > 0` — `AppSheet`, `AppDialog`, the navigation shell; `AppCard` bodies, `AppTextField`, `AppButton` and list rows render on the opaque solid tier.

## Token recipe

```dart
// lib/core/theme/style_pack.dart — Glassmorphism (seed {{BRAND_COLOR}}, mode {{THEME_MODE}}; light + dark derive from the scheme)
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

List<BoxShadow> _sh(Color c, double blur, double y) => [BoxShadow(color: c, blurRadius: blur, offset: Offset(0, y))];

AppStyle stylePack(ColorScheme s) {
  final dark = s.brightness == .dark;
  final ink = s.shadow.withValues(alpha: dark ? 0.45 : 0.10);
  return AppStyle(
    surface1: s.surfaceContainerLow, surface2: s.surfaceContainer, surface3: s.surfaceContainerHigh, // SOLID tier
    surfaceOverlay: s.surface.withValues(alpha: dark ? 0.65 : 0.55), // GLASS tier — text-safe floors of the alpha band
    blurSigma: 16, borderWidth: 1, borderColor: Colors.white.withValues(alpha: dark ? 0.14 : 0.35), // the 1 dp light edge
    radiusSm: 10, radiusMd: 14, radiusLg: 20, radiusXl: 28,
    shadow1: _sh(ink, 12, 4), shadow2: _sh(ink, 24, 8), shadow3: _sh(ink, 48, 16), // large and diffuse
    displayFont: 'Sora', bodyFont: 'Inter', monoFont: 'JetBrainsMono',
    motionMultiplier: 1.15,
    extras: {
      'sp.backdropAsset': 'assets/textures/glass_backdrop.webp', // ONE pre-rendered 3-stop mesh painted by AppScaffold under the shell
      'sp.glassHighlightAlpha': dark ? 0.08 : 0.45, // inner top highlight on glass planes
    },
  );
}

AppStyle quietStylePack(ColorScheme s) { // the solid tier everywhere: zero blur, opaque overlay, no backdrop, no highlight
  final base = stylePack(s);
  return base.copyWith(blurSigma: 0, surfaceOverlay: s.surfaceContainerHigh, borderColor: s.outlineVariant,
      shadow2: base.shadow1, shadow3: base.shadow1, extras: const {});
}
```

HARD RULE: `blurSigma` stays within 8–20 (default `ImageFilter.blur(sigmaX: 16, sigmaY: 16)`); 0 is the fallback value, never a creative value above 20.
HARD RULE: `surfaceOverlay` alpha stays in 0.40–0.60 (light) / 0.50–0.70 (dark); a glass plane carrying text sits at ≥ 0.55 / ≥ 0.65 — the recipe defaults ARE the floors.

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Sora | Inter | JetBrainsMono | geometric, friendly consumer tone |
| B | Fraunces | Inter | JetBrainsMono | warm editorial display against cool glass |
| C | SpaceGrotesk | Geist | GeistMono | tech-product tone |

Faces bundled under `assets/fonts/` (google_fonts 9.0.0 (2026) only with runtime fetching off); text on glass is `onSurface` at full alpha ([standards/design-craft.md](standards/design-craft.md)).

## Motion character

`motionMultiplier: 1.15` — planes feel airy, not snappy ([standards/motion-and-haptics.md](standards/motion-and-haptics.md)); sheets and dialogs enter as whole planes (`FadeTransition` + ≤ 24 dp slide) with the blur already at full sigma.

HARD RULE: `blurSigma` is never animated or lerped at runtime — no blur-in, no blur transitions; a `BackdropFilter` is either present at its sigma or absent.

## Component treatments

| Component | Treatment |
|---|---|
| Button | filled `AppButton` solid `primary` / `onPrimary`, fully opaque, `radiusSm` 10 — buttons are NEVER glass; tonal = `surface2` + hairline |
| Card | Body cards opaque `surface1`, 1 dp `outlineVariant` hairline, `shadow1`, `radiusLg` 20; ONE hero card per screen may be a glass plane (counts toward the budget) |
| Input | Opaque `surface1` fill even inside glass sheets, `radiusMd` 14; focus = 2 dp `primary` outline OUTSIDE the border — a ring inside translucency disappears |
| Sheet | `surfaceOverlay` + `blurSigma` inside `ClipRRect(radiusXl 28)`, `shadow2`, top highlight `sp.glassHighlightAlpha`, scrim `scrim` at 0.35; sheet body content on `surface1` |
| Nav | The glass `NavigationBar` over the backdrop is the signature plane: `surfaceOverlay` + blur, 1 dp top edge; active = `primary` icon + `onSurface` label; ≤ 5 destinations |

## Quiet variant

`quietStylePack`: forms ≥ 6 fields, lists, tables and settings render the solid tier only — `blurSigma 0`, opaque
`surfaceContainerHigh` overlay, `outlineVariant` hairlines, `shadow1` everywhere, no backdrop, no highlight. Body
content is already mandated opaque, so the quiet variant is the resting state of every data screen, not a downgrade.

## A11y & performance warnings

HARD RULE: ≤ 3 `BackdropFilter` per screen, each inside a `ClipRRect`, all sharing one `BackdropGroup` (`BackdropFilter.grouped`), sigma ≤ 20, a solid scrim under every text block, and glass auto-disabled (rendered as the opaque quiet surface) when `MediaQuery.highContrastOf(context)` or `MediaQuery.disableAnimationsOf(context)` is true or `DeviceClass.of(context) == .low` (decided once at bootstrap; owner: [standards/performance-budgets.md](standards/performance-budgets.md)).

- The budget of 3 = navigation shell + one sheet/dialog + one hero card; a typical screen uses 1–2. A fourth plane is a review failure, not a tuning question.
- Contrast is computed against the WORST-CASE composite — `onSurface` over the glass fill over the darkest (light) / lightest (dark) backdrop stop, never the average; AA 4.5:1 holds there and `textContrastGuideline` runs light + dark with the backdrop painted ([standards/accessibility.md](standards/accessibility.md)).
- Every ungrouped `BackdropFilter` forces a `saveLayer` and a full-screen readback; a screen with glass proves build + raster ≤ 16 ms @60 Hz / ≤ 8 ms @120 Hz on the reference mid-tier Android device in profile mode before merge ([standards/performance-budgets.md](standards/performance-budgets.md)).
- No `BackdropFilter` inside a scrolling list row, a dragged widget or a `Hero` — the blurred region would re-render every frame.
- The backdrop is ONE `Image.asset` (WebP, decoded at display size with `cacheWidth`) under a `RepaintBoundary` at the scaffold root ([standards/images-and-assets.md](standards/images-and-assets.md)); never a user photo or wallpaper.
- Text scale 2.0: glass sheets grow with their content; a plane never clips scaled text ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).

## Anti-patterns

- Hue-tinted glass (`s.primaryContainer.withValues(alpha:)` as a fill); translucent text or icons on glass.
- Glass `AppCard` lists, glass `AppTextField`, glass `AppButton`; glass stacked on glass.
- `blurSigma > 20`, a `BackdropFilter` without `ClipRRect`, blurs outside the `BackdropGroup`, or a tween on the sigma.
- A flat single-color scaffold background under glass planes — glass over flat reads as gray boxes.
- Skipping the high-contrast / reduced-motion fallback "because the brand needs the blur".

## Suitability

Consumer: **good** for fintech, media and device-companion shells; weak for utilities with long forms. Enterprise:
**refuse** as the primary pack — a glass `AppSheet` over an `enterprise-clean` base is the only sanctioned use (catalog
mixing rule). Pairs-with: `dark-aurora` (the depth field beneath the glass), `minimalism` (content zones).
Never-mix: `neubrutalism`, `claymorphism`, `cupertino-native`, `material-expressive`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

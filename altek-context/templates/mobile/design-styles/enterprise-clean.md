# Style Pack: Enterprise Clean

Instantiated as `standards/design-language.md`. Fills the `AppStyle` slot set owned by
[standards/design-tokens.md](standards/design-tokens.md) through `lib/core/theme/style_pack.dart`; widgets never branch on it.

## Identity

- Era: contemporary B2B product software (dense dashboards, field tools), translated to the phone.
- Feel: calm and structural — tonal surface steps, 1 dp hairlines, color only where it carries meaning.
- Communicates: competence and trust; "this tool respects your shift".

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Field, internal, operator or B2B companion apps — the enterprise DEFAULT | Brand identity IS the visual (campaign, media, lifestyle) |
| Forms ≥ 6 fields, lists and tables dominate | Playful or premium adjectives dominate the brief |
| Gloves, sunlight, hours-long sessions | Onboarding-heavy consumer funnels (use `material-you`) |

## Palette strategy

Seed `{{BRAND_COLOR}}`, `DynamicSchemeVariant.tonalSpot`, `contrastLevel` per [standards/design-tokens.md](standards/design-tokens.md).
Dynamic color is IGNORED (`dynamicScheme: null`): an operator fleet renders identically on every device. No `scheme.copyWith`.
Surface tiers come from `surfaceContainerLowest → Low → Container`; the neutral ramp carries 95 % of every screen.

HARD RULE: `scheme.primary` appears ONLY on the one primary action per screen, focus, progress, and the selected/active indicator — never on surfaces, headings or decoration.
HARD RULE: elevation is 1 dp hairline + surface step; `shadow3` is used by sheets and dialogs only, never by cards or list items.

## Token recipe

```dart
// lib/core/theme/style_pack.dart — Enterprise Clean (seed {{BRAND_COLOR}}, mode {{THEME_MODE}})
import 'package:material_ui/material_ui.dart';
import 'package:{{PACKAGE_NAME}}/core/theme/app_style.dart';

List<BoxShadow> _sh(Color c, double blur, double y) => [BoxShadow(color: c, blurRadius: blur, offset: Offset(0, y))];

AppStyle stylePack(ColorScheme s) => switch (s.brightness) {
<!-- IF:theme.dark -->
      .dark => _dark(s),
<!-- /IF -->
      _ => _light(s) }; // light — and the only arm when the dark recipe is not generated

AppStyle _light(ColorScheme s) {
  final ink = s.shadow.withValues(alpha: 0.08);
  return AppStyle(
    surface1: s.surfaceContainerLowest, surface2: s.surfaceContainerLow, surface3: s.surfaceContainer,
    surfaceOverlay: s.surfaceContainerLowest,
    blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant,
    radiusSm: 6, radiusMd: 8, radiusLg: 12, radiusXl: 16, // 16 is the ceiling — larger reads consumer
    shadow1: _sh(ink, 2, 1), shadow2: _sh(ink, 6, 2), shadow3: _sh(ink, 16, 6),
    displayFont: 'InterTight', bodyFont: 'Inter', monoFont: 'JetBrainsMono',
    motionMultiplier: 1.0,
  );
}
<!-- IF:theme.dark -->
AppStyle _dark(ColorScheme s) {
  final ink = s.shadow.withValues(alpha: 0.35);
  return AppStyle(
    surface1: s.surfaceContainerLow, surface2: s.surfaceContainer, surface3: s.surfaceContainerHigh,
    surfaceOverlay: s.surfaceContainerHigh, // never pure #000000 — tonal tiers only
    blurSigma: 0, borderWidth: 1, borderColor: s.outlineVariant.withValues(alpha: 0.7),
    radiusSm: 6, radiusMd: 8, radiusLg: 12, radiusXl: 16,
    shadow1: _sh(ink, 2, 1), shadow2: _sh(ink, 6, 2), shadow3: _sh(ink, 16, 6),
    displayFont: 'InterTight', bodyFont: 'Inter', monoFont: 'JetBrainsMono',
    motionMultiplier: 1.0,
  );
}
<!-- /IF -->

AppStyle quietStylePack(ColorScheme s) => stylePack(s); // the quiet variant IS the style
```

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | InterTight | Inter | JetBrainsMono | neutral, dense-friendly, tabular figures for data |
| B | IBMPlexSans | IBMPlexSans | IBMPlexMono | warmer, gov/fintech tone |
| C | SourceSans3 | SourceSans3 | SourceCodePro | compact x-height for long labels |

Headings stay ≤ 1.5× body on data surfaces (`titleMedium` over `headlineSmall`); hierarchy comes from weight + spacing
([standards/design-craft.md](standards/design-craft.md)). Faces are bundled under `assets/fonts/`, never fetched.

## Motion character

`motionMultiplier: 1.0` — the M3 duration tokens apply unmodified through `AppMotion`
([standards/motion-and-haptics.md](standards/motion-and-haptics.md)). Motion is informational only: sheet enter/exit,
list insert/remove, progress. No decorative, parallax or scroll-driven motion.

## Component treatments

| Component | Treatment |
|---|---|
| Button | `FilledButton` brand primary; tonal = `surface2` + hairline; `radiusMd` 8; min height 48 dp; no gradients |
| Card | `surface1`, 1 dp hairline, `shadow1`, `radiusLg` 12, 16 dp padding; tappable card = whole-surface ink |
| Input | `OutlinedBorder` on `surface1`, hairline, `radiusSm` 6; focus = 2 dp `primary` border, label never floats into color |
| Sheet | `surfaceOverlay`, `shadow3`, `radiusXl` 16 top corners, drag handle, scrim `scrim` at 0.4 |
| Nav | `NavigationBar` flat on `surface2`, no indicator pill — active = `primary` icon + label, 2 dp top edge bar |

## Quiet variant

`quietStylePack(s) == stylePack(s)`: the base tokens already satisfy the data-dense contract. Forms, lists, tables and
settings use the same surfaces, hairlines and `shadow1`; density toggles belong to the catalog
([standards/component-system.md](standards/component-system.md)), not to the pack.

## A11y & performance warnings

- Contrast is by construction (`onSurface` on `surfaceContainerLowest…Container` ≥ 4.5:1 at `contrastLevel 0.0`); re-run `textContrastGuideline` after any surface retune.
- Hairlines are structure, not the only affordance: every interactive surface also changes fill or outline on press/focus.
- Cheapest pack in the catalog: `blurSigma 0`, no texture, one blurred shadow per list item — no `BackdropFilter`, no high-contrast fallback branch needed.
- Fixed-height rows (56 dp list tiles) wrap to two lines at text scale 2.0 instead of truncating ([standards/responsive-and-adaptive.md](standards/responsive-and-adaptive.md)).

## Anti-patterns

- Brand-tinted surfaces or headings ("make it feel more branded" → refuse; brand lives in actions).
- `shadow3` on `AppCard` or inside `ListView` items; stacking shadows to fake depth.
- `radiusLg > 12`, `radiusXl > 16`, gradients, `blurSigma > 0` — that is a different pack.
- `DynamicColorBuilder` wiring left active (wallpaper-dependent fleets).
- Gray-on-gray emphasis lowering below `onSurfaceVariant`.

## Suitability

Enterprise: **default, excellent**. Consumer: good for logged-in product surfaces, weak for growth funnels.
Pairs-with: `bento-modernism` (dashboard zone), `dark-aurora` (dark dashboard zone) per the mixing rule.
Never-mix: `neubrutalism`, `claymorphism`, `glassmorphism`, `liquid-glass`, `material-expressive`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/component-system.md](standards/component-system.md) · [standards/motion-and-haptics.md](standards/motion-and-haptics.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

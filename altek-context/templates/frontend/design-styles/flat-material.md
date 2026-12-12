# Style Pack: Flat Material

Instantiated as `standards/design-language.md`. Fills the style-pack slot set defined in standards/design-tokens.md via `src/styles/style-pack.css` — components never branch on style name.

## Identity

- Era: Flat 2.0 matured into Material You (2021+) — Google's tonal product language.
- Feel: friendly, tonal, weightless — color does the work shadows used to do.
- Communicates: approachable consumer software that still behaves precisely.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Consumer apps, Android-adjacent products, PWAs | Brand demands luxury or editorial gravitas |
| Warmth wanted without an illustration budget | Depth/spatial metaphors are core (use spatial-ui) |
| Admin tools that should feel light, not corporate | Print-like long-form reading surfaces |

## Palette strategy

Everything derives from the `{{BRAND_COLOR}}` seed. Build OKLCH lightness ramps (steps
10, 20 … 90, 95 at a fixed chroma band per role) for: primary, secondary (hue ±30°),
tertiary (hue ±60°), neutral (chroma ≤0.01), neutral-variant (chroma 0.02–0.04), error.
Surfaces are tonal: neutral-ramp lightness steps stand in for elevation. Dynamic-color
note: when the platform supplies a user seed (Android 12+ wallpaper color), regenerate
the ramps from that seed at build/startup — token NAMES never change, so components are
untouched.

HARD RULE: elevation is expressed by surface TINT (lightness step), never by shadow depth —
`--shadow-2`/`--shadow-3` resolve to `none`; the maximum usable shadow is `--shadow-1`.

## Token recipe

```css
/* style-pack.css — flat-material, seeded from {{BRAND_COLOR}} */
:root {
  --surface-1: oklch(0.98 0.005 var(--sp-seed-hue));   /* tint level 1 */
  --surface-2: oklch(0.955 0.01 var(--sp-seed-hue));   /* tint level 2 */
  --surface-3: oklch(0.93 0.015 var(--sp-seed-hue));   /* tint level 3 */
  --surface-overlay: oklch(0.97 0.008 var(--sp-seed-hue));
  --shadow-1: 0 1px 3px oklch(0.2 0.02 var(--sp-seed-hue) / 0.10);
  --shadow-2: none;                                    /* elevation = tint */
  --shadow-3: none;
  --blur-surface: 0;
  --border-w: 1px;
  --border-color: oklch(0.87 0.01 var(--sp-seed-hue)); /* outlined tier only */
  --radius-sm: 12px; --radius-md: 16px;
  --radius-lg: 28px; --radius-xl: 9999px;              /* pill CTAs */
  --texture: none;
  --type-display: "Roboto Flex", system-ui, sans-serif;
  --type-body: "Roboto Flex", system-ui, sans-serif;
  --type-mono: "Roboto Mono", ui-monospace, monospace;
  --motion-character: 1.0;
  /* style-specific */
  --sp-seed-hue: 290;                          /* hue extracted from {{BRAND_COLOR}} */
  --sp-ease: cubic-bezier(0.05, 0.7, 0.1, 1);  /* emphasized-decelerate override */
  --sp-state-hover: 0.08;                      /* state-layer opacity: hover */
  --sp-state-press: 0.12;                      /* state-layer opacity: press */
}
<!-- IF:theme.dark -->
[data-theme="dark"] {
  --surface-1: oklch(0.22 0.01 var(--sp-seed-hue));
  --surface-2: oklch(0.26 0.015 var(--sp-seed-hue));
  --surface-3: oklch(0.30 0.02 var(--sp-seed-hue));
  --surface-overlay: oklch(0.28 0.015 var(--sp-seed-hue));
  --border-color: oklch(0.40 0.015 var(--sp-seed-hue));
}
<!-- /IF -->
```

State layers: interactive components overlay their on-color at `--sp-state-hover` (8%) on hover and `--sp-state-press` (12%) on press — implemented as a `::after` overlay, never by mutating the fill color in JS.

## Typography direction

| Pairing | Display | Body | Mono |
|---|---|---|---|
| Google-native (default) | Roboto Flex (opsz axis) | Roboto Flex | Roboto Mono |
| Sans-humanist | Outfit (Google Sans-like) | Figtree | JetBrains Mono |
| Neutral-grotesk | Manrope | Manrope | IBM Plex Mono |

## Motion character

`--motion-character: 1.0`. Entrances may override the system curve with `--sp-ease`
(emphasized-decelerate); exits keep `--ease-out`. Surfaces use `spring.gentle`. Ripples
are NOT part of this pack — state layers replace them (150ms opacity fade only).

## Component treatments

| Component | Treatment |
|---|---|
| Button | 4 tiers: filled (primary-40 fill, on-primary text) · tonal (primary-90 fill, primary-10 text) · outlined (`--border-color`) · text. CTAs are pill (`--radius-xl`); all others `--radius-sm`. Min-height 40px |
| Card | Tint elevation: `--surface-2` at rest, `--surface-3` when interactive/hovered; `--shadow-1` only while dragged |
| Input | Filled variant on `--surface-2` with 2px bottom accent on focus, or outlined variant — pick ONE variant per app |
| Overlay | `--surface-overlay`; Sheet gets `--radius-lg` top corners; scrim `oklch(0 0 0 / 0.4)` |
| Nav | Tonal nav: active item = tonal pill (primary-90 fill) with icon + label; no border lines between items |

## Quiet variant (data surfaces)

Tables and forms drop the tonal play: everything sits on tint level 1 (`--surface-1`),
components switch to the outlined tier, radius clamps to `--radius-sm`, and state layers
stay (they are feedback, not decoration). Chart series use the categorical ramp at fixed
lightness 60 (standards/design-tokens.md).

## A11y & performance warnings

- Tonal contrast is THE failure mode: verify every text/on-surface pair ≥4.5:1 —
  primary-40 on primary-90 passes; primary-60 on primary-95 usually fails.
- Cap total state-layer overlay at 12% so text never drops below AA mid-press.
- Pill buttons: labels never wrap; truncate before wrapping.
- Ramp generation runs at build time (or once at startup for dynamic color) — never
  per-render color math.

## Anti-patterns

- Shadow stacks to fake elevation — any `box-shadow` beyond `--shadow-1`.
- Hardcoded Material hex tables instead of ramps derived from `{{BRAND_COLOR}}`.
- Mixing filled and outlined input variants across screens.
- Ripple libraries or JS-driven state-layer opacity.
- Tailwind `dark:` variant — theme switches via `[data-theme="dark"]` only.

## Suitability

- admin: fine — run the quiet variant as the default surface mode.
- ui: strong for consumer apps and onboarding-heavy flows.
- Pairs with: minimalism (clamp to tint levels 1–2), bento-modernism (tonal tiles).
- Never mix: neubrutalism, skeuomorphism, liquid-glass.

See also: standards/design-tokens.md · standards/design-craft.md · standards/motion-system.md · examples/style-pack-swap.md

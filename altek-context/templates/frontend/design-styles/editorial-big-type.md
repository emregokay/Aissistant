# Style Pack: Editorial Big Type

## Identity

- Era: print magazine tradition, revived by the 2020s editorial web (culture mags, studio sites, quality docs).
- Feel: confident, literary, ink-on-paper flat; typography IS the design — nothing else decorates.
- Communicates: authority and taste; the reader trusts the words before reading them.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| `ui` profile: content sites, blogs, docs, long-form marketing | Data-dense admin, dashboard-heavy products |
| The product's value is written material worth reading slowly | Screens are dominated by controls, filters, tables |
| Brand wants gravitas without illustration budget | Audience expects app-like playfulness |

HARD RULE: refuse this pack for data-dense admin. Pair an admin tree with `enterprise-clean`.

## Palette strategy

Muted paper + ONE ink accent. Base is warm off-white, ink is warm near-black; `{{BRAND_COLOR}}` appears only as the accent — links, rule emphasis, drop caps — never as fills or large areas. No third hue exists anywhere. Dark mode is inverted paper (warm near-black ground, warm off-white ink), not a neutral gray theme.

## Token recipe

```css
/* src/styles/style-pack.css — Editorial Big Type */
:root {
  --surface-1: oklch(0.96 0.01 85);   /* paper */
  --surface-2: oklch(0.93 0.01 85);
  --surface-3: oklch(0.90 0.01 85);
  --surface-overlay: oklch(0.98 0.005 85);
  --shadow-1: none;  --shadow-2: none;              /* flat print — no elevation */
  --shadow-3: 0 1px 0 var(--border-color);          /* overlays separate by rule, not shadow */
  --blur-surface: 0px;
  --border-w: 1px;  --border-color: oklch(0.80 0.01 85);
  --radius-sm: 0px; --radius-md: 2px; --radius-lg: 4px; --radius-xl: 4px;
  --texture: none;
  --type-display: "Fraunces", Georgia, serif;
  --type-body: "Inter", ui-sans-serif, system-ui;
  --type-mono: "IBM Plex Mono", ui-monospace, monospace;
  --motion-character: 0.9;
  --sp-accent: {{BRAND_COLOR}};                     /* the ONE ink accent */
  --sp-rule: 1px solid var(--border-color);         /* primary separator of the system */
  --sp-display-leading: 1.05;  --sp-body-leading: 1.7;
  --sp-measure: 68ch;
}
[data-theme="dark"] {
  --surface-1: oklch(0.21 0.01 85);  --surface-2: oklch(0.24 0.01 85);
  --surface-3: oklch(0.27 0.01 85);  --surface-overlay: oklch(0.19 0.01 85);
  --border-color: oklch(0.38 0.01 85);
}
```

Display scale and layout language:

```css
.hero-display {
  font-family: var(--type-display);
  font-size: clamp(2.75rem, 8vw, 8rem);       /* oversized hero — up to 8rem */
  line-height: var(--sp-display-leading);      /* tight on display */
  letter-spacing: -0.02em;  text-wrap: balance;
}
.article { max-width: var(--sp-measure); line-height: var(--sp-body-leading); }
hr, .rule { border: 0; border-top: var(--sp-rule); margin-inline: calc(50% - 50vw); } /* full-bleed */
```

Column grids: article = 2-col (measure column + margin-note column, `grid-template-columns: minmax(0,68ch) 1fr`); index/landing = 3-col with rule lines between rows, never boxes. Drop caps are optional: gate with `@supports (initial-letter: 3)`, color `var(--sp-accent)`, first paragraph only.

## Typography direction

| Pairing | Display | Body | Character |
|---|---|---|---|
| Warm literary (default) | Fraunces | Inter (Söhne-like stand-in) | Expressive serif optics + neutral grotesque |
| Classic magazine | Playfair Display | Inter | High-contrast didone drama |
| Contemporary sharp | Source Serif 4 (GT-Sectra-like) | system-ui stack | Zero-download body, edged serif display |

## Motion character

`--motion-character: 0.9` — restrained. Fades and ≤16px translateY only; springs and bounces are FORBIDDEN in this pack — use duration + `var(--ease-out)` (see `standards/motion-system.md`). Article-index stagger 30ms/item; scroll reveal once, ≤16px. Nothing on a page should move more than the reader's eye does.

## Component treatments

| Component | Treatment |
|---|---|
| Button | Rectangular (`--radius-sm`), ink fill or 1px ink outline; 0.02em tracking; no shadow ever |
| Card | Ruled block: top rule + 24px padding; separated by rules and whitespace, never boxed |
| Input | Underline field: bottom rule only, thickens 1px→2px and inks on focus; label above in mono caps |
| Overlay | Paper sheet: `--surface-overlay`, hairline border, fade + scale 0.98 (standard modal contract) |
| Nav | Masthead: site name set in display type, full-bleed rule beneath, plain text links — no pills |

## Quiet variant (data surfaces)

Body typography at data scale: `--type-body` at 13–14px, `--sp-body-leading` tightened to 1.5, hairline table rules (`--sp-rule`) between rows only (no verticals, no zebra), radius 0. Display type never enters a table; numerals use `font-variant-numeric: tabular-nums`.

## A11y & performance warnings

- Oversized display fonts are a CLS trap: preload the display woff2, `font-display: optional`, and define `size-adjust` fallback metrics so the hero never reflows (budget CLS ≤0.1, `standards/performance-budgets.md`).
- `{{BRAND_COLOR}}` as link ink must pass 4.5:1 on `--surface-1` in BOTH themes — verify at generation time.
- Hairline rules are never the only affordance: interactive text also gets underline or weight change (`standards/accessibility.md`).
- Display serif below 24px turns to noise — body stays on `--type-body`.

## Anti-patterns

- `box-shadow` on cards — separation is rules + whitespace, full stop.
- A second accent hue, or `--sp-accent` used as a background fill.
- Raising `--radius-*` above 4px "to soften it" — the flat print edge is the identity.
- Springs, bounces, or parallax heroes — this pack fades, nothing else.
- Measure >75ch or display type inside table cells.

## Suitability

- Profile fit: `ui` content / blog / docs / long-form marketing — yes. `admin` — refuse (HARD RULE above).
- Pairs with: `minimalism` app zones, restrained photography (duotone or B/W).
- Never mix: `claymorphism`, `glassmorphism`, `retro-y2k`, `maximalism`.

See also: `standards/design-tokens.md`, `standards/design-craft.md`, `standards/motion-system.md`, `standards/accessibility.md`, `standards/performance-budgets.md`, `examples/style-pack-swap.md`

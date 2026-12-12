# Style Pack: Enterprise Clean

## Identity

Era: contemporary B2B SaaS (Linear/Stripe-dashboard lineage). Feel: dense but calm —
neutral surfaces, hairline structure, color only where it means something. Communicates:
competence, trust, "this tool respects your working hours".

## When to choose / when to refuse

Choose: admin panels, internal tools, data-heavy SaaS, anything operators stare at for
hours. This is the admin-profile DEFAULT. Refuse: brand-heavy marketing, campaign pages,
products whose identity IS the visual (use a ui-profile style and keep this for the admin).

## Palette strategy

Neutral gray ramp with a barely-there cool cast carries 95% of every screen. Brand color
(from the `{{BRAND_COLOR}}` ramp, [standards/design-tokens.md](standards/design-tokens.md))
is scarce by design; status colors are strictly semantic.

HARD RULE: brand color appears ONLY on primary actions, focus rings, active nav
indicators, and selected states — never on surfaces, headings, or decorative elements.
HARD RULE: status colors (`--success/warning/danger/info`) communicate state only — never
used decoratively.

## Token recipe

`{{THEME_MODE}}` — if `light` or `dark`, delete the unused block at instantiation.

```css
/* src/styles/style-pack.css — Enterprise Clean */
:root {
  --surface-1: oklch(0.99 0.002 260);
  --surface-2: oklch(0.975 0.003 260);
  --surface-3: oklch(0.955 0.004 260);
  --surface-overlay: oklch(1 0 0);
  --shadow-1: 0 1px 2px oklch(0 0 0 / 0.05);
  --shadow-2: 0 1px 3px oklch(0 0 0 / 0.07);          /* stays in shadow-sm territory */
  --shadow-3: 0 4px 12px -2px oklch(0 0 0 / 0.09);     /* overlays only */
  --blur-surface: 0;
  --border-w: 1px;
  --border-color: oklch(0.91 0.004 260);
  --radius-sm: 8px; --radius-md: 12px; --radius-lg: 16px;
  --radius-xl: 16px; /* clamped — oversized radii read consumer, not enterprise */
  --texture: none;
  --type-display: "Geist", system-ui, sans-serif;
  --type-body: "Geist", system-ui, sans-serif;
  --type-mono: "Geist Mono", ui-monospace, monospace;
  --motion-character: 1.0;
}
[data-theme="dark"] {
  --surface-1: oklch(0.18 0.005 260);
  --surface-2: oklch(0.21 0.006 260);
  --surface-3: oklch(0.24 0.007 260);
  --surface-overlay: oklch(0.22 0.006 260);
  --border-color: oklch(0.30 0.008 260);
  --shadow-1: 0 1px 2px oklch(0 0 0 / 0.35);
  --shadow-2: 0 1px 3px oklch(0 0 0 / 0.40);
  --shadow-3: 0 4px 12px -2px oklch(0 0 0 / 0.50);
}
```

Elevation is expressed by 1px borders + surface steps, NOT shadow stacking — all tiers
stay small; overlays add a scrim, not a bigger shadow.

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Geist | Geist | Geist Mono | neutral, dense-friendly |
| B | Inter, letter-spacing -0.01em | Inter -0.01em | JetBrains Mono | tightened for density |
| C | IBM Plex Sans | IBM Plex Sans | IBM Plex Mono | warmer, gov/fintech tone |

Scale ratio and rhythm: [standards/design-craft.md](standards/design-craft.md). Headings
stay ≤1.5× body on data surfaces — hierarchy comes from weight + spacing, not size jumps.

## Motion character

`--motion-character: 1.0` — the motion system's base durations apply unmodified
([standards/motion-system.md](standards/motion-system.md)). Motion is informational:
overlay enter/exit, bulk-bar slide, count-ups. No decorative or scroll-driven motion.

## Component treatments

| Component | Treatment |
|---|---|
| Button | Solid brand primary; secondary = `--surface-1` + hairline; radius-sm; no gradients |
| Card | `--surface-1`, hairline border, `--shadow-1`, radius-lg, 16px padding |
| Input | `--surface-1`, hairline border, radius-md; focus = 2px brand outline, border unchanged |
| Overlay | `--surface-overlay`, `--shadow-3`, radius-xl, 1px border; scrim `oklch(0 0 0 / 0.4)` |
| Nav | Flat on `--surface-2`; active item = brand text + 2px brand edge bar, no fill blocks |

## Quiet variant

The quiet variant IS the style — base tokens already satisfy the data-dense contract
([standards/design-language.md](standards/design-language.md) consumers apply no
overrides). Tables/forms use the same surfaces, hairlines, and shadow-1; density toggles
are the component system's job, not the pack's.

## A11y & performance warnings

- High contrast by construction: `--fg` on `--surface-1..3` meets AA at the token tier — verify after any surface retune.
- 1px hairlines are structure, not the only affordance: interactive elements also change background or outline on hover/focus.
- Cheapest pack in the catalog: zero blur, zero texture — no `prefers-reduced-transparency` handling needed beyond the token-layer default.

## Anti-patterns

- Brand-tinted surfaces or headings ("make it feel more branded" → refuse; brand lives in actions).
- Shadow stacking to fake depth (`--shadow-3` on cards).
- Radius above 16px, decorative gradients, glass effects — that is a different style.
- Gray text on gray fills for emphasis-lowering below `--fg-subtle`.

## Suitability

Admin: **default, excellent**. UI: good for logged-in product surfaces; weak for
marketing. Pairs-with: `bento-modernism` (dashboard zone), `dark-aurora` (dark dashboards)
per the catalog mixing rule. Never-mix: `neubrutalism`, `claymorphism`, `retro-y2k`,
`maximalism`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/motion-system.md](standards/motion-system.md) · [standards/component-system.md](standards/component-system.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

# Style Pack: Glassmorphism

## Identity

Era: 2020s Apple-lineage translucency (Big Sur → visionOS). Feel: layered, luminous,
weightless — frosted neutral planes floating over a colorful depth field. Communicates:
polish, modernity, "a designer touched every pixel here".

## When to choose / when to refuse

Choose: consumer ui-profile products, creative/media tools, product marketing, dashboards
where the SHELL may be expressive while content stays sober. Refuse: glass on data-dense
surfaces (glass is shell, never the data), low-end device targets, and uncontrolled
backdrops (user wallpapers break contrast guarantees).

## Palette strategy

Glass only reads as glass with DEPTH BEHIND it. The page background is a 2–3 stop
mesh/aurora gradient built from `{{BRAND_COLOR}}` hues (or controlled imagery) — never a
flat fill; over a flat background these tokens read as gray boxes. Brand color enters
through the backdrop and primary actions ([standards/design-tokens.md](standards/design-tokens.md)).

HARD RULE: the base glass fill is neutral (white / near-black alpha) — never hue-tinted.
HARD RULE: text and icons on glass are fully opaque — no alpha on foreground colors.

## Token recipe

`{{THEME_MODE}}` — if `light` or `dark`, delete the unused block at instantiation.

```css
/* src/styles/style-pack.css — Glassmorphism */
:root {
  /* Solid tier — ALL body content sits here */
  --surface-1: oklch(0.985 0.004 255); --surface-2: oklch(0.96 0.006 255); --surface-3: oklch(0.935 0.008 255);
  --surface-overlay: rgba(255, 255, 255, 0.55);    /* GLASS tier: fill band 0.40–0.60; ≥0.55 under text */
  --shadow-1: 0 1px 2px oklch(0 0 0 / 0.06);
  --shadow-2: 0 8px 24px -8px oklch(0 0 0 / 0.14); --shadow-3: 0 16px 48px -12px oklch(0 0 0 / 0.22);
  --blur-surface: 16px;                            /* band 8–24px, never more */
  --border-w: 1px; --border-color: rgba(255, 255, 255, 0.35);    /* the 1px light edge */
  --radius-sm: 10px; --radius-md: 14px; --radius-lg: 20px; --radius-xl: 28px;
  --texture: none;                                 /* depth comes from the backdrop, not grain */
  --type-display: "Fraunces", Georgia, serif; --type-body: "Inter", system-ui, sans-serif;
  --type-mono: "JetBrains Mono", ui-monospace, monospace;
  --motion-character: 1.15;
  --sp-glass-highlight: inset 0 1px 0 rgba(255, 255, 255, 0.45); /* inner top highlight */
  --sp-backdrop:
    radial-gradient(60% 50% at 12% 8%,  color-mix(in oklch, {{BRAND_COLOR}} 32%, transparent), transparent 70%),
    radial-gradient(50% 45% at 88% 18%, color-mix(in oklch, {{BRAND_COLOR}} 18%, oklch(0.78 0.11 200)), transparent 72%),
    radial-gradient(55% 60% at 50% 96%, color-mix(in oklch, {{BRAND_COLOR}} 12%, oklch(0.82 0.09 320)), transparent 70%);
}
[data-theme="dark"] {
  --surface-1: oklch(0.20 0.012 255); --surface-2: oklch(0.23 0.014 255); --surface-3: oklch(0.26 0.016 255);
  --surface-overlay: rgba(17, 25, 40, 0.65);       /* dark text-safe floor: 0.65 */
  --border-color: rgba(255, 255, 255, 0.14);
  --shadow-2: 0 8px 24px -8px oklch(0 0 0 / 0.45); --shadow-3: 0 16px 48px -12px oklch(0 0 0 / 0.60);
  --sp-glass-highlight: inset 0 1px 0 rgba(255, 255, 255, 0.08);
}
/* MANDATORY fallback — glass degrades to the solid tier, layout unchanged */
@media (prefers-reduced-transparency: reduce) {
  :root { --blur-surface: 0; --surface-overlay: oklch(0.985 0.004 255);
          --border-color: oklch(0.89 0.005 255); --sp-glass-highlight: none; }
  [data-theme="dark"] { --surface-overlay: oklch(0.23 0.014 255); --border-color: oklch(0.33 0.012 255); }
}
/* The one glass recipe — shell and overlays consume it; nothing else does */
.sp-glass { background: var(--surface-overlay);
  backdrop-filter: blur(var(--blur-surface)) saturate(1.4);
  border: var(--border-w) solid var(--border-color);
  box-shadow: var(--sp-glass-highlight), var(--shadow-2); contain: paint; }
```

HARD RULE: glass fill alpha stays in 0.40–0.60; any glass surface carrying text raises it
to ≥0.55 (light) / ≥0.65 (dark) — the defaults sit at the text-safe floor.
HARD RULE: `--blur-surface` stays within 8–24px — more blur costs GPU and legibility.

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Fraunces | Inter | JetBrains Mono | warm editorial display against cool glass |
| B | Space Grotesk | Geist | Geist Mono | tech-product tone |
| C | Sora | Public Sans | IBM Plex Mono | geometric, friendly consumer tone |

## Motion character

`--motion-character: 1.15` — glass moves slightly slower than base; planes feel airy, not
snappy. Overlays enter as whole planes via transform/opacity with blur already applied.
HARD RULE: `backdrop-filter` is never animated — no blur-in effects, no blur transitions
(normative home: [standards/motion-system.md](standards/motion-system.md)).

## Component treatments

| Component | Treatment |
|---|---|
| Button | Solid brand fill, fully opaque — buttons are NEVER glass; radius-sm |
| Card | Body cards: opaque `--surface-1`, 1px border, `--shadow-1`, radius-lg. ONE hero card may be `.sp-glass` (counts toward the plane budget) |
| Input | Opaque `--surface-1` fill even inside glass planes; radius-md; focus ring solid, outside the border |
| Overlay | `.sp-glass` + radius-xl; scrim `oklch(0 0 0 / 0.35)`; overlay body content still on opaque surfaces |
| Nav | The glass shell bar (topbar/sidebar) is the signature plane — sticky over `--sp-backdrop` |

HARD RULE: max 2 glass planes per screen (shell + one overlay); glass is reserved for
shell and overlay layers — body content renders on opaque `--surface-1..3`.

## Quiet variant

Data-dense surfaces (tables, long forms, wizards) use the solid tier exclusively:
`--surface-1..3`, `--shadow-1`, zero blur, no highlight. Body content is already mandated
opaque, so the quiet variant is the default state of every data surface.

## A11y & performance warnings

- Contrast is computed against the WORST-CASE composite: foreground vs glass fill over the darkest (light) / lightest (dark) backdrop stop — never the average. AA 4.5:1 must hold there ([standards/accessibility.md](standards/accessibility.md)).
- Focus rings: 2px solid, `outline-offset: 2px`, OUTSIDE the glass border — a ring inside translucency disappears.
- The `prefers-reduced-transparency` block is a correctness feature, not an enhancement — it ships in every build.
- Every `backdrop-filter` element is its own compositing layer: cap ~6 blurred elements per viewport, keep `contain: paint` on each ([standards/performance-budgets.md](standards/performance-budgets.md)).
- Never put `backdrop-filter` on dragged, scroll-linked, or virtualized elements.

## Anti-patterns

- Hue-tinted glass fills ("brand glass"); translucent text or icons.
- Glass tables, glass form fields, glass buttons.
- Blur past 24px; animating `backdrop-filter`; a flat single-color page background under glass planes.
- A third glass plane, or glass stacked on glass.

## Suitability

UI: **excellent** — a flagship ui-profile choice. Admin: shell + overlays only; all data
surfaces stay on the solid tier. Pairs-with: `dark-aurora` (as the backdrop beneath the
glass). Never-mix: `neubrutalism`, `claymorphism`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/motion-system.md](standards/motion-system.md) · [standards/component-system.md](standards/component-system.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

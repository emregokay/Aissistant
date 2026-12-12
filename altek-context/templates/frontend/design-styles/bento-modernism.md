# Style Pack: Bento Modernism

Instantiated as `standards/design-language.md`. Fills the style-pack slot set defined in
standards/design-tokens.md via `src/styles/style-pack.css` — components never branch on style name.

## Identity

- Era: 2023+ product modernism — capability grids on Apple feature pages, Vercel/Linear dashboards.
- Feel: everything in its box — modular, scannable, quietly confident.
- Communicates: "this product does many things, and each one is polished."

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| Dashboards mixing KPIs, charts, and lists on one screen | Long-form reading or editorial storytelling |
| Feature-marketing capability grids | Single-task flows (checkout, wizard) — a grid adds noise |
| Overview pages with heterogeneous content blocks | Text-dominant CRUD with one table per page |

## Palette strategy

Neutral canvas; tiles sit slightly lighter (light theme) or lighter-stepped (dark theme) than the
page so the grid reads as a relief map. `{{BRAND_COLOR}}` is an in-tile accent (metric deltas,
mini-chart series, ONE featured tile) — never a tile background on more than one tile per screen.
Page background: flat neutral or a ≤6% luminance vertical gradient. Never imagery.

## Token recipe

```css
/* style-pack.css — bento-modernism */
:root {
  --surface-1: oklch(0.985 0.002 260);                 /* page canvas */
  --surface-2: oklch(1 0 0);                           /* tile */
  --surface-3: oklch(0.97 0.004 260);                  /* tile inset / nested visual */
  --surface-overlay: oklch(1 0 0);
  --shadow-1: 0 1px 2px oklch(0.2 0.02 260 / 0.06);    /* tile at rest */
  --shadow-2: 0 4px 12px oklch(0.2 0.02 260 / 0.08);   /* hover lift step */
  --shadow-3: 0 12px 32px oklch(0.2 0.02 260 / 0.12);  /* featured tile / overlay */
  --blur-surface: 0;
  --border-w: 1px;
  --border-color: oklch(0.92 0.004 260);
  --radius-sm: 10px; --radius-md: 16px;
  --radius-lg: 20px; --radius-xl: 24px;                /* squircle band: tiles use 20–24px */
  --texture: none;
  --type-display: "Inter Tight", system-ui, sans-serif;
  --type-body: "Inter", system-ui, sans-serif;
  --type-mono: "JetBrains Mono", ui-monospace, monospace;
  --motion-character: 1.0;
  /* style-specific */
  --sp-tile-gap: 10px;         /* uniform; permitted band 8–12px */
  --sp-featured-scale: 1.02;   /* z-layer: featured tile above base grid */
  --sp-stagger-step: 30ms;
}
<!-- IF:theme.dark -->
[data-theme="dark"] {
  --surface-1: oklch(0.17 0.01 260);
  --surface-2: oklch(0.22 0.012 260);
  --surface-3: oklch(0.26 0.012 260);
  --surface-overlay: oklch(0.24 0.012 260);
  --border-color: oklch(0.32 0.01 260);
  --shadow-2: 0 4px 12px oklch(0 0 0 / 0.35);
  --shadow-3: 0 12px 32px oklch(0 0 0 / 0.5);
}
<!-- /IF -->
```

## Typography direction

| Pairing | Display | Body | Mono |
|---|---|---|---|
| Tech-clean (default) | Inter Tight | Inter | JetBrains Mono |
| Grotesk | Space Grotesk | Inter | IBM Plex Mono |
| Geometric | General Sans | Geist | Geist Mono |

## Motion character

`--motion-character: 1.0`. Hover lift: `translateY(-2px)` + `--shadow-1 → --shadow-2`, 150ms
`--ease-out`. Optional tile drill-down: tile expands into its detail surface via shared-element
transition (`view-transition-name`; SPA fallback `layoutId` FLIP per standards/motion-system.md).
No idle/looping motion.

HARD RULE: stagger-on-mount is mandatory — tiles enter with `--sp-stagger-step` (30ms) per item,
first mount only, total ≤400ms, never re-run on refetch.

## Component treatments

Grid contract first: spans `1x1 | 2x1 | 2x2` only; ≥60% of tiles are `1x1`; max one `2x2` per
viewport; gap is `--sp-tile-gap` everywhere. Every tile is self-contained — a title plus exactly
one visual or metric (KpiTile value, sparkline, mini ChartFrame, icon cluster). Two ideas = two tiles.

| Component | Treatment |
|---|---|
| Button | Solid `{{BRAND_COLOR}}` fill, radius `--radius-md`; secondary = `--surface-3` + border |
| Card | THE tile: `--surface-2`, radius `--radius-lg`, `--border-w` border, `--shadow-1`; hover lift; featured tile adds `scale(var(--sp-featured-scale))` + `--shadow-3` |
| Input | Inset on `--surface-1`, radius `--radius-sm`; focus = border darkens + 2px ring |
| Overlay | Modal/Drawer render as one large tile: `--radius-xl`, `--shadow-3`, no blur |
| Nav | Shell is NOT a tile — flat `--surface-1` + hairline border; the grid starts inside PageShell |

## Quiet variant (data surfaces)

Tables, forms, dense lists: uniform `1x1` rhythm — no spans, no featured tile, no hover lift.
Tiles flatten to border-only separation (`--shadow-1` suppressed). DataTable renders as ONE
full-width tile; never slice rows into per-row tiles.

## A11y & performance warnings

- DOM order = reading order. CSS grid placement must not diverge from source order.
- Drill-down tiles are real `<a>`/`<button>` elements with full-tile hit area; hover lift is never
  the only affordance — visible title + chevron.
- ≤8 mini-visualizations per viewport; below-the-fold tiles get `content-visibility: auto`.
- Every mini-chart shows the ChartFrame skeleton while loading (standards/loading-and-skeleton.md) —
  a blank tile frame is forbidden.

## Anti-patterns

- Mixed gap sizes, or spans beyond `1x1/2x1/2x2` (`grid-template-areas` soup).
- Tile radius outside the 20–24px band (10px reads generic admin; 32px reads claymorphism).
- A tile with two headings or two visuals.
- Skipping mount stagger, or re-running it on data refetch.
- `{{BRAND_COLOR}}` backgrounds on multiple tiles per screen.

## Suitability

- admin: strong for dashboard/overview pages; quiet variant for tables and CRUD.
- ui: strong for feature-marketing capability grids.
- Pairs with: dark-aurora (dark canvas under tiles), minimalism (calms tile chrome).
- Never mix: neubrutalism, maximalism, skeuomorphism.

See also: standards/design-tokens.md · standards/design-craft.md · standards/motion-system.md ·
standards/loading-and-skeleton.md · examples/style-pack-swap.md

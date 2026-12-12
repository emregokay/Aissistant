# Style Pack: Spatial UI

Instantiated as `standards/design-language.md`. Fills the style-pack slot set defined in standards/design-tokens.md via `src/styles/style-pack.css` — components never branch on style name.

## Identity

- Era: 2024+ spatial-computing spillover — visionOS-adjacent web, 3D configurators, digital twins.
- Feel: the interface has depth — content floats in declared layers over an ambient world.
- Communicates: immersive, premium, technically ambitious.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| 3D/AR-adjacent products (configurators, spatial tools, twins) | Standard web admin backoffice — refuse outright |
| Immersive marketing for hardware or games | Data-dense CRUD/tables/forms as the primary surface |
| A real 3D scene or ambient render sits behind the UI | Low-end device audience (the GPU cost is real) |

HARD RULE: refuse this pack for standard web admin products — recommend enterprise-clean or flat-material instead; the quiet variant does not rescue that fit.

## Palette strategy

Dark-leaning canvas so depth reads. The background plane carries ambient color (scene render or a `{{BRAND_COLOR}}`-tinted gradient field); the content plane is near-neutral; the floating plane is brightest. Adjacent planes separate by lightness (≥0.08 OKLCH L difference) plus shadow — never by hue clashes.

## Token recipe

```css
/* style-pack.css — spatial-ui (dark is the recommended default theme) */
:root {
  --surface-1: oklch(0.96 0.008 255);                   /* content plane */
  --surface-2: oklch(0.99 0.004 255);                   /* raised content */
  --surface-3: oklch(0.93 0.012 255);                   /* inset */
  --surface-overlay: oklch(0.98 0.006 255 / 0.72);      /* float plane, glass-capable */
  --shadow-1: 0 2px 8px oklch(0.2 0.03 255 / 0.10);     /* content plane */
  --shadow-2: 0 8px 24px oklch(0.2 0.03 255 / 0.14);
  --shadow-3: 0 24px 64px oklch(0.2 0.03 255 / 0.22);   /* float plane */
  --blur-surface: 16px;                                 /* float plane ONLY */
  --border-w: 1px;
  --border-color: oklch(1 0 0 / 0.4);
  --radius-sm: 12px; --radius-md: 16px; --radius-lg: 22px; --radius-xl: 28px;
  --texture: radial-gradient(120% 90% at 50% 0%, oklch(0.9 0.03 255 / 0.5), transparent);
  --type-display: "Inter Display", system-ui, sans-serif;
  --type-body: "Inter", system-ui, sans-serif;
  --type-mono: "Geist Mono", ui-monospace, monospace;
  --motion-character: 1.15;
  /* style-specific: the three declared z-planes */
  --sp-plane-bg-scale: 1;        --sp-plane-bg-shadow: none;
  --sp-plane-content-scale: 1;   --sp-plane-content-shadow: var(--shadow-1);
  --sp-plane-float-scale: 1.02;  --sp-plane-float-shadow: var(--shadow-3);
  --sp-parallax-max: 8px;        /* pointer parallax travel cap */
  --sp-tilt-max: 4deg;           /* hover card tilt cap */
  --sp-focus-blur: 4px;          /* depth-focus snapshot blur */
  --sp-focus-dim: 0.55;          /* depth-focus dim opacity */
}
<!-- IF:theme.dark -->
[data-theme="dark"] {
  --surface-1: oklch(0.23 0.015 255);
  --surface-2: oklch(0.27 0.015 255);
  --surface-3: oklch(0.19 0.015 255);
  --surface-overlay: oklch(0.25 0.02 255 / 0.72);
  --border-color: oklch(1 0 0 / 0.16);
  --texture: radial-gradient(120% 90% at 50% 0%, oklch(0.35 0.06 255 / 0.6), transparent);
}
<!-- /IF -->
```

Three z-planes, declared once per surface via wrapper class (`plane-bg | plane-content | plane-float`) — a component never sits on two planes:

| Plane | Tokens | Role | Depth language (translateZ-like) |
|---|---|---|---|
| Background | `--sp-plane-bg-*` | ambient scene/gradient, non-interactive | scale 1, no shadow, may parallax |
| Content | `--sp-plane-content-*` | pages, tables, forms | scale 1, `--shadow-1`, static |
| Floating | `--sp-plane-float-*` | overlays, CommandPalette, HUD chrome | scale 1.02, `--shadow-3`, glass allowed |

## Typography direction

| Pairing | Display | Body | Mono |
|---|---|---|---|
| Spatial-native (default) | Inter Display | Inter | Geist Mono |
| Futurist | Space Grotesk | Instrument Sans | JetBrains Mono |
| Soft-tech | Sora | Figtree | IBM Plex Mono |

## Motion character

`--motion-character: 1.15` — springs breathe; surfaces use `spring.gentle` scaled by the multiplier.
- Pointer parallax: background plane ONLY, travel ≤`--sp-parallax-max` (8px), lerped in rAF (factor ≈0.08/frame), gated by `(hover: hover) and (pointer: fine)` — desktop only, transform-only.
- Hover tilt: interactive cards may tilt `perspective(800px) rotateX/rotateY` ≤`--sp-tilt-max` (4°), returning on `spring.gentle`. Never on inputs, tables, or text-entry surfaces.
- Depth-based focus: overlay opens → non-active planes get `blur(var(--sp-focus-blur))` + dim to `--sp-focus-dim`. This is the ONE sanctioned backdrop-filter exception, and it applies to a STATIC snapshot layer created at open; the layer's opacity fades in/out — the blur radius itself is never animated.

HARD RULE: `prefers-reduced-motion` collapses this pack to flat — all planes static, parallax and tilt disabled, depth focus becomes a plain dim. Route through `useMotionSafe` (standards/motion-system.md); no spatial effect may bypass it.

## Component treatments

| Component | Treatment |
|---|---|
| Button | Content plane: solid fill; float plane: glass chip with fully opaque label |
| Card | Content plane, `--shadow-1`; interactive cards tilt ≤4°; promoted/floating cards take `--sp-plane-float-scale` + `--shadow-3` |
| Input | Always content plane: solid `--surface-2` fill — never glass, never tilt |
| Overlay | Float plane: `--surface-overlay` + `--blur-surface` glass, `--shadow-3`; depth focus applied behind it |
| Nav | HUD dock on float plane: glass pill, large soft shadow; content scrolls beneath it |

Glass guardrails (restated because only one style pack ships per repo): blur 8–24px never more; fill 40–60% opacity (light `rgba(255,255,255,0.55)`, dark `rgba(17,25,40,0.65)`); text always fully opaque; max 2 glass planes per screen — the float plane counts as one; solid `prefers-reduced-transparency` fallback mandatory; never animate `backdrop-filter`; focus rings solid, outside the glass border.

## Quiet variant (data surfaces)

Content plane only: no parallax, no tilt, no glass, no float scale. Tables and forms render on `--surface-1..3` with `--shadow-1`, exactly like a flat pack. Depth returns only in overlays, which keep the depth-focus dim (blur optional).

## A11y & performance warnings

- Depth cues are decorative: every plane relationship must survive flattening (reduced motion, reduced transparency, `forced-colors`).
- Parallax/tilt are transform+opacity only; `will-change: transform` on ≤2 elements per screen.
- Snapshot blur is built once per overlay open — live `backdrop-filter` over scrolling content is forbidden.
- GPU budget: one ambient layer + one glass plane; verify INP ≤200ms on integrated GPUs.
- Keyboard users get zero depth motion; focus rings 2px solid on every plane.

## Anti-patterns

- Animating `backdrop-filter` or blur radius (fade the snapshot layer's opacity instead).
- Parallax on the content plane, travel >8px, parallax on touch devices, or tilt on inputs/tables/overlays.
- A fourth plane, or ad-hoc per-component `z-index` instead of the plane classes.
- Shipping this pack to a standard admin backoffice.

## Suitability

- admin: NO — refuse (see When to refuse).
- ui: strong for 3D/AR-adjacent product sites, configurators, and in-app HUDs.
- Pairs with: dark-aurora (ambient background plane), glassmorphism vocabulary on the float plane.
- Never mix: neubrutalism, flat-material, skeuomorphism.

See also: standards/design-tokens.md · standards/design-craft.md · standards/motion-system.md · standards/loading-and-skeleton.md · examples/style-pack-swap.md · examples/motion-recipes.md

# Style Pack: Dark Aurora

## Identity

Era: 2024+ dark-first developer SaaS (Linear/Vercel lineage). Feel: near-black calm with
slow color weather — brand-hued light drifting behind sharp, faintly glowing structure.
Communicates: technical confidence, focus, "built by people who ship at night".

## When to choose / when to refuse

Choose: developer tools (the DEFAULT recommendation for dev-tool uis), analytics and
monitoring products, technical marketing, admin panels run in dark rooms. Refuse:
long-form reading products used in daylight, print-adjacent brands, and projects whose
`{{THEME_MODE}}` is light-only — this pack's identity IS the dark theme.

## Palette strategy

Base is near-black `#0A0A0F`; elevation is expressed by surfaces getting LIGHTER as they
rise — shadows are invisible on near-black. Behind the shell, 2–3 blurred radial mesh
gradients in `{{BRAND_COLOR}}` hues sit at 40% opacity and drift over 30s; a 3% grain
overlay kills banding. Structure comes from 1px borders that pick up a low-alpha brand
glow on interactive emphasis.

HARD RULE: aurora gradients render behind the shell only — never behind or inside data
surfaces (tables, forms, charts, code).
HARD RULE: elevation = surface lightness steps + 1px borders; never shadow stacking.

## Token recipe

`{{THEME_MODE}}` — dark-first: ship `data-theme="dark"` as the default attribute. The
`:root` light theme is the inverted QUIET fallback (no aurora, no glow, no grain).

```css
/* src/styles/style-pack.css — Dark Aurora */
:root {
  /* Light mode = inverted quiet fallback */
  --surface-1: oklch(0.985 0.002 285); --surface-2: oklch(0.965 0.003 285); --surface-3: oklch(0.94 0.004 285);
  --surface-overlay: oklch(1 0 0);
  --shadow-1: 0 1px 2px oklch(0 0 0 / 0.05); --shadow-2: 0 2px 8px -2px oklch(0 0 0 / 0.08);
  --shadow-3: 0 8px 24px -6px oklch(0 0 0 / 0.12);
  --blur-surface: 0; --border-w: 1px; --border-color: oklch(0.90 0.004 285);
  --radius-sm: 12px; --radius-md: 16px; --radius-lg: 24px; --radius-xl: 24px; /* 24 is the ceiling */
  --texture: none;
  --type-display: "Space Grotesk", system-ui, sans-serif; --type-body: "Inter", system-ui, sans-serif;
  --type-mono: "JetBrains Mono", ui-monospace, monospace;
  --motion-character: 1.0;
  --sp-aurora: none; --sp-glow: none;
}
[data-theme="dark"] {
  --surface-1: oklch(0.14 0.012 285);              /* ≈ #0A0A0F */
  --surface-2: oklch(0.18 0.014 285); --surface-3: oklch(0.22 0.016 285); /* raised = lighter */
  --surface-overlay: oklch(0.20 0.015 285);
  --shadow-1: none; --shadow-2: none;              /* elevation is lightness, not shadow */
  --shadow-3: 0 0 0 1px oklch(0.30 0.02 285);      /* overlay separation ring */
  --border-color: oklch(0.27 0.015 285);
  --texture: url("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='128' height='128'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='0.9'/></filter><rect width='128' height='128' filter='url(%23n)'/></svg>");
  --sp-aurora:
    radial-gradient(40% 35% at 15% 10%, color-mix(in oklch, {{BRAND_COLOR}} 40%, transparent), transparent 70%),
    radial-gradient(35% 40% at 84% 6%,  color-mix(in oklch, {{BRAND_COLOR}} 24%, oklch(0.6 0.15 200)), transparent 72%),
    radial-gradient(45% 40% at 60% 94%, color-mix(in oklch, {{BRAND_COLOR}} 16%, oklch(0.55 0.14 320)), transparent 70%);
  --sp-glow: 0 0 18px -6px color-mix(in oklch, {{BRAND_COLOR}} 30%, transparent);
}
/* Shell backdrop: ONE fixed layer, transform-only drift */
.sp-aurora-layer { position: fixed; inset: -20%; background: var(--sp-aurora);
  filter: blur(80px); opacity: 0.4; pointer-events: none;
  animation: sp-aurora-drift 30s ease-in-out infinite alternate; will-change: transform; }
@keyframes sp-aurora-drift { from { transform: translate3d(-3%, -2%, 0) scale(1); }
                             to   { transform: translate3d(3%, 2%, 0) scale(1.08); } }
.sp-grain { position: fixed; inset: 0; background-image: var(--texture); opacity: 0.03; pointer-events: none; }
.sp-glow-border { border: var(--border-w) solid
  color-mix(in oklch, {{BRAND_COLOR}} 35%, var(--border-color)); box-shadow: var(--sp-glow); }
```

The drift is transform-only and obeys the global reduced-motion kill
([standards/motion-system.md](standards/motion-system.md)) — it renders static, never removed.

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Space Grotesk | Inter | JetBrains Mono | the canonical dev-tool voice |
| B | Geist | Geist | Geist Mono | quieter, denser, Vercel-adjacent |
| C | Instrument Sans | Instrument Sans | IBM Plex Mono | warmer marketing-leaning tone |

## Motion character

`--motion-character: 1.0` — base durations unmodified. The 30s aurora drift is ambient
scenery, exempt from the "answers a question" test ONLY because it never touches content
layers; all content motion follows [standards/motion-system.md](standards/motion-system.md).

## Component treatments

| Component | Treatment |
|---|---|
| Button | Solid brand primary; hover adds `--sp-glow`; secondary = `--surface-2` + 1px border |
| Card | `--surface-2`, 1px border, radius-lg; interactive cards take `.sp-glow-border` on hover — glow is invitation, not state |
| Input | `--surface-2` on `--surface-1`; focus = 2px brand outline + border brightens; glow is NOT a focus signal |
| Overlay | `--surface-overlay`, 1px brighter border, `--shadow-3` ring; scrim `oklch(0 0 0 / 0.6)` |
| Nav | `--surface-1` with the aurora layer visible behind it; active item = brand text + 2px brand edge bar |

## Quiet variant

Data surfaces (tables, forms, code panes) kill the atmosphere and keep the base: no
`--sp-aurora` behind them, no `.sp-glow-border`, no grain — plain `--surface-1..3` steps
with 1px borders. Type, radius, and spacing stay identical, so the shell and its data
never read as two products.

## A11y & performance warnings

- 4.5:1 contrast on dark, verified against `--surface-3` (the lightest elevated step is the worst case) — [standards/accessibility.md](standards/accessibility.md).
- Body text is `#EDEDF2` (`oklch(0.945 0.004 285)`), never pure `#FFFFFF` — pure white halates on near-black.
- HARD RULE: glow never conveys meaning alone — every glowing state pairs with a text, icon, or border-color change.
- Exactly ONE `.sp-aurora-layer` and ONE `.sp-grain` per page, both fixed and `pointer-events: none`; keep the grain data-URI under 2KB.

## Anti-patterns

- Aurora or grain behind tables, charts, or editors.
- Glow as focus ring or status channel (`.sp-glow-border` on error states).
- Shadow stacking for elevation; pure-white or brand-hued body text.
- Animating `background-position` of the mesh (paint storm) — drift is transform-only.
- A second aurora layer, or layer opacity above 0.4.

## Suitability

Admin: **excellent** — pairs naturally with dense dark dashboards. UI: **excellent** for
dev-tool and technical products; the default recommendation for dev-tool uis.
Pairs-with: `enterprise-clean` (quiet data zones), `glassmorphism` (glass planes over the
aurora backdrop). Never-mix: `neubrutalism`, `claymorphism`, `skeuomorphism`, `retro-y2k`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/motion-system.md](standards/motion-system.md) · [standards/component-system.md](standards/component-system.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

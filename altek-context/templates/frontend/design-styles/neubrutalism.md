# Style Pack: Neubrutalism

## Identity

Era: 2021+ web revival of 1960s brutalist print (Gumroad/Figma-community lineage). Feel:
loud, flat, physical — thick ink borders, hard offset shadows, color at full volume.
Communicates: personality, indie confidence, "we have nothing to hide".

## When to choose / when to refuse

Choose: dev tools with attitude, portfolios, bold marketing and campaign sites, products
courting a creator audience. Refuse: enterprise trust surfaces (fintech back office,
health, gov), data-dense customer-facing admin panels (3px borders eat density), any
brand that whispers.

## Palette strategy

Flat saturated fills over warm paper neutrals; near-black ink does ALL structural work
(borders, shadows, text). Five accent slots: `{{BRAND_COLOR}}` occupies slot 1; the other
four are picked at the maximum chroma the brand tolerates. A color is either
full-strength or absent — no tints, no ramps on accents
([standards/design-tokens.md](standards/design-tokens.md) still owns status colors).

HARD RULE: every fill is flat — gradients, soft shadows, and blur do not exist in this pack.
HARD RULE: text and borders on accent fills are `--sp-ink` — never white-on-accent
without a contrast check (most saturated accents fail with white).

## Token recipe

`{{THEME_MODE}}` — if `light` or `dark`, delete the unused block at instantiation.

```css
/* src/styles/style-pack.css — Neubrutalism */
:root {
  --surface-1: oklch(0.97 0.015 90);               /* warm paper */
  --surface-2: oklch(0.94 0.02 90); --surface-3: oklch(0.90 0.03 90);
  --surface-overlay: oklch(0.99 0.01 90);
  --shadow-1: 4px 4px 0 0 var(--sp-ink);           /* zero blur, hard offset — always */
  --shadow-2: 6px 6px 0 0 var(--sp-ink);           /* the resting signature */
  --shadow-3: 8px 8px 0 0 var(--sp-ink);           /* hover growth only */
  --blur-surface: 0;
  --border-w: 3px; --border-color: var(--sp-ink);
  --radius-sm: 0px; --radius-md: 2px; --radius-lg: 4px; --radius-xl: 4px; /* 4px ceiling */
  --texture: none;
  --type-display: "Archivo Black", system-ui, sans-serif; --type-body: "Inter", system-ui, sans-serif;
  --type-mono: "IBM Plex Mono", ui-monospace, monospace;
  --motion-character: 0.6;
  --sp-ink: oklch(0.18 0.015 280);                 /* near-black: borders, shadows, text */
  --sp-accent-1: {{BRAND_COLOR}};                  /* slot 1 = brand */
  --sp-accent-2: oklch(0.85 0.17 95);  --sp-accent-3: oklch(0.72 0.19 30);   /* yellow / coral */
  --sp-accent-4: oklch(0.78 0.14 195); --sp-accent-5: oklch(0.70 0.21 330);  /* cyan / magenta */
  --sp-press-offset: 6px;
}
[data-theme="dark"] {
  --surface-1: oklch(0.22 0.02 280); --surface-2: oklch(0.26 0.02 280); --surface-3: oklch(0.30 0.02 280);
  --surface-overlay: oklch(0.24 0.02 280);
  --sp-ink: oklch(0.95 0.01 90);                   /* ink inverts to bone — borders + shadows stay hard */
}
/* Press physics — Button and clickable Card share this */
.sp-press { transition: transform calc(100ms * var(--motion-character)) linear,
            box-shadow calc(100ms * var(--motion-character)) linear; }
.sp-press:hover  { box-shadow: var(--shadow-3); }
.sp-press:active { transform: translate(var(--sp-press-offset), var(--sp-press-offset));
                   box-shadow: none; }             /* the physical push into the page */
```

HARD RULE: shadows are `0`-blur ink offsets at full alpha — a blurred or translucent
shadow anywhere is a defect.

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Archivo Black | Inter | IBM Plex Mono | maximum chunk, clean reading |
| B | Space Grotesk 700 | Space Grotesk 400 | JetBrains Mono | one-family, techier |
| C | Lexend Mega | Public Sans | IBM Plex Mono | widest, poster-like headers |

Display is for headlines and nav wordmarks only — body text never uses the display face.

## Motion character

`--motion-character: 0.6` — everything lands fast and hard. Linear easing is ALLOWED
here, the ONE pack-level exception to the eased-curve rule in
[standards/motion-system.md](standards/motion-system.md): hard UI moves like a stamp, not
a spring. No springs, no bounce, no scroll reveals; transitions cap at ~120ms effective.
Under reduced motion the press swaps to a background darken via `useMotionSafe`.

## Component treatments

| Component | Treatment |
|---|---|
| Button | Accent fill + 3px ink border + `--shadow-2`; `.sp-press` physics; radius-sm |
| Card | Paper fill, 3px border, `--shadow-2`, radius-lg; clickable cards take `.sp-press` |
| Input | `--surface-overlay` fill, 3px border, radius-sm; focus = double outline (see A11y); error swaps border to the danger token at the same 3px |
| Overlay | 3px border, `--shadow-3`, solid scrim `oklch(0 0 0 / 0.5)` — no blur; enters with a 0.6× fade+scale |
| Nav | Flat paper bar with 3px bottom border; active item = accent block behind the label, ink-bordered |

Sticker elements: Badge/chips may rotate ±2–3° with an accent fill and 2px border — max
2 rotated elements per viewport, marketing surfaces only.

## Quiet variant

Data surfaces (tables, long forms, settings): 2px border, `3px 3px 0 0` shadow, neutral
fills only — accents retreat to primary actions and status. Same typography, same radii.
Table rows separate with 1px ink hairlines; the border weight stays on the table frame.

## A11y & performance warnings

- Contrast is naturally strong (ink on paper), but audit every accent fill: `--sp-ink` text passes on all five defaults; white fails on most.
- HARD RULE: the focus ring must differ from decorative borders — focus = double outline (2px brand outline at `outline-offset: 2px`, outside the 3px ink border). A black border alone NEVER signals focus ([standards/accessibility.md](standards/accessibility.md)).
- Cheapest pack after enterprise-clean: zero blur, zero texture — no `prefers-reduced-transparency` concerns.
- The 6px press translate is real movement: keep it off drag handles and virtualized rows.

## Anti-patterns

- Soft, blurred, or alpha shadows (`box-shadow: 0 4px 12px rgba(...)`).
- Radius above 4px, or pill buttons.
- Borders thinner than 3px on interactive elements (quiet variant's 2px is the only exception).
- Gradient fills, accent-on-accent stacking, tinted accents.
- Eased/springy motion, durations above ~200ms, staggered reveals — this pack stamps.
- Sticker rotation on data surfaces, or more than 2 per viewport.

## Suitability

UI: **excellent** for dev-tool marketing, portfolios, and bold campaign products. Admin:
internal-tools only (team dashboards, ops toys) — never customer-facing back office.
Pairs-with: none — neubrutalism diluted reads as costume; run it alone. Never-mix:
`glassmorphism`, `claymorphism`, `neomorphism`, `enterprise-clean`, `minimalism`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/motion-system.md](standards/motion-system.md) · [standards/component-system.md](standards/component-system.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

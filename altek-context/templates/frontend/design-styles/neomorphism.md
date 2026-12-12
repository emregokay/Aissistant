# Style Pack: Neomorphism

## Identity

- Era: 2019 Dribbble soft-UI wave, matured into a niche 2026 concept aesthetic.
- Feel: molded plastic — controls extruded from, or pressed into, one continuous surface.
- Communicates: tactile calm, toy-like focus, single-purpose hardware translated to screen.

## When to choose / when to refuse

| Choose | Refuse |
|---|---|
| Music toys, synth/pedal UIs, timers, single-control gadgets | Admin panels, dashboards, any `admin` profile — refuse outright |
| Concept/portfolio pieces where mood outranks throughput | Forms-heavy or text-dense products (settings, CMS, docs) |
| Small surfaces: ≤1 primary action per screen | Anything a user operates daily for hours |

Be blunt: this style is inherently low-contrast. For an admin tool or text-heavy
product say "neomorphism is the wrong pack" and offer minimalism or flat-material.

## Palette strategy

Monochrome plus one accent. Background, cards, and controls share ONE hue — depth comes
only from the dual shadow, never from fill contrast. `{{BRAND_COLOR}}` is the single
accent, used for the active state, focus ring, and key icon fills. No secondary accent.

## Token recipe

```css
/* src/styles/style-pack.css — Neomorphism */
@theme {
  --surface-1: oklch(0.94 0.012 255);        /* page background */
  --surface-2: oklch(0.94 0.012 255);        /* cards: SAME as bg — shadow makes depth */
  --surface-3: oklch(0.96 0.010 255);        /* rare lifted wells */
  --surface-overlay: oklch(0.95 0.012 255);
  /* Dual soft shadow: light top-left + dark bottom-right, always paired, both soft */
  --shadow-1: -3px -3px 8px rgba(255,255,255,0.90), 3px 3px 8px rgba(163,177,198,0.55);
  --shadow-2: -6px -6px 14px rgba(255,255,255,0.85), 6px 6px 14px rgba(163,177,198,0.60);
  --shadow-3: -10px -10px 24px rgba(255,255,255,0.80), 10px 10px 24px rgba(163,177,198,0.65);
  --blur-surface: 0px;
  --border-w: 1px;                            /* mandatory — see A11y compensations */
  --border-color: oklch(0.85 0.016 255);
  --radius-sm: 16px; --radius-md: 18px; --radius-lg: 20px; --radius-xl: 24px;
  --texture: none;
  --type-display: "Nunito", system-ui, sans-serif;
  --type-body: "Inter", system-ui, sans-serif;
  --type-mono: "JetBrains Mono", monospace;
  --motion-character: 1.0;                    /* subtle — depth changes, no travel */
  --sp-accent: {{BRAND_COLOR}};
  --sp-shadow-pressed: inset 3px 3px 8px rgba(163,177,198,0.60),
                       inset -3px -3px 8px rgba(255,255,255,0.85);
}
[data-theme="dark"] {
  --surface-1: oklch(0.27 0.015 255); --surface-2: oklch(0.27 0.015 255);
  --surface-3: oklch(0.30 0.014 255); --surface-overlay: oklch(0.29 0.015 255);
  --shadow-1: -3px -3px 8px rgba(255,255,255,0.05), 3px 3px 8px rgba(0,0,0,0.55);
  --shadow-2: -6px -6px 14px rgba(255,255,255,0.05), 6px 6px 14px rgba(0,0,0,0.60);
  --shadow-3: -10px -10px 24px rgba(255,255,255,0.04), 10px 10px 24px rgba(0,0,0,0.65);
  --border-color: oklch(0.38 0.016 255);
  --sp-shadow-pressed: inset 3px 3px 8px rgba(0,0,0,0.55),
                       inset -3px -3px 8px rgba(255,255,255,0.05);
}
```

## Typography direction

| Pairing | Display | Body | Mood |
|---|---|---|---|
| Soft Geo (default) | Nunito | Inter | rounded, toy-like |
| Studio Dial | Sora | Inter | technical gadget |
| Quiet Mono | Space Grotesk | IBM Plex Sans | concept-piece cool |

## Motion character

`--motion-character: 1.0` — subtle. State changes swap shadow depth (extruded
`--shadow-2` → pressed `--sp-shadow-pressed`) via `transition: box-shadow` at base/200ms.
No translate on press — the illusion is depth, not movement (`standards/motion-system.md`).

## Component treatments

| Component | Treatment |
|---|---|
| Button | Extruded (`--shadow-2`); `:active` and toggled-on use `--sp-shadow-pressed`; accent fill only for the single primary action |
| Card | Extruded `--shadow-2`, radius `--radius-lg`, same fill as background, mandatory `--border-w` border |
| Input | Pressed well (`--sp-shadow-pressed`) + border; label/text sit on the surface, never inside shadow gradient zones |
| Overlay | `--surface-overlay` + `--shadow-3`; scrim `rgba(0,0,0,0.35)` so the overlay separates despite same-hue fill |
| Nav | Flat rail; active item is a pressed well with accent icon — never stack extruded items in a list |

## Quiet variant

Data surfaces (tables, dense forms, long text) abandon the neomorphic feel entirely:
flat `--surface-1` fills, hairline `--border-w`/`--border-color` borders, `--shadow-1`
at most on the outer card. No dual shadows inside a DataTable — ever.

## A11y & performance warnings

This style is inherently low-contrast. The following compensations are MANDATORY, not
advisory — a neomorphic screen that skips any of them fails review.

- HARD RULE: text/icon contrast is computed against the surface fill, never against
  shadow highlights — ≥4.5:1 (AA) enforced with a per-surface contrast check.
- HARD RULE: every interactive element carries the visible `--border-w` /
  `--border-color` border IN ADDITION to its shadows. Shadows alone do not delimit a
  control for low-vision users or in `forced-colors` mode.
- HARD RULE: focus ring is high-contrast and solid — `outline: 2px solid var(--sp-accent);
  outline-offset: 2px` — never a shadow-based focus treatment.
- HARD RULE: never apply this pack to forms-heavy or text-dense surfaces; those screens
  use the quiet variant unconditionally.
- Disabled states need a non-shadow signal: reduced text color + `cursor: not-allowed`
  + `aria-disabled`. A "less extruded" shadow is invisible to most users.
- Pressed vs extruded must also differ by a non-shadow cue on toggles (accent icon or
  label change) — shadow direction alone is not perceivable at small sizes.
- Perf: dual multi-layer `box-shadow` on dozens of nodes is paint-heavy — cap ~20
  shadowed elements per screen; never animate shadows on scroll.

## Anti-patterns

- Colored or elevated card fills ("to help contrast") — that is not neomorphism; switch
  packs instead of hybridizing.
- Dual shadows on table rows, list items, or form fields (quiet variant violation).
- Focus ring rendered as a glow/shadow — greppable: `box-shadow` inside `:focus-visible`.
- Using this pack with the `admin` profile at all.

## Suitability

admin: never — refuse. ui: niche only (toys, concept pieces, single-control gadgets).
Pairs-with: minimalism (quiet variant borrows its flatness). Never-mix: glassmorphism,
neubrutalism, maximalism.

See also: standards/design-tokens.md · standards/design-craft.md ·
standards/motion-system.md · standards/accessibility.md · examples/style-pack-swap.md

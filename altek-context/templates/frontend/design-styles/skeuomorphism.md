# Style Pack: Skeuomorphism

## Identity

- Era: 2026 neo-skeuo revival — iOS-6 material honesty rebuilt on modern flat layouts.
- Feel: instruments and paper — controls you could grab, on pages that stay quiet.
- Communicates: craft, tactility, "this tool has weight"; ideal when the product IS an instrument.

## When to choose / when to refuse

| Choose | Refuse |
|---|---|
| Audio/creative tools (synths, mixers, editors) | Generic SaaS / CRUD products — refuse; the metaphor has nothing to attach to |
| Learning UIs, playful education, kids' products | Data-dense admin panels |
| Products with a real physical analog (camera, deck, ledger) | Content sites where chrome distracts from reading |

The 2026 rule: realistic material cues live on INTERACTIVE affordances ONLY — switches,
dials, sliders, cards-as-paper. Layout, nav, and typography stay modern and flat.

## Palette strategy

Warm neutrals (paper, brass-tinged grays) as the field; `{{BRAND_COLOR}}` reserved for
engaged states (lit LED, active toggle). Material gradients come from tokens only.

## Token recipe

```css
/* src/styles/style-pack.css — Skeuomorphism */
@theme {
  --surface-1: oklch(0.97 0.008 85);          /* warm paper field */
  --surface-2: oklch(0.99 0.005 85);          /* card-as-paper sheet */
  --surface-3: oklch(0.93 0.010 85);          /* recessed tray/well */
  --surface-overlay: oklch(0.99 0.004 85);
  /* Single global light source, top-center → shadows fall straight down */
  --shadow-1: 0 1px 2px rgba(62,48,30,0.18);
  --shadow-2: 0 3px 8px rgba(62,48,30,0.16), 0 1px 2px rgba(62,48,30,0.12);
  --shadow-3: 0 12px 28px rgba(62,48,30,0.20), 0 2px 6px rgba(62,48,30,0.10);
  --blur-surface: 0px;
  --border-w: 1px;
  --border-color: oklch(0.84 0.014 85);
  --radius-sm: 6px;                            /* machined button edge */
  --radius-md: 10px;
  --radius-lg: 14px;                           /* paper card corner */
  --radius-xl: 999px;                          /* knobs, toggles: true circles/pills */
  --texture: url("/textures/paper-grain.svg"); /* overlay at 4–8% opacity, never more */
  --type-display: "Fraunces", "New York", ui-serif, serif;
  --type-body: -apple-system, "SF Pro Text", "Inter", system-ui, sans-serif;
  --type-mono: "JetBrains Mono", monospace;
  --motion-character: 1.1;                     /* physical easing — things have mass */
  --sp-metal: linear-gradient(180deg, #f7f6f3 0%, #ddd9d2 47%, #c9c4bb 53%, #edeae5 100%);
  --sp-knob-face: radial-gradient(circle at 50% 32%, #fbfaf8 0%, #d9d4cc 68%, #b9b3a9 100%);
  --sp-notch: oklch(0.35 0.02 85);             /* knob position indicator */
  --sp-led: {{BRAND_COLOR}};
}
[data-theme="dark"] {
  --surface-1: oklch(0.24 0.010 85); --surface-2: oklch(0.28 0.010 85);
  --surface-3: oklch(0.21 0.010 85); --surface-overlay: oklch(0.29 0.010 85);
  --shadow-1: 0 1px 2px rgba(0,0,0,0.50);
  --shadow-2: 0 3px 8px rgba(0,0,0,0.45), 0 1px 2px rgba(0,0,0,0.35);
  --shadow-3: 0 12px 28px rgba(0,0,0,0.55), 0 2px 6px rgba(0,0,0,0.30);
  --border-color: oklch(0.38 0.012 85);
  --sp-metal: linear-gradient(180deg, #4a4640 0%, #35322d 47%, #292622 53%, #403c37 100%);
  --sp-knob-face: radial-gradient(circle at 50% 32%, #55504a 0%, #38342f 68%, #26231f 100%);
  --sp-notch: oklch(0.85 0.02 85);
}
```

HARD RULE: one global light source, top-center. Every shadow falls straight down
(`0 Ypx`), every inner highlight sits on the top edge — two lights collapse the illusion.

## Typography direction

| Pairing | Display | Body | Mood |
|---|---|---|---|
| Warm Editorial (default) | Fraunces | SF-like system stack | New York-ish serif warmth |
| Paper Ledger | Literata | Public Sans | archival, bookish |
| Machined | Source Serif 4 | Inter | precise instrument panel |

## Motion character

`--motion-character: 1.1`, physical easing: controls have mass. Knobs rotate with
`spring.gentle`; toggles travel their full track with slight overshoot; paper cards lift
(`--shadow-2` → `--shadow-3`, translateY -2px). Nothing teleports (`standards/motion-system.md`).

## Component treatments

| Component | Treatment |
|---|---|
| Button | `--sp-metal` fill, top inner highlight, `:active` compresses (shadow-2 → shadow-1, translateY 1px) |
| Card | Paper sheet: `--surface-2`, `--radius-lg`, `--texture` overlay at 5%, straight-down `--shadow-2` |
| Input | Recessed well: `--surface-3` + inset top shadow `inset 0 2px 3px rgba(62,48,30,0.12)`; flat modern label |
| Overlay | Flat modern sheet on `--surface-overlay` + `--shadow-3` — overlays are NOT material objects |
| Nav | Fully flat/modern; active item gets a small `--sp-led` engaged dot, nothing more |

Tactile controls (the core): knob = `--sp-knob-face` radial gradient + `--sp-notch`
indicator, rotation mapped to value; toggle = pill track whose thumb travels and casts
`--shadow-1` (depth + travel, both).

## Quiet variant

Data surfaces go flat: `--surface-1/2` fills, hairline borders, `--shadow-1` max,
`--texture: none`, zero gradients. Tables and long forms read as a modern flat product;
material returns only on the interactive controls embedded in them.

## A11y & performance warnings

- States never rely on lighting alone: engaged = `--sp-led` color + `aria-pressed`;
  knob values need a visible numeric readout.
- Texture overlays sit behind text at ≤8% opacity and never reduce measured text
  contrast below 4.5:1 (`standards/accessibility.md`).
- Focus ring: solid 2px `{{BRAND_COLOR}}` outline, outside the material edge.
- Perf: gradients + texture are paint-costly — texture on Card and page background
  only; never on table rows; never animate gradient stops (rotate/translate instead).

## Anti-patterns

- Material treatment on static/layout surfaces (skeuomorphic nav bars, textured modals).
- Two light directions on one screen — greppable: any `box-shadow` with a non-zero
  X offset.
- Photorealistic textures above 8% opacity, leather/wood clichés.
- Applying the pack to a generic SaaS CRUD product "for personality".

## Suitability

admin: no (quiet variant only would remain — pointless). ui: yes, for instrument-like
and learning products. Pairs-with: editorial-big-type (paper affinity), minimalism.
Never-mix: glassmorphism, retro-y2k, neomorphism.

See also: standards/design-tokens.md · standards/design-craft.md ·
standards/motion-system.md · standards/accessibility.md · examples/style-pack-swap.md

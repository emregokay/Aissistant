# Style Pack: Calm Console

## Identity

Era: operations consoles of 2024–2026 (Linear's warm-grey refresh, Vercel Geist, Supabase Studio, Grafana's 2026 refresh).
Feel: a quiet desk: near-neutral greys, hairline structure, ink actions, one brand mark for state. Communicates: nothing
on screen is loud unless it matters, so a red mark always means risk.

## When to choose / when to refuse

Choose: admin consoles whose screens carry semantic colour (security, monitoring, compliance, incident queues); panels
used by operators who are not specialists; any product whose brand hue sits within 30° of the danger hue. Refuse:
marketing, storefront and other brand-led surfaces; a product whose buyer expects brand-filled actions
(`enterprise-clean`).

## Palette strategy

- Neutrals: one ramp derived from the brand's ink, OKLCH chroma ≤ 0.006, its slight warm or cool cast taken from that
  ink. The shell sits on the canvas colour, never on a contrasting slab.
- Actions are ink: the primary button is `--fg` on light and the light ink on dark; secondary is surface plus hairline.
- The brand marks state: the active navigation icon, the selected tab's underline, a switch's on state, the current
  step. It is never a surface, a heading, a rule or a primary fill.
- One interaction colour carries links, the focus ring and a selected row's line: the brand's hue deepened to a tile,
  at least 0.07 from danger in OKLab, 4.5:1 for words on every ground, 3:1 for the ring and the line.
- Selection is neutral: a grey tint, 1.2:1 on the surface, and a 2 px leading line in the interaction colour.
- Severity has four steps and health its own green; unknown is grey, never green. Charts lead with the brand's mark as
  their first series and a blue second; a status colour never becomes a series.

HARD RULE: a colour appears only where it carries one of the meanings this section names.
HARD RULE: text never takes the brand colour unless it measures 4.5:1; the brand mark is non-text and measures 3:1 on
the surface it sits on.

## Token recipe

`{{THEME_MODE}}` — if `light` or `dark`, delete the unused block at instantiation. Hex values are the ones measured in
the reference build; a project with another ink recomputes them on the same lightness steps.

```css
/* src/styles/style-pack.css — Calm Console */
:root {
  --surface-1: #FFFFFF;          /* base: content, panels */
  --surface-2: #F9F9F8;          /* canvas and shell */
  --surface-3: #F4F4F2;          /* inset: table head, hovered row, segment track */
  --surface-overlay: #FFFFFF;
  --shadow-1: none;              /* panels are drawn by the hairline alone */
  --shadow-2: 0 1px 2px rgb(25 24 22 / 0.06);
  --shadow-3: 0 12px 32px -8px rgb(25 24 22 / 0.20), 0 2px 6px rgb(25 24 22 / 0.06);
  --blur-surface: 0;
  --border-w: 1px;
  --border-color: #E6E5E1;
  --radius-sm: 6px; --radius-md: 8px; --radius-lg: 8px; --radius-xl: 12px;
  --texture: none;
  --type-display: "Inter", system-ui, sans-serif;
  --type-body: "Inter", system-ui, sans-serif;
  --type-mono: "JetBrains Mono", ui-monospace, monospace;
  --motion-character: 0.9;
  --sp-selected: #ECEBE8;        /* pressed, selected row */
  --sp-interaction: #A94F24; --sp-select-edge: #A94F24;  /* 4.60:1 on --sp-selected, 0.071 from danger */
  --sp-border-input: #8F8B84;    /* 3.39:1 on white: a field's edge is non-text contrast */
  --sp-row: 40px; --sp-row-dense: 32px; --sp-control: 32px; --sp-shell: 232px; --sp-rail: 56px;
}
[data-theme="dark"] {
  --surface-1: #1A1918; --surface-2: #131211; --surface-3: #211F1E; --surface-overlay: #211F1E;
  --border-color: #2B2927;
  --shadow-2: 0 1px 2px rgb(0 0 0 / 0.40);
  --shadow-3: 0 16px 40px -8px rgb(0 0 0 / 0.60), 0 2px 8px rgb(0 0 0 / 0.40);
  --sp-selected: #2A2826; --sp-interaction: #D5774D; --sp-select-edge: #D5774D;  /* 4.60:1, 0.087 from danger */
  --sp-border-input: #75716A;    /* 3.62:1 on #1A1918 */
}
```

## Typography direction (pick ONE at instantiation)

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Inter, −0.012em at 20 px and up | Inter 14/20; `tnum` in tables | JetBrains Mono | the company's one Inter: the variable `wght` axis only, no optical size, no stylistic sets; codes and IDs whose characters can be confused (I, l, 1; O, 0) are set in JetBrains Mono |
| B | IBM Plex Sans 600 | IBM Plex Sans | IBM Plex Mono | more distinctive; verify tabular figures before choosing |
| C | Geist | Geist | Geist Mono | Turkish glyph coverage (unverified) |

Scale 12 · 13 (table) · 14 (body) · 16 · 20 (page title) · 28 (figure); weights 400/500/600. Labels and table headers in
sentence case: no uppercase eyebrows.

## Motion character

`--motion-character: 0.9`. Motion explains a change: overlays, drawers, a row leaving a list. A skeleton's sheen runs
1.6 s, turns static after 5 s (WCAG 2.2.2) and under reduced motion.

## Component treatments

| Component | Treatment |
|---|---|
| Button | Primary: ink fill, label in the surface colour. Secondary: `--surface-1` and a strong hairline. Ghost: text only. Radius-sm, height `--sp-control`; no brand fill, no gradient |
| Card | `--surface-1`, hairline, no shadow, radius-md; a 48 px header row over a rule, 16 px body; no icon tile, no eyebrow |
| Input | `--surface-1`, 1 px `--sp-border-input`, radius-sm, height `--sp-control`; focus a 2 px outline in the interaction colour; error a danger border plus a message under the field |
| Overlay | `--surface-overlay`, `--shadow-3`, radius-xl, hairline; scrim ink at 32 % (55 % dark); a row's detail opens as a drawer from the right |
| Nav | Shell on `--surface-2`, `--sp-shell` wide, `--sp-rail` collapsed; group titles 12 px; active item raised to `--surface-1` with a 2 px leading bar in the brand's vermilion (the state mark, 3:1 on the row); no count badge |

## Quiet variant

The base is the quiet variant. Tables: `--sp-row` rows (`--sp-row-dense` on request), sentence-case 12 px headers on
`--surface-3`, hairline rules, no zebra. Filters: one row of chips. Figures: one bordered strip of at most four, not
a grid of cards.

## A11y & performance warnings

- Measured on the reference build: body text 17.7:1, secondary 7.2:1, subtle 4.86:1 on its hardest ground; dark 14.6,
  7.5, 4.98. Re-measure on any ink change.
- The brand mark at 3.33:1 is non-text only. A severity mark also carries a shape (how many of four bars are filled)
  and its word, so colour is never the only cue.
- The interaction colour reads 4.60:1 on the selected tint in both themes (a selected row's line, WCAG 1.4.11) and
  5.48:1 on white; against the body text 3.24:1 (2.66:1 dark), so a link inside a sentence is underlined.
- Hover, where the lane allows it, is a background tone under `(hover: hover)` and never the only cue.
- No blur and no texture: the cheapest pack after `minimalism`.

## Anti-patterns

- A dark sidebar slab under a light content area; a teal or navy that is nobody's brand.
- Uppercase micro-labels above every value; tinted icon tiles on figures; a card holding one number and air.
- Brand-filled primary buttons when the brand sits near the danger hue; a link or a focus ring in the brand's vermilion
  itself or in the error colour (beside red severity marks it reads as an alarm); a selected row told by its tint alone.
- Shadows on panels, zebra rows plus rules, radius above 12 px, a fifth figure in the strip.

## Suitability

Admin: excellent for semantic-colour consoles, good for any back office. UI: logged-in product surfaces only.
Pairs-with: `bento-modernism` (dashboard zone). Never-mix: `glassmorphism`, `liquid-glass`, `neomorphism`,
`claymorphism`, `neubrutalism`, `maximalism`, `retro-y2k`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/motion-system.md](standards/motion-system.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

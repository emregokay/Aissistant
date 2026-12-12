# Style Pack: Minimalism

## Identity

Era: timeless — Swiss typography through modern SaaS (Vercel/Notion lineage). Feel:
whitespace does the layout, type does the hierarchy, almost nothing else exists.
Communicates: confidence, focus, "we removed everything that wasn't the product".

## When to choose / when to refuse

Choose: SaaS products, dev tools, content-forward apps, docs — anywhere reading and focus
dominate. Refuse: maximal or ornament-driven brands, campaign pages, products that need
visual warmth (see `claymorphism`/`flat-material`).

## Palette strategy

Near-monochrome: white/near-white surfaces, near-black text, one accent from the
`{{BRAND_COLOR}}` ramp ([standards/design-tokens.md](standards/design-tokens.md)).

HARD RULE: ≤2 accent-color uses per view (e.g. one primary action + one active indicator).
A third accent use means the hierarchy is wrong — fix it with type or space, not color.

## Token recipe

`{{THEME_MODE}}` — if `light` or `dark`, delete the unused block at instantiation.

```css
/* src/styles/style-pack.css — Minimalism */
:root {
  --surface-1: oklch(1 0 0);
  --surface-2: oklch(0.985 0.002 250);   /* steps nearly invisible — space separates */
  --surface-3: oklch(0.97 0.003 250);
  --surface-overlay: oklch(1 0 0);
  --shadow-1: 0 2px 8px oklch(0 0 0 / 0.06);
  --shadow-2: var(--shadow-1);           /* ONE elevation level */
  --shadow-3: var(--shadow-1);           /* overlays separate via scrim, not depth */
  --blur-surface: 0;
  --border-w: 1px;
  --border-color: oklch(0.93 0.002 250); /* functional borders only: inputs, table rules */
  --radius-sm: 4px; --radius-md: 6px; --radius-lg: 8px; --radius-xl: 12px;
  --texture: none;
  --type-display: "Newsreader", Georgia, serif;
  --type-body: "Inter", system-ui, sans-serif;
  --type-mono: "JetBrains Mono", ui-monospace, monospace;
  --motion-character: 0.9;               /* fast, subtle */
  --sp-block-gap: 24px;                  /* gap between sibling blocks */
  --sp-section-gap: 32px;                /* gap between sections */
}
[data-theme="dark"] {
  --surface-1: oklch(0.16 0.004 250);
  --surface-2: oklch(0.185 0.005 250);
  --surface-3: oklch(0.21 0.005 250);
  --surface-overlay: oklch(0.19 0.005 250);
  --border-color: oklch(0.29 0.006 250);
  --shadow-1: 0 2px 8px oklch(0 0 0 / 0.45); /* shadows read poorly on dark — surface steps carry more */
  --shadow-2: var(--shadow-1);
  --shadow-3: var(--shadow-1);
}
```

HARD RULE: surfaces are separated by space (`--sp-block-gap`/`--sp-section-gap`), not
lines — Card and section containers render borderless outside the quiet variant.

## Typography direction (pick ONE at instantiation)

Type carries the hierarchy: use one step LARGER scale ratio than the
[standards/design-craft.md](standards/design-craft.md) default; display sizes jump ≥1.5×
body. Weight range narrow (400/500/650) — size and space differentiate, not boldness.

| Pairing | Display | Body | Mono | Notes |
|---|---|---|---|---|
| A (default) | Newsreader | Inter | JetBrains Mono | editorial serif headings |
| B | Fraunces | Source Sans 3 | Source Code Pro | warmer, literary |
| C | Instrument Serif | Geist | Geist Mono | sharper, gallery tone |

## Motion character

`--motion-character: 0.9` — everything slightly faster than base
([standards/motion-system.md](standards/motion-system.md)). Motion is nearly invisible:
fades and ≤16px translates; no springs on entrances, no scroll-driven theatrics; stagger
only on first mount of list views.

## Component treatments

| Component | Treatment |
|---|---|
| Button | Primary = solid near-black (dark: near-white) fill, radius-md; accent fill only when it is one of the view's ≤2 accent uses; secondary = hairline border |
| Card | Borderless, no shadow, same fill as page — bounded by `--sp-block-gap` and a heading |
| Input | Hairline full border (functional), radius-sm; focus = 2px accent outline |
| Overlay | `--surface-overlay` + the single `--shadow-1` + scrim `oklch(0 0 0 / 0.45)`, radius-xl |
| Nav | Text-only; active = full-weight `--fg`, inactive = `--fg-muted`; no fills, no bars |

## Quiet variant

Data-dense surfaces get structure back: hairline row separators and form-field rules
return, gaps compress 24/32 → 12/16, and the type scale drops to the design-craft default
ratio. The accent budget still applies. Whitespace-only separation on a 40-row table is
unreadable — the quiet variant is not optional there.

## A11y & performance warnings

- Contrast is easy (near-white vs near-black) — the risk is **affordance**, not contrast.

HARD RULE: primary actions keep a solid fill and interactive elements are identifiable by
more than position or whitespace — links in body text stay underlined; icon-only controls
get visible hover/focus states.

- Ghost-everything drift: if every control is borderless text, users cannot find the verbs. Audit each view: one obvious primary action.
- Zero blur, zero texture, one shadow — cheapest pack alongside `enterprise-clean`.

## Anti-patterns

- A third accent use in one view (`grep` the view for `--brand` usages).
- Adding borders/shadows back to Card outside the quiet variant "for definition".
- Center-aligning body text or letter-spacing lowercase body copy.
- Compensating for missing hierarchy with boldness instead of size/space.

## Suitability

Admin: good — but the quiet variant does the work; if every surface is a table, prefer
`enterprise-clean`. UI: excellent for SaaS, dev tools, content. Pairs-with:
`editorial-big-type` (content zones), `glassmorphism` (shell overlays only, per catalog
mixing rule). Never-mix: `maximalism`, `retro-y2k`, `claymorphism`, `neubrutalism`.

See also: [standards/design-tokens.md](standards/design-tokens.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/motion-system.md](standards/motion-system.md) · [standards/component-system.md](standards/component-system.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

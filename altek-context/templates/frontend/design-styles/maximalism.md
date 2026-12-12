# Style Pack: Maximalism

## Identity

- Era: 2024–2026 anti-minimal collage wave — fashion drops, festival sites, zine energy.
- Feel: loud on purpose — layered patterns, clashing color, stickers, overlap.
- Communicates: personality over polish; the brand shouts and means it.

## When to choose / when to refuse

| Choose | Refuse |
|---|---|
| Fashion, events, festivals, campaign microsites | Admin panels — never, no exceptions |
| Artist/label pages, drop announcements, lookbooks | Daily-use tools of any kind — never |
| Short-lived, high-emotion `ui` surfaces | Anything with tables, settings, or long reading |

Maximalism is a campaign costume, not a product wardrobe. If the product is used more
than a few minutes at a time, refuse and point at editorial-big-type or bento-modernism.

## Palette strategy

Clashing-on-purpose, but token-driven: EXACTLY 5 accent slots and 2 pattern tokens —
no sixth color, no inline hex. `{{BRAND_COLOR}}` is slot 1; slots 2–5 vibrate against
it (complement, split-complement, acid neutral, one dark). Every accent combination
used anywhere must appear in the `## Measured contrast` table.

## Token recipe

```css
/* src/styles/style-pack.css — Maximalism */
@theme {
  --surface-1: oklch(0.97 0.015 95);           /* warm off-white field */
  --surface-2: oklch(1 0 0);
  --surface-3: oklch(0.93 0.03 95);
  --surface-overlay: oklch(1 0 0);
  --shadow-1: 2px 2px 0 oklch(0.2 0.02 95);    /* hard shadows, no blur */
  --shadow-2: 4px 4px 0 oklch(0.2 0.02 95);
  --shadow-3: 8px 8px 0 oklch(0.2 0.02 95);
  --blur-surface: 0px;
  --border-w: 2px;                              /* thick borders are structural here */
  --border-color: oklch(0.2 0.02 95);
  --radius-sm: 4px; --radius-md: 8px; --radius-lg: 16px; --radius-xl: 999px;
  --texture: none;                              /* patterns are placed, not global */
  --type-display: "Editorial New", "Playfair Display", serif;
  --type-body: "Space Grotesk", system-ui, sans-serif;
  --type-mono: "IBM Plex Mono", monospace;
  --motion-character: 1.2;                      /* playful */
  --sp-accent-1: {{BRAND_COLOR}};
  --sp-accent-2: oklch(0.68 0.21 25);           /* hot coral */
  --sp-accent-3: oklch(0.88 0.17 100);          /* acid yellow */
  --sp-accent-4: oklch(0.55 0.22 300);          /* violet */
  --sp-accent-5: oklch(0.30 0.05 260);          /* ink navy */
  --sp-pattern-1: url("/patterns/checker.svg");
  --sp-pattern-2: url("/patterns/wavy-stripes.svg");
}
[data-theme="dark"] {
  --surface-1: oklch(0.18 0.02 285); --surface-2: oklch(0.22 0.02 285);
  --surface-3: oklch(0.26 0.03 285); --surface-overlay: oklch(0.22 0.02 285);
  --shadow-1: 2px 2px 0 oklch(0.95 0.02 95);
  --shadow-2: 4px 4px 0 oklch(0.95 0.02 95);
  --shadow-3: 8px 8px 0 oklch(0.95 0.02 95);
  --border-color: oklch(0.95 0.02 95);
  --sp-accent-5: oklch(0.92 0.03 95);           /* ink flips to paper */
}
```

## Typography direction

Mixed type personalities in ONE view are allowed here — this is the only pack where
display serif + grotesque + mono may share a screen (mono for captions/stickers only).

| Pairing | Display | Body | Mono accent |
|---|---|---|---|
| Zine (default) | Editorial New / Playfair | Space Grotesk | IBM Plex Mono |
| Poster | Clash Display | Archivo | Space Mono |
| Couture | GT Sectra-like serif | Neue Haas-like grotesque | JetBrains Mono |

## Motion character

`--motion-character: 1.2`, playful. Wiggle/rotate micro-motion allowed at ≤3° rotation
(hover stickers, badge entrances); hard-shadow offset shifts on press (4px → 2px).
Staggers lean on 50ms/item but keep ≤400ms total, first mount only (`standards/motion-system.md`).

## Component treatments

| Component | Treatment |
|---|---|
| Button | Thick `--border-w` border + `--shadow-2` hard shadow; press translates into the shadow; each CTA may take a different accent slot |
| Card | Collage member: overlap via sanctioned negative margins (`-mt-4`/`-ml-6` scale, by rule not by eye), optional `--sp-pattern-*` header band, thick border |
| Input | Calm inside the noise: `--surface-2`, thick border, NO pattern, NO accent fill — accent appears only on `:focus` border |
| Overlay | `--surface-overlay`, thick border, `--shadow-3`; a single sticker/badge element allowed in the header |
| Nav | Marquee-energy allowed visually (pattern band) but structure stays fixed; active link = accent underline 4px, ≤2 accents in the nav total |

Stickers/badges: white-bordered (3px), rotated (-3°..3°) chips; duotone imagery maps
photos to `--sp-accent-1` + `--sp-accent-5` via CSS filters or SVG.

## Quiet variant

MANDATORY. Data surfaces (tables, forms, checkout, account) drop to ONE accent
(`--sp-accent-1`) + neutral surfaces: patterns off, hard shadows replaced by
`0 1px 2px rgba(0,0,0,0.1)`, borders 1px, single type family. The collage stops
where the user starts entering data — no exceptions.

## A11y & performance warnings

- HARD RULE: pattern-behind-text is forbidden. Patterns live in dedicated bands,
  borders, and image areas; any text block sits on a plain surface.
- HARD RULE: every colour combination the pack uses (accent-on-surface and accent-on-accent)
  gets a row in this doc's `## Measured contrast` table; an unlisted pair is unusable.
- Repeat: data surfaces use the quiet variant — 1 accent, neutral surfaces, no patterns.
- Motion ≤3° rotation, honors `useMotionSafe`; no infinite wiggle loops.
- Perf: pattern SVGs ≤4KB each, served inline-once; duotone via `filter` not canvas;
  hard shadows are cheap — blurred glows are not part of this pack.

## Anti-patterns

- A sixth accent or any inline hex — greppable: `#[0-9a-fA-F]{3,8}` outside style-pack.css.
- Pattern or duotone treatment on a form, table, or drawer (quiet-variant violation).
- Overlap by eyeballing arbitrary negative margins outside the sanctioned scale.
- Mixed type stacks carried into body copy (mono is caption/sticker only).
- Shipping this pack on an admin profile or daily-use tool "because the brand is fun".

## Suitability

admin: never. ui: campaign/fashion/events surfaces only, ideally time-boxed. Pairs-with:
editorial-big-type. Never-mix: minimalism, enterprise-clean, neomorphism, glassmorphism.

See also: standards/design-tokens.md · standards/design-craft.md ·
standards/motion-system.md · standards/accessibility.md · examples/style-pack-swap.md

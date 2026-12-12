# Style Pack: Retro-Y2K

## Identity

- Era: 1998–2003 web optimism (chrome, pixels, glow) replayed with 2026 discipline.
- Feel: liquid metal and CRT shine — nostalgic, hyper, slightly unserious.
- Communicates: internet-native playfulness; a brand in on the joke.

## When to choose / when to refuse

| Choose | Refuse |
|---|---|
| Campaign microsites, product-drop landings | Admin/B2B products — never, full stop |
| Music/gaming/streetwear audiences | Anything with forms beyond an email capture |
| Nostalgia-driven marketing moments | Long-form reading, docs, dashboards |

Campaign and landing surfaces ONLY. Asked for a Y2K admin panel? Say bluntly it does
not exist in this kit — enterprise-clean or flat-material for the tool, Y2K for marketing.

## Palette strategy

Saturated gradient fields (violet→cyan, pink→orange); chrome/silver as neutral.
`{{BRAND_COLOR}}` seeds gradients + glow; `--sp-chrome` silver stops carry a subtle
hue shift, never flat gray.

## Token recipe

```css
/* src/styles/style-pack.css — Retro-Y2K */
@theme {
  --surface-1: oklch(0.96 0.02 300);            /* pale violet field */
  --surface-2: oklch(0.99 0.01 300);
  --surface-3: oklch(0.92 0.04 300);
  --surface-overlay: oklch(0.99 0.01 300);
  --shadow-1: 2px 2px 0 rgba(20,10,40,0.9);     /* sticker hard shadow */
  --shadow-2: 4px 4px 0 rgba(20,10,40,0.9);
  --shadow-3: 0 12px 32px rgba(120,60,220,0.35);/* soft glow lift for overlays */
  --blur-surface: 0px;
  --border-w: 1.5px;
  --border-color: oklch(0.30 0.06 300);
  --radius-sm: 2px;                              /* sharp… */
  --radius-md: 8px;
  --radius-lg: 16px;
  --radius-xl: 999px;                            /* …to full pill — the Y2K mix */
  --texture: none;
  --type-display: "Pixelify Sans", "VT323", monospace; /* bitmap accent — labels only */
  --type-body: "Inter", system-ui, sans-serif;         /* body stays modern */
  --type-mono: "VT323", monospace;
  --motion-character: 1.1;
  --sp-chrome: linear-gradient(175deg, #ffffff 0%, #c9d4e2 22%, #8fa2ba 45%,
               #eaf2fc 52%, #7e93ab 70%, #f4f9ff 100%);
  --sp-gradient-bg: linear-gradient(160deg, {{BRAND_COLOR}} 0%,
                    oklch(0.75 0.16 200) 55%, oklch(0.85 0.12 330) 100%);
  --sp-glow: 0 0 6px rgba(160,90,255,0.8), 0 0 18px rgba(160,90,255,0.45);
  --sp-sticker-outline: 3px;                     /* white outline width on sticker icons */
}
[data-theme="dark"] {
  --surface-1: oklch(0.16 0.04 300); --surface-2: oklch(0.21 0.04 300);
  --surface-3: oklch(0.26 0.05 300); --surface-overlay: oklch(0.21 0.04 300);
  --shadow-1: 2px 2px 0 rgba(0,0,0,0.9); --shadow-2: 4px 4px 0 rgba(0,0,0,0.9);
  --shadow-3: 0 12px 32px rgba(160,90,255,0.45);
  --border-color: oklch(0.85 0.04 300);
  --sp-glow: 0 0 8px rgba(180,120,255,0.9), 0 0 24px rgba(180,120,255,0.55);
}
```

## Typography direction

| Pairing | Display/labels (bitmap = labels ONLY) | Body (stays modern) | Mood |
|---|---|---|---|
| Cyber Chrome (default) | Pixelify Sans | Inter | classic Y2K |
| Terminal Pop | VT323 | Space Grotesk | CRT hacker |
| Liquid | Chrome-gradient display sans (e.g. Archivo Black + `--sp-chrome` clip) | Inter | metal poster |

## Motion character

`--motion-character: 1.1`. Homage motion — marquee or blink — STRICTLY ≤1 per page,
pausable (visible control), removed under `useMotionSafe`. Otherwise
`standards/motion-system.md` applies: hover glow via opacity crossfade (never animate
`text-shadow`), stickers pop with `spring.snappy`. Cursor effects (trail/sparkle):
optional, desktop-only, only when reduced motion is off, never over interactive hit areas.

## Component treatments

| Component | Treatment |
|---|---|
| Button | Pill radius, `--sp-chrome` fill with dark text, hard `--shadow-1`; primary CTA may add `--sp-glow` on hover |
| Card | `--surface-2` on the gradient field, sharp `--radius-sm` corners OR full pill — never mid-values on the same card |
| Input | Plain modern field (`--surface-2`, 1.5px border, radius-md); Y2K styling stays OFF inputs entirely |
| Overlay | `--surface-overlay` + `--shadow-3` glow lift; chrome border top band allowed; body content stays flat |
| Nav | Sticker-logo left (white `--sp-sticker-outline` + hard shadow), pill links; active link gets glow underline |

Sticker icons: lucide glyph on a filled circle, white `--sp-sticker-outline`, hard
`--shadow-1`, optional ≤3° rotation. Gradient headlines: `--sp-chrome` + `background-clip: text`.

## Quiet variant

Near-flat: gradient background drops to solid `--surface-1`, glow off, chrome only on
small accents (logo, one CTA). Every data, account, and form surface uses the quiet
variant. Body text never sits directly on `--sp-gradient-bg`.

## A11y & performance warnings

- HARD RULE: glow never carries meaning — state changes always pair glow with a color,
  label, or icon change (`standards/accessibility.md`).
- HARD RULE: gradient-clipped text ships a solid fallback `color` before
  `background-clip: text` — unsupported browsers and forced-colors mode still render text.
- HARD RULE: bitmap/pixel fonts render at ≥14px, labels only, never body copy or form
  fields; contrast measured like any text (≥4.5:1).
- Marquee/blink: ≤1 per page, pausable, removed under reduced motion — a homage budget.
- Perf: gradients and glows are paint-heavy — no glow on scroll-animated elements;
  cursor effects are `pointer-events: none`, rAF-throttled, lazy-loaded.

## Anti-patterns

- Y2K treatment on inputs, tables, or any admin/B2B surface.
- A second marquee/blink, or one without pause — greppable: `marquee`, `animation: blink`.
- Glow as the only hover/focus signal; focus ring must stay a solid 2px outline.
- Pixel font below 14px or used for paragraphs.
- Flat gray chrome (skipping the hue shift) — reads as broken metal, not liquid metal.

## Suitability

admin: never — refuse bluntly. ui: campaign/landing surfaces only. Pairs-with:
maximalism (sticker language, campaign DNA). Never-mix: enterprise-clean, minimalism,
skeuomorphism, glassmorphism.

See also: standards/design-tokens.md · standards/design-craft.md ·
standards/motion-system.md · standards/accessibility.md · examples/style-pack-swap.md

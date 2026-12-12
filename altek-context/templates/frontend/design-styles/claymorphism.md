# Style Pack: Claymorphism

## Identity

- Era: 2021–2023 playful-web wave (edu apps, onboarding illustrations, 3D mascots).
- Feel: soft inflated clay — every surface looks squeezable, toy-like, hand-molded.
- Communicates: friendliness and zero intimidation; the product promises to be easy.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| `ui` profile: playful consumer, kids, education, onboarding-heavy flows | Enterprise admin, dense data tables, regulated/serious domains |
| Brand is illustration- or mascot-led (clay frames 2D/3D art perfectly) | Brand voice is authoritative or technical |
| Few, large, decisive controls per screen | Screens need >8 interactive controls visible at once |

HARD RULE: refuse this pack for enterprise admin. Pair an admin tree with `enterprise-clean` or `flat-material`.

## Palette strategy

Pastel, low saturation, cream base. Derive the ramp by desaturating `{{BRAND_COLOR}}` to chroma ≤0.06 in OKLCH and lifting lightness to 0.90–0.97; shadows are tinted (never gray) using the ramp's hue. Text stays dark — see A11y. One saturated pop (chroma ≈0.15) is allowed for the primary action only.

## Token recipe

```css
/* src/styles/style-pack.css — Claymorphism */
:root {
  --surface-1: oklch(0.97 0.02 90);   /* cream base */
  --surface-2: oklch(0.94 0.03 85);
  --surface-3: oklch(0.91 0.04 80);
  --surface-overlay: oklch(0.97 0.02 90);
  /* dual inset = the clay signature: light top-left inner + dark bottom inner */
  --sp-clay: inset 6px 6px 12px rgba(255, 255, 255, 0.85),
             inset -6px -8px 12px rgba(120, 100, 140, 0.18);
  --shadow-1: var(--sp-clay), 0 10px 20px -8px rgba(120, 100, 140, 0.25);
  --shadow-2: var(--sp-clay), 0 20px 40px -10px rgba(120, 100, 140, 0.30);
  --shadow-3: var(--sp-clay), 0 32px 64px -12px rgba(120, 100, 140, 0.35);
  --blur-surface: 0px;
  --border-w: 0px;  --border-color: transparent;   /* clay has no outlines */
  --radius-sm: 24px; --radius-md: 28px; --radius-lg: 32px; --radius-xl: 40px;
  --texture: none;
  --type-display: "Baloo 2", "Nunito", ui-rounded, ui-sans-serif;
  --type-body: "Nunito", ui-sans-serif, system-ui;
  --type-mono: "JetBrains Mono", ui-monospace, monospace;
  --motion-character: 1.1;
  --sp-clay-well: inset -4px -4px 10px rgba(255, 255, 255, 0.75),
                  inset 5px 6px 10px rgba(120, 100, 140, 0.20); /* pressed-in fields */
}
[data-theme="dark"] {
  --surface-1: oklch(0.28 0.03 300);  --surface-2: oklch(0.32 0.03 300);
  --surface-3: oklch(0.36 0.04 300);  --surface-overlay: oklch(0.30 0.03 300);
  --sp-clay: inset 6px 6px 12px rgba(255, 255, 255, 0.06),
             inset -6px -8px 12px rgba(0, 0, 0, 0.35);
  --shadow-2: var(--sp-clay), 0 20px 40px -10px rgba(0, 0, 0, 0.45);
}
```

## Typography direction

| Pairing | Display | Body | Character |
|---|---|---|---|
| Rounded default | Baloo 2 | Nunito Sans | Chunky, matches the inflated radii |
| Soft geometric | Quicksand | Nunito | Lighter, more grown-up playful |
| Edu/kids | Fredoka | Atkinson Hyperlegible | Maximum readability for young readers |

Display weight ≥600 always — thin strokes read as broken clay.

## Motion character

`--motion-character: 1.1` — bouncy. `spring.gentle` is the pack default even for micro-interactions (see `standards/motion-system.md` for presets). Squash press is the signature:

```tsx
// Fat button press: squash + inner shadow deepen (opacity swap, never a shadow tween)
<m.button whileTap={{ scale: 0.96 }} transition={spring.gentle} className="clay-btn" />
// .clay-btn::after holds the deepened inset at opacity: 0; [data-pressed="true"] → opacity: 1
```

## Component treatments

| Component | Treatment |
|---|---|
| Button | Fat pill: min-height 48px, padding-inline 28px, `--shadow-1`, squash press above |
| Card | Puffed slab: `--surface-1` + `--shadow-2`, generous 24px padding, illustration slot top |
| Input | Pressed-in well: `--sp-clay-well`, `--radius-sm`, no border; 16px min font on mobile |
| Overlay | Clay sheet: `--surface-overlay` + `--shadow-3`; Sheet rounds top corners `--radius-xl` |
| Nav | Floating pill tab bar; active tab = darker clay blob sliding via `layoutId` FLIP |

## Quiet variant (data surfaces)

Tables, forms, settings lists: `--radius-md: 16px`, single soft shadow `0 8px 20px -8px rgba(120,100,140,0.20)` (both insets dropped), same cream palette. Rows separated by background alternation, never by borders.

## A11y & performance warnings

- Pastel contrast trap: text tokens stay dark — body ≥ `oklch(0.30 0.05 285)` on `--surface-1` (≥7:1), secondary ≥ `oklch(0.42 0.04 285)` (≥4.5:1). The pack never lightens the text tokens owned by `standards/design-tokens.md`.
- Focus rings must be high-contrast, not pastel: 3px solid `oklch(0.45 0.20 280)`, offset 2px, outside the surface.
- Touch targets ≥44px (kids audience); triple-shadow stacks are paint-heavy — never on >20 simultaneous elements (virtualize lists, see `standards/performance-budgets.md`).

## Anti-patterns

- Pastel text on pastel background — the #1 clay accessibility failure.
- Radius <20px on hero surfaces (quiet variant excepted) — breaks the inflated language.
- Adding 1px hairline borders — clay is defined by shadow, never by outline.
- Outer drop shadow without the dual inset pair — reads as flat sticker, not clay.
- Tweening `box-shadow` for press states — use the pre-rendered opacity-swap layer.

## Suitability

- Profile fit: `ui` playful consumer / kids / edu / onboarding — yes. `admin` — refuse (HARD RULE above).
- Pairs with: flat 2D/3D illustration systems, `bento-modernism` layout bones.
- Never mix: `enterprise-clean`, `editorial-big-type`, `neubrutalism`, `glassmorphism`.

See also: `standards/design-tokens.md`, `standards/design-craft.md`, `standards/motion-system.md`, `standards/accessibility.md`, `examples/style-pack-swap.md`

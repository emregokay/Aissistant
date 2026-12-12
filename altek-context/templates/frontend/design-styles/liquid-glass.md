# Style Pack: Liquid Glass

Extends the glassmorphism style spec — this file specifies only the deltas. Generating agent: when this style is chosen, merge the glassmorphism Token recipe (as the non-refract baseline) and its guardrails into the emitted `standards/design-language.md` — a generated repo contains exactly one style file.
HARD RULE: every glassmorphism guardrail applies unchanged (fill-alpha bounds, blur 8–24px cap, 1px light border, max 2 glass planes per screen, glass for shell/overlay layers only, body content on `--surface-solid`, text fully opaque, `prefers-reduced-transparency` fallback, never animate `backdrop-filter`, focus rings solid outside the glass border). Link there; never restate values here.

## Identity

- Era: Apple 2025 — the "liquid glass" material language of the visionOS-era HIG.
- Feel: optical and fluid; surfaces behave like curved lenses floating over live content.
- Communicates: premium consumer polish — hardware-grade craft, expensive by default.

## When to choose / when to refuse

| Choose when | Refuse when |
|---|---|
| `ui` profile, premium consumer product (media, devices, fintech app) | Any admin CRUD surface — density and refraction never mix |
| Brand ships rich imagery / gradient backdrops for the glass to refract | Backdrops are flat white or gray (nothing to refract → dead effect) |
| Audience hardware is recent, GPU compositing headroom exists | Low-end or kiosk hardware, battery-critical PWAs |

HARD RULE: refuse this pack for admin CRUD; pair an admin tree with `enterprise-clean` instead.

## Palette strategy

Fills come from the glassmorphism base. The liquid delta is **adaptive tint**: each backdrop section declares `data-tint-h` (its dominant hue, 0–360, chosen at design time — no runtime canvas sampling), and glass elements mix it in via `background: color-mix(in oklch, var(--surface-1), var(--sp-tint) 30%)`.
Accent stays `{{BRAND_COLOR}}`, used at full opacity on solid layers only — never inside a glass fill.

## Token recipe

```css
/* src/styles/style-pack.css — Liquid Glass deltas over the glassmorphism base */
:root {
  --surface-1: rgba(255, 255, 255, 0.55);  --surface-2: rgba(255, 255, 255, 0.62);
  --surface-3: rgba(255, 255, 255, 0.70);  --surface-overlay: rgba(255, 255, 255, 0.72);
  --blur-surface: 20px;                /* glassmorphism 24px cap still applies */
  --border-w: 1px;  --border-color: rgba(255, 255, 255, 0.35);
  /* edge specular — the liquid signature */
  --sp-specular: inset 1px 1px 0 rgba(255, 255, 255, 0.75),
                 inset -1px -1px 0 rgba(15, 23, 42, 0.08);
  --shadow-1: var(--sp-specular), 0 1px 2px rgba(15, 23, 42, 0.06);
  --shadow-2: var(--sp-specular), 0 8px 24px rgba(15, 23, 42, 0.10);
  --shadow-3: var(--sp-specular), 0 24px 64px rgba(15, 23, 42, 0.16);
  --radius-sm: 16px; --radius-md: 20px; --radius-lg: 28px; --radius-xl: 40px; /* squircle language */
  --texture: none;
  --type-display: "Inter Display", ui-sans-serif, system-ui;
  --type-body: "Inter", ui-sans-serif, system-ui;
  --type-mono: "Geist Mono", ui-monospace, monospace;
  --motion-character: 1.2;
  --sp-tint-h: 250;  --sp-tint: oklch(0.92 0.03 var(--sp-tint-h) / 0.35);
  --sp-refract-scale: 12;              /* feDisplacementMap scale; 0 disables */
}
[data-theme="dark"] {
  --surface-1: rgba(17, 25, 40, 0.65);  --surface-2: rgba(17, 25, 40, 0.72);
  --surface-3: rgba(17, 25, 40, 0.80);  --surface-overlay: rgba(17, 25, 40, 0.82);
  --border-color: rgba(255, 255, 255, 0.18);
  --sp-specular: inset 1px 1px 0 rgba(255, 255, 255, 0.28),
                 inset -1px -1px 0 rgba(0, 0, 0, 0.45);
  --sp-tint: oklch(0.35 0.04 var(--sp-tint-h) / 0.40);
}
```

### Refraction (progressive enhancement — Chromium only)

`backdrop-filter: url(#filter)` renders correctly only in Chromium; Safari parses it but paints it wrong. Feature-detect at boot, default OFF; the OFF state IS the glassmorphism recipe — the app must look finished without refraction.

```tsx
// src/lib/theme/refraction.ts — call once at boot
export function detectRefraction(): void {
  const supports = CSS.supports("backdrop-filter", "url(#lg-refract)");
  const isChromium = "chrome" in window;          // engine-gate: Safari false-positives
  const lowEnd = (navigator.hardwareConcurrency ?? 8) <= 4;
  document.documentElement.dataset.refract = supports && isChromium && !lowEnd ? "on" : "off";
}
```

```css
.glass { backdrop-filter: blur(var(--blur-surface)); }        /* baseline for all engines */
[data-refract="on"] .glass-lens { backdrop-filter: blur(var(--blur-surface)) url(#lg-refract); }
```

The `#lg-refract` filter (one `feTurbulence baseFrequency="0.008 0.012"` + `feDisplacementMap scale={var --sp-refract-scale}`) is mounted once as a 0×0 SVG in the app shell (`src/app/GlassDefs.tsx`).

## Typography direction

| Pairing | Display | Body | Character |
|---|---|---|---|
| System-grade (default) | Inter Display | Inter | Closest free stand-in for SF Pro |
| Humanist | Instrument Sans | Inter | Slightly warmer, keeps optical neutrality |
| Geometric | Onest | Geist | Rounder, matches the squircle radii |

## Motion character

`--motion-character: 1.2` — fluid springs. Surfaces use `spring.gentle` scaled by the multiplier; micro-interactions stay on `spring.snappy`. Specular hover sweep: a `::after` gradient strip at `transform: translateX(-120%)` sweeps to `120%` over 200ms `var(--ease-out)` on hover — transform/opacity only, never animate the shadow or `backdrop-filter` (see `standards/motion-system.md`).

## Component treatments

| Component | Treatment |
|---|---|
| Button | Glass pill (`--radius-xl`), specular sweep on hover; pressed = specular inverts (light bottom-right) via opacity swap of a pre-rendered layer |
| Card | Lens card: `--surface-2` + `--shadow-2`; `glass-lens` refraction only if within the 3-element cap |
| Input | Solid field (`--surface-solid`) inside glass panels — never glass-on-glass; text fully opaque |
| Overlay | Modal/Drawer = thickest plane: `--surface-overlay`, `--shadow-3`, `--radius-lg`; counts toward the 2-plane budget |
| Nav | Floating dock: detached glass pill (`--radius-xl`), 16px from viewport edge, active item = solid tint chip |

## Quiet variant (data surfaces)

Tables, forms, long lists: no refraction, no specular sweep; fill alpha raised to 0.92 (near-solid), `--radius-md: 16px`, `--shadow-1` only. Rows never individually glassed — one quiet panel holds the whole table.

## A11y & performance warnings

All glassmorphism warnings apply — see the glassmorphism style spec. Extra, refraction-specific:

- Displacement forces a full backdrop re-render per frame per element. HARD RULE: max 3 `glass-lens` elements per screen; scrolling containers never refract.
- Low-end fallback: `detectRefraction` gates on cores; additionally ship a static pre-blurred backdrop image (`--texture: url(/img/backdrop-static.webp)`) for devices reporting `saveData` or ≤2 cores — zero live blur, screenshot-quality glass illusion.
- `prefers-reduced-transparency` collapses everything to solid surfaces (inherited rule; verify it also zeroes `--sp-refract-scale`).

## Anti-patterns

- Refraction on more than 3 elements, or on any scroll container.
- Shipping Chromium-only refraction without the `[data-refract="off"]` baseline looking finished.
- Animating `backdrop-filter`, `--sp-refract-scale`, or box-shadow for the hover sweep.
- Tinting text or icons with `--sp-tint` — content color never derives from backdrop hue.
- Using this pack on admin CRUD because "it looks premium" — refuse (see Suitability).

## Suitability

- Profile fit: `ui` premium consumer — yes. `admin` — refuse (HARD RULE above).
- Pairs with: `dark-aurora` backdrops (gradient fuel for refraction), `minimalism` content zones.
- Never mix: `neubrutalism`, `claymorphism`, `skeuomorphism`.

See also: the glassmorphism style spec, `standards/design-tokens.md`, `standards/design-craft.md`, `standards/motion-system.md`, `standards/performance-budgets.md`, `examples/style-pack-swap.md`

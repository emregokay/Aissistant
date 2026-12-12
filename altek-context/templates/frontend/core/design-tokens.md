# Design Tokens — Single Source of Truth

Every color, typeface, space, radius, shadow, blur, duration, and z-index resolves to
a token defined in exactly one place:

| Location | Holds | Consumed by |
|---|---|---|
| `src/styles/globals.css` | Tailwind v4 `@theme` + tiers 1–2 | all components (utilities / `var(--…)`) |
| `src/styles/style-pack.css` | style-pack SLOT overrides only (contract below) | the cascade |
| `src/lib/theme/tokens.ts` | JS-side chart palette reader | chart wrappers only |

HARD RULE: No component writes a literal hex, `rgb()`, `oklch()`, px, or ms value — components use semantic utilities or `var(--…)` only.
HARD RULE: Tokens are declared CSS-first in `@theme`. A `tailwind.config.{js,ts}` JS config is deprecated — never create one.

## Three-tier architecture

| Tier | What | May be referenced by |
|---|---|---|
| 1 — Raw palette | OKLCH ramps: `--brand-500`, `--neutral-900`, `--red-500` | tier 2 only |
| 2 — Semantic | `--bg`, `--fg-muted`, `--brand`, `--danger`, `--chart-1..6` + slot set | tier 3, style pack |
| 3 — Component usage | `bg-surface-2`, `text-fg-muted`, `rounded-md` | everything |

HARD RULE: Components never reach into tier 1. A new color need is first promoted to a semantic token, then used.

## Canonical implementation (Tailwind v4 CSS-first)

```css
/* src/styles/globals.css — the ONLY token source */
@import "tailwindcss";
@import "./style-pack.css"; /* slot overrides only — loaded last, cascade wins */

/* ── Tier 1: raw OKLCH ramps. 50–950 steps, constant hue, generated from
      {{BRAND_COLOR}}. Abridged here — full ramps in the real file. ── */
:root {
  --brand-400: oklch(0.68 0.17 294);
  --brand-600: oklch(0.50 0.22 294);
  --neutral-0: oklch(1 0 0);
  --neutral-100: oklch(0.96 0.006 264);
  --neutral-950: oklch(0.14 0.01 264);
  --red-500: oklch(0.58 0.21 27);
}

/* ── Tier 2: semantic tokens — the only names components and packs use ── */
:root {
  color-scheme: light;
  --bg: var(--neutral-100);   --fg: var(--neutral-950);
  --fg-muted: oklch(0.45 0.02 264);
  --brand: var(--brand-600);  --danger: var(--red-500);
  --chart-1: var(--brand-600); /* …--chart-2..6 from offset hues */
}
[data-theme="dark"] {
  color-scheme: dark;
  --bg: var(--neutral-950);   --fg: var(--neutral-0);
  --brand: var(--brand-400);  /* every semantic token re-mapped here */
}

/* ── Tier 3: expose semantics as utilities (bg-bg, text-fg-muted, bg-brand) ── */
@theme inline {
  --color-bg: var(--bg);           --color-fg: var(--fg);
  --color-fg-muted: var(--fg-muted);
  --color-brand: var(--brand);     --color-danger: var(--danger);
  --color-surface-1: var(--surface-1); /* slot pass-throughs, one per slot */
}
@theme {
  /* non-color namespaces; style-pack :root overrides win by cascade */
  --radius-sm: 6px; --radius-md: 10px; --radius-lg: 14px; --radius-xl: 20px;
  --ease-out: cubic-bezier(0.32, 0.72, 0, 1);
}
```

Motion duration/spring values are normative in [standards/motion-system.md](standards/motion-system.md) — this file only hosts the variables.

## Dark mode ({{THEME_MODE}})

- Theme is driven ONLY by `html[data-theme="light" | "dark"]`. Toggling swaps tier-2 values; no component participates.
- `meta[name="theme-color"]` and `color-scheme` stay in sync with the active theme.

HARD RULE: The Tailwind `dark:` variant is forbidden, as is any theme-conditional class (`bg-white`, `text-black`, `bg-gray-*`). Semantic tokens resolve dark mode automatically.

<!-- IF:theme.dark -->
FOUC prevention — a classic, synchronous script FILE loaded from `<head>` before any stylesheet: `<script src="/theme-init.js"></script>`. It lives in `public/`, so Vite copies it as written instead of bundling it; a module script runs too late.

```js
// public/theme-init.js — plain ES5: public/ is not transpiled
(function () {
  try {
    var t = localStorage.getItem("theme");
    if (t !== "light" && t !== "dark")
      t = matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
    document.documentElement.dataset.theme = t;
  } catch (e) {
    document.documentElement.dataset.theme = "light"; // storage blocked: default theme
  }
})();
```

HARD RULE: No inline `<script>` in any HTML entry file (`index.html`). A strict `script-src` CSP refuses it, so the first-paint flash comes back and every load reports a violation. A `'sha256-…'` source is not the fix: it breaks silently the first time the block is edited. `tests/csp-policy.test.ts` reads the HTML entry files and fails on any `<script>` without `src`.
<!-- IF:frontend.profile=admin -->
The preview bench's `preview.html` is an HTML entry file too ([development/preview-bench.md](development/preview-bench.md)).
<!-- /IF -->
<!-- IF:auth.enabled -->
CSP policy: [standards/auth-and-security.md](standards/auth-and-security.md) §CSP.
<!-- /IF -->

Next variant: the script in `app/layout.tsx` (first child of `<head>`, `<html suppressHydrationWarning>`) either carries the middleware's per-request nonce or references the same `/theme-init.js` file. Un-nonced inline code is never allowed.
<!-- /IF -->

## Brand discipline

`--brand` appears ONLY on: primary action, active/selected state, focus ring, one deliberate brand accent per view. Success states use `--success` — the semantic split holds even if values coincide. Decorative brand washes are forbidden.

## Category rules

| Category | Tokens | Rule |
|---|---|---|
| Surface | `--bg`, `--surface-1..3`, `--surface-overlay` | Elevation order bg < 1 < 2 < 3; overlay for modal/drawer/popover fills. |
| Text | `--fg`, `--fg-muted`, `--fg-subtle` | WCAG 2.2 AA contrast guaranteed at token level; measured in [standards/design-language.md](standards/design-language.md) §Measured contrast. |
| Border | `--border-color`, `--border-w` | Slot-owned; components never restyle borders ad hoc. |
| Brand | `--brand`, `--brand-soft` | Brand discipline above. |
| Status | `--success/warning/danger/info` + `-soft` | Semantic; dark mode may lighten tone. |
| Spacing | 4px scale (`--space-*` / Tailwind scale) | Arbitrary values (`p-[7px]`) forbidden; rhythm in [standards/design-craft.md](standards/design-craft.md). |
| Radius | `--radius-sm/md/lg/xl` | Fixed per component type (card=lg, input=md, overlay=xl). |
| Shadow | `--shadow-1..3` | Tied to elevation tier; random shadows forbidden. |
| Motion | `--duration-*`, `--ease-out`, `--motion-character` | Values + usage: [standards/motion-system.md](standards/motion-system.md). |
| Z-index | `--z-sticky: 10 < --z-shell: 20 < --z-dropdown: 40 < --z-launcher: 45 < --z-overlay: 50 < --z-modal: 60 < --z-anchored: 65 < --z-toast: 70` | Fixed ladder; `z-[9999]` forbidden; rules below the table. |
| Content width | `--content-narrow: 40rem`, `--content-default: 72rem`, `--content-full: 100%` | Page-body max-width tiers; the tier per page type is set by the admin page anatomy (standards/page-anatomy.md). |
| Typography | `--type-display/body/mono` + ratio scale | Scale: [standards/design-craft.md](standards/design-craft.md); mobile inputs ≥16px. |
| Focus | `:focus-visible`, chosen by control class ([standards/state-vocabulary.md](standards/state-vocabulary.md)) | Never disabled; never per component. |

- `--z-dropdown` is an in-flow menu that never opens inside a dialog. `--z-anchored` covers every portalled layer anchored to a trigger: dropdown menu, select, combobox list, popover, date picker, tooltip. It sits ABOVE `--z-modal` because any of these can open inside a Drawer or Modal. Below `--z-modal` it would be hidden behind the dialog. On the same rung it would win only by portal append order.
- `--z-shell` is the frame: the sticky top bar and a permanent desktop sidebar. It sits above `--z-sticky` so sticky table headers and pinned columns scroll under the top bar, and below `--z-overlay` so scrims, dialogs, menus and toasts cover it. A sidebar in its mobile drawer state is an overlay (`--z-modal` over the `--z-overlay` scrim), not shell.
- `--z-toast` stays above everything that can be open.
- Traps a build will not report (bare `[--token]`, undefined tokens, Lightning CSS): [standards/css-and-hydration-traps.md](standards/css-and-hydration-traps.md).

## Style-pack slot contract (normative home)

A design style ([standards/design-language.md](standards/design-language.md)) is installed as `src/styles/style-pack.css` overriding EXACTLY this slot set:

| Slot | Purpose |
|---|---|
| `--surface-1` / `--surface-2` / `--surface-3` | base → raised → top surface fills |
| `--surface-overlay` | overlay surface fill (modal/drawer/popover) |
| `--shadow-1` / `--shadow-2` / `--shadow-3` | elevation shadow tiers |
| `--blur-surface` | backdrop blur radius (`0` in flat styles) |
| `--border-w`, `--border-color` | hairline weight + color |
| `--radius-sm/md/lg/xl` | radius scale |
| `--texture` | grain/noise `background-image` data-URI, or `none` |
| `--type-display`, `--type-body`, `--type-mono` | font stacks (pairing per [standards/design-craft.md](standards/design-craft.md)) |
| `--motion-character` | duration multiplier read by the motion system |
| `--sp-*` | optional style-specific extras, always `--sp-` namespaced |

HARD RULE: A style pack overrides only these slots, only in `src/styles/style-pack.css`. It never adds component CSS, never touches tier-1 ramps or brand/status colors.
HARD RULE: Components never branch on style name — no `if (style === "glass")`, no `.glass-*` class forks. Swapping the pack file restyles the app with zero component diffs ([examples/style-pack-swap.md](examples/style-pack-swap.md)).

Every style also ships a quiet variant for data-dense surfaces (tables, forms) — defined in [standards/design-language.md](standards/design-language.md).

## OS accessibility preferences — handled at the token layer

Declared once here; components inherit and never re-implement:

```css
@media (prefers-reduced-transparency: reduce) {
  :root { --blur-surface: 0; --surface-overlay: var(--surface-2); }
}
@media (prefers-contrast: more) {
  :root { --border-color: var(--fg); --fg-muted: var(--fg); }
}
```

`prefers-reduced-motion` lives ONLY in [standards/motion-system.md](standards/motion-system.md).

## Chart palette — the single JS escape hatch

Chart libraries cannot read CSS variables, so `src/lib/theme/tokens.ts` resolves the theme-aware `--chart-1..6` tokens at render time. No other file touches colors from JS.

```ts
// src/lib/theme/tokens.ts — consumed by ChartFrame only
const read = (name: string): string =>
  getComputedStyle(document.documentElement).getPropertyValue(name).trim();

export const chartPalette = (): string[] =>
  Array.from({ length: 6 }, (_, i) => read(`--chart-${i + 1}`));
```

## Anti-patterns

- Literal `#fff`, `rgb(...)`, or `oklch(...)` inside a component.
- Any `dark:` prefix, or manual theme classes (`bg-white`, `bg-gray-900`).
- A second `:root` token block outside `globals.css` / `style-pack.css`.
- Arbitrary values: `text-[13px]`, `p-[7px]`, `duration-[280ms]`, `z-[9999]`.
- Creating `tailwind.config.ts` — v4 CSS-first only.
- Chart colors defined in a page/component instead of `lib/theme/tokens.ts`.
- Style-name branching in components or CSS.

See also: [standards/design-language.md](standards/design-language.md) · [standards/design-craft.md](standards/design-craft.md) · [standards/motion-system.md](standards/motion-system.md) · [standards/component-system.md](standards/component-system.md) · [standards/accessibility.md](standards/accessibility.md) · [examples/style-pack-swap.md](examples/style-pack-swap.md)

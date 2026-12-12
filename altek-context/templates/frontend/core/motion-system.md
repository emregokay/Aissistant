# Motion System

Motion is a **rich, curated vocabulary**: every animation answers a question, and the same component type uses the same
direction + duration + easing everywhere. New animations are added here first.
<!-- IF:frontend.profile=admin -->
Inside a panel [standards/panel-motion.md](standards/panel-motion.md) wins: CSS only, no page transitions, short overlays.
<!-- /IF -->
<!-- IF:frontend.profile=ui -->
Reveal failure rules: [standards/reveal-and-motion.md](standards/reveal-and-motion.md).
<!-- /IF -->
Library:

- `motion/react` only, via `LazyMotion` + `domAnimation` + `strict` in
  `src/app/providers.tsx`; components import `m.` — `import { motion }` is
  forbidden (strict mode makes it throw).
- A surface animates with CSS tokens OR `motion/react` — never both on one element.
  Simple open/close stays CSS; JS for stagger, exit, layout/FLIP, drag, springs.

## Motion tokens (single source of truth)

CSS variables in `@theme` (`src/styles/globals.css`) + parallel JS constant. Hardcoded
durations/beziers (`duration-[280ms]`, `transition: all .3s`) forbidden in components.

| Token | Value | Use |
|---|---|---|
| `--duration-instant` | 100ms | Micro feedback (checkbox, toggle, tooltip) |
| `--duration-fast` | 150ms | Hover, focus, dropdown, route fade-out |
| `--duration-base` | 200ms | Standard transitions, modal, fades |
| `--duration-slow` | 320ms | Drawer/Sheet open |
| `--duration-slower` | 400ms | Large surfaces / stagger total (upper bound) |
| `--ease-out` | `cubic-bezier(0.32, 0.72, 0, 1)` | Primary easing (natural spring feel) |
| `--ease-in-out` | `cubic-bezier(0.45, 0, 0.55, 1)` | Positional moves |

```ts
// src/lib/utils/motion.ts — the ONLY source of animation values in JS
export const MOTION = {
  duration: { instant: 0.1, fast: 0.15, base: 0.2, slow: 0.32, slower: 0.4 },
  ease: { out: [0.32, 0.72, 0, 1], inOut: [0.45, 0, 0.55, 1] },
  spring: { // the ONLY two presets — inline stiffness/damping never appears in a component
    snappy: { type: "spring", stiffness: 500, damping: 40 }, // micro: press, toggle knob, checkmark
    gentle: { type: "spring", stiffness: 170, damping: 26 }, // surfaces: sheet settle, FLIP, drag release
  },
} as const;
```

Style-pack multiplier: each design style sets `--motion-character`
(`standards/design-language.md`) — `1.0` default, `1.15` glass, `0.6` neubrutalism.
Consumed mechanically: `calc(var(--duration-slow) * var(--motion-character))` in CSS;
`motionScale()` (same file as `MOTION`) reads the variable in JS.
HARD RULE: components consume the multiplier — they never branch on the style-pack name.

## Reduced motion (WCAG 2.3.3 — this block's ONLY home)

Under `prefers-reduced-motion: reduce`, slide/scale/translate die; only a 120ms
opacity fade remains. Declared ONCE in `src/styles/globals.css`, never restated:

```css
@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after {
    animation-duration: 1ms !important;
    animation-iteration-count: 1 !important;
    scroll-behavior: auto !important;
  }
  [data-state="open"], [data-state="closed"] {
    animation: none !important;
    transition: opacity 120ms ease-out !important;
  }
  /* Also neutralize hover/press translates */
  .transition-transform, [class*="animate-slide"], [class*="animate-sheet"], [class*="animate-dialog"] {
    transition-property: opacity !important;
    transform: none !important;
  }
}
```

```tsx
// src/lib/utils/motion.ts — full motion props first, opacity-only fallback second
export function useMotionSafe<T extends object>(motionProps: T, reducedProps: T): T {
  return useReducedMotion() ? reducedProps : motionProps; // useReducedMotion from "motion/react"
}
```

HARD RULE: no JS-driven animation ships without `useMotionSafe` (or an equivalent
`useReducedMotion` gate inside the shared component).

## Overlay contract

**Mount/unmount via `open` prop.** Exit animations need the element in the DOM —
`{cond && <Modal />}` is forbidden (parent unmount kills the exit). Always render;
control with `open`; unmount children after the exit finishes (`MOUNT → VISIBLE →
onTransitionEnd/AnimatePresence → UNMOUNT`). Radix handles this via `data-state`; keep it controlled.

| Surface | Enter | Exit | Duration |
|---|---|---|---|
| Drawer (right default / left) | slide in from its own edge | slide out to same edge | open 320ms / close 260ms |
| Sheet (bottom; mobile modal) | slide up from bottom | slide down | open 320ms / close 260ms |
| Modal (desktop) | fade + scale 0.98 → 1 | fade + scale 1 → 0.98 | open 200ms / close 150ms |
| Dropdown / Popover | fade + 4px translate from anchor edge | reverse | 150ms |
| Tooltip | fade only | fade only | 100ms |

Easing: `--ease-out`. Keyframes live once in `globals.css` — never in component scope.
Forbidden variants: dramatic zoom modal (scale from ≤0.9 — modal starts at 0.98); top-anchored
dialog dropping from above; desktop modal sliding from screen bottom (that is a `Sheet`); any open past 400 ms at 95 % of its travel; linear easing anywhere.

## 1. Page transitions (View Transitions API)

react-router data router: pass `viewTransition` on `Link`/`navigate` — it feature-detects
`document.startViewTransition`, falls back to instant swap (custom calls must
feature-detect the same way). Shell excluded via its own name:

```css
@keyframes vt-fade-out { to { opacity: 0; } }
@keyframes vt-fade-up  { from { opacity: 0; transform: translateY(12px); } }
::view-transition-old(root) { animation: vt-fade-out var(--duration-fast) var(--ease-out) both; }
::view-transition-new(root) { animation: vt-fade-up 250ms var(--ease-out) both; }
.app-shell { view-transition-name: app-shell; } /* sidebar/topbar do not re-animate */
::view-transition-group(app-shell) { animation-duration: 0s; }
```


## 2. Shared element (list card → detail hero)

Same `view-transition-name` on the clicked card's image and the detail hero, set only on the navigating card. Fallback: `motion/react` FLIP via `layoutId` with `MOTION.spring.gentle`.

## 3. Stagger orchestration

Dashboard cards / list rows enter staggered: 30–50ms per item, total choreography
capped at 400ms (items beyond the cap appear with the last batch). First mount ONLY —
never on refetch, invalidation, filter change, or pagination. Guard: a `hasAnimated` ref set once `isLoading` first turns false:

```tsx
<m.ul initial={hasAnimated.current ? false : "hidden"} animate="show"
  variants={{ show: { transition: { staggerChildren: 0.04 } } }}>
  {items.map((it) => <m.li key={it.id} variants={{ hidden: { opacity: 0, y: 8 },
    show: { opacity: 1, y: 0, transition: { duration: MOTION.duration.base, ease: MOTION.ease.out } } }} />)}
</m.ul>
```

List-row exit on optimistic delete: `AnimatePresence` + opacity/height-collapse via transform — cache contract in `standards/mutation-and-state-contract.md`.

## 4. Scroll-driven reveal (ui profile surfaces)

Marketing/content sections reveal via CSS scroll-driven animations — progressive enhancement, no library, no IntersectionObserver boilerplate:

```css
@supports (animation-timeline: view()) {
  .scroll-reveal { animation: reveal-up linear both; animation-timeline: view();
    animation-range: entry 10% entry 40%; }
}
@keyframes reveal-up { from { opacity: 0.6; transform: translateY(24px); } }
```

Rules: translateY ≤24px; opacity floor 0.6 (readable before reveal); each section reveals
once — never re-hide revealed content; unsupported browsers show content fully visible.
Admin data surfaces do not scroll-reveal.

## 5. Gesture sheets

`Sheet` drag-to-dismiss (`drag="y"`, check in `onDragEnd`): dismiss when release
velocity >500px/s downward OR drag offset >50% of sheet height; otherwise spring back
with `spring.gentle`. Upward overscroll rubber-bands (`dragElastic: { top: 0.2, bottom: 0.6 }`).
Gestures are an enhancement — Escape and scrim click always work; drag is disabled
while the sheet is `busy` (mutation close-lock, `standards/mutation-and-state-contract.md`).

## 6. Micro-interactions

| Interaction | Effect | Timing |
|---|---|---|
| Press (Button, Card, row action) | scale 0.97 (`whileTap`) | `spring.snappy` |
| Hover, guarded by `(hover: hover) and (pointer: fine)` | translateY(-2px) + shadow one step up, or color/background only; never the only path | 150ms |
| Focus ring | instant, no transition | 0ms, `focus-visible` |
| Checkbox check | SVG stroke draw-in (dashoffset 24→0) | 200ms base |
| Toast enter | slide + fade from its corner | 240ms |
| Mutation success row flash | tone color → transparent | 600ms, once |
| KPI count-up | 0 → value | 600ms, once per mount — never on refetch |

Touch devices never depend on hover for critical info — hover-only affordances need a visible fallback.

## Performance rules

HARD RULE: animate `transform` and `opacity` only — never `height`, `width`, `margin`, `top/left`, never `backdrop-filter`. The one exception is the disclosure region's `grid-template-rows` ([standards/disclosure-and-exit.md](standards/disclosure-and-exit.md)).
HARD RULE: no entrance/stagger/count-up animation runs during a data refetch —
animations key off first mount (`isLoading`), never `isFetching`.
`layout`/`layoutId` FLIP only on small lists (≤20 visible items); verify 60fps in
DevTools Performance. Animated surfaces reserve fixed height or show a skeleton
(`standards/loading-and-skeleton.md`) so entrances never shift layout.

## Anti-patterns

- `{cond && <Modal/>}` / `{open && <Drawer` — kills exit animation.
- `transition: all`, `duration-[`, inline `style={{ transition:` — token bypass.
- `@keyframes` in component scope; a second reduced-motion block anywhere.
- `import { motion }` instead of `LazyMotion` + `m.`; JS animation without
  `useMotionSafe`; inline `stiffness:`/`damping:` values.
- Animating `height`/`width`/`margin`/`backdrop-filter`; linear easing.
- Top-anchored dialog; zoom-pop modal; open duration >400ms.
- Stagger, row flash, or count-up re-running on refetch/filter change.
- Branching on style-pack name instead of consuming `--motion-character`.

See also: `standards/design-tokens.md` · `standards/loading-and-skeleton.md` · `standards/disclosure-and-exit.md` · `standards/accessibility.md` · `standards/performance-budgets.md`

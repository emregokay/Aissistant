# Example: Motion Recipes

Six runnable recipes covering the motion vocabulary. Durations, easing, `spring.*`
presets, `useMotionSafe`, and the reduced-motion CSS live ONLY in
`standards/motion-system.md` — recipes consume them, never redefine them.

```tsx
// app/providers.tsx — once. Every recipe assumes LazyMotion + m. (strict throws on motion.)
import { LazyMotion, domAnimation } from "motion/react";
<LazyMotion features={domAnimation} strict>{children}</LazyMotion>;
```

## 1. Route change — View Transitions API

Use when: top-level page navigation; gives spatial continuity for one attribute.

```tsx
// react-router feature-detects document.startViewTransition; unsupported browsers
// get an instant swap — no polyfill, no branching in your code.
<NavLink to="/{{RESOURCES}}" viewTransition>All {{RESOURCES}}</NavLink>
```

```css
/* styles/globals.css — normative recipe: standards/motion-system.md */
::view-transition-old(root) { animation: vt-fade-out var(--duration-fast) var(--ease-out) both; } /* 150ms out */
::view-transition-new(root) { animation: vt-fade-up 250ms var(--ease-out) both; }                 /* 250ms up  */
```

Reduced motion: the global reduced-motion block zeroes these animations — instant swap.

## 2. Shared element — list → detail

Use when: a card image/avatar visually "becomes" the detail header.

```tsx
// List card AND detail header give the same element the same transition name:
const supportsVT = typeof document !== "undefined" && "startViewTransition" in document;
return supportsVT ? (
  <img src={p.coverUrl} alt="" style={{ viewTransitionName: `cover-${p.id}` }} />
) : (
  <m.img src={p.coverUrl} alt="" layoutId={`cover-${p.id}`} transition={MOTION.spring.gentle} />
); // layoutId = FLIP fallback for in-SPA swaps without startViewTransition
```

One shared element per navigation; duplicate `view-transition-name`s abort the
transition. Reduced motion: no morph — the element appears in place.

## 3. Stagger grid mount — 30ms per item

Use when: a card grid mounts for the FIRST time; stagger says "these are siblings".

```tsx
import { m } from "motion/react";
import { useFirstMount } from "@/lib/hooks";
import { MOTION, useMotionSafe } from "@/lib/utils/motion";

const grid = { show: { transition: { staggerChildren: 0.03 } } }; // 12 items ≈ 360ms ≤ 400ms budget
const cell = useMotionSafe(
  { hidden: { opacity: 0, y: 12 }, show: { opacity: 1, y: 0, transition: MOTION.spring.gentle } },
  { hidden: { opacity: 1, y: 0 }, show: { opacity: 1, y: 0 } }, // reduced: appear in place
);
const firstMount = useFirstMount();

<m.ul variants={grid} initial={firstMount ? "hidden" : false} animate="show">
  {items.map((it) => <m.li key={it.id} variants={cell}>…</m.li>)}
</m.ul>;
```

HARD RULE: first mount only — never re-stagger on refetch, filter, or pagination.
Reduced motion: the second `useMotionSafe` argument — opacity only, no travel.

## 4. Gesture bottom sheet — drag-to-dismiss

Use when: the mobile Sheet; dismissal must follow the finger, not a button.

```tsx
// Inside Sheet — animates via its `open` prop (mounted state; exit needs it).
<m.div
  initial={{ y: "100%" }} animate={{ y: 0 }} exit={{ y: "100%" }}
  transition={MOTION.spring.gentle}
  drag="y" dragConstraints={{ top: 0 }} dragElastic={0.2}
  onDragEnd={(_, info) => {
    // Contract (standards/motion-system.md): flick >500px/s OR drag past 50% of sheet height
    if (info.velocity.y > 500 || info.offset.y > sheetHeight / 2) onClose();
  }}
>
  {children}
</m.div>
```

Velocity > 500px/s dismisses even from a short drag — a flick is intent.
Reduced motion: slide becomes a 150ms fade; the drag STILL works — gestures are
input, not decoration.

## 5. KPI count-up — 600ms, once, honest

Use when: a KpiTile receives its FIRST real value. Never on refetch — recounting
implies the number changed.

```tsx
// lib/hooks/useCountUp.ts
import { useEffect, useRef, useState } from "react";
import { animate, useReducedMotion } from "motion/react";
import { MOTION } from "@/lib/utils/motion";

export function useCountUp(value: number | undefined, duration = 600) {
  const [display, setDisplay] = useState<number>();
  const played = useRef(false);
  const reduced = useReducedMotion();
  useEffect(() => {
    if (value === undefined) return; // no data yet — the tile is showing its skeleton
    if (played.current || reduced) { played.current = true; setDisplay(value); return; }
    played.current = true;
    const c = animate(0, value, { duration: duration / 1000, ease: MOTION.ease.out, onUpdate: setDisplay });
    return () => c.stop();
  }, [value, duration, reduced]);
  return display;
}
```

Reduced motion: the value renders immediately (the `reduced` branch above).

## 6. Skeleton → content crossfade — 150ms

Use when: any AsyncBoundary swap; the crossfade hides the pixel snap between
ghost and real content.

```tsx
const showSkeleton = useDelayedLoading(query.isPending, { delay: 200 }); // 200ms guard
<AnimatePresence initial={false} mode="wait">
  {showSkeleton ? (
    <m.div key="sk" exit={{ opacity: 0, transition: { duration: 0.15 } }}>
      <PageSkeleton variant="list" rows={10} />
    </m.div>
  ) : (
    <m.div key="content" initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ duration: 0.15 }}>
      {children}
    </m.div>
  )}
</AnimatePresence>;
```

Reduced motion: durations collapse to 0 via the global block — instant swap.

## Why this reads human-designed

- Every recipe answers a question — where did I go (1, 2), what belongs together
  (3), did my gesture register (4), is this number real (5), is it ready (6) —
  per `standards/design-craft.md`, motion is explanation, not garnish.
- Honesty beats spectacle: the count-up plays once because replaying it would lie.
- Gestures keep working under reduced motion; only the decoration is removed.
- Everything animates transform/opacity at token durations — one physical world.

See also: `standards/motion-system.md` · `standards/loading-and-skeleton.md` ·
`examples/skeleton-gallery.md` · `standards/design-craft.md`

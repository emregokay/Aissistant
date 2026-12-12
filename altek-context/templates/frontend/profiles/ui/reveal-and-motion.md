# Reveal and motion on public pages

Each rule here is a way for content to never appear or to appear late, found on real devices. A headline hidden until hydration made LCP 7 to 14 s on a slow phone.

## Reveal correctness

1. The in-view trigger sits on an unclipped element. An element hidden by its own overflow mask or `clip-path` never reports an intersection, so the heading or frame owns `whileInView` and masked children follow through variants.
2. Trigger by edge, not area: `viewport={{ once: true, amount: "some", margin: "0px 0px -4% 0px" }}`. `amount: 0.2` never fires for a group taller than the screen, such as six stacked cards on a phone.
3. Headline masks are padded so descenders survive: `pb-[0.22em]` with `-mb-[0.14em]`. Turkish ç ş ğ were clipped.
4. The above-the-fold `h1`, eyebrow and intro animate in CSS from first paint, never waiting for hydration.
5. `useReducedMotion` is false on the server and during hydration, so a server-rendered start state must be finished by the reduced branch: keep `initial` and `whileInView`, and let `MotionConfig reducedMotion="user"` jump transforms to their end state. Give every clip reveal a marker class whose reduce rule is `clip-path: none !important`.
6. Every hidden-until-revealed element carries that marker class, and a `<noscript>` style forces it visible.
7. CSS narrative animation sits inside `@media (prefers-reduced-motion: no-preference)` with its clip kept as structure outside it, so `reduce` shows the final state, not a degraded one.

## Three tiers of time

An art-directed public site sets motion in three tiers, each with a ceiling and an e2e measure, judged at 95 % of travel ([standards/performance-budgets.md](standards/performance-budgets.md) §Motion budgets).

| Tier | What | Ceiling |
|---|---|---|
| Reaction | Anything answering the visitor: a toggle, a menu, a press | ≤ 0.3 s |
| Reveal | Content that scrolls in at rest, starting after 5 % of the block is in view, stagger ≤ 0.2 s | ≤ 1.2 s |
| Arrival | The first hero, a route reveal | Exempt, confirmed by the look |

Text that travels uses an out curve (`cubic-bezier(0.22, 1, 0.36, 1)`) for at least 0.8 s; frames, images and curtains keep the in-out curve. An in-out curve at 0.5 s shows about 0.25 s of movement and reads as a jump. One live site's tempo was rejected twice: toggles settling in 0.8 to 2.0 s read as heavy, and then ceilings of 0.3, 0.5 and 0.6 s read as too fast. A look may raise a ceiling or the rise beyond the core's 24 px, confirmed by name.

## Continuous motion runs on the compositor

Anything that keeps running while on screen (hero scene zoom, progress line, timer) runs on the compositor.

- With the `motion` library write `animate={{ transform: "scale(1.08)" }}`, not `{{ scale: 1.08 }}`: the `scale`, `x`, `y` keys are animated in script every frame and re-rasterise the layer.
- A timer is a CSS animation ended by `animationend`, never a rAF loop or a per-frame CSS-variable write.
- A full-screen wipe is two opposite `transform` slides, not `clip-path`: browsers repaint a clip-path animation every frame. `clip-path` stays for small reveals.
- Everything that loops pauses off screen and in a hidden tab.
- Fixed bars are solid: no `backdrop-filter` blur and no blended full-section overlay (film grain) over scrolling content. A soft tinted shadow replaces blur.

Test: with the home page idle at the top, DevTools Performance shows no recurring "Recalculate style".

## Presence helpers

A hand-written mount and unmount helper flips its state on a double `requestAnimationFrame` AND a timer fallback (about 60 ms): rAF does not run while the document is not painted, and without the fallback a surface mounts closed and stays there, open, scroll-locked and invisible.

## Headlines

Author a headline as an array of 2 to 3 lines: the data shape makes a line-by-line reveal possible and per-letter animation impossible.

## Route curtain, when confirmed

Interaction effects are off by default, and the curtain's ceiling lives with them ([standards/performance-budgets.md](standards/performance-budgets.md)). A confirmed curtain dresses the navigation and never holds it:

- `router.push` and the cover start in the same tick; the panel is a CSS transition on `transform` or `opacity`, never a repaint per frame.
- The gate component WRAPS the page (`if (gate) use(gate); return children`), so a suspended attempt renders no page. A gate beside the page rendered it 3.6 times per navigation.
- The new page's above-the-fold reveals hold under the cover (`html[data-route="cover"]`), start in the step the uncover starts, at route speed, with no first-visit delay. Reveals running under the panel made an `h1` whole at a median of 1.36 s after the click, and 0.71 s once they waited.
- No curtain on Back, Forward or a first load. An e2e spec measures click → `h1` fully visible.

## Smooth scroll, when confirmed

Interaction effects are off by default ([standards/performance-budgets.md](standards/performance-budgets.md)). If wheel smoothing is confirmed: no CSS `scroll-behavior: smooth` while it runs; `data-lenis-prevent` on scrollable popovers; one `smoothScrollTo` helper reading the real `scrollY`; overlays stop and start it.

The library clamps a target to the document height of its last resize, refreshed a frame or two after the layout changes. Every programmatic jump calls `lenis.resize()` first, then `scrollTo`: a jump to a far anchor from a short page was clamped and landed thousands of pixels short, on every header, footer and enquire link of every inner page. A unit test pins the order; a browser spec jumps from the shortest inner page to a far anchor and lands within 2 px.

## Hover

Effects that need a mouse gate on `(hover: hover) and (pointer: fine)`, never on width: an iPad in landscape is 1024 px wide with no mouse. Keep one hover signature for the whole site; do not invent a second language.

## Anti-patterns

- `opacity: 0` on the LCP element until hydration.
- `amount: 0.5` on a tall section.
- `backdrop-filter` on a fixed mobile bar.
- A rAF loop for a progress line.

See also: [standards/motion-system.md](standards/motion-system.md) · [standards/marketing-and-landing.md](standards/marketing-and-landing.md) · [standards/performance-budgets.md](standards/performance-budgets.md)

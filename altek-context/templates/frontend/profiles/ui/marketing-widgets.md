# Marketing widgets

Each widget had a shipped defect this contract now prevents.

## Hero carousel

- Autoplay interval clamped 4 to 20 s, default 7.
- A pause and play button whenever 2+ scenes autoplay (WCAG 2.2.2). Autoplay pauses on hover, focus inside, hidden tab and off screen.
- The hero never changes height between scenes: invisible `aria-hidden` copies of every scene's text share one grid cell.
- Scene buttons at least 44 px, named by visible text.
- Reduced motion means no autoplay, wipe or zoom.
- The first scene image is preloaded with high priority, and a full-bleed photo is not the LCP. Chrome ignores a photo filling the viewport, and one 2 px short counts only once downloaded (4.3 s and more on simulated slow 4G). A resting scale of 0.99999 was counted in 0 of 5 Lighthouse runs: LCP 4.6 to 5.0 s, score 81 to 83.
- Make the first visit's LCP text. Behind an opaque intro curtain, hold the hero's text blocks at opacity 1 for the first 0.3 s (`step-end`; headline lines stay in their masks), so Chrome records the text at first paint: score 89 to 93. A once-per-session loader's wordmark serves too. A test asserts no scale trick, and the LCP element is text, median under 1 s. A hero that does not fill the viewport counts once downloaded: at 82svh, 3.8 to 4.6 s on slow 4G.

## Count-up

The server renders the final value. The client rewinds to 0 only if off screen at mount, counts once in view (1.8 s ease-out), and `aria-label` carries the final value. Reduced motion shows the final value.

The final text is laid out invisibly in the same grid cell, so a rewind never changes the box: a numbers band grew from 437 to 477 px at 320 (CLS 0.0526 → 0). A bare year (1800 to 2100) is printed, never counted.

## Card carousel

Never autoplays. A focusable `role="region"` track with `aria-label`. 48 px previous and next buttons, disabled at the ends and absent when every card fits. The track is `position: relative`: off-screen cards otherwise widen the document and phones zoom out. Mouse drag after a 6 px threshold, only for `pointerType === "mouse"`. A focusable track plus visible buttons is enough; no swipe-only surface.

## FAQ

Native `<details>` and `<summary>`.

## Marquee

The duplicate half is `aria-hidden`. Pauses on hover, focus-within and off screen. Never carries content that must be read.

## Live showcase

Show working interfaces rather than screenshots. The stage has a fixed aspect ratio owned by the chrome (4/5, 4/3, 16/10 by width); skeleton, demo and poster all fill the same `absolute inset-0` box, so nothing shifts.

- Each demo is a lazy chunk (budget 12 KB gz) mapped by a STATIC loader object: a template-literal `import()` collapses every demo into one chunk. Warm it on `pointerenter` (not touch) and on focus.
- A demo imports nothing from content or i18n; every control is `<button type="button">`; no `<a href>` can navigate the embedding page.
- The server renders an `sr-only` list of every project name and summary, so the content stays indexable. A "skip the interactive demo" link precedes the stage. It must not trap focus.
- Missing, unknown or failed demos render the same poster; only the failed one offers Retry.
- When a stage embeds a live running product, check what the embedded origin sets (cookies, trackers) against the consent text.

## Comparison slider

A real `role="slider"` (`aria-valuenow` 0 to 100). Arrow keys move 2 %, Shift 10 %, Home and End jump; keys and geometry invert in RTL. Touch: `touch-action: pan-y` keeps vertical scrolling, and the divider moves only once the finger has travelled 8 px sideways, or on a tap. First time in view it sweeps once and rests at 50 %; the first touch, click or key stops the sweep; reduced motion skips it.

## Anti-patterns

- A carousel with no pause.
- An auto-advancing slider of testimonials.
- A count-up rendering 0 on the server.
- A marquee holding the only copy of a claim.

See also: [standards/marketing-and-landing.md](standards/marketing-and-landing.md) · [standards/reveal-and-motion.md](standards/reveal-and-motion.md) · [standards/accessibility.md](standards/accessibility.md)

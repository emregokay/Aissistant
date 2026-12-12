# Performance budgets

Budgets are CI-enforced numbers, not aspirations. A PR that breaks a budget fails —
the fix is code-splitting or removal, never raising the number without a written
decision.

## Budgets

| Metric | Budget | Measured by |
|---|---|---|
| LCP | ≤ 2.5s | Lighthouse CI (preview) + field data |
| INP | ≤ 200ms | Field data (web-vitals → Sentry) |
| CLS | ≤ 0.1 | Lighthouse CI + field data |
| Initial-route JS = entry chunk + every chunk in its modulepreload list | ≤ 200KB gzip (admin profile: ≤ 250KB) | `size-limit`, fed from `dist/.vite/manifest.json` |
| Any lazy chunk | ≤ 100KB gzip | `size-limit` |
| Fonts | ≤ 2 families + 1 mono, woff2 subsets | review |

## Enforcement

- `size-limit` runs in CI and **fails the build** on breach:

```js
// .size-limit.js — needs build.manifest: true in vite.config.ts; budgets are gzip
import manifest from "./dist/.vite/manifest.json" with { type: "json" };
const entry = Object.keys(manifest).find((k) => manifest[k].isEntry);
const seen = new Set();
const walk = (k) => { if (seen.has(k)) return; seen.add(k); (manifest[k].imports ?? []).forEach(walk); };
walk(entry);
const accepted = {}; // manifest key → limit, only beside a MAINTENANCE_NOTES "Accepted, not drift" row
export default [
  { name: "initial (entry + preloads)", path: [...seen].map((k) => `dist/${manifest[k].file}`), limit: "200 KB", gzip: true },
  // one check per lazy chunk: a multi-file path is measured as ONE sum
  ...Object.entries(manifest)
    .filter(([k, c]) => c.file.endsWith(".js") && !seen.has(k))
    .map(([k, c]) => ({ name: k, path: `dist/${c.file}`, limit: accepted[k] ?? "100 KB", gzip: true })),
];
```

- A lazy chunk over budget on purpose (for example a rich-text engine paid for only by
  the screen that needs it) is recorded with its size and load point under
  [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) "Accepted, not drift"; only that row gives
  it an `accepted` key. No other chunk may cite it as precedent.
- Lighthouse CI asserts LCP/CLS budgets on every preview deploy.
- Field data: `web-vitals` reports LCP/INP/CLS to Sentry
  ([standards/errors-and-monitoring.md](standards/errors-and-monitoring.md)).

## JS delivery

- Route code-splitting: every route below the shell is `lazy()` in the data router —
  the initial bundle contains shell + first route only.
- Charts: `ChartFrame` lazy-loads Recharts; Recharts must never appear in initial-route
  JS. Lazy-load any chart grid beyond 4 charts per page.
- Vendor chunking groups ONLY what the first screen downloads anyway:

```ts
// vite.config.ts
build: {
  manifest: true, // read by .size-limit.js
  rollupOptions: {
    output: {
      manualChunks(id) {
        if (/[\\/]node_modules[\\/](react|react-dom|react-router|scheduler)[\\/]/.test(id)) return "react";
      },
    },
  },
},
```

HARD RULE: never name a library that must stay lazy (charts, rich-text editor, maps,
canvas or diagram libraries) in `manualChunks`. A named group also pulls in every
dependency the library shares with eager code, so the entry chunk imports the group
statically and Vite writes a `<link rel="modulepreload">` for it. It then downloads before
the first screen, whichever route actually uses it, and "Recharts is lazy" passes in the
bundle report but fails in the network panel. A lazy library stays lazy only when nothing
eager imports it.

- After any change to `manualChunks` or the dependencies, read the modulepreload list in
  the built `dist/index.html`. Chunk names in a bundle report prove nothing.
- List every heavy dependency that only lazy routes reach in `optimizeDeps.include` (dev
  server only; the build ignores it). Otherwise the dev server may find it only the first
  time that screen opens, re-optimize, and answer `504 Outdated Optimize Dep` to every
  request in flight.
<!-- IF:frontend.ui_kit -->
- The UI kit's own dependencies follow
  [standards/ui-kit-consumption.md](standards/ui-kit-consumption.md) step 1.
<!-- /IF -->
- Icons: import per-icon from `lucide-react`; no project barrel that re-exports the
  whole icon set.

## INP tactics

HARD RULE: no synchronous work > 50ms inside an event handler — move it to a
transition, a worker, or memoized derivation.

- Filter/search typing over large lists: wrap the state update in `startTransition`
  (or derive with `useDeferredValue`) so keystrokes stay responsive.
- Expensive recomputes keyed off scroll/resize: throttle via `requestAnimationFrame`.

## Virtualization

HARD RULE: virtualize tables/lists over 100 rows and picker/combobox option lists
over 50 options (`@tanstack/react-virtual`). Native `<select>` or non-virtual Radix
Select with 50+ options is forbidden — DOM bloat, no search.

## Memo discipline

Measure first. `useMemo`/`useCallback`/`memo` are applied only on a profiled hot path
(React Profiler evidence), not as ritual. Read Zustand via selectors
(`useStore((s) => s.user)`) — whole-store subscription re-renders on every change
([standards/state-management.md](standards/state-management.md)).

## Images (CLS + LCP)

- Serve AVIF/WebP with fallback (`<picture>` or the CDN's format negotiation).
- Explicit `width`/`height` (or `aspect-ratio`) on every image — CLS budget depends on it.
- Below-the-fold: `loading="lazy"`. The LCP image: NOT lazy, plus
  `fetchpriority="high"`.

## Fonts

- ≤ 2 text families + 1 mono, self-hosted woff2, subset to used scripts.
- `font-display: swap` + preload the primary text face; define fallback metrics
  (`size-adjust`/`ascent-override`) so the swap does not shift layout.

## Idle prefetch (warm lookups)

After auth bootstrap, warm hot lookup caches off the main thread:

```ts
// src/lib/query/prefetch.ts
export function warmLookups(qc: QueryClient) {
  const idle: typeof requestIdleCallback =
    window.requestIdleCallback ?? ((cb) => setTimeout(cb, 300));
  idle(() => {
    qc.prefetchQuery(lookupQueries.{{DOMAIN_A}}());
    qc.prefetchQuery(lookupQueries.{{DOMAIN_B}}());
  });
}
```

Lookup staleTime (10min) and prefetch on intent (`pointerdown` or focus) on rows and nav links are defined
in [standards/data-fetching.md](standards/data-fetching.md).

## Interaction effects — off unless the user confirms them

The page answers pointer, wheel, touch and keyboard at once — nothing lags, trails or holds content
back. These effects are OFF by default and exist only when the user explicitly confirms that effect
for this project (a brief, reference site or style pack naming one is a question to ask, not a decision):

- custom cursors, cursor followers or trails, follower images, magnetic or tilt-on-pointer elements;
- smooth-scroll libraries (Lenis, Locomotive) and any wheel/touch interception — snapped or pinned
  scroll-scrubbed sections, wheel-to-slide;
- preloaders, intro screens and page-transition curtains;
- fixed full-viewport layers with `mix-blend-mode`, `backdrop-filter` or live SVG filters over scrolling
  content (a static `--texture` background is fine).

HARD RULE: a confirmed effect never costs flow. A custom cursor is a CSS `cursor: url(…)` image (drawn
by the OS, no lag) — never a JS element chasing a hidden native cursor; anything that follows the
pointer tracks it 1:1 (no spring, no lerp). Smooth scroll is wheel-only (touch stays native) and light
(`lerp` 0.1–0.15 without `duration`, or `duration` ≤ 0.8 s); anchor jumps ≤ 1 s. A preloader shows
once per session for ≤ 1 s and never waits on a fixed timer; a route curtain adds ≤ 400 ms and the
navigation starts at once. Every effect is off on touch, coarse pointers and reduced motion, and the
INP and frame budgets above hold with it on.

Those numbers are defaults. A look may raise one when the user confirms that effect by name, and
`standards/design-language.md` records the raised value and who confirmed it. The flow clause is never raised.

## Motion budgets

A motion budget is met when the motion has covered 95 % of its travel, the moment the visitor sees the end
state, never by its declared duration. A cubic-bezier solver in a unit test pins every token. A reaction uses a
front-loaded curve: an in-out curve at 0.7 s is at 26 % after 0.3 s.

## Next variant

`next/image` and `next/font` replace the manual image/font rules above; budgets are
asserted per-route on `next build` output; `dynamic()` replaces `lazy()` for
route-level splitting. The numbers do not change.

## Anti-patterns

- Recharts, a rich-text editor or a map lib in the initial chunk, or in its modulepreload
  list (the same download).
- A lazy library named in `manualChunks` "for caching".
- An initial budget measured on `index-*.js` alone.
- `loading="lazy"` on the LCP hero image.
- Images without dimensions ("it looks fine on my machine" CLS).
- Blanket `useMemo`/`useCallback` with no profile evidence.
- 50+ option `<select>`; 100+ row table without a virtualizer.
- Raising a `size-limit` number inside a feature PR.
- Animating during data refetch or animating layout properties — budget killers;
  see [standards/motion-system.md](standards/motion-system.md).

See also: [standards/data-fetching.md](standards/data-fetching.md) ·
[standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[standards/state-management.md](standards/state-management.md) ·
[standards/errors-and-monitoring.md](standards/errors-and-monitoring.md) ·
[development/testing.md](development/testing.md)

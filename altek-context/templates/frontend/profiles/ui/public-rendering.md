# Public rendering

> Template note (delete on generation): generate this doc when `frontend.rendering=next` on the `ui` profile.

This doc overrides the per-route `loading.tsx` and the client prefetch variants of the core docs: on a public site a crawler reads the first response.

## Real status codes

HARD RULE: no route segment has `loading.tsx`, and no `<Suspense>` wraps page content that can call `notFound()` or `permanentRedirect()`. A boundary streams a 200 shell before the page decides, so 404s and slug redirects become soft 200s.

- Server-rendered content gets no skeleton and no spinner.
- The one allowed Suspense wraps a leaf that reads `useSearchParams` (fallback `null`).
- Missing entity: a real 404. Moved slug: `permanentRedirect()` (308). Never a 200 "not found" page, never a redirect home.
- A stray root request (`/ads.txt`) must 404 without calling the API: check the locale segment first.

## Navigation feedback

A 2 px top bar started by a same-origin link click (ignore modifier keys, `target=_blank`, `download`, the current URL), easing to 80 % over 2.4 s, completing with a 0.4 s fade when the new URL has rendered. A page transition plays on client-side navigations only: the first page of a visit is never animated.

After a client navigation, a hero that loads late arrives instead of popping. A route cover waits for the new hero's decode at most 300 ms, a ceiling and never a delay. A hero that mounts still loading is held at opacity 0 by its ref callback and fades in on `load` or `error` over 0.7 s on an out curve; one complete at mount is untouched; nothing is set without JavaScript or under reduced motion, and the server HTML never holds it. A spec with an empty cache and a delayed request asserts no frame step over 60 %: the hero's luminance once went from 25 to 136 in one painted frame, 1.6 s after the page was revealed.

## One read boundary

All content of a public site is read by ONE server-only module (`import "server-only"`, so a client import fails the build).

```ts
const res = await fetch(url, { cache: "force-cache", next: { tags, revalidate: 3600 } }); // revalidate is a safety net only
if (res.status === 429) throw new Error("content read limited");     // a limit is not a missing page
if (res.status >= 400 && res.status < 500) return null;   // the page calls notFound()
if (!res.ok) throw new Error(`content read failed: ${res.status}`);   // reaches error.tsx
```

A 429 treated as a 4xx would serve and cache a real 404 on a live route. Size the public read budget for `next build`, which reads from one address: a build once hit 600 a minute.

- Client components get props or a context, and never fetch content.
- Each read declares every tag whose content it embeds: a treatment page embeds cases and FAQs, so three tags.
- A new tag is added to the `ContentTag` type, the revalidate route's allow-list and the backend emitter together.
- The backend outbox calls a secret-gated `POST /api/revalidate` (constant-time compare, unknown tags dropped, 400 if none left) that expires tags immediately.
- Stale content is fixed by adding the missing tag, never with `no-store` or `force-dynamic`.
- `.next/cache/fetch-cache` survives `next build`. A release that adds a field or a copy key to a public read builds the site from an empty fetch cache, or posts every affected tag after the backend is up. Order: backend, migrate, site. The proof is the new element on the live page, not the build log: a new call to action and its phone bar were simply absent, because their keys read empty from the old cached payload.
- Slug routes export `generateStaticParams() { return [] }`: render on first visit, then cache.
- Only a short named list of reads may degrade silently (UI-string overrides, redirect map, robots.txt keeps its last good copy). Everything else throws.

A site with no backend yet keeps the same shape: one async `getContent(locale)`, so a later API replaces the source with no component change.

A site built before its API reads one `ContentSource` with `mock` and `api` implementations chosen by a server env; components know view models only; fixtures `satisfies` them and generate the backend's seed, with a drift check in `verify`. The mock applies what the API applies: published only, the same order, `null` for unknown, cards for lists. The swap is proven, not claimed: mapped real API responses equal the fixtures record by record, the DOM of every URL is identical once chunk hashes are normalised, and screenshots differ in 0 pixels at two widths after a 3 s settle. One such proof caught a legal-list order and full records on home cards.

## Do not de-opt a prerendered route

On a statically prerendered route nothing may de-opt it: no `useSearchParams`, no `searchParams` prop, no `cookies()` or `headers()`. One `useSearchParams` call pushes the tree up to the nearest Suspense boundary and discards the server-rendered copy.

Shareable UI state (an interactive showcase selection) goes in the URL hash: it never reaches the server, cannot fragment the CDN cache, creates no crawlable duplicate URL, and composes with section anchors. Write it with `history.replaceState` so Back leaves the page; read it in a mount effect and stay in sync via `hashchange`; never read `window.location` in a `useState` initialiser.

Indexable paginated lists are the opposite: server `searchParams`, self-canonical `?page=N`.

## A filterable index

An index that must open filtered without JavaScript is the named exception to the rule above: the page is per-request (server `searchParams`), a client island reads `useSearchParams` and writes `history.replaceState`, and the canonical drops the query. Measured at 5 to 10 ms against 2 to 3 ms TTFB.

- It reads the whole set once, cached by tag, up to 100 items; above that it moves to API parameters and records the decision.
- Server and client share pure filter and sort functions: no `localeCompare`, `Date` or random, or hydration differs.
- State lives in the URL through one codec. A phone sheet edits a draft and shows a live "show n".

## First load

Measure first load as every `<script>` of the HTML, gzip. What moved one site's home from 359.7 to 242.7 KB and a form route from 392.9 to 286 KB:

| Lever | Gain |
|---|---|
| Zod as `import * as z`, so the bundler drops its locales | About 60 KB on a form route |
| `LazyMotion` + `m`, drag and layout in one lazy chunk, a Turbopack alias `motion/react` → `framer-motion` | About 12 KB |
| `libphonenumber-js/min` as a lazy chunk opened with the step that needs it | 28 KB |
| No form stack in a shared layout | Every route |

React Compiler costs about 13 KB per page: a recorded decision, either way.

A page's LCP photograph is rendered by a client component on Next with prefetching links. In a Server Component React turns `preload()`, `<link rel="preload">` and an eager high-priority `<img>` alike into hints of the route's RSC payload, so every prefetch fetches that hero at high priority on the current page: an 840 KB home hero loaded on every inner page. From a client component the server HTML keeps its preload, and a prefetch carries props only. Two tests: the build's `.rsc` files hold no image `:HL[` hint, and a browser spec asserts each page fetches one hero through `initiatorType=link`, its own. Re-verify on a React or Next bump.

Twenty client page changes grow the heap by at most 2 MB and the DOM by at most 500 nodes after a forced collection through CDP, in e2e: navigation once leaked 22.5 MB and 15.6 k nodes over 20 changes, one detached subtree per route. With `motion`, set `supportsFlags.viewTimeline = false`: `useScroll({ target })` keeps one timeline per target in a module cache that is never emptied.

## Hydration

- `suppressHydrationWarning` belongs on `<html>` and `<body>` only. Before using it, prove the attribute is not ours: `curl -s <url> | grep -c <attr>` returns 0.
- Values that differ between server and browser are decided up front: counted stats render the final number on the server; `Intl.DisplayNames` is built in the browser only; cookie-backed preferences use `useSyncExternalStore` with a `null` server snapshot; pre-paint code goes through `useServerInsertedHTML`, never a `<script>` created in a component.

## Anti-patterns

- `app/**/loading.tsx` on a public route.
- A client `fetch` of CMS content.
- `export const dynamic = "force-dynamic"` to fix stale content.
- A marketing page calling `useSearchParams`.

See also: [standards/seo-meta-and-social.md](standards/seo-meta-and-social.md) · [standards/routing-and-navigation.md](standards/routing-and-navigation.md) · [standards/performance-budgets.md](standards/performance-budgets.md)

# Routing and navigation

react-router data router (`createBrowserRouter`) is the ONLY router setup. The tree
lives in `src/app/router.tsx`; each feature co-locates its own route fragment.

## Route tree

```tsx
// src/app/router.tsx
export const router = createBrowserRouter([
<!-- IF:auth.enabled -->
  // public routes (login, reset, invite) sit outside the shell, each with its own boundary
  { path: "/login", lazy: () => import("@/features/auth/routes/login"), errorElement: <RouteErrorPage /> },
<!-- /IF -->
  {
    path: "/",
    element: <AppShell />,
    errorElement: <RouteErrorPage />, // the shell itself failed
    children: [
      {
        errorElement: <RouteErrorPage />, // pathless, no element: a screen failed, the shell stays
        children: [
          { index: true, lazy: () => import("@/features/{{DOMAIN_A}}/routes/home") },
          ...{{DOMAIN_A}}Routes, // features/{{DOMAIN_A}}/routes.tsx exports RouteObject[]
          { path: "*", element: <NotFoundPage /> },
        ],
      },
    ],
  },
]);
```

- Feature fragments: `features/<domain>/routes.tsx` exports `RouteObject[]` spread
  into the tree — pages never register themselves elsewhere.
- Lazy per route: `lazy: () => import(...)`; the route module exports `Component`
  (+ optional `loader`). `handle` sits on the static route object beside `lazy` — the shell
  reads it before the chunk loads. Route-level code-split is the default; eager
  imports only for the shell and index route.
- Hover/focus prefetch on nav links and list rows: `onPointerEnter`/`onFocus` fires
  both the chunk import AND `queryClient.prefetchQuery(...)` — contract in
  [data-fetching.md](standards/data-fetching.md).
<!-- IF:auth.enabled -->
- Protected segments wrap in `ProtectedRoute` (redirect to login, preserving `from`);
  permission gates per [auth-and-security.md](standards/auth-and-security.md).
<!-- /IF -->

## Errors, 404, 403

- `errorElement={<RouteErrorPage />}` sits on the shell route (the shell itself failed), on the
  pathless child every screen sits under (a screen failed — navigation and sidebar stay), and on
  each public route. A test throws inside a screen and asserts the navigation still renders.
  `RouteErrorPage` reports to monitoring ([errors-and-monitoring.md](standards/errors-and-monitoring.md)).
- HARD RULE: a lazy route is never its own error boundary: with the data router, a route that has `lazy` AND `errorElement` keeps drawing its fallback forever after its chunk fails. Put every `errorElement` on a pathless parent; a contract test asserts it. A chunk that did not arrive says so, with a retry that reloads.
- Unknown URL → catch-all `*` route → `NotFoundPage` (message + "Go home" + search).
  Known route with a missing entity (query 404) → page renders
  `EmptyState variant="error-loading"` in place — never a redirect that hides the
  bad URL.
- A route the caller lacks → in a panel, by default, the same not-found screen as an unknown URL
  ([standards/access-on-screen.md](standards/access-on-screen.md)). A 403 on a screen already open →
  `EmptyState variant="no-permission"` in place, naming the permission. Never a silent redirect home.

## Scroll and focus

- `<ScrollRestoration />` mounted once in the shell. When `<main>`, not the window, scrolls, it does not apply: a NEW screen opens at the top; Back and Forward restore the position remembered per `location.key`, retried for about 10 frames while cached content arrives; `?panel=`, filters and paging move nothing.
- Each page writes its own document title; a layout-level effect runs AFTER the children's.
- An UNREADABLE session (5xx, network) is a full-page error with retry, never "signed out".
- Route change moves focus to the page `h1` (`tabIndex={-1}`) — normative in
  [accessibility.md](standards/accessibility.md).

## View Transitions wiring

Internal navigations pass the `viewTransition` prop on `<Link>`/`useNavigate`. The
animation itself — feature detection, instant-swap fallback, shared-element
`view-transition-name` — is normative in [motion-system.md](standards/motion-system.md);
this file only wires the prop.

## Breadcrumbs from route handles

```tsx
// src/app/route-handle.ts — the ONE handle type; set on the STATIC route object, never in the lazy module
export interface RouteHandle {
  crumb: (data: unknown) => string;
  skeleton?: PageSkeletonVariant; // ui profile: the route's loading fallback variant
  pageType?: PageType;            // admin profile: required on every routed screen
}
// route: { path: ":id", lazy: ..., handle: { crumb: (data) => data?.name ?? "Detail" } }
const crumbs = useMatches()
  .filter((m) => Boolean((m.handle as RouteHandle | undefined)?.crumb))
  .map((m) => (m.handle as RouteHandle).crumb(m.data));
```

The breadcrumb component consumes `useMatches()` — hand-maintained breadcrumb maps
are forbidden.

## URL-state contract (NORMATIVE HOME)

HARD RULE: view state a user would share, refresh into, or restore — filters, page,
sort, active tab, open panel — lives in `searchParams`, never in component state or
a store. Every list/detail URL is shareable as-is.

A search term or id that can identify a person is the exception: component state, never a URL param ([standards/personal-data-on-screen.md](standards/personal-data-on-screen.md)).

Links: all internal hrefs come from typed builders in one module, and a fence test RESOLVES every string link against the declared routes. A renamed path gets a redirect that keeps the query string and hash: a bare `<Navigate>` opened an unfiltered list silently.

| State | Param shape | Example |
|---|---|---|
| Filters | one flat param per filter | `?status=active&q=cafe` |
| Pagination | `page` (1-based); `limit` only when ≠ default | `?page=3` |
| Sort | `sort=<field>:<dir>` | `?sort=createdAt:desc` |
| Tab | `tab=<id>` | `?tab=billing` |
| Overlay panel | `panel=<kind>&id=<publicId>` | `?panel=edit&id=abc123` |

Typed read/write through one helper — raw string plucking is forbidden:

```tsx
// lib/hooks/useSearchState.ts — Zod-parsed, defaults applied, unknown keys preserved
const [state, setState] = useSearchState(listParamsSchema);
setState({ page: 2 });                 // push — history entry per page
setState({ q: value }, { replace: true }); // typing replaces, no history spam
```

- Defaults are OMITTED from the URL (`page=1` is never serialized).
- Changing any filter resets `page` — the helper owns this rule, not call sites.
- Invalid param values parse to defaults (never crash, never NaN pages).

## Environment

Client env is read EXACTLY ONCE, in `src/lib/env.ts`, Zod-parsed at boot:

```ts
// src/lib/env.ts
const schema = z.object({
  VITE_API_BASE_URL: z.string().url(),
  VITE_SENTRY_DSN: z.string().optional(),
});
export const env = schema.parse(import.meta.env); // fails at boot, not at first use
```

HARD RULE: only `VITE_`-prefixed vars reach the client; secrets (API keys, private
tokens) never ship client-side — a secret in `import.meta.env` is a leak, not config.

- Feature code imports `env` from `@/lib/env` — direct `import.meta.env` reads
  outside `env.ts` are forbidden.
- `.env.example` lists every var name with a comment; real values never committed.

## Next App Router variant

| Concern | Next.js replacement |
|---|---|
| Route tree | file-system `app/` segments; route groups `(shell)` for layouts |
| lazy | automatic per-segment splitting; `loading.tsx` = route skeleton |
| errorElement / 404 | `error.tsx` + `not-found.tsx` per segment |
| URL state | same contract via `useSearchParams` (client) / `searchParams` prop (server) |
| viewTransition | Next `<Link>` + View Transitions per motion-system Next notes |
| Env | `NEXT_PUBLIC_` prefix; same `lib/env.ts` Zod parse over `process.env` |

## Localized public URLs

When a brief fixes public URLs in the product language (SEO slugs such as `/urun/<slug>`), the
code stays English — folders, route files, components, identifiers (`app/product/[slug]/`) — and
ONE framework-free module, `src/lib/routes.ts` (it imports no page), owns every public path:

- typed builders (`paths.product(slug)`) — links, redirects, sitemap, canonicals, JSON-LD and
  e-mails build URLs only through them;
- Next: the `rewrites` list (public path → English route) and the permanent `redirects` list
  (English path → public path) that `next.config.ts` imports, so only the public form is served
  and indexed; SPA: router `path` values are read from the same module;
- localized query-param names and values (`?kategori=`) exist only as constants inside the
  URL-state codec, which maps them to English state keys (`category`).

HARD RULE: a localized folder or route-file name (`app/urun/`) is forbidden, and a path string
hard-coded outside `routes.ts` fails review. Internal surfaces (admin, back office) use English
URLs and need no map.

## Anti-patterns

- Filters/tab/panel state in `useState` or Zustand — breaks share/refresh/back.
- `window.location` reads/writes for navigation; `<a>` for internal links.
- Redirect-to-home on 404/403 — hides the broken URL from the user and Sentry.
- `import.meta.env.VITE_X` scattered through feature code.
- A `routes.ts` God-file importing every page eagerly; hand-built breadcrumb arrays.

See also: [data-fetching.md](standards/data-fetching.md) ·
[loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[motion-system.md](standards/motion-system.md) · [empty-states.md](standards/empty-states.md) ·
[accessibility.md](standards/accessibility.md) · [errors-and-monitoring.md](standards/errors-and-monitoring.md)

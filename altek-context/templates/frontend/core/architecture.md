# Architecture

{{PROJECT_NAME}} — {{ONE_LINE_DESCRIPTION}}. Vite + React + TypeScript SPA on the
react-router data router. Every feature follows the same layer flow and provider
chain; only feature content and the style pack change.

## Layer flow

```
Route (app/router.tsx — lazy, View Transition)
  → feature page (features/<domain>/pages/)
    → overlay (Drawer / Modal / Sheet)
      → hooks (features/<domain>/queries.ts)
        → API module (features/<domain>/api.ts → lib/api/client.ts)
          → backend
            │
  components/{ui,data,feedback,layout,charts}  ·  lib/{utils,theme,hooks}
```

| Layer | Responsibility | Never does |
|---|---|---|
| Route | composition, guards, code splitting | business logic |
| Feature page | assemble catalog components + hooks | raw fetch, raw HTML controls |
| Overlay | Drawer/Modal/Sheet, keyed by `resetKey` | its own data-fetching rules |
| Hooks | `queryOptions()` factories, mutation hooks | rendering |
| API module | typed endpoint functions on the single client | importing components |

- Server state lives in TanStack Query only; `queryOptions()` factories are the one
  typed source for `useQuery`/prefetch/`getQueryData` — standards/data-fetching.md.
- Global client state = narrow Zustand slices (auth summary, theme, UI flags); form
  state = RHF — standards/state-management.md.

## Provider chain (`app/providers.tsx`)

```
ErrorBoundary
└─ QueryClientProvider
   └─ ThemeProvider (sets data-theme)
      └─ AuthProvider
         └─ RealtimeProvider
            └─ RouterProvider + Toaster
```

HARD RULE: no provider triggers side effects on mount — first render stays light.

`AuthProvider` ships only when auth is enabled; `RealtimeProvider` only with the
realtime module. The order is fixed: realtime depends on auth, both depend on Query.

## Route → navigation single source

- Route definitions live in `app/router.tsx`; permission gates via
  `<ProtectedRoute perm>` (standards/routing-and-navigation.md).
- The nav menu is generated from `src/app/nav.config.ts` — ONE source keeps route,
  nav item, and permission in sync.
- Unknown path → `NotFoundPage`; unauthorized → 403 surface
  (standards/errors-and-monitoring.md).

## Code splitting & route transitions

- Route-level splitting = the data router's route `lazy: () => import(...)`; the module
  exports `Component` (+ `loader`) — standards/routing-and-navigation.md.
- HARD RULE: while a lazy route loads, the shell renders that route's page-sized
  `PageSkeleton` variant, never a spinner — standards/loading-and-skeleton.md.
- Heavy chart/editor components inside a page are `React.lazy` + `Suspense` on their own.
- Route changes run through the View Transitions API (feature-detected; fallback =
  instant swap), except inside a panel, which has no page transitions; recipe owned by standards/motion-system.md.

<!-- IF:modules.realtime -->
## Realtime integration point

- `RealtimeProvider` follows auth: login → connect, logout → disconnect.
- Pages subscribe via `useRealtimeChannel(channel, handler)`; if the backend channel
  is absent the screen degrades to a silent no-op — standards/realtime.md.
<!-- /IF -->

## Boundaries

HARD RULE: feature → feature imports are forbidden. Cross-feature reuse goes through
`components/*` or `lib/*` only (lint-enforced — architecture/project-structure.md).

- API modules never import components; components consume API modules through hooks.
- Circular imports are build errors.

## Theme flow

`ThemeProvider` → sets `document.documentElement.dataset.theme` → semantic tokens in
`styles/globals.css` (`@theme`) resolve → `styles/style-pack.css` overrides only the
style-pack slot set. Never drive theming with inline styles. Token rules: standards/design-tokens.md.
<!-- IF:theme.dark -->
First-paint flash is prevented by `public/theme-init.js`, loaded from `index.html` `<head>`.
<!-- /IF -->

## Next.js App Router variant

Route layer = `app/` directory segments; route `lazy` becomes segment splitting +
`loading.tsx` (rendering the same `PageSkeleton` variant); providers mount in the
root layout under a `"use client"` boundary. All other layers are identical.

## Anti-patterns

- `fetch`/`axios` inside a page or component — the API layer is the only HTTP path.
- A second nav source (hardcoded sidebar array) diverging from `nav.config.ts`.
- A spinner as the route-loading fallback; `React.lazy` + `Suspense` around a route page.
- Importing from another feature's folder.

See also: architecture/project-structure.md · standards/data-fetching.md ·
standards/loading-and-skeleton.md · standards/motion-system.md ·
standards/design-tokens.md

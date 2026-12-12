# Project map (frontend)

{{PROJECT_NAME}} — {{ONE_LINE_DESCRIPTION}}. Feature-first React + TypeScript + Vite SPA.
This layout is canonical: new code goes where this map says, nowhere else.

## Directory structure

<!-- fill from discovery: replace <domain> with the real feature folders; prune ws/ (realtime only) and labels/ (i18n Mode A only) if unused -->

```text
{{REPO_ROOT}}/
├── index.html                    # viewport meta (+ `<script src="/theme-init.js">` with dark mode — prevents FOUC)
<!-- IF:theme.dark -->
├── public/
│   └── theme-init.js             # theme before first paint — classic ES5, never inline (standards/design-tokens.md)
<!-- /IF -->
├── vite.config.ts                # @ → src alias, manualChunks (eager vendors only), build.manifest, CSP nonce
├── .size-limit.js                # initial + per-lazy-chunk gzip budgets from the Vite manifest
├── src/
│   ├── main.tsx                  # createRoot + provider chain
│   ├── app/
│   │   ├── providers.tsx         # QueryClient + Theme + Auth + Toaster (+ Realtime)
│   │   ├── router.tsx            # createBrowserRouter + route lazy() + ProtectedRoute; RouteHandle
│   │   ├── nav.config.ts         # typed nav config (+ landingFor() on admin): sidebar, ⌘K, crumbs
│   │   ├── permissions.ts        # admin + auth: PERMISSIONS — label + granting role per permission
│   │   └── shell.tsx             # app shell composition (nav + outlet)
│   ├── components/
│   │   ├── ui/                   # Button, IconButton, Badge, Card, form field wrappers
│   │   ├── data/                 # DataTable, Pagination, EmptyState, Combobox, TagInput
│   │   ├── feedback/             # Drawer, Modal, ConfirmDialog, Sheet, AsyncBoundary,
│   │   │   └── skeletons/        #   ContentDim, Toaster · PageSkeleton + SkLine/SkBlock
│   │   ├── layout/               # PageShell, Sidebar/TopBar + page chrome (admin) or Header (ui)
│   │   └── charts/               # ChartFrame, KpiTile — Recharts wrapped, never imported raw
│   ├── features/                 # feature-first pages
│   │   └── <domain>/
│   │       ├── routes.tsx        # RouteObject[] — `handle` on the static route object
│   │       ├── pages/            # <Domain><Type>Page.tsx (admin: type from standards/page-types.md)
│   │       ├── components/       # feature-local components
│   │       ├── forms/*.schema.ts # Zod schemas
│   │       ├── role-defaults.ts  # admin + auth: roleDefaults — per-role default view / range
│   │       ├── api.ts            # endpoint functions built on the shared client
│   │       └── queries.ts        # queryOptions() factories for this domain
│   ├── lib/
│   │   ├── api/                  # client.ts — the ONLY HTTP layer; generated/ (openapi-typescript, read-only)
│   │   ├── query/                # queryClient.ts + cross-domain query factories
│   │   ├── hooks/                # useDelayedLoading, useDrawerQuery, useMotionSafe, useSmartSticky,
│   │   │                         #   useNavEntry, useAccess (admin), …
│   │   ├── stores/               # Zustand: auth, theme, UI flags — narrow scope only
│   │   ├── theme/tokens.ts       # JS-side token mirror (charts only)
│   │   ├── utils/                # cn, toast, format helpers
│   │   ├── ws/                   # native WebSocket wrapper (realtime projects only)
│   │   ├── labels/               # single-locale label modules (i18n Mode A only)
│   │   └── env.ts                # Zod-validated import.meta.env — the only env access
│   └── styles/
│       ├── globals.css           # Tailwind v4 `@theme` — semantic tokens, shimmer keyframe
│       └── style-pack.css        # style-pack slot overrides ONLY
├── tests/                        # cross-cutting suites: router.contract.test.ts, role-matrix.test.tsx (admin),
│                                 #   csp-policy.test.ts (dark mode)
└── package.json
```

## Path alias

`@/` → `src/` (in `vite.config.ts` **and** `tsconfig.json` paths).

HARD RULE: deep relative imports (`../../`) are forbidden — always import via `@/`.
HARD RULE: `src/lib/api/client.ts` is the only HTTP layer; raw `fetch`/`axios` in features or components is forbidden. Legacy `utils/` or `services/` top-level folders do not exist in this layout.

## Entry points

| File | Responsibility |
|---|---|
| `index.html` | Viewport meta; with dark mode, loads `public/theme-init.js` (reads stored theme before paint) |
| `src/main.tsx` | Mount + provider chain from `src/app/providers.tsx` |
| `src/app/router.tsx` | Route table, lazy imports, route-level guards |
| `src/styles/globals.css` | Single normative token source (`@theme`, `[data-theme="dark"]`) |
| `src/lib/env.ts` | Typed, Zod-validated environment — nothing else reads `import.meta.env` |

## style-pack.css role

`src/styles/style-pack.css` is the ONLY file the chosen design style ({{DESIGN_STYLE}})
may touch. It overrides exactly the slot set defined in
[standards/design-tokens.md](standards/design-tokens.md) (`--surface-*`, `--shadow-*`,
`--radius-*`, `--border-*`, `--type-*`, `--motion-character`, `--sp-*` extras).
Swapping the visual style = replacing this one file — see
[examples/style-pack-swap.md](examples/style-pack-swap.md). Components never branch on style name.

## Tech stack (locked)

<!-- fill from discovery: pin exact versions from package.json -->

| Category | Choice |
|---|---|
| Framework | React 18+/19 · TypeScript strict · Vite SPA |
| Routing | react-router (data router) + route `lazy` splitting; `React.lazy` only inside a page |
| Server state | TanStack Query v5 (`queryOptions` factories) |
| Tables / lists | TanStack Table v8 (headless, wrapped) + TanStack Virtual |
| Forms | React Hook Form + Zod |
| Global state | Zustand — narrow scope (auth, theme, UI flags) |
| Styling | Tailwind v4 CSS-first `@theme` + semantic tokens |
| Primitives | Radix (wrapped by the project catalog) |
| Icons | lucide-react, sizes 14/16/18 |
| Motion | `motion/react` with `LazyMotion` + `m.` |
| Command palette | `cmdk` |
| Charts | Recharts, always behind `ChartFrame` |
| Toasts | sonner behind `@/lib/utils/toast` |
| Testing | Vitest + RTL + MSW + Playwright + vitest-axe |
| Monitoring | Sentry |

## Next.js App Router variant

Same standards apply; only the shell maps differently. Behavior deltas live in "Next
variant" sections inside each standard — never in parallel files.

| Vite SPA | Next.js App Router |
|---|---|
| `index.html` + `src/main.tsx` | `app/layout.tsx` (imports `globals.css`, theme-init in `<head>`) |
| `src/app/router.tsx` | File-based `app/**/page.tsx` segments |
| Route `lazy` splitting | Automatic per-route splitting |
| `ProtectedRoute` | `middleware.ts` + layout-level guards |
| `src/lib/env.ts` | Split server/client env modules (`NEXT_PUBLIC_` boundary) |
| Features | Unchanged — `page.tsx` stays thin and imports from `features/<domain>/` |

## Anti-patterns

- `../../` import paths (greppable) — use `@/`.
- `src/utils/` or `src/services/` top-level folders — dead legacy layout.
- Fetching in components with raw `fetch`/`axios` — go through `features/<domain>/api.ts`.
- A second QueryClient, HTTP client, or toast entry point.
- Token values declared anywhere outside `globals.css` / `style-pack.css`.

See also: [architecture/project-structure.md](architecture/project-structure.md) ·
[standards/api-client.md](standards/api-client.md) ·
[standards/design-tokens.md](standards/design-tokens.md)

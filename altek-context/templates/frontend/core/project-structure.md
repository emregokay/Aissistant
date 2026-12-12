# Project structure

Feature-first layout. `@/` maps to `src/`. This tree is the ONLY layout — do not
invent parallel folders.

## Canonical tree

```
src/
├── app/                        # router.tsx, nav.config.ts (the ONE nav config), providers.tsx, app shell
├── components/
│   ├── ui/                     # Button, Badge, Card, Combobox … (barrel allowed)
│   ├── data/                   # DataTable, Pagination, KpiTile
│   ├── feedback/               # AsyncBoundary, PageSkeleton, EmptyState, ContentDim, Toaster
│   ├── layout/                 # PageShell, CommandPalette — nav items come from app/nav.config.ts
│   └── charts/                 # ChartFrame + wrappers (ONLY place importing recharts)
├── features/
│   └── <domain>/               # e.g. {{DOMAIN_A}}/, {{DOMAIN_B}}/
│       ├── pages/              # <X>Page.tsx — route entry points
│       ├── components/         # feature-private components
│       ├── forms/              # *.schema.ts (Zod) + form components
│       ├── api.ts              # endpoint functions on lib/api/client
│       └── queries.ts          # queryOptions() factories + mutation hooks
├── lib/
│   ├── api/                    # client.ts, envelope types, generated/, mocks/
│   ├── query/                  # queryClient.ts, cross-domain query factories
│   ├── hooks/                  # useDelayedLoading, shared hooks (useMotionSafe lives in utils/motion.ts)
│   ├── stores/                 # Zustand slices (narrow)
│   ├── theme/                  # tokens.ts (chart palette), theme glue
│   ├── utils/                  # formatters, mappers, toast wrapper, motion.ts (MOTION + useMotionSafe)
│   ├── ws/                     # realtime client (modules.realtime only)
│   └── env.ts                  # typed import.meta.env access
└── styles/
    ├── globals.css             # @theme tokens, shimmer keyframe, resets
    └── style-pack.css          # the ONLY file a design style overrides
```

| Folder | Owns | Must not contain |
|---|---|---|
| `app/` | router, nav config (`nav.config.ts`), providers, shell composition | business logic, API calls |
| `components/` | project catalog (standards/component-system.md) | feature logic, data fetching |
| `features/<domain>/` | pages, forms, domain queries | imports from other features |
| `lib/api/` | the ONLY HTTP layer | components, JSX |
| `lib/` (rest) | shared framework-free logic | domain business rules |
| `styles/` | tokens + style pack | component-scoped CSS files |

HARD RULE: `src/lib/api/` is the only HTTP layer — `utils/`- or `services/`-style
request folders must not exist.

## Naming conventions

| Thing | Convention | Example |
|---|---|---|
| Component file | PascalCase `.tsx` | `UserDrawer.tsx` |
| Hook | `use`-prefixed camelCase | `useDelayedLoading.ts` |
| Zod schema | `*.schema.ts` inside `forms/` | `{{RESOURCE}}.schema.ts` |
| Endpoint module | `api.ts` (feature) / `<domain>.api.ts` (lib) | `features/{{DOMAIN_A}}/api.ts` |
| Query factory | `queries.ts` / `<domain>.queries.ts` | `lib/query/{{DOMAIN_B}}.queries.ts` |
| Store | `<name>.store.ts` | `lib/stores/theme.store.ts` |
| Non-component TS | kebab-case | `date-format.ts` |

HARD RULE: every name in code is English ASCII — files, folders, route segments, identifiers,
query keys, URL-state params, storage keys, env vars, test ids — whatever the UI language. Only
rendered copy is localized ([standards/i18n.md](standards/i18n.md)); a localized public URL maps
onto an English route through the route map
([standards/routing-and-navigation.md](standards/routing-and-navigation.md) §Localized public
URLs), never through a localized folder.

## Import order

react → external libs → `@/lib` → `@/components` → relative (same feature). Enforced
by the ESLint import-order rule (development/dev-workflow.md).

```tsx
import { useMemo } from "react";
import { useQuery } from "@tanstack/react-query";
import { {{DOMAIN_A}}Queries } from "@/lib/query/{{DOMAIN_A}}.queries";
import { DataTable } from "@/components/data/DataTable";
import { columns } from "./columns";
```

HARD RULE: deep relative imports (`../../`) are forbidden — use `@/`. Single-level
`./` within a feature is fine.

## Barrel policy

- `components/ui/index.ts` is the ONLY allowed barrel.
- Features, `lib/`, and the other component folders export named files directly —
  barrels there cause import cycles and defeat tree shaking.

## Co-location

Everything a feature owns lives inside `features/<domain>/`. Promote code to
`components/*` or `lib/*` at the SECOND consumer, never speculatively.

## Boundary enforcement

Feature → feature imports are banned (architecture/architecture.md). Enforce with
`no-restricted-imports` patterns (or `eslint-plugin-boundaries`): `@/features/*` may
be imported only from `app/` route wiring; features reach shared code exclusively via
`@/components` and `@/lib`. The rule block lives in development/dev-workflow.md.

## Next.js App Router variant

- `src/app/` becomes the framework routes dir: `app/<segment>/page.tsx` re-exports
  the feature page; `loading.tsx` renders the matching `PageSkeleton` variant.
- `lib/env.ts` types `process.env` (server) + `NEXT_PUBLIC_*` (client) instead of
  `import.meta.env`.
- Everything else — `features/`, `components/`, `lib/`, `styles/` — is unchanged.

## Anti-patterns

- `src/utils/` or `src/services/` folders (legacy layout leakage).
- A shared `types/` dump folder — types live with their domain or in `lib/api/`.
- Barrel `index.ts` inside `features/<domain>/`.
- Importing `@/features/{{DOMAIN_A}}/…` from `features/{{DOMAIN_B}}/`.

See also: architecture/architecture.md · standards/component-system.md ·
standards/api-client.md · development/dev-workflow.md

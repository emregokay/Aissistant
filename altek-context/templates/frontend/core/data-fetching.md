# Data Fetching

Server state = TanStack Query v5. Nothing else fetches, caches, or tracks loading.
Every query fn calls the single client ([standards/api-client.md](standards/api-client.md)); raw `fetch`/`axios` in pages is forbidden.

HARD RULE: every server-originated read (list, detail, KPI, log, lookup) goes through
`useQuery` / `useInfiniteQuery`. The `useState(loading)` + `useEffect` + fetch trio is forbidden.
HARD RULE: never copy Query data into a store or context — it forks the cache and
shows stale UI ([standards/state-management.md](standards/state-management.md)).

## `queryOptions()` factory — THE pattern

One typed factory per domain in `features/<domain>/queries.ts` (or
`src/lib/query/<domain>.queries.ts`) — the single source for `useQuery`, `prefetchQuery`,
`ensureQueryData`, `getQueryData`, and `invalidateQueries`. Keys, types, and options
can never drift apart. DTO → view-model mapping runs once inside the factory
(queryFn `.then(map)` or `select`) — [standards/types-dtos-and-codegen.md](standards/types-dtos-and-codegen.md).

```ts
// src/features/{{DOMAIN_A}}/queries.ts — the ONLY place this domain's keys exist
import { queryOptions, infiniteQueryOptions } from "@tanstack/react-query";
import { api, buildParams } from "@/lib/api/client";
import { normalizeFilters } from "@/lib/query/normalize";
import { keepPreviousPage } from "@/lib/query/queryClient";
import type { Page } from "@/lib/api/types";
import type { RowDto, DetailDto, ListFilters } from "./types";

export const {{DOMAIN_A}}Queries = {
  all: () => ["{{DOMAIN_A}}"] as const,
  lists: () => [...{{DOMAIN_A}}Queries.all(), "list"] as const,
  list: (filters: ListFilters) =>
    queryOptions({
      queryKey: [...{{DOMAIN_A}}Queries.lists(), normalizeFilters(filters)] as const,
      queryFn: ({ signal }) => api.get<Page<RowDto>>("/{{DOMAIN_A}}", { params: buildParams(filters), signal }),
      staleTime: 30_000,
      placeholderData: keepPreviousPage(normalizeFilters(filters)), // pagination only — pair with isFetching dim
    }),
  detail: (id: string) =>
    queryOptions({
      queryKey: [...{{DOMAIN_A}}Queries.all(), "detail", id] as const,
      queryFn: ({ signal }) => api.get<DetailDto>(`/{{DOMAIN_A}}/${id}`, { signal }),
      staleTime: 0,
      refetchOnMount: "always", // drawer/detail surfaces are always fresh
    }),
};

useQuery({{DOMAIN_A}}Queries.list(filters)); // usage — always through the factory
```

A disabled query (`enabled: false`) is not loading — [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md).

## Query key discipline

- Array form, domain first: `["{{DOMAIN_A}}", "list", normalizedFilters]`.
- Filters normalized before entering a key (`normalizeFilters` = drop empty/default
  values + sort keys) — unstable objects break cache hits. Page is a filter field.
- HARD RULE: string-concat keys (`"list-" + JSON.stringify(f)`) and hand-typed key
  arrays outside the factory are forbidden.

## staleTime per surface

| Surface | staleTime | Refetch flags | Notes |
|---|---|---|---|
| Lookup / picker / dropdown | 10 min | `refetchOnMount/Focus/Reconnect: false` | `gcTime` 30 min; narrow invalidate after related mutations |
| Detail drawer / modal | 0 | `refetchOnMount: "always"` | + `removeQueries` on close — [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) |
| List page table | 30–60 s | defaults | `placeholderData: keepPreviousPage(normalizeFilters(filters))` — page steps only |
| Dashboard / KPI | 60 s+ | defaults | `refetchInterval` for live tiles, never `setInterval` |
| Log / audit | 0 | defaults | always fresh |

A polling interval returns `false` while the tab is hidden and after 10 minutes without pointer, key or touch input; the first input refetches the active stale queries once, which restarts the intervals. A server's idle limit counts requests, so an untouched polling tab otherwise keeps a session alive for ever.

## QueryClient defaults (`src/lib/query/queryClient.ts`)

HARD RULE: TanStack Query is the only retry owner for reads; `request()` sends once.
<!-- IF:auth.enabled -->
The 401 single-flight refresh (and its one replay) stays in the client.
<!-- /IF -->
TanStack's default retries ANY error 3× (1 s, 2 s, 4 s) — on top of a client retry that is
12 requests for one failed read, and a 404 detail sits on its skeleton ~7 s.

```ts
const transient = (e: ApiError) => e.status === 0 || [408, 429, 502, 503, 504].includes(e.status); // 0 = network_error / timeout
export const queryClient = new QueryClient({ defaultOptions: { queries: {
  retry: (n, e) => transient(e) && n < (e.status === 429 ? 1 : 2),
  retryDelay: (n, e) => e.status === 429
    ? Number(e.details?.retryAfterSeconds ?? 2) * 1000
    : 300 * 2 ** n + Math.random() * 100,
} } });
```

Mutations keep TanStack's default `retry: 0`; no `placeholderData` default — set per query.

## Freshness across pages and writes

Tiers: `live` 15 s, `record` 60 s (default), `reference` 15 min, `immutable`. On a path change every live and record answer older than entry is marked stale without refetching; whatever the new page mounts refetches behind the cached rows. Any successful write marks all but never-stale queries stale, and on-screen ones refetch in the next task; quiet writes (autosave, read receipts, chat) do not announce.

## First-person surfaces

A query behind "My requests" or Home passes the caller's own subject id as a REQUIRED positional argument; `null` disables it. The server narrows only for own-record grants: a manager's "My requests" once listed the whole company.

## `keepPreviousData` honesty rule

- **Allowed:** pagination within the same list — rows stay, `isFetching` dim shows.
- **FORBIDDEN:** across filter/range/tab changes on analytics/dashboard surfaces — old
  numbers under a new filter label are a lie; the panel re-enters its skeleton.

`keepPreviousPage(params)` (in `src/lib/query/queryClient.ts`) returns the previous data only
when the previous key's LAST element equals `params` ignoring `page`/`limit`; a filter, search
or sort change drops the rows and the skeleton returns. `(prev) => prev` / bare
`keepPreviousData` on a key that contains filters keeps old rows under new filters. List keys
END with their params object.

## Mutations & invalidation

Full contract: [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md). Summary: narrow,
prefix-based `invalidateQueries` from the factory (`lists()` / `detail(id)`); editing a
detail invalidates detail + list; delete = optimistic remove + `removeQueries` + clear `?panel`.

## Typed error flow

The client throws a normalized `ApiError` — register it once (in `src/lib/query/queryClient.ts`):

```ts
import type { ApiError } from "@/lib/api/types";
declare module "@tanstack/react-query" {
  interface Register { defaultError: ApiError } // every query.error typed, no casts
}
```

Query errors render in `AsyncBoundary` (`error-loading` EmptyState + retry); mutation
errors are toasts. One shared util maps `ApiError.code` → user copy ([standards/errors-and-monitoring.md](standards/errors-and-monitoring.md)).

`useQueries` surfaces cannot keep previous data: hold the last shown page in state, reset it when the scope changes.

## Prefetch & cancellation

- **Prefetch on INTENT**, `pointerdown` or focus, never on hover: a phone has no hover, and a mouse pass-over fires dozens. Use the screen's own query factory with default filters and `staleTime: 30_000`. Never prefetch a read the server records as an access.

```tsx
const prefetch = () => queryClient.prefetchQuery({ ...{{DOMAIN_A}}Queries.detail(row.id), staleTime: 30_000 });
<a onPointerDown={prefetch} onFocus={prefetch}>
```

- **Route loaders / next page:** `ensureQueryData({{DOMAIN_A}}Queries.list(defaults))` in
  loaders; prefetch page+1 in the background when `meta.pagination.hasNext`.
- **Cancellation:** the factory passes Query's `signal` into the client; route/filter
  changes abort in-flight requests. Manual `AbortController` in components is forbidden.

## `useInfiniteQuery` contract

Feeds and infinite-scroll surfaces only — admin tables use server-side pagination.

```ts
feed: (filters: ListFilters) =>
  infiniteQueryOptions({
    queryKey: [...{{DOMAIN_A}}Queries.all(), "feed", normalizeFilters(filters)] as const,
    queryFn: ({ pageParam, signal }) => api.get<Page<RowDto>>("/{{DOMAIN_A}}",
      { params: buildParams({ ...filters, page: pageParam }), signal }),
    initialPageParam: 1,
    getNextPageParam: (l) => (l.pagination.hasNext ? l.pagination.page + 1 : undefined),
    select: (data) => data.pages.flatMap((p) => p.data), // flatten once, here
  }),
```

Fetch next via an `IntersectionObserver` sentinel (never scroll listeners); virtualize past
100 rows ([standards/performance-budgets.md](standards/performance-budgets.md)).

## `select` for derived data

`select` derives without duplicating cache and narrows re-renders to the selected slice
(`select: (d) => d.meta.pagination.total`). Keep it pure and cheap — it runs on every
read; hoist the function for a stable identity.

## Next variant

Next.js App Router: same factories. A per-request server `QueryClient` runs
`prefetchQuery({{DOMAIN_A}}Queries.list(...))`; `<HydrationBoundary state={dehydrate(qc)}>`
wraps the page; client components call the identical `useQuery`.

## Anti-patterns

- `useEffect` + fetch + `setState` — manual server-state lifecycle.
- Inline `queryKey: [...]` arrays or string-concat keys beside an existing factory.
- Query data mirrored into Zustand/context.
- `placeholderData`/`keepPreviousData` across a filter change on a dashboard.
- `placeholderData: (prev) => prev` / `keepPreviousData` on a list key that includes filters
  (a combobox's search-as-you-type is exempt — [standards/widget-catalog.md](standards/widget-catalog.md)).
- Keyless `invalidateQueries()` — global cache collapse.
- Lookup fetched with short-stale defaults (re-downloads per mount) or a detail
  drawer fetched with lookup-style caching (stale flash after edit).

See also: [standards/api-client.md](standards/api-client.md) ·
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[standards/types-dtos-and-codegen.md](standards/types-dtos-and-codegen.md) ·
[standards/state-management.md](standards/state-management.md)

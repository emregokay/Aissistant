# Loading & Skeleton Standard

Zero flash, zero stale data, zero plain "Loading…" text. Loading state is derived
from data flow (TanStack Query `isPending` / `isFetching`) — never simulated with
`setTimeout` or artificial delays.

## The surface rule

HARD RULE: No surface (page, drawer, modal, popover, tab panel) ever renders with
undefined data — it renders its skeleton until its query resolves. Enforcement
point: `AsyncBoundary` (sections/panels) and `PageSkeleton` (routes/pages).

```tsx
<AsyncBoundary query={query} skeleton={<PageSkeleton variant="detail" />}>
  {(data) => <DetailView data={data} />}
</AsyncBoundary>
```

`AsyncBoundary` resolves loading → error → empty → content in one contract, so a
surface cannot skip a state. Never bypass it with `data!` or `data ?? {}`.

HARD RULE: a query with `enabled: false` that never ran (`isPending && fetchStatus === "idle"`) is
disabled, not loading: `AsyncBoundary` renders its `disabledReason` (no permission, nothing selected)
or `—`, never a skeleton. A paused offline first load (`fetchStatus: "paused"`) keeps its skeleton.

## 3 base rules

1. **Under 200 ms → nothing drawn, space held** ([standards/skeleton-frame.md](standards/skeleton-frame.md)). A flash on a fast API *creates* a feeling of slowness.
2. **From 200 ms + known layout → skeleton** mirroring row count, column widths and header placement. Generic gray blocks are forbidden.
3. **Unknown layout / short action → spinner + label.** In-button spinner or
   `ContentDim` overlay. Full-screen spinners are forbidden.

## 200ms delay guard (mandatory hook)

Every skeleton render passes through this hook:

```tsx
// @/lib/hooks/use-delayed-loading.ts
export function useDelayedLoading(
  isLoading: boolean,
  { delay = 200 }: { delay?: number } = {},
): boolean {
  const [show, setShow] = useState(false);
  useEffect(() => {
    if (!isLoading) { setShow(false); return; }
    const t = setTimeout(() => setShow(true), delay);
    return () => clearTimeout(t);
  }, [isLoading, delay]);
  return show;
}
```

Thresholds: under 200 ms nothing, with the space held; from 200 ms a skeleton when the layout is known, otherwise a spinner with a label.

## Five-layer loading model

| Layer | Solution | Rule |
|-------|----------|------|
| **1. Route** | data-router route `lazy`; while it loads, the shell renders the target route's `<PageSkeleton>` (below) | Route fallback is a **skeleton** behind the 200ms guard, never a spinner; `React.lazy` + `Suspense` only for heavy components inside a page. |
| **2. Page** | Shell `isLoading={query.isPending && query.fetchStatus !== "idle"}` → `<PageSkeleton>`; on refetch, table + pagination take `isLoading={query.isFetching}` | First fetch = full-page skeleton; refetch = row shimmer, layout stays. |
| **3. Section** (drawer/modal/panel) | Drawer stale-data 3-layer protection below + `AsyncBoundary` per panel | The section owns its loading; the page around it never blanks. |
| **4. Mutation** | Button `loading` prop + `ContentDim` + overlay `busy` lock + toast | Contract: [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md). |
| **5. Optimistic** | onMutate cache patch + onError rollback + onSettled invalidate | Fast, predictable actions show no loading at all. |

Route-level wiring — the data router's route `lazy`
([standards/routing-and-navigation.md](standards/routing-and-navigation.md)):

```tsx
// features/{{DOMAIN_A}}/routes.tsx — static `handle`, readable before the chunk loads
{ path: "/{{DOMAIN_A}}", handle: { skeleton: "list" },
  lazy: () => import("@/features/{{DOMAIN_A}}/pages/ListPage") }, // exports Component (+ loader)

// src/app/shell.tsx — while a lazy route loads, render THAT route's skeleton (200ms guard)
const location = useLocation();
const navigation = useNavigation();
const next = navigation.location;                             // set while the router is "loading"
const target = next && next.pathname !== location.pathname    // ?query changes keep the page
  ? matchRoutes(router.routes, next)?.at(-1) : undefined;
const showSkeleton = useDelayedLoading(navigation.state === "loading" && target !== undefined);
// <main>{showSkeleton && target ? <PageSkeleton variant={target.route.handle.skeleton} /> : <Outlet />}</main>
```

<!-- IF:frontend.profile=admin -->
Admin routes declare `handle.pageType` instead of `handle.skeleton`; the shell's route fallback derives
its variant from it ([standards/page-types.md](standards/page-types.md)) — never one variant for
every route.
<!-- /IF -->

## Skeleton system

- **One source:** variant-based `PageSkeleton` — `variant: "list" | "detail" |
  "dashboard" | "drawer" | "form" | "hub"` plus `rows`, `kpis`, `fields` props (`hub`: admin
  hub pages — attention-row ghosts, `kpis` tiles, one card ghost per section). No ad-hoc
  per-page skeleton files; a new layout means a new variant.
- Primitives `SkLine` / `SkBlock` compose inline and narrow areas (cell, header,
  badge slot).
- Every skeleton region carries `role="status"` + `aria-label="Loading"`.
- **Table skeleton:** real column widths taken from the column defs
  (`meta.width`), exactly 10 ghost rows, pinned columns ghosted in place —
  the table must not reflow when data lands.
- **Chart skeleton:** fixed-height frame (identical to `ChartFrame` height) with
  an axis ghost and 3 ghost bars. Never a blank frame or a spinner inside a chart
  frame — a chart area that collapses or spins reads broken and causes CLS.

### Shimmer (single keyframe)

HARD RULE: exactly ONE shimmer keyframe exists, in `src/styles/globals.css`.
Per-component shimmer CSS is a defect.

```css
@keyframes shimmer { from { background-position: 200% 0; } to { background-position: -200% 0; } }
.skeleton {
  background: linear-gradient(90deg, var(--surface-2) 25%, var(--surface-3) 50%, var(--surface-2) 75%);
  background-size: 200% 100%;
  animation: shimmer 1.6s ease-in-out infinite;
  border-radius: var(--radius-sm);
}
```

Token-driven gradient only — it stays visible in dark mode by definition. Under
reduced motion the shimmer stops and a static tone remains; the reduced-motion CSS
lives ONLY in [standards/motion-system.md](standards/motion-system.md).

### Skeleton → content handoff

Content replaces its skeleton with a 150ms opacity crossfade (`--duration-fast`,
opacity only) — never a hard swap, never a layout shift. Because the skeleton
mirrors the real layout, only pixels inside the boxes change.

## Drawer / Modal stale-data 3-layer protection (mandatory)

Kills the "previous record's data flashed" bug in detail drawers:

1. **KeyedSlot (parent remount):** the list page wraps the drawer in a component
   that changes its Fragment key when `targetKey` (selected id) changes → the
   drawer parent remounts with fresh state. The key is held until the close
   animation finishes.
2. **Drawer query:** detail data uses `staleTime: 0` + `refetchOnMount: "always"`
   + `removeQueries` on close (`useDrawerQuery` pattern) — a stale cached detail
   is never rendered.
3. **resetKey + stale guard:** the `Drawer`/`Modal` takes `resetKey={targetId}`
   (content remount); the render guard treats `data.id !== targetId` as
   not-ready, so the skeleton stays up (surface rule above).

On open: `<PageSkeleton variant="drawer" />`. On close: children unmount.

### Drawer header skeleton (mandatory)

Title and description skeleton together with the body — the previous record's
title must never sit above a loading body:

```tsx
<Drawer
  title={ready ? data.name : <DrawerHeaderSkeleton kind="title" />}
  description={ready ? subtitle : <DrawerHeaderSkeleton kind="description" />}
>
  {ready ? <Body data={data} /> : <PageSkeleton variant="drawer" />}
</Drawer>
```

## Empty state

Never show empty before loading resolves — no `data.length === 0` check while
`isPending`. `AsyncBoundary` enforces the ordering. Variants and copy:
[standards/empty-states.md](standards/empty-states.md).

<!-- IF:frontend.rendering=next -->
## Next variant (App Router)

Route layer = `loading.tsx` exporting the matching `<PageSkeleton variant>`;
section layer = streaming `<Suspense>` boundaries around each server component
slice. The delay guard, shimmer, crossfade, and drawer protection are unchanged —
they run in client components exactly as above.
<!-- /IF -->

## Anti-patterns

- Plain text `"Loading…"` / `"Saving…"` as a loading state.
- `useState(loading)` + `useEffect` + fetch — server data comes from TanStack
  Query (`useQuery`) only; manual async lifecycle is forbidden.
- Skeleton without the delay guard (sub-300ms flash).
- Full-screen spinner; generic skeleton that does not mirror the real layout.
- Spinner or blank state inside a chart frame.
- Raw cached `useQuery` in a detail drawer (stale flash).
- `keepPreviousData` across a filter change on analytics/dashboard surfaces —
  the panel must re-enter its skeleton (honesty rule).
- `data!` / `data ?? {}` to force-render a surface past the boundary.
- A skeleton gated on bare `isPending` for an `enabled:`-gated query.
- A second shimmer keyframe anywhere outside `globals.css`.
- `React.lazy` + `<Suspense>` around a route page — routes split with the data router's `lazy`.

See also: [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[standards/empty-states.md](standards/empty-states.md) ·
[standards/motion-system.md](standards/motion-system.md) ·
[standards/data-fetching.md](standards/data-fetching.md) ·
[examples/skeleton-gallery.md](examples/skeleton-gallery.md)

# Example: Admin Dashboard

Reference implementation of the {{PROJECT_NAME}} analytics page — a Report
(`handle.pageType: "report"`, `standards/page-types.md`): a KPI row, a synced chart pair,
and a breakdown table. Composes `standards/dashboard-and-charts.md` with the loading
and motion contracts. Copy this shape for any Report; only the queries and column defs change.

## 1. Page shell + range in URL

The date range is table-state: it lives in searchParams so dashboards are shareable
and both charts plus the KPI row read the same value.

```tsx
// src/features/dashboard/routes.tsx: { path: "/analytics", handle: { pageType: "report" }, lazy: … }
// src/features/dashboard/pages/AnalyticsReportPage.tsx — the file name carries the page type
export function Component() {
  const [params, setParams] = useSearchParams();
  const range = rangeSchema.parse(params.get("range") ?? "30d");   // "7d" | "30d" | "90d"

  return (
    <PageShell
      title="Analytics"                  // its subject — "Overview" is the hub's tab label
      secondaryActions={[                // a Report has no primary action
        <DateRangePicker key="range" presets={["7d", "30d", "90d"]} value={range}
          onChange={(r) => setParams((p) => { p.set("range", r); return p; })} />,
      ]}
    >
      <KpiRow range={range} />
      <ChartPair range={range} />
      <BreakdownTable range={range} />
    </PageShell>
  );
}
```

## 2. Queries — `src/features/dashboard/queries.ts`

```tsx
export const dashboardKeys = {
  all: ["dashboard"] as const,
  kpis: (range: Range) => [...dashboardKeys.all, "kpis", range] as const,
  series: (metric: string, range: Range) =>
    [...dashboardKeys.all, "series", metric, range] as const,
  breakdown: (range: Range) => [...dashboardKeys.all, "breakdown", range] as const,
};

export const kpiQuery = (range: Range) =>
  queryOptions({
    queryKey: dashboardKeys.kpis(range),
    queryFn: ({ signal }) => api.get<KpiSummary>("/dashboard/kpis", { params: { range }, signal }),
    staleTime: 60_000,
    refetchInterval: 60_000,   // auto-refresh; pauses on hidden tab —
                               // refetchIntervalInBackground stays false (default)
  });

export const seriesQuery = (metric: string, range: Range) =>
  queryOptions({
    queryKey: dashboardKeys.series(metric, range),
    queryFn: ({ signal }) =>
      api.get<SeriesPoint[]>(`/dashboard/series/${metric}`, { params: { range }, signal }),
    staleTime: 60_000,
    refetchInterval: 60_000,
    // Analytics surface: NO keepPreviousData across range changes — a fresh chart
    // skeleton replaces stale lines (standards/mutation-and-state-contract.md).
  });
```

## 3. KPI row — four `KpiTile`s

```tsx
// src/features/dashboard/components/KpiRow.tsx
const KPI_DEFS = [
  { id: "activeUsers", label: "Active users", format: "number", href: "/users?status=active" },
  { id: "signups", label: "Signups", format: "number", href: "/users?sortBy=createdAt&sortOrder=desc" },
  { id: "revenue", label: "Revenue", format: "currency", href: "/orders" },
  { id: "churn", label: "Churn", format: "percent", invertDelta: true, href: "/users?status=inactive" },
] as const;

export function KpiRow({ range }: { range: Range }) {
  const kpis = useQuery(kpiQuery(range));
  return (
    <section aria-label="Key metrics" className="grid grid-cols-2 gap-4 xl:grid-cols-4">
      {kpis.isPending
        ? KPI_DEFS.map((k) => <KpiTile.Skeleton key={k.id} />)   // same footprint, no CLS
        : KPI_DEFS.map((k, i) => (
            <KpiTile
              key={k.id}
              label={k.label}
              value={kpis.data![k.id].value}
              format={k.format}
              delta={kpis.data![k.id].delta}          // badge; invertDelta flips color
              sparkline={kpis.data![k.id].trend}      // 30-point mini line, no axes
              countUp                                  // 600ms count-up, first mount only
              data-stagger={i}                         // 40ms/item mount stagger
              onClick={() => navigate(k.href)}         // KPI click → filtered list
            />
          ))}
    </section>
  );
}
```

`KpiTile` owns the count-up (600ms, once — never re-runs on refetch), the delta badge,
and its skeleton. Refetches update numbers in place with a brief `ContentDim`, no
skeleton flash.

## 4. Chart pair — `ChartFrame` line + bar

Raw Recharts imports in pages are FORBIDDEN; `ChartFrame` wraps title, states, and the
tokenized palette.

```tsx
export function ChartPair({ range }: { range: Range }) {
  const signups = useQuery(seriesQuery("signups", range));
  const revenue = useQuery(seriesQuery("revenue", range));
  return (
    <div className="grid gap-4 lg:grid-cols-2">
      <ChartFrame title="Signups" query={signups} height={280}
        empty={<EmptyState variant="no-data" title="No signups in this range" />}>
        {(data) => <LineChartBasic data={data} x="date"
          series={[{ key: "count", label: "Signups" }]} />}
      </ChartFrame>
      <ChartFrame title="Revenue" query={revenue} height={280}
        empty={<EmptyState variant="no-data" title="No revenue in this range" />}>
        {(data) => <BarChartBasic data={data} x="date"
          series={[{ key: "amount", label: "Revenue" }]} />}
      </ChartFrame>
    </div>
  );
}
```

`ChartFrame` state contract (normative home: `standards/dashboard-and-charts.md`):

| State | Render |
|---|---|
| Loading | fixed-height frame + axis ghost + 3 ghost bars — never blank, never a spinner |
| Range change | fresh chart skeleton (no stale lines under new labels) |
| Background refetch | data stays; subtle `ContentDim`; chart animation DISABLED |
| Empty | `EmptyState variant="no-data"` inside the frame, height preserved |
| Error | `EmptyState variant="error-loading"` + Retry inside the frame |

Chart animation runs once on mount (400ms) and never on refetch. Palette comes from
`lib/theme/tokens.ts`; max 6 series then "other".

## 5. Breakdown — compact `DataTable` for the same range

A Report ends with the breakdown behind its charts (`standards/page-types.md`); recent
activity belongs on the entry's hub page, not here.

```tsx
const breakdown = useQuery(breakdownQuery(range)); // same range key, staleTime 60s, refetch 60s

<SectionCard heading="Revenue by {{DOMAIN_A}}" actions={<ExportMenu name="revenue-breakdown" />}>
  {breakdown.isPending ? (
    <PageSkeleton variant="list" rows={10} />
  ) : (
    <DataTable
      tableId="report-revenue-breakdown"
      density="compact"                       // report tables are always compact
      columns={breakdownColumns}              // {{DOMAIN_A}} · revenue · share % · Δ vs prior range
      data={breakdown.data!.data}
      pagination={false}                      // top 10 rows; the row link opens the filtered list
      onRowClick={(r) => navigate(`/{{DOMAIN_A}}?id=${r.id}&range=${range}`)}
    />
  )}
</SectionCard>
```

## 6. Refresh + motion behavior

- Auto-refresh: every query on this page uses `refetchInterval: 60_000`. TanStack
  Query's default (`refetchIntervalInBackground: false`) pauses polling while the tab
  is hidden; returning to the tab refetches immediately.
- Freshness caption: `PageShell` renders "Updated {relative(dataUpdatedAt)}" from the
  KPI query — the user can trust what they see.
- Mount stagger: tiles and both chart frames reveal with a 40ms/item stagger
  (translate 8px + fade, `--ease-out`), first mount only, total under 400ms. Recipe:
  `examples/motion-recipes.md`; reduced-motion handling lives in
  `standards/motion-system.md`.
- HARD RULE: no surface on this page re-animates on refetch — count-up, chart draw,
  and stagger are mount-only.

## 7. Layout note per style pack

Default layout is a uniform 12-col grid: KPI row (4×3 cols) → chart pair (2×6 cols) →
breakdown (12 cols). If `{{DESIGN_STYLE}}` is `bento-modernism`, the dashboard is the
bento showcase: mixed tile spans (hero KPI 2×2, charts asymmetric), gaps and radii
from the style pack — but the state contract above is identical. Components never
branch on style name; only `src/styles/style-pack.css` changes.

## Why this reads human-designed

- **Scan order is engineered.** Numbers first (KPI row), trend second (charts), detail
  last (breakdown) — the eye path matches how a human reads a briefing, top-left down.
- **One scale of emphasis.** KPI values use the display size; deltas are badges, not
  more big numbers. Four tiles, never six — restraint reads as intent.
- **Charts look owned, not embedded.** Frame titles, tokenized palette, and matching
  heights make both charts one family instead of two library defaults.
- **Motion answers "what changed".** The single mount stagger introduces the page;
  refetches change numbers silently. Nothing wiggles for attention.
- **Loading preserves geometry.** Tile skeletons, axis-ghost charts, and fixed frame
  heights mean zero layout shift between loading and loaded — the calm a designer
  would have specified.

See also: `standards/dashboard-and-charts.md` · `standards/loading-and-skeleton.md` ·
`standards/motion-system.md` · `standards/data-fetching.md` ·
`standards/design-craft.md` · `examples/admin-users-page.md` · `examples/motion-recipes.md`

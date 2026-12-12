# Example: Admin Dashboard

Reference implementation of the {{PROJECT_NAME}} analytics page, a Report (`handle.pageType: "report"`, [standards/page-types.md](standards/page-types.md)): a KPI row, a chart pair, and a breakdown table. Composes [standards/dashboard-and-charts.md](standards/dashboard-and-charts.md) with the loading and motion contracts. Copy this shape for any Report; only the queries and columns change. A later block leaves out what the first block shows and the imports between this project's own files. `RouterAnchor`: [examples/admin-hub-page.md](examples/admin-hub-page.md).

On this kit a tile is `KpiCard` inside `MetricGrid`, a region grid is `SectionGrid`, the range is `PeriodPicker`, and `ChartFrame` is the only way to Recharts: no page imports it.

## 1. Page shell, period in the URL

The period is table state: it lives in the URL so a report is shareable and every block reads the same value. `PeriodPicker` speaks its own Turkish slugs (`son-30-gun`), and a URL value is English: the map is the one place that knows both.

```tsx
// src/features/analytics/pages/AnalyticsReportPage.tsx: the file name carries the page type
import { useMutation, useQuery } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { Activity, Download, UserPlus, Users, Wallet } from "lucide-react";
import { useState } from "react";
import { Link, useSearchParams } from "react-router";
import { BarSeriesChart, type SeriesPoint } from "@altek/ui/components/chart/BarSeriesChart";
import { ChartFrame } from "@altek/ui/components/chart/ChartFrame";
import { LineSeriesChart } from "@altek/ui/components/chart/LineSeriesChart";
import { Sparkline } from "@altek/ui/components/chart/Sparkline";
import { MetricGrid, PeriodPicker, SectionGrid, type PeriodPreset, type PeriodValue } from "@altek/ui/components/data/DashboardKit";
import { DataTable } from "@altek/ui/components/data/DataTable";
import { ExportDialog } from "@altek/ui/components/data/ImportExport";
import { KpiCard } from "@altek/ui/components/data/KpiCard";
import { ContentSection } from "@altek/ui/components/feedback/DataStates";
import { PageShell } from "@altek/ui/components/layout/PageShell";
import { Button } from "@altek/ui/components/ui/Button";
import { addDays, formatRelative, today, toIso } from "@altek/ui/lib/format/date";
import { formatCount, formatMoney, formatPercent } from "@altek/ui/lib/format/number";
import { toast } from "@altek/ui/lib/utils/toast";
import type { ChartRow } from "@altek/ui/models/chart/chart-format";
import { RouterAnchor } from "@/components/local/RouterAnchor";
import { api } from "@/lib/api/client";
import { breakdownQuery, kpiQuery, seriesQuery, type BreakdownRow, type Period } from "../queries";

const PRESETS: Record<string, PeriodPreset> = { "this-month": "bu-ay", "last-month": "gecen-ay", "this-quarter": "bu-ceyrek",
  "this-year": "bu-yil", "last-30-days": "son-30-gun", "last-12-months": "son-12-ay", custom: "ozel" };
const SLUGS = Object.fromEntries(Object.entries(PRESETS).map(([english, slug]) => [slug, english]));

export function Component() {
  const [params, setParams] = useSearchParams();
  const now = today();                                   // injected into the picker: one date for every block
  const value: PeriodValue = {
    preset: PRESETS[params.get("period") ?? ""] ?? "son-30-gun",
    from: params.get("from") ?? toIso(addDays(now, -29)),
    to: params.get("to") ?? toIso(now),
  };
  const setPeriod = (next: PeriodValue) => setParams((p) => {
    p.set("period", SLUGS[next.preset] ?? "custom"); p.set("from", next.from); p.set("to", next.to);
    return p;
  });
  const period: Period = { from: value.from, to: value.to };
  const kpis = useQuery(kpiQuery(period));
  const [exporting, setExporting] = useState(false);
  const exportReport = useMutation({ mutationFn: () => api.post("/analytics/exports", period),
    onSuccess: () => { setExporting(false); toast.success("Dışa aktarma başladı", "Hazır olunca bildirim gelir."); },
    onError: (err) => toast.error(err, "Dışa aktarılamadı") });
  return (
    <PageShell title="Analiz"                             // its subject; a Report has no primary action
      description={kpis.dataUpdatedAt ? `Güncellendi: ${formatRelative(new Date(kpis.dataUpdatedAt).toISOString())}` : undefined}
      actions={<Button variant="secondary" icon={<Download size={16} aria-hidden="true" />} onClick={() => setExporting(true)}>Dışa aktar</Button>}>
      <PeriodPicker value={value} onChange={setPeriod} today={toIso(now)} />
      <KpiRow period={period} />
      <section aria-labelledby="trends">
        <h2 id="trends" className="mb-3 text-md font-semibold text-fg">Eğilim</h2>{/* ChartFrame's own title is an h3 */}
        <SectionGrid columns={2} items={[
          { id: "signups", span: 1, node: <SignupsChart period={period} /> },
          { id: "revenue", span: 1, node: <RevenueChart period={period} /> },
        ]} />
      </section>
      <Breakdown period={period} />
      <ExportDialog open={exporting} onOpenChange={setExporting} subject="Analiz raporu" formats={["xlsx", "csv"]}
        columns={[{ key: "role", label: "Rol" }, { key: "revenue", label: "Gelir" }, { key: "share", label: "Pay" }]}
        counts={{ all: 3 }} isPending={exportReport.isPending} onExport={() => exportReport.mutate()} />
    </PageShell>
  );
}
```

```tsx
// src/features/analytics/routes.tsx (excerpt)
{ path: "/analytics", handle: { pageType: "report" } satisfies RouteHandle, lazy: () => import("./pages/AnalyticsReportPage") },
```

## 2. Queries

```ts
// src/features/analytics/queries.ts
import { queryOptions } from "@tanstack/react-query";
import type { SeriesPoint } from "@altek/ui/components/chart/BarSeriesChart";
import type { ChartRow } from "@altek/ui/models/chart/chart-format";
import type { Page } from "@/lib/api/client";

export interface Period { from: string; to: string }
export interface KpiFigure { value: string; change: number; trend: string[] }
export type KpiSummary = Record<"activeUsers" | "signups" | "revenue" | "churn", KpiFigure>;
export interface BreakdownRow { id: string; role: string; revenue: string; share: number }

const live = { staleTime: 60_000, refetchInterval: 60_000 } as const;   // polling pauses on a hidden tab
export const analyticsKeys = {
  all: ["analytics"] as const,
  kpis: (p: Period) => [...analyticsKeys.all, "kpis", p] as const,
  series: (metric: string, p: Period) => [...analyticsKeys.all, "series", metric, p] as const,
  breakdown: (p: Period) => [...analyticsKeys.all, "breakdown", p] as const,
};
export const kpiQuery = (p: Period) => queryOptions({ ...live, queryKey: analyticsKeys.kpis(p),
  queryFn: ({ signal }) => api.get<KpiSummary>("/analytics/kpis", { params: { ...p }, signal }) });
// Analytics surface: NO placeholder across a period change: a fresh skeleton replaces stale lines.
export const seriesQuery = <T extends ChartRow[] | SeriesPoint[]>(metric: string, p: Period) => queryOptions({
  ...live, queryKey: analyticsKeys.series(metric, p),
  queryFn: ({ signal }) => api.get<T>(`/analytics/series/${metric}`, { params: { ...p }, signal }) });
export const breakdownQuery = (p: Period) => queryOptions({ ...live, queryKey: analyticsKeys.breakdown(p),
  queryFn: ({ signal }) => api.get<Page<BreakdownRow>>("/analytics/breakdown",
    { params: { ...p, limit: 10, sortBy: "revenue", sortOrder: "desc" }, signal }) });
```

## 3. KPI row: four `KpiCard`s

```tsx
// src/features/analytics/pages/AnalyticsReportPage.tsx: the blocks below the page
const KPI_DEFS = [
  { id: "activeUsers", label: "Aktif kullanıcı", icon: Users, href: "/users?status=ACTIVE", riseIsGood: true,
    text: (v: string) => formatCount(Number(v)) },
  { id: "signups", label: "Yeni kayıt", icon: UserPlus, href: "/users?sortBy=createdAt", riseIsGood: true,
    text: (v: string) => formatCount(Number(v)) },
  { id: "revenue", label: "Gelir", icon: Wallet, href: "/orders", riseIsGood: true, text: (v: string) => formatMoney(v) },
  { id: "churn", label: "Kayıp", icon: Activity, href: "/users?status=DISABLED", riseIsGood: false,
    text: (v: string) => formatPercent(Number(v), 1) },
] as const;

function KpiRow({ period }: { period: Period }) {
  const kpis = useQuery(kpiQuery(period));
  return (
    <MetricGrid count={KPI_DEFS.length} isLoading={kpis.isPending} reserveKey="analytics.kpis">
      {KPI_DEFS.map((def) => {
        const k = kpis.data?.[def.id];
        return (
          <KpiCard key={def.id} label={def.label} icon={<def.icon size={16} aria-hidden="true" />} className="panel-enter"
            value={k ? def.text(k.value) : undefined} href={def.href} renderLink={(link) => <RouterAnchor {...link} />}
            {...(k ? { delta: { value: formatPercent(Math.abs(k.change), 1), isGood: k.change > 0 === def.riseIsGood,
              direction: k.change > 0 ? "up" as const : k.change < 0 ? "down" as const : "flat" as const } } : {})}
            trend={k ? <Sparkline values={k.trend} upIsGood={def.riseIsGood} ariaLabel={def.label} /> : undefined}
            error={kpis.isError ? "Okunamadı" : null} onRetry={() => void kpis.refetch()} />
        );
      })}
    </MetricGrid>
  );
}
```

`value` is a formatted string: money stays a decimal string to the screen. `error` + `onRetry` show the em dash and a sentence: a failed count is never a zero. `MetricGrid` balances the row, and draws `count` ghosts while loading.

## 4. Chart pair: `ChartFrame` line + bar

```tsx
// src/features/analytics/pages/AnalyticsReportPage.tsx: the charts
function retryAction(query: { isError: boolean; refetch: () => unknown }) {   // ChartFrame's error state draws no retry of its own
  return query.isError ? <Button size="sm" variant="quiet" onClick={() => void query.refetch()}>Tekrar dene</Button> : undefined;
}

function SignupsChart({ period }: { period: Period }) {
  const signups = useQuery(seriesQuery<ChartRow[]>("signups", period));
  return (
    <ChartFrame title="Yeni kayıtlar" description="Güne göre" height={280} isLoading={signups.isPending} error={signups.error}
      isEmpty={signups.data?.length === 0} emptyMessage="Bu dönemde kayıt yok." actions={retryAction(signups)}
      summary={`${signups.data?.length ?? 0} günlük yeni kayıt sayısı.`}>
      <LineSeriesChart rows={signups.data ?? []} series={[{ key: "count", label: "Yeni kayıt" }]} categoryHeading="Gün" />
    </ChartFrame>
  );
}

function RevenueChart({ period }: { period: Period }) {
  const revenue = useQuery(seriesQuery<SeriesPoint[]>("revenue", period));
  return (
    <ChartFrame title="Gelir" description="Aya göre, TL" height={280} isLoading={revenue.isPending} error={revenue.error}
      isEmpty={revenue.data?.length === 0} emptyMessage="Bu dönemde gelir yok." actions={retryAction(revenue)}
      summary={`${revenue.data?.length ?? 0} aylık gelir.`}>
      <BarSeriesChart data={revenue.data ?? []} formatValue={(v) => formatMoney(String(v))} />
    </ChartFrame>
  );
}
```

`ChartFrame` state contract, on this kit:

| State | Render |
|---|---|
| Loading | the frame's own ghost at `height` after the 200 ms guard, never a spinner |
| Period change | a fresh ghost: no stale lines under new labels |
| Background refetch | data stays; no animation replays |
| Empty | `isEmpty` + `emptyMessage`, height kept: a flat line at zero would be a claim |
| Error | `error` draws the sentence; the retry is the caller's, in `actions` |

`LineSeriesChart` takes `rows` of decimal strings, a `null` value is a gap; `BarSeriesChart` takes numbers. `interactive` takes the body's fixed height away, so an axis chart inside it draws nothing. `summary` stands in for the drawing, and the frame hides its body from a screen reader; at this tag Recharts' surface stays focusable in there (axe `aria-hidden-focus`): upstream's to fix, not a local bridge.

## 5. Breakdown: compact `DataTable` for the same period

A Report ends with the breakdown behind its charts ([standards/page-types.md](standards/page-types.md)); recent activity belongs on the entry's hub.

```tsx
// src/features/analytics/pages/AnalyticsReportPage.tsx: the breakdown
const BREAKDOWN_COLUMNS: Array<ColumnDef<BreakdownRow, unknown>> = [
  { accessorKey: "role", header: "Rol", meta: { label: "Rol", card: "title" },
    cell: ({ row }) => <Link to={`/users?role=${row.original.id}`} className="font-medium text-fg">{row.original.role}</Link> },
  { accessorKey: "revenue", header: "Gelir", meta: { label: "Gelir", numeric: true }, cell: ({ row }) => formatMoney(row.original.revenue) },
  { accessorKey: "share", header: "Pay", meta: { label: "Pay", numeric: true }, cell: ({ row }) => formatPercent(row.original.share, 1) },
];

function Breakdown({ period }: { period: Period }) {
  const breakdown = useQuery(breakdownQuery(period));
  return (
    <ContentSection title="Role göre gelir">
      <DataTable caption="Role göre gelir" density="compact" columns={BREAKDOWN_COLUMNS} getRowId={(row) => row.id} rows={breakdown.data?.rows}
        isLoading={breakdown.isPending} isFetching={breakdown.isFetching && !breakdown.isPending} reserveKey="analytics.breakdown"
        error={breakdown.error} onRetry={() => void breakdown.refetch()} emptyTitle="Bu dönemde gelir yok" />
    </ContentSection>
  );
}
```

## 6. Refresh and motion

- Every query here refetches every 60 s; TanStack Query's default pauses polling on a hidden tab. The freshness line comes from the KPI query.
- `KpiCard` takes `countTo` + `formatCount` for a count-up, once on first data. `className="panel-enter"` plays one entrance on insertion, all tiles together: that class reads no `--i`, only the chart marks' classes do. No surface re-animates on a refetch.
- Layout: `MetricGrid` and `SectionGrid` balance themselves from the row's measured width, one column on a phone; a page writes no breakpoints. The state contract does not change with the style.

## Why this reads human-designed

- **Scan order is engineered.** Numbers first, trend second, detail last: how a person reads a briefing.
- **One scale of emphasis.** Figures carry the size; deltas are small. Four tiles, never six.
- **Charts look owned, not embedded.** One frame, one palette, matching heights.
- **Motion answers "what changed".** One entrance; refetches change numbers silently.
- **Loading preserves geometry.** Tile ghosts, frame heights and `reserveKey` keep the page still when numbers land.

See also: [standards/dashboard-and-charts.md](standards/dashboard-and-charts.md) · [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) · [standards/data-fetching.md](standards/data-fetching.md) · [standards/kit-easy-to-miss.md](standards/kit-easy-to-miss.md) · [examples/admin-users-page.md](examples/admin-users-page.md)

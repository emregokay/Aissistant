# Dashboard & Charts

Layout, KPI, and charting standards for {{PROJECT_NAME}} admin dashboards. Every
number on screen comes from a `KpiTile` or a `ChartFrame` — pages never assemble
raw chart primitives.

## Dashboard grid

12-column CSS grid, gap from spacing tokens, three stacked rows:

| Row | Desktop (≥1280) | Tablet | Mobile |
|---|---|---|---|
| KPI row: 4× `KpiTile` | 4 × 3 cols | 2 × 2 grid | stacked |
| Chart row: primary + secondary `ChartFrame` | 8 + 4 cols | stacked | stacked |
| Table row: recent-activity `DataTable` | 12 cols | 12 cols | card list |

- Every `ChartFrame` has a fixed height (`--chart-h`, default 320px) so refetches
  and empty states never shift layout (CLS budget in
  [standards/performance-budgets.md](standards/performance-budgets.md)).
- Bento variant: when the style pack is bento-flavored (e.g. `bento-modernism`),
  the same rows render as a bento mosaic — cell spans change, contracts don't.
  Grid treatment comes from [standards/design-language.md](standards/design-language.md);
  components never branch on style name.

## Dashboard-wide date range (single URL source)

One `DateRangePicker` in the page header; its value is the ONLY time filter:

```tsx
// features/dashboard/hooks/use-dashboard-range.ts
const { range, setRange } = useDashboardRange(); // reads/writes ?range=30d | ?from=&to=
// every dashboard query key includes it:
queryKey: ["dashboard", "revenue", { range }]
```

- Range lives in searchParams (`?range=7d|30d|90d` or `?from&to`) — shareable,
  survives refresh, Back restores the previous range.
- Changing range is a view-state mutation: every tile and frame shows honest
  loading per [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md);
  `keepPreviousData` is FORBIDDEN across range changes on analytics surfaces.

HARD RULE: no chart on a dashboard owns a private date range in local state. A
`ChartFrame` range selector reads and writes the same URL param.

Failed reads, zero, tone and the number that is the list it opens: [standards/honest-data.md](standards/honest-data.md). Fit, motion and colour validation: [standards/chart-behaviours.md](standards/chart-behaviours.md). A chart element that corresponds to a filtered list is a link: a chart is a control, not a picture. A count-up runs once on first data, never on a refresh.

## KpiTile contract

```tsx
interface KpiTileProps {
  label: string;                    // "Active {{RESOURCES}}"
  value: number | undefined;        // undefined → skeleton
  format: "number" | "currency" | "percent";
  delta?: { value: number; direction: "up" | "down"; positiveIsGood?: boolean };
  sparkline?: number[];             // optional 30-point trend, no axes
  href: string;                     // click → filtered list URL
}
```

- Skeleton until data: `SkLine` label + `SkBlock` value; never renders "0" or "—"
  while loading ([standards/loading-and-skeleton.md](standards/loading-and-skeleton.md)).
- Count-up animation: 600ms, once on first data only — never replays on refetch
  or range change refresh of the same magnitude order; `useMotionSafe` swaps it
  for an instant value ([standards/motion-system.md](standards/motion-system.md)).
- Delta badge: ▲ / ▼ glyph + percentage. Colors are SEMANTIC, not directional:
  `direction` picks the glyph, `positiveIsGood` maps it to success/danger tokens
  (churn going down is green). Screen-reader text: "up 12% vs previous period".
- Click-through: the whole tile is a link to the list/detail route with the
  matching filters AND the current range serialized into searchParams — a KPI
  the user cannot drill into is a defect.

## ChartFrame contract

`ChartFrame` in `src/components/charts/` is the ONLY chart surface. It owns:

| Slot | Behavior |
|---|---|
| Header | title, optional description, optional range selector (URL-bound, see above) |
| Loading | chart skeleton per [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) — never blank, never a spinner in the frame |
| Empty | `EmptyState variant="no-data"` inside the fixed-height frame |
| Error | `EmptyState variant="error-loading"` + Retry button calling `refetch` |
| Refetch | header `isFetching` indicator + `ContentDim` on the plot — no skeleton, no animation replay |
| Export menu | PNG (client-side render of the chart SVG) + CSV (the underlying series data) |

```tsx
<ChartFrame title="Revenue by {{DOMAIN_A}}" query={revenueQuery} exportName="revenue">
  {(data) => <RevenueAreaChart data={data} />}   // chart component, components/charts/
</ChartFrame>
```

HARD RULE: raw Recharts imports in pages or features are FORBIDDEN. Recharts is
imported only inside `src/components/charts/*`; pages compose `ChartFrame` +
named chart components.

## Chart standards

- Palette: ordered categorical ramp exported from `@/lib/theme/tokens` — series
  colors assigned by index. HARD RULE: no hex/oklch literals inside chart code;
  the palette file is the single source
  ([standards/design-tokens.md](standards/design-tokens.md)).
- Series cap: max 6 series; aggregate the tail into "Other" before render, in the
  data-shaping layer, not in the chart component.
- Axes & gridlines: axis text uses the muted text token; gridlines use
  `--border-color` at reduced opacity; no axis lines heavier than 1px; no chart
  borders. Tooltip surface is `--surface-overlay` with `--shadow-2`.
- Tooltip: ONE shared `<ChartTooltip>` in `components/charts/` used by every
  chart — default Recharts tooltip is forbidden.
- Number formatting: `Intl.NumberFormat` via the shared formatters
  (`formatNumber`, `formatCurrency`, `formatPercent` from `@/lib/utils/format`),
  locale-aware per [standards/i18n.md](standards/i18n.md). Inline `toFixed`/`toLocaleString`
  in chart code is a defect.
- Animation: once on mount, 400ms, `--ease-out`; `isAnimationActive` is switched
  off for every render triggered by refetch or range change — data updates swap
  values, they do not re-draw bars from zero
  ([standards/motion-system.md](standards/motion-system.md)).
- A11y: each `ChartFrame` renders a visually hidden data table of the series and
  an `aria-label` one-sentence summary ("Revenue trend, last 30 days, up 8%").
  The plot itself is `role="img"`. Contract in
  [standards/accessibility.md](standards/accessibility.md).

## Auto-refresh

- Dashboard queries: `staleTime: 60_000`, `refetchInterval: 60_000`,
  `refetchIntervalInBackground: false` — refresh pauses while the tab is hidden
  and resumes on focus ([standards/data-fetching.md](standards/data-fetching.md)).
- Refetches are silent: `isFetching` indicator + dim only. Skeletons, count-ups,
  and chart mount animations never replay on interval refresh.
<!-- IF:modules.realtime -->
- Live counters pushed over WebSocket patch the query cache
  ([standards/realtime.md](standards/realtime.md)); the 60s interval
  remains as reconciliation, not the primary transport.
<!-- /IF -->

## Anti-patterns

- `import { BarChart } from "recharts"` inside `features/` or a page — grep for it.
- Hex color or `fill="#8884d8"` (Recharts default purple) anywhere in chart code.
- A chart that renders a spinner, `null`, or collapses to 0px height while loading.
- Per-chart `useState` date range on a dashboard; two pickers on one page.
- Count-up or bar-grow animation replaying on every 60s refetch.
- 7+ series legends; legend as the only way to identify a hovered series.
- KPI tile that is not clickable, or whose click loses the active date range.
- Blocking the whole dashboard behind one slow query — each tile/frame loads independently.

See also: [standards/data-fetching.md](standards/data-fetching.md) ·
[standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[standards/motion-system.md](standards/motion-system.md) ·
[standards/design-tokens.md](standards/design-tokens.md) ·
[standards/filters-and-search.md](standards/filters-and-search.md) ·
[examples/admin-dashboard.md](examples/admin-dashboard.md)

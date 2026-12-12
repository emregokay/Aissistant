# Example: Admin Hub Page

Reference implementation of the `{{DOMAIN_A}}` overview — the page its sidebar row opens: the four hub
blocks (attention queue, KPI tiles, section cards, recent activity), the first-run checklist that
replaces them, and the route, queries and skeletons behind both. Blocks, order and caps are normative
in [standards/hub-pages.md](standards/hub-pages.md); the Hub type in
[standards/page-types.md](standards/page-types.md).

HARD RULE: a generated hub deviating from this file's state handling (setup gate, one query and skeleton
per block, silent refetch, permission-trimmed blocks) is a defect, not a variation.

## 1. Entry and route

```tsx
// src/app/nav.config.ts (excerpt) — the hub is the entry's base path and its first tab, "Overview"
{
  id: "{{DOMAIN_A}}", label: "{{DOMAIN_A}}", icon: Inbox, hub: "/{{DOMAIN_A}}",
  screens: [
    { label: "Overview", to: "/{{DOMAIN_A}}" },
    { label: "All {{RESOURCES}}", to: "/{{DOMAIN_A}}/{{RESOURCES}}", permission: "{{RESOURCES}}.read" },
    { label: "Review queue", to: "/{{DOMAIN_A}}/review", permission: "{{RESOURCES}}.review" },
    { label: "Reports", to: "/{{DOMAIN_A}}/reports", permission: "{{DOMAIN_A}}.reports" },
    { label: "Automations", to: "/{{DOMAIN_A}}/automations", permission: "{{DOMAIN_A}}.configure" },
  ],
},

// src/features/{{DOMAIN_A}}/routes.tsx — static handle: the shell shows the `hub` skeleton pre-chunk
{ path: "/{{DOMAIN_A}}", handle: { pageType: "hub" } satisfies RouteHandle,
  lazy: () => import("./pages/<Domain>HubPage") },
// the four sections declare list · list · report · list the same way
```

## 2. Queries — a setup gate plus one query per block

```ts
// src/features/{{DOMAIN_A}}/queries.ts (hub excerpt) — every hub query sits on the 60 s dashboard tier
const live = { staleTime: 60_000, refetchInterval: 60_000 } as const; // polling pauses on a hidden tab
const hubQuery = <T>(part: string, path: string, params?: Record<string, unknown>) => queryOptions({
  ...live,
  queryKey: [...{{DOMAIN_A}}Queries.all(), "hub", part] as const,
  queryFn: ({ signal }) => api.get<T>(path, { params, signal }),
});

export const {{DOMAIN_A}}Queries = {
  all: () => ["{{DOMAIN_A}}"] as const,
  hub: {
    setup: () => hubQuery<SetupStep[]>("setup", "/{{DOMAIN_A}}/setup"),
    attention: () => hubQuery<Record<QueueKey, number>>("attention", "/{{DOMAIN_A}}/attention"),
    kpis: () => hubQuery<Record<KpiId, KpiValue>>("kpis-7d", "/{{DOMAIN_A}}/kpis", { range: "7d" }),
    sections: () => hubQuery<SectionStats>("sections", "/{{DOMAIN_A}}/section-stats"),
    activity: () => hubQuery<AuditRow[]>("activity", "/audit", { entry: "{{DOMAIN_A}}", limit: 10 }),
  },
  // list(), detail() … per standards/data-fetching.md
};
```

`SetupStep` is the server-owned contract of [standards/hub-pages.md](standards/hub-pages.md) §First run.
Aggregates never join the gate — a slow KPI query would otherwise blank the whole body.

## 3. Page — header real at t=0, body by setup state

```tsx
// src/features/{{DOMAIN_A}}/pages/<Domain>HubPage.tsx
// FOCAL: "Needs attention" — the answer to "what needs me now?"; KPI tiles stay quiet.
// PATTERN: quiet/symmetric data surface. RHYTHM: 48px between blocks, 12–16px inside them.
const isOpenStep = (s: SetupStep) => s.required && s.status !== "completed";

export function Component() {
  const q = {{DOMAIN_A}}Queries.hub;
  const entry = useNavEntry("{{DOMAIN_A}}");   // NavItem after the permission filter (admin-shell)
  const setup = useQuery(q.setup());
  usePrefetchQuery(q.attention()); usePrefetchQuery(q.kpis());       // blocks load beside the gate,
  usePrefetchQuery(q.sections()); usePrefetchQuery(q.activity());    // not after it
  const returning = setup.data?.some(isOpenStep) === false;   // false while pending and in first run
  const create = (
    <Button variant="primary" asChild>
      <Link to="/{{DOMAIN_A}}/{{RESOURCES}}?panel=create">New {{RESOURCE}}</Link>
    </Button>
  );
  return (
    <PageShell title={entry.label} primaryAction={returning ? create : undefined}>
      <AsyncBoundary query={setup} skeleton={<PageSkeleton variant="hub" kpis={3} />}
        error={(retry) => <EmptyState variant="error-loading" onRetry={retry} />}>
        {(steps) => steps.some(isOpenStep)
          ? <FirstRun entry={entry} steps={steps} />
          : <ReturningHub entry={entry} />}
      </AsyncBoundary>
    </PageShell>
  );
}
```

During first run the next setup step is the page's one primary action, so the header create appears
with the returning hub ([standards/page-anatomy.md](standards/page-anatomy.md) §Page header).

## 4. Returning hub — four blocks, this order, nothing else

```tsx
// src/features/{{DOMAIN_A}}/components/ReturningHub.tsx
const LIST = "/{{DOMAIN_A}}/{{RESOURCES}}";
const pathOf = (href: string) => href.split("?")[0];

export function ReturningHub({ entry }: { entry: NavItem }) {
  const sections = entry.screens.filter((s) => s.to !== entry.hub);   // "Overview" is this page
  const open = new Set(sections.map((s) => s.to));      // rows and tiles of filtered-out screens drop
  return (
    <div className="space-y-12">
      <AttentionBlock open={open} />
      <KpiBlock open={open} />
      <SectionsBlock sections={sections} />
      <ActivityBlock />
    </div>
  );
}

const QUEUE = [   // row text = count + label: "3 {{RESOURCES}} failed"
  { key: "failed", label: "{{RESOURCES}} failed", tone: "danger", href: `${LIST}?status=failed` },
  { key: "overdue", label: "{{RESOURCES}} overdue", tone: "danger", href: `${LIST}?status=overdue` },
  { key: "mine", label: "awaiting your review", tone: "warning", href: "/{{DOMAIN_A}}/review?assignee=me" },
] as const;
const RANK = { danger: 0, warning: 1, info: 2 } as const;

function AttentionBlock({ open }: { open: Set<string> }) {
  const counts = useQuery({{DOMAIN_A}}Queries.hub.attention());
  return (
    <SectionCard id="attention" heading="Needs attention">
      <AsyncBoundary query={counts} skeleton={<PageSkeleton variant="list" rows={3} />}
        error={(retry) => <EmptyState variant="error-loading" dense onRetry={retry} />}>
        {(c) => {
          const rows = QUEUE.filter((row) => open.has(pathOf(row.href)) && c[row.key] > 0)
            .map((row) => ({ label: row.label, count: c[row.key], href: row.href, tone: row.tone }))
            .sort((a, b) => RANK[a.tone] - RANK[b.tone] || b.count - a.count).slice(0, 5);
          return rows.length > 0 ? <AttentionQueue items={rows} />
            : <EmptyState variant="no-data" dense title="Nothing needs attention" />;
        }}
      </AsyncBoundary>
    </SectionCard>
  );
}

function KpiBlock({ open }: { open: Set<string> }) {
  const kpis = useQuery({{DOMAIN_A}}Queries.hub.kpis());
  const since = daysAgoISO(7);           // lib/utils/datetime — the window the heading names
  const tiles = ([   // most global number first; no tile repeats an attention row's URL
    { id: "created", label: "Created", format: "number", href: `${LIST}?createdFrom=${since}` },
    { id: "completed", label: "Completed", format: "number",
      href: `${LIST}?status=completed&completedFrom=${since}` },
    { id: "onTime", label: "Completed on time", format: "percent", href: "/{{DOMAIN_A}}/reports?range=7d" },
  ] as const).filter((t) => open.has(pathOf(t.href)));
  const grid = (tilesNode: ReactNode) => <div className="grid gap-4 @2xl:grid-cols-3">{tilesNode}</div>;
  return (
    <SectionCard id="kpis" heading="Last 7 days">
      <div className="@container">
        <AsyncBoundary query={kpis} skeleton={grid(tiles.map((t) => <KpiTile.Skeleton key={t.id} />))}
          error={(retry) => <EmptyState variant="error-loading" dense onRetry={retry} />}>
          {(k) => grid(tiles.map((t) => (
            <KpiTile key={t.id} label={t.label} format={t.format} href={t.href}
              value={k[t.id].value} delta={k[t.id].delta} />
          )))}
        </AsyncBoundary>
      </div>
    </SectionCard>
  );
}

const STATUS_LINE: Record<string, (s: SectionStats) => string> = {   // keyed by NavScreen.to
  [LIST]: (s) => `${formatNumber(s.open)} open · ${formatNumber(s.total)} in total`,
  "/{{DOMAIN_A}}/review": (s) => `${formatNumber(s.waiting)} waiting for review`,
  "/{{DOMAIN_A}}/reports": (s) => `Updated ${formatTimestamp(s.reportsAt)}`,
  "/{{DOMAIN_A}}/automations": (s) => `${formatNumber(s.activeRules)} rules active`,
};

function SectionsBlock({ sections }: { sections: NavScreen[] }) {
  const stats = useQuery({{DOMAIN_A}}Queries.hub.sections());
  const ghost = useDelayedLoading(stats.isPending);       // the 200 ms guard before any ghost
  return (
    <SectionCard id="sections" heading="Sections">
      <div className="@container">
        <ul className="grid gap-4 @2xl:grid-cols-2">
          {sections.map((s) => (
            <li key={s.to}>
              <Card className="relative">   {/* the nav label is the card's only link; tabs are nav */}
                <Link to={s.to} className="font-medium after:absolute after:inset-0">{s.label}</Link>
                <p className="text-sm text-fg-muted">
                  {stats.data ? STATUS_LINE[s.to]?.(stats.data) : ghost && <SkLine w="60%" />}
                </p>
              </Card>
            </li>
          ))}
        </ul>
      </div>
    </SectionCard>
  );
}
```

`ActivityBlock` has `AttentionBlock`'s shape over `hub.activity()`: ten rows of who · when · what
([standards/admin-ux-conventions.md](standards/admin-ux-conventions.md) §Audit trail), each linking
`${recordPath}?event=${id}` so two changes to one record never repeat a URL; footer "View all
activity"; empty → dense `no-data` "No activity yet". Tile contract:
[standards/dashboard-and-charts.md](standards/dashboard-and-charts.md).

## 5. First run — a checklist, not a wall of zeros

```tsx
// src/features/{{DOMAIN_A}}/components/FirstRun.tsx — replaces the four blocks, never sits beside them
const STEP_TEXT = { "not-started": "Not started", "in-progress": "In progress",
  completed: "Completed", "cannot-start": "Cannot start yet" } as const;

export function FirstRun({ entry, steps }: { entry: NavItem; steps: SetupStep[] }) {
  const next = steps.find((s) => s.status === "not-started" || s.status === "in-progress");
  return (
    <div className="space-y-12">
      <EmptyState variant="onboarding" title={`Set up ${entry.label}`}
        description="Track every {{RESOURCE}} from intake to completion in one place."
        action={next && (
          <Button variant="primary" asChild><Link to={next.href}>{next.label}</Link></Button>
        )} />
      <SectionCard id="setup" heading="Setup steps">
        <ol className="space-y-3">   {/* GOV.UK task list: dependency order, status beside each step */}
          {steps.map((s) => (
            <li key={s.id} className="flex items-center justify-between gap-4">
              {s === next || s.status === "cannot-start"          // `next` is linked once: above
                ? <span aria-current={s === next ? "step" : undefined}>{s.label}</span>
                : <Link to={s.href}>{s.label}</Link>}
              {s.status === "completed" || s.status === "cannot-start"
                ? <span className="text-sm text-fg-muted">{STEP_TEXT[s.status]}</span>
                : <Badge tone={s.status === "in-progress" ? "info" : "neutral"}>{STEP_TEXT[s.status]}</Badge>}
            </li>
          ))}
        </ol>
      </SectionCard>
    </div>
  );
}
```

## 6. Every state, rendered

| Surface | Condition | Render |
|---|---|---|
| Route chunk loading | lazy import pending | shell fallback: `PageSkeleton variant="hub"`, read from `handle.pageType` |
| Setup gate pending | `setup.isPending` | real title; `hub` skeleton below after the 200 ms guard; block queries already in flight |
| Setup gate failed | `setup.isError` | full-page `error-loading` + Retry under the real title |
| First run | a required step not `completed` | onboarding `EmptyState` (its action = the next step's only link) + "Setup steps" card; no header create, no blocks |
| Block pending / failed | its own query | its own skeleton / `error-loading dense` + Retry inside that block only |
| Nothing waiting / no activity | 0 rows | dense `no-data`: "Nothing needs attention" / "No activity yet"; the block keeps its place |
| Section stats pending / failed | `sections` query | card links real at once; status lines ghost, then fill — or stay empty until the next refetch |
| Interval refetch (60 s) | `isFetching` | values change in place under `ContentDim`; no skeleton, no count-up replay |
| Role missing a section | screen filtered out | its queue row, tile and card are gone; the rest close ranks |
| Phone (< 768 px) | viewport | blocks stack in the same order, tiles 2 × 2, activity in a closed `<details>` |

<!-- IF:auth.enabled -->
The create action renders inside `<Can action="{{RESOURCES}}.create">`; without it the header has no
primary — nothing is promoted into the slot. A role left with one section lands on it instead of a
one-card hub, and a role that cannot finish setup sees onboarding without steps, naming who can
([standards/role-simplification.md](standards/role-simplification.md) §4 blocked surfaces, §7 landing per role).
<!-- /IF -->

## Anti-patterns

- `<DataTable`, `<Pagination`, a filter bar or bulk selection on the hub — link to the List instead.
- `<ChartFrame` or `<DateRangePicker` on the hub; a fifth `<KpiTile`, or a tile added to fill a row.
- A tile or row without `href`; a row with `count: 0`; a KPI and an attention row opening the same URL.
- A "Sections" card whose label is typed as a literal instead of read from `NavScreen.label`.
- KPI, section or activity data folded into the setup gate; one query feeding every block.
- `toast.error(` for a block that failed to load; `setInterval(` polling instead of `refetchInterval`.
- The setup checklist beside the returning blocks, or opened in a modal.

## Why this reads human-designed

- **Triage before telemetry.** The first block answers "what needs me now?"; numbers come second,
  navigation third, history last — the order a lead reads a morning briefing in.
- **Restraint.** Three tiles, no chart, no icon beside a number: the Reports section owns trends.
- **One vocabulary.** Card labels are the sidebar's and the tabs' labels; each place is learned once.
- **Every number is a door.** Rows, tiles and cards open the exact filtered list they summarise and
  carry its window; no two content links open the same URL — only the tabs repeat a card's.
- **First run is a plan.** A new area shows its purpose and the next step, not a grid of zeros.
- **Honest, local loading.** The title is real at t=0; each block fills or fails on its own.

## Sources

Hubs — [Cloudscape service dashboard](https://cloudscape.design/patterns/general/service-dashboard/) ·
[Cloudscape details page as hub](https://cloudscape.design/patterns/resource-management/details/details-page-as-hub/) ·
[Stripe Dashboard basics](https://docs.stripe.com/dashboard/basics) ·
[Pencil & Paper dashboard patterns](https://www.pencilandpaper.io/articles/ux-pattern-analysis-data-dashboards).
Attention and restraint — [NN/g dashboards](https://www.nngroup.com/articles/dashboards-preattentive/) ·
[NN/g complex applications](https://www.nngroup.com/articles/complex-application-design/).
First run and loading — [GOV.UK task list](https://design-system.service.gov.uk/components/task-list/) ·
[Carbon loading pattern](https://carbondesignsystem.com/patterns/loading-pattern/) ·
[TanStack Query prefetching](https://tanstack.com/query/latest/docs/framework/react/guides/prefetching).

See also: [standards/hub-pages.md](standards/hub-pages.md) ·
[standards/page-types.md](standards/page-types.md) ·
[standards/page-anatomy.md](standards/page-anatomy.md) ·
[standards/role-simplification.md](standards/role-simplification.md) ·
[examples/admin-dashboard.md](examples/admin-dashboard.md) ·
[examples/admin-record-page.md](examples/admin-record-page.md)

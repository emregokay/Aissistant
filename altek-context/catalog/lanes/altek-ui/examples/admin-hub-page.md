# Example: Admin Hub Page

Reference implementation of a work area's overview, the page its sidebar row opens: the four hub blocks (attention queue, KPI tiles, section cards, recent activity), the first-run checklist that replaces them, and the route, queries and skeletons behind both. Blocks, order and caps: [standards/hub-pages.md](standards/hub-pages.md); the type: [standards/page-types.md](standards/page-types.md). A later block leaves out what the first block shows and the imports between this project's own files.

HARD RULE: a generated hub deviating from this file's state handling (setup gate, one query and skeleton per block, silent refetch, permission-trimmed blocks) is a defect, not a variation.

On this kit a block is `WidgetCard`: it owns the block's loading, error and empty states. A tile is `KpiCard` inside `MetricGrid`. The attention queue is local: the kit has none. Application-owned: `src/app/nav.config.ts`, `src/hooks/useNav.ts`, `src/components/local/AttentionQueue.tsx`, `src/components/local/RouterAnchor.tsx` (all below), `usePermissions`, `api`.

## 1. Page: header real at t=0, body by setup state

```tsx
// src/features/team/pages/TeamHubPage.tsx
// FOCAL: "İlgi bekleyenler", the answer to "what needs me now?". PATTERN: quiet data surface. RHYTHM: 24 px between blocks.
import { usePrefetchQuery, useQuery } from "@tanstack/react-query";
import { Plus } from "lucide-react";
import { Link } from "react-router";
import { MetricGrid, WidgetCard } from "@altek/ui/components/data/DashboardKit";
import { KpiCard } from "@altek/ui/components/data/KpiCard";
import { Timeline } from "@altek/ui/components/data/Timeline";
import { AsyncBoundary } from "@altek/ui/components/feedback/DataStates";
import { EmptyState } from "@altek/ui/components/feedback/EmptyState";
import { KpiRowSkeleton, RecordListSkeleton, TimelineSkeleton } from "@altek/ui/components/feedback/PageSkeleton";
import { SkLine } from "@altek/ui/components/feedback/Skeleton";
import { PageShell } from "@altek/ui/components/layout/PageShell";
import { Badge } from "@altek/ui/components/ui/Badge";
import { Button } from "@altek/ui/components/ui/Button";
import { Card } from "@altek/ui/components/ui/Card";
import { useDelayedLoading } from "@altek/ui/hooks/useDelayedLoading";
import type { NavItem } from "@altek/ui/models/layout/nav-catalog";
import { formatRelative, today, toIso, addDays } from "@altek/ui/lib/format/date";
import { formatCount, formatPercent } from "@altek/ui/lib/format/number";
import { AttentionQueue, type AttentionItem } from "@/components/local/AttentionQueue";
import { RouterAnchor } from "@/components/local/RouterAnchor";
import { useNav } from "@/hooks/useNav";
import { Can } from "@/lib/permissions/Can";
import { isOpenStep, teamQueries, type SetupStep } from "../queries";

export function Component() {
  const screens = useNav("team")[0]?.items ?? [];        // after the permission filter
  const setup = useQuery(teamQueries.setup());
  usePrefetchQuery(teamQueries.attention()); usePrefetchQuery(teamQueries.kpis());      // blocks load beside the gate,
  usePrefetchQuery(teamQueries.sections()); usePrefetchQuery(teamQueries.activity());   // not after it
  const returning = setup.data?.some(isOpenStep) === false;   // false while pending and in first run
  return (
    <PageShell title="Ekip" actions={returning ? (
      <Can permission="users.create">
        <Button asChild icon={<Plus size={16} aria-hidden="true" />}><Link to="/users?panel=create">Yeni kullanıcı</Link></Button>
      </Can>
    ) : undefined}>
      <AsyncBoundary data={setup.data} isPending={setup.isPending} error={setup.error} onRetry={() => void setup.refetch()}
        emptyVariant="onboarding" emptySize="md"
        skeleton={<div className="flex flex-col gap-6"><RecordListSkeleton rows={3} /><KpiRowSkeleton count={3} /></div>}>
        {(steps) => steps.some(isOpenStep) ? <FirstRun steps={steps} /> : <ReturningHub screens={screens} />}
      </AsyncBoundary>
    </PageShell>
  );
}
```

```tsx
// src/features/team/routes.tsx (excerpt)
{ path: "/team", handle: { pageType: "hub" } satisfies RouteHandle, lazy: () => import("./pages/TeamHubPage") },
```

```ts
// src/app/nav.config.ts (excerpt)
import { ChartLine, ClipboardCheck, LayoutDashboard, Users } from "lucide-react";
{ title: "Ekip", panel: "team", aboutOthers: true, items: [
  { label: "Genel bakış", to: "/team", icon: LayoutDashboard },
  { label: "Kullanıcılar", to: "/users", icon: Users, permissions: ["users.read"] },
  { label: "İnceleme kuyruğu", to: "/team/review", icon: ClipboardCheck, permissions: ["users.review"] },
  { label: "Raporlar", to: "/analytics", icon: ChartLine, permissions: ["reports.read"] },
] },
```

```ts
// src/hooks/useNav.ts: the kit ships only the filter; the catalogue is the product's
import { visibleNav, type NavGroup } from "@altek/ui/models/layout/nav-catalog";
import { NAV } from "@/app/nav.config";
import { usePermissions } from "@/lib/permissions/Can";

export function useNav(panel: string): NavGroup[] {
  const { can } = usePermissions();
  return visibleNav(NAV, { can, canForOthers: can, isModuleEnabled: () => true, panel });
}
```

`NavGroup.aboutOthers` is required: the compiler asks who a panel is about. During first run the next setup step is the page's one primary action, so the header create appears with the returning hub.

## 2. Queries: a setup gate plus one query per block

```ts
// src/features/team/queries.ts: every hub query sits on the 60 s dashboard tier
import { queryOptions } from "@tanstack/react-query";
import { api } from "@/lib/api/client";

export interface SetupStep { id: string; label: string; href: string; status: "not-started" | "in-progress" | "completed" | "cannot-start"; required: boolean }
export const isOpenStep = (step: SetupStep) => step.required && step.status !== "completed";
export type QueueKey = "locked" | "invited" | "mine";
export interface KpiValue { value: string; change: number }
export interface SectionStats { total: number; active: number; waiting: number; reportsAt: string }
export interface ActivityRow { id: string; at: string; actor: string; summary: string; href: string }

const hubQuery = <T,>(part: string, path: string, params?: Record<string, string | number>) => queryOptions({
  staleTime: 60_000, refetchInterval: 60_000,            // polling pauses on a hidden tab
  queryKey: ["team", "hub", part] as const,
  queryFn: ({ signal }) => api.get<T>(path, { ...(params ? { params } : {}), signal }),
});
export const teamQueries = {
  setup: () => hubQuery<SetupStep[]>("setup", "/team/setup"),
  attention: () => hubQuery<Record<QueueKey, number>>("attention", "/team/attention"),
  kpis: () => hubQuery<Record<"created" | "active" | "onTime", KpiValue>>("kpis-7d", "/team/kpis", { range: "7d" }),
  sections: () => hubQuery<SectionStats>("sections", "/team/section-stats"),
  activity: () => hubQuery<ActivityRow[]>("activity", "/audit/recent", { entry: "team", limit: 10 }),
};
```

Aggregates never join the gate: a slow KPI query would otherwise blank the whole body.

## 3. Returning hub: four blocks, this order, nothing else

```tsx
// src/features/team/pages/TeamHubPage.tsx: the blocks
const LIST = "/users";
const pathOf = (href: string) => href.split("?")[0] ?? href;

function ReturningHub({ screens }: { screens: readonly NavItem[] }) {
  const sections = screens.filter((s) => s.to !== "/team");   // "Genel bakış" is this page
  const open = new Set(sections.map((s) => s.to));            // rows and tiles of filtered-out screens drop
  return (
    <div className="flex flex-col gap-6">
      <AttentionBlock open={open} />
      <KpiBlock open={open} />
      <SectionsBlock sections={sections} />
      <ActivityBlock />
    </div>
  );
}

const QUEUE = [   // row text = count + label
  { key: "locked", label: "kullanıcı kilitli", tone: "danger", href: `${LIST}?status=LOCKED` },
  { key: "mine", label: "inceleme sizi bekliyor", tone: "warning", href: "/team/review?assignee=me" },
  { key: "invited", label: "davet yanıt bekliyor", tone: "info", href: `${LIST}?status=INVITED` },
] as const;
const RANK = { danger: 0, warning: 1, info: 2 } as const;

function AttentionBlock({ open }: { open: Set<string> }) {
  const counts = useQuery(teamQueries.attention());
  const rows: AttentionItem[] = !counts.data ? [] : QUEUE.filter((row) => open.has(pathOf(row.href)) && (counts.data[row.key] ?? 0) > 0)
    .map((row) => ({ label: row.label, count: counts.data[row.key], href: row.href, tone: row.tone }))
    .sort((a, b) => RANK[a.tone] - RANK[b.tone] || b.count - a.count).slice(0, 5);
  return (
    <WidgetCard title="İlgi bekleyenler" isLoading={counts.isPending} skeleton={<RecordListSkeleton rows={3} />} reserveKey="team.attention"
      error={counts.isError ? "Sayılar okunamadı." : null} onRetry={() => void counts.refetch()}
      isEmpty={rows.length === 0} empty={<EmptyState variant="no-data" size="sm" title="Şu an bekleyen iş yok" />}>
      <AttentionQueue items={rows} />
    </WidgetCard>
  );
}

function KpiBlock({ open }: { open: Set<string> }) {
  const kpis = useQuery(teamQueries.kpis());
  const since = toIso(addDays(today(), -7));
  const tiles = ([   // most global number first; no tile repeats an attention row's URL
    { id: "active", label: "Aktif", href: `${LIST}?status=ACTIVE` },
    { id: "created", label: "Yeni", href: `${LIST}?createdAt=${since}..` },
    { id: "onTime", label: "Zamanında inceleme", href: "/analytics?period=last-30-days" },
  ] as const).filter((t) => open.has(pathOf(t.href)));
  return (
    <section aria-labelledby="team-kpis">
      <h2 id="team-kpis" className="mb-3 text-md font-semibold text-fg">Son 7 gün</h2>
      <MetricGrid count={tiles.length} tile="sm" isLoading={kpis.isPending} reserveKey="team.kpis">
        {tiles.map((t) => {
          const k = kpis.data?.[t.id];
          return (
            <KpiCard key={t.id} label={t.label} href={t.href} renderLink={(link) => <RouterAnchor {...link} />}
              value={k ? (t.id === "onTime" ? formatPercent(Number(k.value)) : formatCount(Number(k.value))) : undefined}
              hint={k ? `önceki 7 güne göre ${formatPercent(k.change, 1)}` : undefined}
              error={kpis.isError ? "Okunamadı" : null} onRetry={() => void kpis.refetch()} />
          );
        })}
      </MetricGrid>
    </section>
  );
}

const STATUS_LINE: Record<string, (s: SectionStats) => string> = {   // keyed by the nav item's `to`
  [LIST]: (s) => `${formatCount(s.active)} aktif · ${formatCount(s.total)} toplam`,
  "/team/review": (s) => `${formatCount(s.waiting)} inceleme bekliyor`,
  "/analytics": (s) => `Güncellendi: ${formatRelative(s.reportsAt)}`,
};

function SectionsBlock({ sections }: { sections: readonly NavItem[] }) {
  const stats = useQuery(teamQueries.sections());
  const ghost = useDelayedLoading(stats.isPending);       // the 200 ms guard before any ghost
  return (
    <WidgetCard title="Bölümler">
      <div className="@container">
        <ul className="grid gap-4 @2xl:grid-cols-2">
          {sections.map((s) => (
            <li key={s.to}>
              <Card className="relative p-4">   {/* the nav label is the card's only link */}
                <Link to={s.to} className="font-medium text-fg after:absolute after:inset-0">{s.label}</Link>
                <div className="mt-1 min-h-5 text-sm text-fg-muted">
                  {stats.data ? STATUS_LINE[s.to]?.(stats.data) : ghost ? <SkLine w="60%" /> : null}
                </div>
              </Card>
            </li>
          ))}
        </ul>
      </div>
    </WidgetCard>
  );
}

function ActivityBlock() {
  const activity = useQuery(teamQueries.activity());
  return (
    <WidgetCard title="Son hareketler" isLoading={activity.isPending} skeleton={<TimelineSkeleton items={5} />} reserveKey="team.activity"
      error={activity.isError ? "Hareketler okunamadı." : null} onRetry={() => void activity.refetch()}
      isEmpty={activity.data?.length === 0} empty={<EmptyState variant="no-data" size="sm" title="Henüz hareket yok" />}
      footer={<Link to="/audit?entry=team" className="text-sm font-medium text-brand">Tüm hareketler</Link>}>
      <Timeline entries={(activity.data ?? []).map((row) => ({ id: row.id, actor: row.actor, timestamp: formatRelative(row.at),
        title: <Link to={row.href} className="text-fg">{row.summary}</Link> }))} />
    </WidgetCard>
  );
}
```

```tsx
// src/components/local/AttentionQueue.tsx: the kit has none; every row is a link to the list filtered to exactly those
import { formatCount } from "@altek/ui/lib/format/number";

export interface AttentionItem { label: string; count: number; href: string; tone: "danger" | "warning" | "info" }

export function AttentionQueue({ items }: { items: AttentionItem[] }) {
  return (
    <ul className="divide-y divide-border-subtle">
      {items.map((item) => (
        <li key={item.href}>
          <Link to={item.href} className="flex min-h-11 items-center gap-3 py-2 text-base text-fg">
            <Badge tone={item.tone}>{formatCount(item.count)}</Badge>
            <span className="min-w-0">{item.label}</span>
          </Link>
        </li>
      ))}
    </ul>
  );
}
```

```tsx
// src/components/local/RouterAnchor.tsx: anything that renders a link takes renderLink; this is the app's router link
import type { ComponentPropsWithRef } from "react";

export function RouterAnchor({ href, ...rest }: ComponentPropsWithRef<"a">) {
  return <Link to={href ?? ""} {...rest} />;
}
```

## 4. First run: a checklist, not a wall of zeros

```tsx
// src/features/team/pages/TeamHubPage.tsx: replaces the four blocks, never sits beside them
const STEP_TEXT = { "not-started": "Başlanmadı", "in-progress": "Sürüyor", completed: "Tamamlandı", "cannot-start": "Henüz başlanamaz" } as const;

function FirstRun({ steps }: { steps: SetupStep[] }) {
  const next = steps.find((s) => s.status === "not-started" || s.status === "in-progress");
  return (
    <div className="flex flex-col gap-6">
      <EmptyState variant="onboarding" title="Ekip kurulumu" description="Her kullanıcıyı davetten ilk oturuma kadar tek yerden izleyin."
        action={next ? <Button asChild><Link to={next.href}>{next.label}</Link></Button> : undefined} />
      <WidgetCard title="Kurulum adımları">
        <ol className="flex flex-col gap-3">   {/* dependency order, status beside each step */}
          {steps.map((s) => (
            <li key={s.id} className="flex items-center justify-between gap-4">
              {s === next || s.status === "cannot-start"          // `next` is linked once: above
                ? <span aria-current={s === next ? "step" : undefined} className="min-w-0 text-fg">{s.label}</span>
                : <Link to={s.href} className="min-w-0 text-fg">{s.label}</Link>}
              {s.status === "completed" || s.status === "cannot-start"
                ? <span className="shrink-0 text-sm text-fg-muted">{STEP_TEXT[s.status]}</span>
                : <Badge tone={s.status === "in-progress" ? "info" : "neutral"}>{STEP_TEXT[s.status]}</Badge>}
            </li>
          ))}
        </ol>
      </WidgetCard>
    </div>
  );
}
```

## 5. Every state, rendered

| Surface | Condition | Render |
|---|---|---|
| Setup gate pending | `setup.isPending` | real title; the ghost after the 200 ms guard; block queries already in flight |
| Setup gate failed | `setup.error` | `error-loading` + retry under the real title |
| First run | a required step not `completed` | onboarding `EmptyState` (its action is the next step's only link) + "Kurulum adımları"; no header create, no blocks |
| Block pending / failed | its own query | its own ghost / its own sentence + retry inside that block only |
| Nothing waiting / no activity | 0 rows | `no-data` in the block; the block keeps its place |
| Section stats pending | `sections` | card links real at once; status lines ghost, then fill |
| Interval refetch (60 s) | `isFetching` | values change in place; no skeleton |
| Role missing a section | screen filtered out | its queue row, tile and card are gone; the rest close ranks |

## Anti-patterns

- `<DataTable`, `<Pagination`, a `FilterBar` or bulk selection on the hub: link to the List.
- `<ChartFrame` or `<PeriodPicker` on the hub; a fifth `<KpiCard`; a tile or row without a destination; a row with count 0.
- KPI, section or activity data folded into the setup gate; `toast.error(` for a block; `setInterval(` polling.

## Why this reads human-designed

- **Triage before telemetry.** The first block answers "what needs me now?"; numbers second, navigation third, history last.
- **Restraint.** Three tiles, no chart, no icon beside a number: Reports owns trends.
- **One vocabulary.** Card labels are the nav's labels; each place is learned once.
- **Every number is a door.** Rows, tiles and cards open the exact filtered list they summarise.
- **First run is a plan.** A new area shows its purpose and the next step, not a grid of zeros.

See also: [standards/hub-pages.md](standards/hub-pages.md) · [standards/page-types.md](standards/page-types.md) · [standards/page-anatomy.md](standards/page-anatomy.md) · [standards/role-simplification.md](standards/role-simplification.md) · [examples/admin-dashboard.md](examples/admin-dashboard.md) · [examples/admin-record-page.md](examples/admin-record-page.md)

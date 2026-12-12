# Example: Admin Record Page

Reference implementation of one user's record: a header with one status-driven primary action, a four-fact strip, section cards in anatomy order (key facts, a related-list preview, activity, folded secondary blocks, Danger zone), an "On this page" outline and a smart-sticky side column. Anatomy: [standards/page-anatomy.md](standards/page-anatomy.md); the type: [standards/page-types.md](standards/page-types.md). The domain carries on from [examples/admin-users-page.md](examples/admin-users-page.md), and a later block leaves out what the first block shows and the imports between this feature's own files.

HARD RULE: a generated record page deviating from this file's query split, per-section states or side-column contents is a defect, not a variation.

On this kit a section card is `ContentSection`, a block's four states are `AsyncBoundary`, a fold is `Disclosure`. Application-owned, NOT in the package: `src/hooks/useSmartSticky.ts` ([standards/admin-shell.md](standards/admin-shell.md) §Sticky rules), `src/components/local/PageOutline.tsx` (below), `src/components/local/TypedConfirmDialog.tsx` ([examples/admin-settings-hub.md](examples/admin-settings-hub.md)).

## 1. Page: one ordered list drives the cards and the outline

```tsx
// src/features/users/pages/UserRecordPage.tsx
// FOCAL: the record's name and status. PATTERN: main column + side column, 2fr 1fr. RHYTHM: PageShell's 24 px.
import { useMutation, useQuery, useQueryClient, type UseQueryResult } from "@tanstack/react-query";
import type { ColumnDef } from "@tanstack/react-table";
import { Fragment, useRef, useState, type ReactNode } from "react";
import { Link, useNavigate, useParams } from "react-router";
import { AuditTrail } from "@altek/ui/components/data/AuditTrail";
import { DataTable } from "@altek/ui/components/data/DataTable";
import { DefinitionList } from "@altek/ui/components/data/DefinitionList";
import { AsyncBoundary, ContentSection } from "@altek/ui/components/feedback/DataStates";
import { EmptyState } from "@altek/ui/components/feedback/EmptyState";
import { FieldListSkeleton, RecordListSkeleton } from "@altek/ui/components/feedback/PageSkeleton";
import { SkeletonFrame } from "@altek/ui/components/feedback/SkeletonFrame";
import { PageShell } from "@altek/ui/components/layout/PageShell";
import { Badge } from "@altek/ui/components/ui/Badge";
import { Button } from "@altek/ui/components/ui/Button";
import { Card } from "@altek/ui/components/ui/Card";
import { Disclosure } from "@altek/ui/components/ui/Disclosure";
import { StatusBadge } from "@altek/ui/components/ui/StatusBadge";
import { Stepper } from "@altek/ui/components/ui/Stepper";
import { formatDate, formatDateTime } from "@altek/ui/lib/format/date";
import { formatCount } from "@altek/ui/lib/format/number";
import { toast } from "@altek/ui/lib/utils/toast";
import { PageOutline, type OutlineEntry } from "@/components/local/PageOutline";
import { TypedConfirmDialog } from "@/components/local/TypedConfirmDialog";
import { useSmartSticky } from "@/hooks/useSmartSticky";
import { api, type Page } from "@/lib/api/client";
import { Can } from "@/lib/permissions/Can";
import { UserDrawer } from "../components/UserDrawer";
import { useUserPanel } from "../hooks/useUserPanel";

const LABEL = { details: "Bilgiler", tasks: "Görevler", activity: "Hareketler", sync: "Eşitleme", danger: "Tehlikeli bölge" } as const;
type CardKey = keyof typeof LABEL;

export function Component() {
  const { id = "" } = useParams();
  const qc = useQueryClient();
  const record = useQuery(userRecordQuery(id));      // identity: title, facts, key facts
  const tasks = useQuery(userTasksQuery(id));        // every section fetches on mount, none gates the page
  const activity = useQuery(userActivityQuery(id));
  const panel = useUserPanel();
  const unlock = useMutation({ mutationFn: () => api.post<UserRecord>(`/users/${id}/unlock`),
    onSuccess: (saved) => { qc.setQueryData(recordKey(id), saved); toast.success("Kilit açıldı"); },
    onError: (err) => toast.error(err, "Kilit açılamadı") });
  if (record.isError) return (                       // the only full-page error; the URL stays
    <PageShell title="Bu kullanıcı açılamadı">
      <EmptyState variant="error-loading" action={<Button variant="secondary" onClick={() => void record.refetch()}>Tekrar dene</Button>} />
    </PageShell>
  );
  const r = record.data;
  const edit = (variant: "primary" | "secondary") => <Button variant={variant} asChild><Link to={panel.editHref(id)}>Düzenle</Link></Button>;
  const order: CardKey[] = r?.sync.status === "failed"           // needs action first; rare content last
    ? ["sync", "details", "tasks", "activity", "danger"] : ["details", "tasks", "activity", "sync", "danger"];
  const cards: Record<CardKey, ReactNode> = {
    details: (
      <ContentSection id="details" title={LABEL.details}>
        <SkeletonFrame isLoading={record.isPending} skeleton={<FieldListSkeleton fields={2} />}>
          <DefinitionList labels="plain" items={r ? [{ label: "E-posta", value: r.email }, { label: "Oluşturulma", value: formatDateTime(r.createdAt) }] : []} />
        </SkeletonFrame>
      </ContentSection>
    ),
    tasks: <TasksCard query={tasks} recordId={id} />,
    activity: (
      <ContentSection id="activity" title={LABEL.activity}
        actions={<Link to={`/audit?subject=users/${id}`} className="text-sm font-medium text-brand">Tümünü gör</Link>}>
        <AuditTrail caption="Bu kullanıcının hareketleri" entries={activity.data?.rows} isLoading={activity.isPending}
          error={activity.error} onRetry={() => void activity.refetch()} reserveKey="users.record.activity" />
      </ContentSection>
    ),
    sync: <SyncCard record={record} />,
    danger: r ? <Can permission="users.delete"><DangerCard record={r} /></Can> : null,
  };
  const failed: Partial<Record<CardKey, boolean>> = { tasks: tasks.isError, activity: activity.isError };
  const outline: OutlineEntry[] = order.map((key) => ({ id: key, label: LABEL[key], hasError: failed[key] ?? false }));
  return (
    <PageShell title={r?.name ?? ""} isLoading={record.isPending} breadcrumb={<Link to="/users" className="text-sm text-fg-muted">Kullanıcılar</Link>}
      actions={r?.status === "LOCKED"
        ? <>{edit("secondary")}<Button loading={unlock.isPending} onClick={() => unlock.mutate()}>Kilidi aç</Button></> : edit("primary")}>
      <Card className="p-4">
        <SkeletonFrame isLoading={record.isPending} skeleton={<FieldListSkeleton fields={4} />} reserveKey="users.record.facts">
          <DefinitionList labels="plain" className="lg:grid-cols-4" items={r ? [
            { label: "Durum", value: <StatusBadge domain="user" status={r.status} /> },
            { label: "Rol", value: ROLE_LABELS[r.role] },
            { label: "Son düzenleyen", value: r.updatedBy },
            { label: "Güncellendi", value: formatDateTime(r.updatedAt) },
          ] : []} />
        </SkeletonFrame>
      </Card>
      <div className="@container">
        <PageOutline variant="row" sections={outline} />
        <div className="mt-6 grid gap-6 @[52rem]:mt-0 @[52rem]:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
          <div className="min-w-0 space-y-6">{order.map((key) => <Fragment key={key}>{cards[key]}</Fragment>)}</div>
          <RecordSide outline={outline} record={r} />
        </div>
      </div>
      <UserDrawer onSaved={(saved) => {
        qc.setQueryData<UserRecord>(recordKey(id), (old) => old && { ...old, ...saved });
        void qc.invalidateQueries({ queryKey: recordKey(id), exact: true });
      }} />
    </PageShell>
  );
}
```

```tsx
// src/features/users/routes.tsx (excerpt)
{ path: "/users/:id", handle: { pageType: "record" } satisfies RouteHandle, lazy: () => import("./pages/UserRecordPage") },
```

No loader awaits the record: the page renders at t=0 with the header ghost. `PageShell` takes a string `title` and swaps the whole header for `HeaderSkeleton` while `isLoading`, with no 200 ms guard of its own. The four facts come from the set every record has, so none is ever empty; none repeats in the Details card. Primary and secondary swap with the status: a locked user's next step is "Kilidi aç".

## 2. Queries: one identity query, one query per data section

```ts
// src/features/users/queries.ts: what the record page adds
import type { AuditEntry } from "@altek/ui/components/data/AuditTrail";

export interface UserRecord extends User {
  updatedAt: string; updatedBy: string; lifecycle: Array<{ label: string; at: string | null }>;
  sync: { status: "ok" | "failed"; at: string; error: string | null }; source: Array<{ label: string; value: string }>;
}
export interface UserTask { id: string; title: string; dueOn: string }
export const recordKey = (id: string) => [...userKeys.all, "record", id] as const;
export const userRecordQuery = (id: string) => queryOptions({
  queryKey: recordKey(id), staleTime: 0, refetchOnMount: "always",
  queryFn: ({ signal }) => api.get<UserRecord>(`/users/${id}`, { signal }),
});
// previews read the real list endpoints with a limit: never an aggregate "everything" request
export const userTasksQuery = (id: string) => queryOptions({ queryKey: [...recordKey(id), "tasks"] as const,
  queryFn: ({ signal }) => api.get<Page<UserTask>>("/tasks", { params: { userId: id, limit: 10, sortBy: "dueOn", sortOrder: "asc" }, signal }) });
export const userActivityQuery = (id: string) => queryOptions({ queryKey: [...recordKey(id), "activity"] as const,
  queryFn: ({ signal }) => api.get<Page<AuditEntry>>("/audit", { params: { subject: `users/${id}`, limit: 10 }, signal }) });
```

## 3. A related-list preview

```tsx
// src/features/users/pages/UserRecordPage.tsx: the same file, below the page
const TASK_COLUMNS: Array<ColumnDef<UserTask, unknown>> = [
  { accessorKey: "title", header: "Görev", meta: { label: "Görev", card: "title" },
    cell: ({ row }) => <Link to={`/tasks/${row.original.id}`} className="font-medium text-fg">{row.original.title}</Link> },
  { accessorKey: "dueOn", header: "Son gün", meta: { label: "Son gün", fit: "content", card: "compact" },
    cell: ({ row }) => formatDate(row.original.dueOn) },
];

function TasksCard({ query, recordId }: { query: UseQueryResult<Page<UserTask>>; recordId: string }) {
  const all = `/tasks?userId=${recordId}`;     // the List filtered by this record
  const total = query.data?.pagination.total ?? 0;
  return (
    <ContentSection id="tasks" title={LABEL.tasks} description="Bu kullanıcıya bağlı görevler, en yakın son gün önce."
      actions={<Button size="sm" variant="secondary" asChild><Link to={`${all}&panel=create`}>Görev ekle</Link></Button>}>
      <AsyncBoundary data={query.data} isPending={query.isPending} error={query.error} onRetry={() => void query.refetch()}
        isEmpty={(page) => page.rows.length === 0} emptyVariant="no-data" emptyTitle="Bağlı görev yok"
        skeleton={<RecordListSkeleton rows={5} />}>
        {(page) => (
          <DataTable caption="Bağlı görevler" density="compact" columns={TASK_COLUMNS} getRowId={(task) => task.id}
            rows={total > 10 ? page.rows.slice(0, 5) : page.rows} isFetching={query.isFetching}
            footer={total > 10 ? <Link to={all} className="text-sm font-medium text-brand">Tümünü gör ({formatCount(total)})</Link> : undefined} />
        )}
      </AsyncBoundary>
    </ContentSection>
  );
}
```

Up to 10 related rows render in full; past 10 the card previews 5 and a counted link opens the filtered List. `AuditTrail` owns its ghost, its empty state and its retry; `AsyncBoundary` takes `data`, `isPending` and `error`, never a `query`. `ContentSection` has no footer slot: a link sits in `actions` or under the table.

## 4. Folded secondary blocks, Danger zone

```tsx
// src/features/users/pages/UserRecordPage.tsx: folds and the Danger zone
function Fold({ summary, needsAction = false, children }: { summary: ReactNode; needsAction?: boolean; children: ReactNode }) {
  const [open, setOpen] = useState(needsAction);   // needs action: open; the rest start closed
  return <Disclosure open={open} onOpenChange={setOpen} summary={summary} panelClassName="pb-2 pl-6 text-sm text-fg">{children}</Disclosure>;
}

function SyncCard({ record }: { record: UseQueryResult<UserRecord> }) {
  const retry = useMutation({ mutationFn: (id: string) => api.post(`/users/${id}/sync`),
    onSuccess: () => toast.success("Eşitleme başladı"), onError: (err) => toast.error(err, "Eşitleme başlatılamadı") });
  return (
    <ContentSection id="sync" title={LABEL.sync} description="Dizin eşitlemesinin durumu, kaydın kaynağı.">
      <AsyncBoundary data={record.data} isPending={record.isPending} error={record.error} onRetry={() => void record.refetch()}
        skeleton={<RecordListSkeleton rows={2} />} emptyVariant="no-data">
        {(r) => (
          <div className="flex flex-col gap-2">
            <Fold needsAction={r.sync.status === "failed"}
              summary={<span className="flex items-center gap-2">Eşitleme durumu {r.sync.error ? <Badge tone="danger">Başarısız</Badge> : null}</span>}>
              <p>{formatDateTime(r.sync.at)}{r.sync.error ? `: ${r.sync.error}` : ""}</p>
              {r.sync.error
                ? <Button size="sm" variant="secondary" className="mt-2" loading={retry.isPending} onClick={() => retry.mutate(r.id)}>Yeniden eşitle</Button> : null}
            </Fold>
            <Fold summary={`Kaynak bilgileri (${r.source.length})`}><DefinitionList labels="plain" items={r.source} /></Fold>
          </div>
        )}
      </AsyncBoundary>
    </ContentSection>
  );
}

function DangerCard({ record }: { record: UserRecord }) {
  const [confirming, setConfirming] = useState(false);
  const navigate = useNavigate();
  const qc = useQueryClient();
  const remove = useMutation({ mutationFn: () => api.del(`/users/${record.id}`),
    onSuccess: () => {                                    // close, leave with replace, toast on the List
      setConfirming(false); toast.success(`${record.name} silindi`);
      void qc.invalidateQueries({ queryKey: userKeys.lists() }); void navigate("/users", { replace: true });
    },
    onError: (err) => toast.error(err, "Kullanıcı silinemedi") });
  return (
    <ContentSection id="danger" title={LABEL.danger} className="border-danger/60">
      <div className="flex flex-wrap items-center justify-between gap-4">
        <p className="min-w-0 text-sm text-fg-muted">Kullanıcı tamamen silinir, geçmişi anonimleşir. Geri alınamaz.</p>
        <Button variant="destructive-outline" onClick={() => setConfirming(true)}>Kullanıcıyı sil</Button>
      </div>
      <TypedConfirmDialog open={confirming} onOpenChange={setConfirming} title="Kullanıcı silinsin mi?" phrase={record.name}
        impact="Bu işlem geri alınamaz." confirmLabel="Kullanıcıyı sil" isPending={remove.isPending} onConfirm={() => remove.mutate()} />
    </ContentSection>
  );
}
```

`ContentSection` has no `tone`: the Danger zone is its `className`, on its own border. `ConfirmDialog` has no typed gate and no `confirmDisabled`: the typed name is `Modal` composed in `TypedConfirmDialog`.

## 5. Side column: outline, state card, one line

```tsx
// src/features/users/pages/UserRecordPage.tsx: the side column
function RecordSide({ outline, record }: { outline: OutlineEntry[]; record: UserRecord | undefined }) {
  const ref = useRef<HTMLElement>(null);
  useSmartSticky(ref);
  const steps = record?.lifecycle ?? [];
  const current = steps.findIndex((step) => step.at === null);
  return (
    <aside ref={ref} aria-label="Bu kullanıcı hakkında" className="flex flex-col gap-4 self-start">
      <PageOutline variant="rail" sections={outline} />
      <Card className="p-4">
        <h2 className="mb-3 text-md font-semibold text-fg">Durum</h2>
        <Stepper ariaLabel="Hesabın durumu" current={current < 0 ? steps.length : current}
          steps={steps.map((step) => ({ label: step.label, detail: step.at ? formatDate(step.at) : undefined }))} />
      </Card>
      {record ? <p className="text-xs text-fg-muted">Son düzenleyen: {record.updatedBy}</p> : null}
    </aside>
  );
}
```

```tsx
// src/components/local/PageOutline.tsx: the kit has none. A real product also measures: it renders past 1.5 screens.
import { useEffect, useState } from "react";
import { SelectControl } from "@altek/ui/components/form/Select";

export interface OutlineEntry { id: string; label: string; hasError: boolean }

export function PageOutline({ sections, variant }: { sections: OutlineEntry[]; variant: "rail" | "row" }) {
  const [current, setCurrent] = useState(sections[0]?.id);
  const ids = sections.map((section) => section.id).join();
  useEffect(() => {
    const seen = new IntersectionObserver((entries) => {
      for (const entry of entries) if (entry.isIntersecting) setCurrent(entry.target.id);
    }, { rootMargin: "-20% 0px -70% 0px" });
    for (const id of ids.split(",")) { const node = document.getElementById(id); if (node) seen.observe(node); }
    return () => seen.disconnect();
  }, [ids]);
  if (variant === "row") return (
    <div className="sticky top-2 z-(--z-sticky) @[52rem]:hidden">
      <SelectControl ariaLabel="Bu sayfada" placeholder="Bu sayfada" value={null} options={sections.map((s) => ({ value: s.id, label: s.label }))}
        onChange={(id) => { if (id) document.getElementById(id)?.scrollIntoView(); }} />
    </div>
  );
  return (
    <nav aria-label="Bu sayfada" className="hidden @[52rem]:block">
      <ul className="flex flex-col gap-1 text-sm">
        {sections.map((s) => <li key={s.id}><a href={`#${s.id}`} aria-current={s.id === current ? "location" : undefined}
          className="flex items-center justify-between gap-2 text-fg-muted aria-[current]:font-medium aria-[current]:text-fg">
          {s.label}{s.hasError ? <span className="text-xs text-danger">Hata</span> : null}</a></li>)}
      </ul>
    </nav>
  );
}
```

## 6. Every state, rendered

| Surface | Condition | Render |
|---|---|---|
| Cold deep link | `record.isPending` | `HeaderSkeleton`, one ghost per fact; card headings real, bodies ghost after the 200 ms guard |
| Record missing or failing | `record.isError` | full-page `error-loading` + "Tekrar dene", URL kept, no redirect |
| Section pending / failed | its query | its own ghost / `error-loading` + retry in that card only; the outline marks the entry |
| Related rows | 0 / more than 10 | `no-data` "Bağlı görev yok", the card's action is the way forward / first 5 rows + "Tümünü gör (N)" |
| Sync failed | `sync.status === "failed"` | the card moves first, its fold opens with "Yeniden eşitle" |
| Status locked | identity loaded | primary "Kilidi aç"; "Düzenle" drops to secondary |
| Edit | `?panel=edit&id=` | `UserDrawer` over the page; save closes it and patches the record |

## Anti-patterns

- `useQuery(["users", id, "everything"])` gating the page; a query per field or per row; a `loader` awaiting the record; `toast.error(` in a section's error path.
- A column of "—" for empty optional fields: omit them. All folds open; fold labels "Daha fazla" or "Detay". `position: sticky; top: 0` on the side column.
- A `<form` or `<table` in the side column; "Kullanıcıyı sil" in the header as well: the Danger zone is its one place.

## Why this reads human-designed

- **Reads like a briefing.** What it is, four facts, detail, history, top to bottom, with one action to take: the step the status calls for.
- **Previews, not dumps.** Five rows and a counted link keep every card one glance tall.
- **Quiet until something is wrong.** Folds stay closed; a failing sync rises to the top, opens itself and brings its fix. Each card fills or fails alone.

See also: [standards/page-anatomy.md](standards/page-anatomy.md) · [standards/page-types.md](standards/page-types.md) · [standards/crud-surfaces.md](standards/crud-surfaces.md) · [standards/kit-easy-to-miss.md](standards/kit-easy-to-miss.md) · [examples/admin-users-page.md](examples/admin-users-page.md) · [examples/admin-hub-page.md](examples/admin-hub-page.md)

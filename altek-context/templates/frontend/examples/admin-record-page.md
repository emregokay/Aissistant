# Example: Admin Record Page

Reference implementation of one `{{RESOURCE}}` of the `{{DOMAIN_A}}` entry: a header with one
status-driven primary action and a four-fact summary strip, section cards in anatomy order (key facts, a
related-list preview, activity, folded secondary blocks, Danger zone), an "On this page" outline and a
smart-sticky side column. Anatomy is normative in [standards/page-anatomy.md](standards/page-anatomy.md),
the Record type in [standards/page-types.md](standards/page-types.md), the outline in
[standards/crud-surfaces.md](standards/crud-surfaces.md) §"On this page".

HARD RULE: a generated record page deviating from this file's query split, per-section states or
side-column contents is a defect, not a variation.

## 1. Route and queries — one identity query, one query per data section

```tsx
// src/features/{{DOMAIN_A}}/routes.tsx (excerpt) — static handle; the shell's route fallback is `detail`
{ path: "/{{DOMAIN_A}}/{{RESOURCES}}/:id", handle: { pageType: "record" } satisfies RouteHandle,
  lazy: () => import("./pages/<Domain>RecordPage") },

// src/features/{{DOMAIN_A}}/queries.ts (record excerpt) — list rows prefetch detail(id) on hover and focus
detail: (id: string) => queryOptions({
  queryKey: [...{{DOMAIN_A}}Queries.all(), "detail", id] as const,
  queryFn: ({ signal }) => api.get<{{RESOURCE_CLASS}}Dto>(`/{{RESOURCES}}/${id}`, { signal }),
  staleTime: 0, refetchOnMount: "always",
}),
// previews reuse the real list factories with a limit — never an aggregate "everything" request
related: (id: string) => {{DOMAIN_B}}Queries.list({ {{RESOURCE}}Id: id, limit: 10, sortBy: "createdAt", sortOrder: "desc" }),
activity: (id: string) => auditQueries.list({ subject: `{{RESOURCES}}/${id}`, limit: 10 }),
```

No loader awaits the record: the page renders at t=0 with a title ghost when `detail(id)` is not cached
yet ([standards/page-anatomy.md](standards/page-anatomy.md) §Section loading and errors).

## 2. Page — one ordered list drives the cards and the outline

```tsx
// src/features/{{DOMAIN_A}}/pages/<Domain>RecordPage.tsx
// FOCAL: the record name with its status. PATTERN: main column + side column, 2fr 1fr (quiet data
// surface). RHYTHM: 48px between cards, 12px inside; the side column holds three quiet blocks.
const LABEL = { details: "Details", related: "{{DOMAIN_B}}", activity: "Activity",
  sync: "Sync and source", danger: "Danger zone" } as const;
type CardKey = keyof typeof LABEL;

export function Component() {
  const { id = "" } = useParams();
  const record = useQuery({{DOMAIN_A}}Queries.detail(id));      // identity: title, facts, key facts
  const related = useQuery({{DOMAIN_A}}Queries.related(id));    // every section fetches on mount
  const activity = useQuery({{DOMAIN_A}}Queries.activity(id));
  const approve = useApprove(id);                                // mutation + settle toast
  const duplicate = useDuplicate(id);
  const archive = useArchive(id);
  const main = useRef<HTMLDivElement>(null);
  useSmartSticky(main);                                          // both columns are smart-sticky
  if (record.isError) return (                                   // the only full-page error
    <PageShell title="This {{RESOURCE}} is unavailable">
      <EmptyState variant="error-loading" onRetry={() => record.refetch()} />
    </PageShell>
  );
  const r = record.data;                                         // undefined → title and fact ghosts
  const pending = r?.status === "pending";
  const edit = (variant: "primary" | "secondary") => (
    <Button key="edit" variant={variant} asChild><Link to="?panel=edit">Edit {{RESOURCE}}</Link></Button>
  );
  const order: CardKey[] = r?.sync.status === "failed"           // needs action first; rare content last
    ? ["sync", "details", "related", "activity", "danger"]
    : ["details", "related", "activity", "sync", "danger"];
  const cards = {
    details: <DetailsCard record={record} />,
    related: <RelatedCard query={related} recordId={id} />,
    activity: <ActivityCard query={activity} recordId={id} />,
    sync: <SyncCard record={record} />,
    danger: <DangerZoneCard record={record} />,
  };
  const errors: Partial<Record<CardKey, boolean>> = { related: related.isError, activity: activity.isError };
  const outline = order.map((key) => ({ id: key, label: LABEL[key], hasError: errors[key] }));
  return (
    <PageShell
      title={r?.name}
      primaryAction={r && (pending
        ? <Button variant="primary" loading={approve.isPending} onClick={() => approve.mutate()}>
            Approve {{RESOURCE}}</Button>
        : edit("primary"))}
      secondaryActions={[pending ? edit("secondary") : undefined,
        <Button key="dup" variant="secondary" onClick={() => duplicate.mutate()}>Duplicate</Button>]}
      overflow={[{ label: "Archive {{RESOURCE}}", onSelect: () => archive.mutate() }]}
      summary={[                                               // labels real at t=0, values ghost
        { label: "Status", value: r && <Badge tone={statusTone[r.status]}>{STATUS_LABEL[r.status]}</Badge> },
        { label: "Owner", value: r?.owner.name },
        { label: "Amount", value: r && formatCurrency(r.amount) },
        { label: "Updated", value: r && formatTimestamp(r.updatedAt) },
      ]}
    >
      <div className="record-split">
        <PageOutline variant="row" className="outline-row" sections={outline} />
        <div className="record-split-grid grid gap-8">
          <div ref={main} className="min-w-0 space-y-12 self-start">
            {order.map((key) => <Fragment key={key}>{cards[key]}</Fragment>)}
          </div>
          <RecordSide outline={outline} record={r} />
        </div>
      </div>
      <EditDrawer id={id} />   {/* ResourceDrawer mode="edit", open while ?panel=edit */}
    </PageShell>
  );
}
```

Edit, archive and delete follow [standards/crud-surfaces.md](standards/crud-surfaces.md) (drawer URL
contract, delete flows, close-then-sync); the four facts come from the set every record has, so none is
ever empty, and none is repeated in the Details card.

## 3. Key facts and a related-list preview

```tsx
function DetailsCard({ record }: { record: UseQueryResult<{{RESOURCE_CLASS}}Dto> }) {
  return (
    <SectionCard id="details" heading={LABEL.details}>
      <AsyncBoundary query={record} skeleton={<PageSkeleton variant="form" fields={6} />}>
        {(r) => (
          <div className="@container">
            <dl className="grid gap-x-8 gap-y-3 @xl:grid-cols-2">
              {detailRows(r).filter((row) => row.value != null && row.value !== "").map((row) => (
                <div key={row.label}>
                  <dt className="text-sm text-fg-muted">{row.label}</dt>
                  <dd>{row.value}</dd>
                </div>
              ))}
            </dl>
          </div>
        )}
      </AsyncBoundary>
    </SectionCard>
  );
}

type RelatedCardProps = { query: UseQueryResult<Page<RelatedRow>>; recordId: string };
function RelatedCard({ query, recordId }: RelatedCardProps) {
  const navigate = useNavigate();
  const all = `/{{DOMAIN_B}}?{{RESOURCE}}Id=${recordId}`;          // the List filtered by this record
  const total = query.data?.pagination.total ?? 0;
  return (
    <SectionCard id="related" heading={LABEL.related} description="Linked to this {{RESOURCE}}, newest first."
      actions={[<Button key="add" asChild><Link to={`${all}&panel=create`}>Add {{DOMAIN_B}}</Link></Button>]}
      footer={total > 10 && <Link to={all}>View all {formatNumber(total)} {{DOMAIN_B}}</Link>}>
      <AsyncBoundary query={query} skeleton={<PageSkeleton variant="list" rows={5} />}
        error={(retry) => <EmptyState variant="error-loading" dense onRetry={retry} />}>
        {(page) => page.rows.length === 0
          ? <EmptyState variant="no-data" dense title="No {{DOMAIN_B}} linked yet" />
          : <DataTable tableId="{{RESOURCE}}-related" density="compact" pagination={false}
              columns={relatedColumns} data={total > 10 ? page.rows.slice(0, 5) : page.rows}
              onRowClick={(row) => navigate(`/{{DOMAIN_B}}/${row.id}`)} />}
      </AsyncBoundary>
    </SectionCard>
  );
}
```

Up to 10 related rows render in full; past 10 the card previews 5 and its footer opens the filtered List
([standards/page-types.md](standards/page-types.md) §Anatomy per type). `ActivityCard` has the same shape
over `activity(id)`: audit rows of actor · time · change, footer "View all activity".

## 4. Folded secondary blocks

```tsx
function SyncCard({ record }: { record: UseQueryResult<{{RESOURCE_CLASS}}Dto> }) {
  const retry = useRetrySync();                                  // settle toast: "Sync started"
  const failed = record.data?.sync.status === "failed";
  return (
    <SectionCard id="sync" heading={LABEL.sync}
      description="Integration state and where this {{RESOURCE}} came from.">
      <AsyncBoundary query={record} skeleton={<PageSkeleton variant="list" rows={2} />}>
        {(r) => (
          <>
            <details open={failed}>                              {/* needs action → open */}
              <summary>Sync status {failed && <Badge tone="danger">Failed</Badge>}</summary>
              <p>{failed ? `Failed ${formatTimestamp(r.sync.at)}: ${r.sync.error}`
                : `Synced ${formatTimestamp(r.sync.at)}`}</p>
              {failed && (
                <Button loading={retry.isPending} onClick={() => retry.mutate(r.id)}>Retry sync</Button>
              )}
            </details>
            <details>
              <summary>Source and attribution ({r.source.length})</summary>
              <SourceList fields={r.source} />                   {/* set fields only */}
            </details>
          </>
        )}
      </AsyncBoundary>
    </SectionCard>
  );
}
```

`DangerZoneCard` is last with `tone="danger"`: one row "Delete this {{RESOURCE}}" plus its consequence
sentence, opening `ConfirmDialog` with the typed name; success navigates to the List with `replace` and
toasts ([standards/admin-ux-conventions.md](standards/admin-ux-conventions.md) §Danger zone).

## 5. Side column — outline, state card, one line; smart-sticky

```tsx
function RecordSide({ outline, record }: { outline: OutlineEntry[]; record?: {{RESOURCE_CLASS}}Dto }) {
  const ref = useRef<HTMLElement>(null);
  useSmartSticky(ref);                                           // standards/admin-shell.md §Sticky rules
  return (
    <aside ref={ref} aria-label="About this {{RESOURCE}}" className="space-y-6 self-start">
      <PageOutline variant="rail" className="outline-rail" sections={outline} />
      <Card header={<p className="text-sm font-medium">State</p>}>
        <ol className="space-y-1 text-sm">
          {record?.lifecycle.map((step) => (                     // Submitted · Approved · Completed
            <li key={step.label} className={step.at ? undefined : "text-fg-muted"}>
              {step.label}{step.at && ` · ${formatTimestamp(step.at)}`}
            </li>
          ))}
        </ol>
      </Card>
      {record && <p className="text-xs text-fg-muted">Last edited by {record.updatedBy.name}</p>}
    </aside>
  );
}
```

```css
/* src/styles/globals.css — the side column of standards/page-anatomy.md: 2fr 1fr from a 52rem container */
.record-split { container-type: inline-size; }
.record-split .outline-rail { display: none; }
@container (min-width: 52rem) {
  .record-split-grid { grid-template-columns: minmax(0, 2fr) minmax(0, 1fr); }
  .record-split .outline-row { display: none; }
  .record-split .outline-rail { display: block; }
}
```

Narrower than 52rem the page is one column: the outline is the sticky `<select>` row above the cards and
the state card and note follow the last section. `PageOutline` renders only when the page is taller than
1.5 screens — measured, not counted.

## 6. Every state, rendered

| Surface | Condition | Render |
|---|---|---|
| Row hovered, then opened | `detail(id)` prefetched | real title and facts at once; card headings real, bodies fill as their queries land |
| Cold deep link | lazy chunk, then `detail(id)` pending | route fallback `detail` skeleton, then a title ghost and one ghost per fact |
| Record missing or failing | `record.isError` | full-page `error-loading` + Retry, URL kept — no redirect |
| Section pending | its query pending | its own skeleton in final geometry (5 preview rows) after the 200 ms guard |
| Section failed | its query errored | `error-loading dense` + Retry in that card only; the outline marks the entry |
| No related rows | total 0 | dense `no-data` in the card; the card's "Add" action is the way forward |
| More than 10 related | total > 10 | first 5 rows + footer "View all N {{DOMAIN_B}}" |
| Sync failed | `sync.status === "failed"` | the Sync card moves first and its fold opens with "Retry sync" |
| Status `pending` | identity loaded | primary "Approve {{RESOURCE}}"; Edit drops to the first secondary slot |
| Background refetch | `isFetching` | `ContentDim` on the refetching card; no skeleton, no layout shift |
| Edit | `?panel=edit` | drawer over the page; save closes it and patches `detail(id)` |

## 7. A11y notes

- Route entry focuses the `h1`; every card is a `section` labelled by its `h2`; nothing below `h3`.
- Fold summaries name their content and count; native `<details>` exposes the expanded state.
- The outline is a `nav` labelled "On this page" that marks the section in view with
  `aria-current="location"` and moves focus on a jump; the side column is one labelled `aside`.

## Anti-patterns

- `useQuery(["{{RESOURCES}}", id, "everything"])` gating the page; a query per field or per row.
- A `loader` that awaits the record before the page can render its title ghost.
- `<Suspense` around a single field or row; `toast.error(` in a section's error path.
- A column of "—" for empty optional fields — omit them; a summary fact that can be empty.
- `<details open` on every fold; fold labels "More", "Show more" or "Details".
- `position: sticky; top: 0` on the side column — `useSmartSticky`.
- A `<form` or `<table` in the side column; a side card of IDs and version numbers.
- "Delete {{RESOURCE}}" in the header or overflow as well — the Danger zone card is its one place.

## Why this reads human-designed

- **Reads like a briefing.** What it is (name, status) → four facts → detail → history, top to bottom,
  with one action to take — and that action is the step the status calls for.
- **Previews, not dumps.** Five rows and a counted "View all" keep every card one glance tall.
- **Quiet until something is wrong.** Folds stay closed; a failing sync rises to the top, opens itself
  and brings its fix.
- **Nothing blanks.** The title is real on arrival or a ghost for a blink; each card fills or fails alone,
  and the outline says which one failed.
- **The side column earns its width.** Outline, lifecycle and one line of provenance — never a second page.

## Sources

Record anatomy — [Cloudscape details page](https://cloudscape.design/patterns/resource-management/details/details-page/) ·
[Cloudscape details page as hub](https://cloudscape.design/patterns/resource-management/details/details-page-as-hub/) ·
[GOV.UK summary list](https://design-system.service.gov.uk/components/summary-list/).
In-page navigation — [USWDS in-page navigation](https://designsystem.digital.gov/components/in-page-navigation/) ·
[NN/g table of contents](https://www.nngroup.com/articles/table-of-contents/).
Disclosure — [WAI-ARIA APG disclosure](https://www.w3.org/WAI/ARIA/apg/patterns/disclosure/) ·
[NN/g progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/).
Loading — [TanStack Query prefetching](https://tanstack.com/query/latest/docs/framework/react/guides/prefetching) ·
[React Suspense](https://react.dev/reference/react/Suspense).

See also: [standards/page-anatomy.md](standards/page-anatomy.md) ·
[standards/page-types.md](standards/page-types.md) ·
[standards/crud-surfaces.md](standards/crud-surfaces.md) ·
[standards/navigation-ia.md](standards/navigation-ia.md) ·
[examples/admin-users-page.md](examples/admin-users-page.md) ·
[examples/admin-hub-page.md](examples/admin-hub-page.md)

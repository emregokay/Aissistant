# Example: Admin Users Page (canonical admin reference)

The master reference for every admin list page in {{PROJECT_NAME}}: copy this shape
and rename the domain. It composes the data-table, filters, CRUD, loading, and mutation standards into one working page.

HARD RULE: a generated list page deviating from this file's state handling (skeleton,
empty variants, close-then-sync, URL-held table state) is a defect, not a variation.

## 1. Route + page shell

```tsx
// src/features/users/routes.tsx: { path: "/users", handle: { pageType: "list" }, lazy: … }
// src/features/users/pages/UsersListPage.tsx — the file name carries the page type
import { AsyncBoundary, PageSkeleton, EmptyState } from "@/components/feedback";
import { userListQuery, parseUserFilters, hasActiveFilters } from "@/features/users/queries";

export function Component() {
  const [params, setParams] = useSearchParams();
  const filters = parseUserFilters(params);          // Zod-parsed, defaults applied
  const list = useQuery(userListQuery(filters));

  return (
    <PageShell
      title="Users"                                   // route change focuses this h1
      primaryAction={<Button asChild><Link to="?panel=create">New user</Link></Button>}
    >
      <SavedViewChips tableId="users" filters={filters} />
      <UserFilterBar filters={filters} />
      <AsyncBoundary query={list}
        skeleton={<PageSkeleton variant="list" rows={10} />}
        error={(retry) => <EmptyState variant="error-loading" onRetry={retry} />}>
        {(page) => <UsersTable page={page} filters={filters} isFetching={list.isFetching} />}
      </AsyncBoundary>
      <UserDrawer />                                  {/* always mounted; open via URL */}
    </PageShell>
  );
}
```

The page renders NOTHING with undefined data — `AsyncBoundary` holds the skeleton.
`UserDrawer` stays mounted so its exit animation can play (`standards/motion-system.md`).

## 2. Queries — `src/features/users/queries.ts`

One typed `queryOptions()` factory feeds `useQuery`, prefetch, and cache patches:

```tsx
export const userFiltersSchema = z.object({
  q: z.string().default(""),
  role: z.array(z.enum(["admin", "editor", "viewer"])).default([]),
  status: z.enum(["all", "active", "inactive"]).default("all"),
  createdFrom: z.string().optional(), createdTo: z.string().optional(),
  page: z.coerce.number().int().min(1).default(1), sortBy: z.string().default("createdAt"), sortOrder: z.enum(["asc", "desc"]).default("desc"),
});
export type UserFilters = z.infer<typeof userFiltersSchema>;
export const parseUserFilters = (p: URLSearchParams): UserFilters =>
  userFiltersSchema.parse({ ...Object.fromEntries(p), role: p.getAll("role") });
export const hasActiveFilters = (f: UserFilters) =>
  f.q !== "" || f.role.length > 0 || f.status !== "all" || !!f.createdFrom;
export const userKeys = {
  all: ["users"] as const,
  lists: () => [...userKeys.all, "list"] as const,
  list: (f: UserFilters) => [...userKeys.lists(), f] as const,   // normalized filters
  detail: (id: string) => [...userKeys.all, "detail", id] as const,
  facets: (f: UserFilters) => [...userKeys.all, "facets", f] as const,
};

export const userListQuery = (f: UserFilters) =>
  queryOptions({
    queryKey: userKeys.list(f),
    queryFn: ({ signal }) => api.get<Page<User>>("/users", { params: f, signal }),
    staleTime: 30_000,
    placeholderData: keepPreviousPage(f), // pagination only; DataTable dims via isFetching
  });
export const userDetailQuery = (id: string) =>
  queryOptions({
    queryKey: userKeys.detail(id),
    queryFn: ({ signal }) => api.get<User>(`/users/${id}`, { signal }),
    staleTime: 0, refetchOnMount: "always",   // drawer contract: never trust cached detail
  });
```

## 3. Table config

```tsx
// src/features/users/components/UsersTable.tsx (columns excerpt)
const columns: ColumnDef<User>[] = [
  selectColumn(),   // 36px checkbox column
  { accessorKey: "name", header: "Name", meta: { width: 260 },
    cell: ({ row }) => (
      <div className="flex flex-col">
        <span className="font-medium text-fg">{row.original.name}</span>
        <span className="text-xs text-fg-muted">{row.original.email}</span>
      </div>) },
  { accessorKey: "role", header: "Role", meta: { width: 120, filterVariant: "multi-select" },
    cell: ({ getValue }) => <Badge tone="neutral">{ROLE_LABELS[getValue<string>()]}</Badge> },
  { accessorKey: "status", header: "Status", meta: { width: 110, filterVariant: "select" },
    cell: ({ getValue }) => <StatusBadge status={getValue<string>()} /> },
  { accessorKey: "createdAt", header: "Created", meta: { width: 140, align: "right" },
    cell: ({ getValue }) => <RelativeDate value={getValue<string>()} /> },
  rowActionsColumn({ onEdit: (u) => openPanel("edit", u.id), onDelete: confirmDelete }),
];
```

```tsx
<DataTable
  tableId="users"                       // persists visibility/resize/pin per table
  columns={columns} data={page.rows} sort={{ by: filters.sortBy, order: filters.sortOrder }}
  pagination={page.pagination}          // server-side: page/sort/filter via searchParams
  isFetching={isFetching}               // ContentDim over rows behind 200ms delay guard
  onRowHover={(u) => qc.prefetchQuery(userDetailQuery(u.id))}   // also fired on focus
  onRowClick={(u) => openPanel("edit", u.id)}
  bulkBar={(sel, clear) => <UserBulkBar selection={sel} onClear={clear} />}
  emptyState={hasActiveFilters(filters)
    ? <EmptyState variant="no-results" onClearFilters={clearFilters} />
    : <EmptyState variant="no-data" title="No users yet"
        action={<Button asChild><Link to="?panel=create">Invite the first user</Link></Button>} />}
/>
```

## 4. Filters + saved views

All table state lives in searchParams (shareable, restorable URLs); every filter
setter resets `page` to 1. Facet counts come from a sibling query:

```tsx
// src/features/users/components/UserFilterBar.tsx (excerpt)
const facets = useQuery(userFacetsQuery(filters));   // { role: [{ value, count }], status: [...] }

<div className="flex flex-wrap items-center gap-2">
  <SearchInput value={filters.q} onChange={(q) => setFilters({ q, page: 1 })} />
  <FacetFilter label="Role" multiple value={filters.role} options={facets.data?.role ?? []}
    onChange={(role) => setFilters({ role, page: 1 })} />   {/* renders "Editor (12)" */}
  <FacetFilter label="Status" value={[filters.status]} options={facets.data?.status ?? []}
    onChange={([status]) => setFilters({ status, page: 1 })} />
  <DateRangePicker from={filters.createdFrom} to={filters.createdTo}
    onChange={(r) => setFilters({ createdFrom: r.from, createdTo: r.to, page: 1 })} />
  {hasActiveFilters(filters) && <Button variant="ghost" onClick={clearFilters}>Clear</Button>}
</div>
```

Saved views (named filter+sort+column sets) render as a chip row above the filter
bar; applying one replaces the whole search string (`standards/filters-and-search.md`).

## 5. Row selection → bulk bar

Selecting rows slides the bulk bar up (200ms translateY). Bulk mutations are chunked
and report progress through ONE updating toast, never 12 separate toasts:

```tsx
const bulkDeactivate = useMutation({
  mutationFn: async (ids: string[]) => {
    const t = toast.progress("Deactivating users…", { total: ids.length });
    let done = 0;
    for (const chunk of chunked(ids, 5)) {
      await api.post("/users/bulk-deactivate", { ids: chunk });
      done += chunk.length; t.update({ done });   // renders "3/12"
    }
    t.success(`${ids.length} users deactivated`);
  },
  onSettled: () => qc.invalidateQueries({ queryKey: userKeys.all }),
});
```

The bar's button uses `loading={isPending}`; the table gets `ContentDim`; selection clears on success.

## 6. CRUD Drawer — `?panel=edit&id=usr_123`

Form ≤2/3 width → Drawer (`standards/crud-surfaces.md`). Stale protection is 3-layer:
keyed remount · fresh query + `removeQueries` on close · render guard until data.

```tsx
// src/features/users/components/UserDrawer.tsx
export function UserDrawer() {
  const [params, setParams] = useSearchParams();
  const panel = params.get("panel");                  // "edit" | "create" | null
  const id = params.get("id");
  const open = panel === "edit" || panel === "create";

  const close = () => {
    setParams((p) => { p.delete("panel"); p.delete("id"); return p; }, { replace: true });
    if (id) qc.removeQueries({ queryKey: userKeys.detail(id) });   // layer 2b
  };

  const detail = useQuery({ ...userDetailQuery(id ?? ""), enabled: panel === "edit" && !!id });
  const save = useSaveUser({ id, onDone: close });

  return (
    <Drawer open={open} side="right" title={panel === "create" ? "New user" : "Edit user"}
      resetKey={id ?? "create"}                       // layer 1: keyed remount
      busy={save.isPending}                           // close-locked while pending
      onClose={close}>
      {panel === "edit" && detail.isPending ? (
        <PageSkeleton variant="drawer" fields={5} />  // layer 3: render guard
      ) : panel === "edit" && detail.isError ? (
        <EmptyState variant="error-loading" onRetry={() => detail.refetch()} />
      ) : (
        <UserForm defaultValues={detail.data} save={save} onCancel={close} />
      )}
    </Drawer>
  );
}
```

```tsx
// src/features/users/forms/user.schema.ts
export const userFormSchema = z.object({
  name: z.string().min(2, "Name must be at least 2 characters"),
  email: z.string().email("Enter a valid email"),
  role: z.enum(["admin", "editor", "viewer"]), active: z.boolean(),
});
export type UserFormValues = z.infer<typeof userFormSchema>;

// UserForm — RHF + Zod; submit state is mutation.isPending, never formState.isSubmitting
const form = useForm<UserFormValues>({
  resolver: zodResolver(userFormSchema),
  defaultValues: defaultValues ?? { name: "", email: "", role: "viewer", active: true },
});
const onSubmit = form.handleSubmit((values) =>
  save.mutateAsync(values).catch((err) => applyServerFieldErrors(err, form.setError)),
);

<form onSubmit={onSubmit} className="flex h-full flex-col">
  <div className="flex-1 space-y-5 overflow-y-auto p-6">
    <TextField control={form.control} name="name" label="Name" autoFocus />
    <TextField control={form.control} name="email" label="Email" type="email" />
    <SelectField control={form.control} name="role" label="Role" options={ROLE_OPTIONS} />
    <SwitchField control={form.control} name="active" label="Active" hint="Inactive users cannot sign in" />
  </div>
  <DrawerFooter>
    <Button type="button" variant="ghost" onClick={onCancel} disabled={save.isPending}>Cancel</Button>
    <Button type="submit" loading={save.isPending}>Save user</Button>
  </DrawerFooter>
</form>
```

## 7. Mutations — close-then-sync + optimistic delete with undo

```tsx
function useSaveUser({ id, onDone }: { id: string | null; onDone: () => void }) {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (v: UserFormValues) =>
      id ? api.patch<User>(`/users/${id}`, v) : api.post<User>("/users", v),
    onSuccess: (saved) => {
      onDone();                                               // 1. close IMMEDIATELY
      qc.setQueriesData<Page<User>>({ queryKey: userKeys.lists() }, (page) =>
        page && { ...page, rows: page.rows.map((u) => (u.id === saved.id ? saved : u)) });
      toast.success(`User ${saved.name} saved`);              // 2. patch lists; subject + verb
      announce(`User ${saved.name} saved`);
      qc.invalidateQueries({ queryKey: userKeys.all, refetchType: "none" }); // 3. bg sync
    },
  });
}

const deleteUser = useMutation({
  mutationFn: (id: string) => api.delete(`/users/${id}`),
  onMutate: async (id) => {
    await qc.cancelQueries({ queryKey: userKeys.all });
    const snapshot = qc.getQueriesData<Page<User>>({ queryKey: userKeys.lists() });
    qc.setQueriesData<Page<User>>({ queryKey: userKeys.lists() }, (page) =>
      page && { ...page, rows: page.rows.filter((u) => u.id !== id) });
    return { snapshot };
  },
  onError: (_e, _id, ctx) => {
    ctx?.snapshot.forEach(([key, data]) => qc.setQueryData(key, data));  // rollback
    toast.error("Delete failed — user restored");
  },
  onSuccess: (_d, id) =>
    toast.success("User deleted", { action: { label: "Undo", onClick: () => restore.mutate(id) } }),
  onSettled: () => qc.invalidateQueries({ queryKey: userKeys.all }),
});
```

Delete goes through `ConfirmDialog` first (destructive-variant confirm button with `loading`).

## 8. Every state, rendered

| Surface | Condition | Render |
|---|---|---|
| First load | `list.isPending` | `PageSkeleton variant="list"` — real column widths, 10 ghost rows |
| Filter/sort change | `isFetching` + data | `ContentDim` over rows, behind 200ms delay guard |
| Page change | `isFetching` + `keepPreviousPage` | previous rows dimmed, pagination disabled |
| Zero rows, filters on | `rows.length === 0` | `EmptyState variant="no-results"` + Clear filters |
| Zero rows, no filters | `rows.length === 0` | `EmptyState variant="no-data"` + invite CTA |
| Load failed | `list.isError` | `EmptyState variant="error-loading"` + Retry |
| Drawer loading | `detail.isPending` | `PageSkeleton variant="drawer" fields={5}` |
| Save pending | `save.isPending` | button spinner + `busy` close-lock + `ContentDim` |
| Bulk running | `bulk.isPending` | progress toast "3/12" + dimmed table |

## 9. A11y notes

- Route entry focuses the `PageShell` h1 (`tabIndex={-1}`); Drawer open focuses the
  first field, close returns focus to the trigger row — `Drawer` itself handles both.
- One global announcer (`announce()` from `@/lib/utils/announcer`): fires on save,
  delete, bulk completion, and on filter result changes (`"14 users found"`).
- Hover prefetch is mirrored on `onFocus` — keyboard users get the same instant drawer.
- Bulk bar is `role="region" aria-label="Bulk actions"`; selection checkboxes carry
  `aria-label={`Select ${user.name}`}`. Full contract: `standards/accessibility.md`.
<!-- IF:auth.enabled -->
- Row actions render behind permission gates (`<Can action="user.update">`); users
  without `user.delete` see no Delete item — not a disabled one without explanation.
<!-- /IF -->

## Why this reads human-designed

- **One focal block.** The table is the page; filters, chips, and pagination are
  visually subordinate — smaller type, muted color, nothing competing.
- **One primary action.** "New user" is the only filled button on the page; row and
  bulk actions are outline/ghost. Instant hierarchy per `standards/design-craft.md`.
- **Density rhythm.** Spacing steps on the 4/8 grid: 8px inside cells, 16px between
  filter bar and table, 24px page gutter — dense but calm, never cramped.
- **Real typographic scale.** Name/email cells pair sm/medium over xs/muted — a real scale, not two grays.
- **States are designed, not defaulted.** Skeleton mirrors true column widths; the
  empty variants say different things; errors offer Retry — nothing flashes blank.

See also: `standards/data-table-standard.md` · `standards/filters-and-search.md` ·
`standards/crud-surfaces.md` · `standards/mutation-and-state-contract.md` ·
`standards/loading-and-skeleton.md` · `standards/empty-states.md` ·
`standards/design-craft.md` · `examples/admin-dashboard.md` · `examples/skeleton-gallery.md`

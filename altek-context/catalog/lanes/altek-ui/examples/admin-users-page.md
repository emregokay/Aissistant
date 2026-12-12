# Example: Admin Users Page (canonical admin reference)

The master reference for every admin list page in {{PROJECT_NAME}}: copy this shape and rename the domain. Every kit import below resolves; UI copy is Turkish because the kit's own is ([standards/kit-lane.md](standards/kit-lane.md) §Locale gate), names in code stay English. A later block leaves out what the first block shows and the imports between this feature's own files. A name a standard uses and the kit lacks: [standards/kit-components.md](standards/kit-components.md) §Names in the template standards.

HARD RULE: a generated list page deviating from this file's state handling (skeleton, empty variants, close-then-sync, URL-held table state) is a defect, not a variation.

Application-owned, NOT in the package: `src/hooks/useListParams.ts` ([standards/kit-list-params.md](standards/kit-list-params.md)), `src/hooks/useSingleFlight.ts` ([standards/write-safety.md](standards/write-safety.md)), `src/lib/permissions/Can.tsx` (`Can`, `usePermissions`; a product without sign-in drops them), `src/lib/api/client.ts` (`api`, `Page<T>`: [standards/api-client.md](standards/api-client.md)), `src/lib/query/queryClient.ts` (`keepPreviousPage`: [standards/data-fetching.md](standards/data-fetching.md)). `Toaster` and `TooltipProvider` are mounted once at the root, beside the router; the root route takes `hydrateFallbackElement: <RouteFallback />`, or a lazy first route warns.

## 1. Route + page shell

```tsx
// src/features/users/pages/UsersListPage.tsx: the file name carries the page type
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import type { OnChangeFn, RowSelectionState, SortingState } from "@tanstack/react-table";
import { Plus } from "lucide-react";
import { useState } from "react";
import { Link } from "react-router";
import { DataTable } from "@altek/ui/components/data/DataTable";
import { FilterBar, type FilterField } from "@altek/ui/components/data/FilterBar";
import { Pagination } from "@altek/ui/components/data/Pagination";
import { PageShell } from "@altek/ui/components/layout/PageShell";
import { Button } from "@altek/ui/components/ui/Button";
import { statusOptions } from "@altek/ui/components/ui/StatusBadge";
import { useRowFlash } from "@altek/ui/hooks/useRowFlash";
import { toast } from "@altek/ui/lib/utils/toast";
import { useListParams } from "@/hooks/useListParams";
import { api } from "@/lib/api/client";
import { usePermissions } from "@/lib/permissions/Can";
import { UserDrawer } from "../components/UserDrawer";
import { USER_COLUMNS } from "../components/user-columns";
import { useUserPanel } from "../hooks/useUserPanel";
import { ROLE_OPTIONS, userDetailQuery, userKeys, userListQuery, type User } from "../queries";

const FIELDS: FilterField[] = [
  { key: "role", label: "Rol", type: "multiSelect", options: ROLE_OPTIONS, placeholder: "Tümü" },
  { key: "status", label: "Durum", type: "select", options: statusOptions("user") },
  { key: "createdAt", label: "Oluşturulma", type: "dateRange" },
];

export function Component() {
  const qc = useQueryClient();
  const canCreate = usePermissions().can("users.create");
  const params = useListParams({ defaultSort: "createdAt", defaultOrder: "desc", filters: { role: "", status: "", createdAt: "" } });
  const list = useQuery(userListQuery(params.query));
  const panel = useUserPanel();
  const { flashRowIds, flash } = useRowFlash();
  const [selection, setSelection] = useState<RowSelectionState>({});
  const bulk = useMutation({   // one mutation, one toast, one invalidation
    mutationFn: (ids: string[]) => api.post("/users/bulk-deactivate", { ids }),
    onSuccess: (_answer, ids) => { toast.success(`${ids.length} kullanıcı pasifleştirildi`); setSelection({}); },
    onError: (err) => toast.error(err, "Toplu işlem tamamlanamadı"),
    onSettled: () => qc.invalidateQueries({ queryKey: userKeys.lists() }),
  });

  // The URL and the API speak sortBy + sortOrder; DataTable speaks TanStack's SortingState.
  const sorting: SortingState = [{ id: params.sortBy, desc: params.sortOrder === "desc" }];
  const onSortingChange: OnChangeFn<SortingState> = (updater) => {
    const first = (typeof updater === "function" ? updater(sorting) : updater)[0];
    if (first) params.setSort(first.id, first.desc ? "desc" : "asc");
  };
  const createLink = canCreate
    ? <Button asChild icon={<Plus size={16} aria-hidden="true" />}><Link to={panel.createHref}>Yeni kullanıcı</Link></Button> : undefined;
  const blank = list.data?.pagination.total === 0 && !params.hasActiveFilters;   // no records, no filter: no toolbar

  return (
    <PageShell title="Kullanıcılar" description="Panele girebilen herkes." actions={createLink}>
      {blank ? null : (
        <FilterBar fields={FIELDS} value={params.filters} onChange={params.setFilter} onClearAll={params.clearFilters}
          search={params.search} onSearchChange={params.setSearch} searchPlaceholder="Ad, e-posta"
          resultCount={list.isFetching ? undefined : list.data?.pagination.total} />
      )}
      <DataTable caption="Kullanıcılar" columns={USER_COLUMNS} rows={list.data?.rows} getRowId={(u: User) => u.id}
        isLoading={list.isPending} isFetching={list.isFetching && !list.isPending} reserveKey="users.list"
        error={list.error} onRetry={() => void list.refetch()}
        sorting={sorting} onSortingChange={onSortingChange} selection={selection} onSelectionChange={setSelection}
        bulkActions={(ids) => (
          <Button size="sm" variant="secondary" loading={bulk.isPending} onClick={() => bulk.mutate(ids)}>Pasifleştir</Button>
        )}
        onRowClick={(u) => panel.openEdit(u.id)} activeRowId={panel.id} flashRowIds={flashRowIds}
        onRowIntent={(u) => void qc.prefetchQuery({ ...userDetailQuery(u.id), staleTime: 30_000 })}
        hasActiveFilters={params.hasActiveFilters}
        emptyTitle={params.hasActiveFilters ? "Bu filtrelerle kullanıcı yok" : "Henüz kullanıcı yok"}
        emptyAction={params.hasActiveFilters
          ? <Button variant="secondary" onClick={params.clearFilters}>Filtreleri temizle</Button> : createLink}
        footer={list.data && <Pagination {...list.data.pagination} onPageChange={params.setPage}
          onSizeChange={params.setSize} isLoading={list.isFetching} unitLabel="kullanıcı" />} />
      <UserDrawer onSaved={(saved) => flash(saved.id)} />
    </PageShell>
  );
}
```

```tsx
// src/features/users/routes.tsx (excerpt)
{ path: "/users", handle: { pageType: "list" } satisfies RouteHandle, lazy: () => import("./pages/UsersListPage") },
```

`PageShell` reads no route handle: title, description and the ONE filled button are props, and `handle.pageType` is for the shell's route fallback. There is no wrapper around the table: `DataTable` owns the skeleton, the error, both empty variants and the refetch dim. `useListParams(config)` returns `page, limit, search, sortBy, sortOrder, filters, hasActiveFilters`, `query` (what the API takes: `page, limit, q, sortBy, sortOrder` and one key per filter) and `setPage, setSize, setSearch, setSort, setFilter, setFilters, clearFilters`. The URL uses the same keys: a value equal to its default leaves the URL, every write but paging drops `page`, as `replace`, and each write starts from `location.search`, not from the render: `SearchInput`'s debounce fires a callback from the render it began in, and a filter removed meanwhile would come back.

## 2. Queries

```ts
// src/features/users/queries.ts
import { queryOptions } from "@tanstack/react-query";
import { api, type Page } from "@/lib/api/client";
import { keepPreviousPage } from "@/lib/query/queryClient";

export type UserRole = "admin" | "editor" | "viewer";
export interface User { id: string; name: string; email: string; role: UserRole; status: string; createdAt: string }
export interface UserFilters {
  page: number; limit: number; q: string; sortBy: string; sortOrder: "asc" | "desc";   // the API ignores any other sort key
  role: string; status: string; createdAt: string;   // strings: FilterBar and the URL hold no other type
}
export const ROLE_LABELS: Record<UserRole, string> = { admin: "Yönetici", editor: "Editör", viewer: "İzleyici" };
export const ROLE_OPTIONS = (Object.keys(ROLE_LABELS) as UserRole[]).map((value) => ({ value, label: ROLE_LABELS[value] }));
export const userKeys = {
  all: ["users"] as const,
  lists: () => [...userKeys.all, "list"] as const,
  list: (f: UserFilters) => [...userKeys.lists(), f] as const,   // a list key ENDS with its params
  detail: (id: string) => [...userKeys.all, "detail", id] as const,
};
export const userListQuery = (f: UserFilters) => queryOptions({
  queryKey: userKeys.list(f), staleTime: 30_000,
  queryFn: ({ signal }) => api.get<Page<User>>("/users", { params: { ...f }, signal }),
  placeholderData: keepPreviousPage({ ...f }),   // page steps only: a filter or sort change drops the rows
});
export const userDetailQuery = (id: string) => queryOptions({
  queryKey: userKeys.detail(id), staleTime: 0, refetchOnMount: "always",   // drawer contract: never trust a cached detail
  queryFn: ({ signal }) => api.get<User>(`/users/${id}`, { signal }),
});
```

## 3. Table config, filters, selection

```tsx
// src/features/users/components/user-columns.tsx
import type { CellContext, ColumnDef } from "@tanstack/react-table";
import { selectColumn } from "@altek/ui/components/data/DataTable";
import { Badge } from "@altek/ui/components/ui/Badge";
import { StatusBadge } from "@altek/ui/components/ui/StatusBadge";
import { formatDateTime, formatRelative } from "@altek/ui/lib/format/date";

// The kit's <tr> takes no focus and onRowClick is pointer-only: the primary cell is the keyboard path.
function NameCell({ row }: CellContext<User, unknown>) {
  const panel = useUserPanel();
  return (
    <div className="flex min-w-0 flex-col">
      <Link to={panel.editHref(row.original.id)} onClick={(event) => event.stopPropagation()} className="font-medium text-fg">{row.original.name}</Link>
      <span className="truncate text-xs text-fg-muted">{row.original.email}</span>
    </div>
  );
}

export const USER_COLUMNS: Array<ColumnDef<User, unknown>> = [
  { ...selectColumn<User>(), meta: { width: "40px", label: "Seçim", alwaysVisible: true, card: "hidden" } },
  { accessorKey: "name", header: "Ad", meta: { label: "Ad", card: "title" }, cell: NameCell },
  { accessorKey: "role", header: "Rol", enableSorting: false, meta: { label: "Rol", fit: "content", card: "compact" },
    cell: ({ row }) => <Badge>{ROLE_LABELS[row.original.role]}</Badge> },
  { accessorKey: "status", header: "Durum", enableSorting: false, meta: { label: "Durum", fit: "content", card: "compact" },
    cell: ({ row }) => <StatusBadge domain="user" status={row.original.status} /> },
  { accessorKey: "createdAt", header: "Oluşturulma", meta: { label: "Oluşturulma", width: "9rem", card: "hidden" },
    cell: ({ row }) => <span title={formatDateTime(row.original.createdAt)}>{formatRelative(row.original.createdAt)}</span> },
];
```

A sortable column needs an accessor key and `onSortingChange`, or no sort control is drawn. `meta` reaches the kit through a cast: a misspelt key compiles and does nothing. A column with no `meta.card` prints on a phone as a labelled row: `selectColumn()` declares none, and its row would sit under a corner menu, so a phone's card hides it. Row actions are a kit `Menu` in a last column, `{ id: "actions", meta: { label: "İşlemler", fit: "content", card: "corner" } }`: its default trigger stops the press from opening the row.

All table state lives in the URL. `FilterBar` is DATA plus callbacks: chips, count, clear-all (from two chips), debounce and the phone sheet come with it, so nothing is assembled beside it. A range is one value (`2026-01-01..2026-03-31`), a multi-select is comma-separated. `isLoading` swaps the whole bar for a ghost, so it is for option catalogues, never the list's own fetch; facet counts ride in an option's `description`, from a sibling query. Saved views are `views`, `onSaveView`, `onApplyView`, `onDeleteView` over `/users/views`: `onSaveView` is what offers "save", and `onApplyView` writes the whole filter set in one `setFilters`. `bulkActions` renders inside the table's own bar ("N kayıt seçili", or the screen's own sentence through `selectionLabel`; the actions; "Seçimi temizle"): there is no separate `BulkActionBar`. Selection is ephemeral React state and holds ids.

## 4. CRUD Drawer: `?panel=edit&id=usr_123`

Open is a push, close is a replacing strip: Back closes it, refresh restores it. `Drawer` has no `resetKey` and no close lock, so the caller keys the session and refuses `onOpenChange` while pending. `useDisclosureMount` and `useLayerContent` hold the session and its last record through the exit animation.

```ts
// src/features/users/hooks/useUserPanel.ts
import { useNavigate, useSearchParams } from "react-router";

export function useUserPanel() {
  const [params, setParams] = useSearchParams();
  const navigate = useNavigate();
  const id = params.get("id");
  const mode: "create" | "edit" | null = params.get("panel") === "create" ? "create" : params.get("panel") === "edit" && id ? "edit" : null;
  const href = (panel: string, target?: string) =>
    `?${new URLSearchParams({ ...Object.fromEntries(params), panel, ...(target ? { id: target } : {}) })}`;
  return { mode, id: mode === "edit" ? id : null, createHref: href("create"), editHref: (target: string) => href("edit", target),
    openEdit: (target: string) => navigate(href("edit", target)),
    close: () => setParams((p) => { p.delete("panel"); p.delete("id"); return p; }, { replace: true }) };
}
```

```tsx
// src/features/users/components/UserDrawer.tsx
import { zodResolver } from "@hookform/resolvers/zod";
import { useEffect } from "react";
import { Controller, useForm } from "react-hook-form";
import { Banner } from "@altek/ui/components/feedback/Banner";
import { Drawer } from "@altek/ui/components/feedback/Drawer";
import { EmptyState } from "@altek/ui/components/feedback/EmptyState";
import { FieldListSkeleton } from "@altek/ui/components/feedback/PageSkeleton";
import { SelectField } from "@altek/ui/components/form/Select";
import { TextField } from "@altek/ui/components/form/TextField";
import { useDisclosureMount } from "@altek/ui/components/ui/Disclosure";
import { useLayerContent } from "@altek/ui/hooks/useAnchoredLayer";
import { fieldErrorsFrom, messageFor } from "@altek/ui/lib/problem";
import { useSingleFlight } from "@/hooks/useSingleFlight";

type Session = { mode: "create" | "edit"; id: string | null };

export function UserDrawer({ onSaved }: { onSaved?: (saved: User) => void }) {
  const panel = useUserPanel();
  const open = panel.mode !== null;
  const { mounted } = useDisclosureMount(open, "--overlay-exit");
  const shown = useLayerContent<Session>(open, { mode: panel.mode ?? "create", id: panel.id });
  if (!mounted) return null;
  return <UserDrawerSession key={shown.id ?? "create"} {...shown} open={open} onClose={panel.close} onSaved={onSaved} />;
}

function UserDrawerSession({ mode, id, open, onClose, onSaved }: Session & { open: boolean; onClose: () => void; onSaved: ((saved: User) => void) | undefined }) {
  const qc = useQueryClient();
  const detail = useQuery({ ...userDetailQuery(id ?? ""), enabled: open && mode === "edit" });
  useEffect(() => () => qc.removeQueries({ queryKey: userKeys.detail(id ?? "") }), [qc, id]);   // a reopen starts from the skeleton
  const save = useSaveUser(id, (saved) => { onClose(); onSaved?.(saved); });
  const waiting = mode === "edit" && detail.isPending;
  const failed = mode === "edit" && detail.isError;   // a read error draws no Save button
  return (
    <Drawer open={open} onOpenChange={(next) => { if (!next && !save.isPending) onClose(); }}
      title={mode === "create" ? "Yeni kullanıcı" : (detail.data?.name ?? "Kullanıcı")}
      loading={waiting} skeleton={<FieldListSkeleton fields={3} />} reserveKey="users.drawer"
      footer={waiting || failed ? undefined : (
        <>
          <Button variant="secondary" onClick={onClose} disabled={save.isPending}>Vazgeç</Button>
          <Button type="submit" form="user-form" loading={save.isPending}>Kaydet</Button>
        </>
      )}>
      {failed ? <EmptyState variant="error-loading" size="sm" action={
        <Button variant="secondary" size="sm" onClick={() => void detail.refetch()}>Tekrar dene</Button>} />
        : waiting ? null : <UserForm user={detail.data} save={save} />}
    </Drawer>
  );
}

function UserForm({ user, save }: { user: User | undefined; save: ReturnType<typeof useSaveUser> }) {
  const form = useForm<UserFormValues>({ resolver: zodResolver(userFormSchema),
    defaultValues: user ? { name: user.name, email: user.email, role: user.role } : { name: "", email: "", role: "viewer" } });
  const submit = useSingleFlight((values: UserFormValues) => save.mutateAsync(values).catch((err: unknown) => {
    for (const field of ["name", "email", "role"] as const) {      // only the fields this form draws
      const message = fieldErrorsFrom(err)[field];
      if (message) form.setError(field, { type: "server", message });
    }
  }));
  const refused = save.error && Object.keys(fieldErrorsFrom(save.error)).length === 0;   // no field to land on: stays in the surface
  return (
    <form id="user-form" noValidate autoComplete="off" className="flex flex-col gap-4" onSubmit={form.handleSubmit((values) => submit(values))}>
      {refused ? <Banner tone="danger" title="Kaydedilemedi">{messageFor(save.error)}</Banner> : null}
      <TextField label="Ad soyad" required autoFocus error={form.formState.errors.name?.message} {...form.register("name")} />
      <TextField label="E-posta" type="email" required error={form.formState.errors.email?.message} {...form.register("email")} />
      <Controller control={form.control} name="role" render={({ field, fieldState }) => (
        <SelectField label="Rol" required value={field.value} options={ROLE_OPTIONS} onChange={(next) => field.onChange(next ?? "")} error={fieldState.error?.message} />
      )} />
    </form>
  );
}
```

```ts
// src/features/users/forms/user.schema.ts
import { z } from "zod";
export const userFormSchema = z.object({
  name: z.string().trim().min(2, "En az 2 karakter girin"),
  email: z.email("Geçerli bir e-posta girin"),
  role: z.enum(["admin", "editor", "viewer"], "Bir rol seçin"),
});
export type UserFormValues = z.infer<typeof userFormSchema>;
```

The kit's fields take `{...form.register()}` and an `error`; `SelectField` goes through `Controller`. Fields stay enabled while saving; `loading` is the only lock. A yes-or-no in a form is `CheckboxField`, not `SwitchField`: a switch saves itself ([examples/admin-settings-hub.md](examples/admin-settings-hub.md)).

## 5. Mutations: close-then-sync

```ts
// src/features/users/mutations.ts
import { useMutation } from "@tanstack/react-query";
import { toast } from "@altek/ui/lib/utils/toast";
import { api, type Page } from "@/lib/api/client";

export function useSaveUser(id: string | null, onDone: (saved: User) => void) {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (values: UserFormValues) => id ? api.patch<User>(`/users/${id}`, values) : api.post<User>("/users", values),
    onSuccess: (saved) => {
      onDone(saved);                                           // 1. close IMMEDIATELY
      qc.setQueriesData<Page<User>>({ queryKey: userKeys.lists() }, (page) =>   // 2. patch what is on screen
        page && { ...page, rows: page.rows.map((u) => (u.id === saved.id ? saved : u)) });
      toast.success(`${saved.name} kaydedildi`);
      void qc.invalidateQueries({ queryKey: userKeys.lists(), refetchType: id ? "none" : "active" });   // 3. a new row is on no page yet
    },
  });
}
```

`toast.error` takes the error object and is silent for validation errors. `toast.success(title, description, action)` is positional: an undo is its third argument, on the optimistic contract of [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md). A run in chunks reports through one `toast.progress(id, done, total, label)`. Delete goes through a dialog: [examples/admin-record-page.md](examples/admin-record-page.md).

## 6. Every state, rendered

| Surface | Condition | Render |
|---|---|---|
| First load, filter or sort change | `isPending`, new key | under 200 ms a reserved box, then the ghost at real column widths; old rows never sit under a new filter |
| Page step | `keepPreviousPage` | previous rows dimmed by `isFetching`, `Pagination` locked by `isLoading` |
| Zero rows | filters on / off | `no-results` + "Filtreleri temizle" / `no-data`, no toolbar; its default sentence prints only beside an `emptyAction` |
| Load failed | `error` | `error-loading` + `onRetry` "Tekrar dene" |
| Drawer loading / read failed | `detail` | `FieldListSkeleton` at once, no Save / sentence + retry, no Save |
| Save pending / refused | `save` | `Button loading`, `onOpenChange` refuses to close / `setError` on a drawn field, else `Banner` inside the drawer; typed values stay |

## Why this reads human-designed

- **One focal block, one primary action.** The table is the page; filters and pagination stay subordinate, and "Yeni kullanıcı" is the only filled button.
- **States are designed, not defaulted.** The ghost mirrors the real columns, the two empty states say different things, an error offers a way out; nothing flashes blank.
- **Every path works without a pointer.** The primary cell is a real link, `onRowIntent` fires on press and focus and never on hover, `Drawer` returns focus to its opener, and `caption` names the table's box when it scrolls.

See also: [standards/data-table-standard.md](standards/data-table-standard.md) · [standards/filters-and-search.md](standards/filters-and-search.md) · [standards/crud-surfaces.md](standards/crud-surfaces.md) · [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) · [standards/kit-easy-to-miss.md](standards/kit-easy-to-miss.md) · [examples/admin-record-page.md](examples/admin-record-page.md)

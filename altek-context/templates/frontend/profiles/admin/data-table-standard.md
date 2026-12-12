# Data Table Standard

Every tabular surface in {{PROJECT_NAME}} is ONE component: `DataTable` in
`src/components/data/DataTable.tsx`, wrapping **TanStack Table v8 headless**.
HARD RULE: pages never call `useReactTable` directly and never import from
`@tanstack/react-table` — they render `<DataTable>` with column defs and a query.

## 1. Column definition schema

Column defs live per feature in `features/{{RESOURCES}}/columns.tsx` (`Row` = the list DTO from
generated API types). All rendering hints go through typed `meta` — never ad-hoc props or className branching:

```ts
// src/components/data/table-types.ts — module augmentation, imported once
import "@tanstack/react-table";
declare module "@tanstack/react-table" {
  interface ColumnMeta<TData extends RowData, TValue> {
    align?: "left" | "center" | "right"; // default left; numeric columns MUST be right
    width?: number;                      // initial px width; user resize overrides
    pinnable?: boolean;                  // eligible for pin left/right
    filterVariant?: "text" | "select" | "multi-select" | "date-range" | "number-range";
    editable?: boolean;                  // participates in inline edit
  }
}
// e.g. numeric column: meta: { align: "right", width: 120, filterVariant: "number-range" }
```

## 2. Server-side everything — state lives in searchParams

Sort, filter, and pagination are **server-side**. The URL is the single source of truth for all query-shaped table state — every table URL is shareable and reload-safe.

| State | Home | Why |
|---|---|---|
| page, limit, `sortBy`, `sortOrder`, filters, search `q`, active view id | searchParams | shareable, back-button, deep-linkable |
| column visibility, sizing, pinning, density | server-side user preference per table id, localStorage only as its fallback | follows the person, not query shape |
| row selection, expanded rows, inline-edit cell | React state | ephemeral, never survives reload |

A list that fits on one page at the screen's smallest page size keeps its count sentence and drops the page buttons and size picker: they took three lines under a one-row queue on a phone. A larger size someone chose keeps the picker so it can be undone; a list without a known total keeps everything. One wrapper owns this.

Parse is **typed** — raw `searchParams.get` in pages is forbidden:

```ts
// features/{{RESOURCES}}/table-params.ts
export const tableParamsSchema = z.object({
  page: z.coerce.number().int().min(1).catch(1),
  limit: z.coerce.number().int().min(1).max({{MAX_PAGE_SIZE}}).catch({{DEFAULT_PAGE_SIZE}}),
  sortBy: z.string().optional(), sortOrder: z.enum(["asc", "desc"]).optional(), // the API's own names
  q: z.string().trim().max(200).optional(),
  view: z.string().optional(), // saved-view id
});
export type TableParams = z.infer<typeof tableParamsSchema>;
// src/lib/hooks/useTableParams.ts — shared hook, react-router data router
export function useTableParams<S extends z.ZodTypeAny>(schema: S) {
  const [searchParams, setSearchParams] = useSearchParams();
  const params = schema.parse(paramsToObject(searchParams)); // getAll for multi-value keys
  const patch = (next: Partial<z.infer<S>>) => setSearchParams((prev) => mergeParams(prev, next), { replace: true });
  return [params, patch] as const;
}
```

HARD RULE: a filter or sort change resets `page` to 1 inside `mergeParams` — a stale page against a new filter set is a lying URL.

Query wiring uses the `queryOptions()` factory with normalized params in the key
([standards/data-fetching.md](standards/data-fetching.md)). `placeholderData: keepPreviousPage(...)` is
allowed for page changes; FORBIDDEN across filter changes on analytics surfaces — honest-loading
rules in [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md).

## 3. Column visibility, resize, pin

- Visibility menu: `IconButton` (Columns icon, 16px) → Radix Popover checklist; the select and actions columns are never hideable.
- Resize: pointer drag on header handle + keyboard (focus handle, arrow keys, 8px steps). Min width 60px.
- Pin: per-column menu, only when `meta.pinnable`. Pinned-left renders before the select
  column boundary; pinned-right holds the actions column by default.
- Layout persists per **table id** (stable string, unique, never reused — e.g.
  `"{{RESOURCES}}-list"`) under `table:${TABLE_ID}:layout:v1`. Persisted: columnVisibility,
  columnSizing, columnPinning, density. NOT persisted: filters, sort, page, q (URL) · selection,
  expansion (ephemeral). Corrupted or version-mismatched payloads drop silently to defaults — never crash on parse.

## 4. Saved views

A saved view is a named bundle of query + layout state, per-user:

```ts
interface SavedView {
  id: string; tableId: string;
  name: string;       // user-typed, 1–40 chars
  isDefault: boolean; // at most one per (user, tableId)
  state: {
    filters: Record<string, unknown>; // serialized filter model, see filters doc
    sort?: string; columnVisibility: Record<string, boolean>;
    columnPinning: { left: string[]; right: string[] };
    density: "compact" | "comfortable";
  };
}
```

- View switcher sits left of the filter bar: current view name + chevron → list, "Save
  current as view", rename, delete, "Set as default".
- Selecting a view writes `?view=<id>` and applies its state to URL + layout. Editing filters
  while a view is active marks it "modified" (dot badge) with Save / Reset actions — it never silently overwrites the saved state.
- Opening the table with no params applies the default view when one exists.
<!-- IF:auth.enabled -->
- Views persist per-user through `src/lib/api` (server-side), following the user across devices; localStorage is the fallback cache only.
<!-- /IF -->

## 5. Row selection → bulk action bar

- Selection column: 36px checkbox column, first position, not resizable/hideable.
- Header checkbox is tri-state (unchecked / indeterminate / checked), toggling the current
  page. Selecting all pages requires the explicit "Select all N matching" link shown after a full-page select.
- Shift+click selects the range from the last-clicked row. Store selected **ids**, never row objects.
- When `selectedCount > 0` the bulk action bar slides up from the table's bottom edge:
  `translateY(100%) → 0`, 200ms `--ease-out`, transform/opacity only
  ([standards/motion-system.md](standards/motion-system.md)). Contents in order: count
  ("3 selected") · bulk actions (max 4 visible, rest in overflow menu) · `Clear` far right.
  Destructive bulk actions go through `ConfirmDialog` with the count in the message.
  Selection-count changes are announced through the single global `aria-live="polite"` announcer.

HARD RULE: every bulk action is a mutation — full pending contract applies (button spinner, `ContentDim` on the table body, toast on settle).

## 6. Inline edit

- Entry: double-click an `editable` cell, or the table-level Edit toggle (touch and keyboard path — Enter on a focused editable cell).
- The cell swaps to the matching field control at identical size — zero layout shift. `Esc` cancels and restores; `Enter` or blur commits.
- Commit is **optimistic**: patch the row in the Query cache, show an undo toast ("Name updated" + Undo restoring the snapshot and re-syncing).
- Server validation failure: rollback is WRONG here — the cell stays in edit state with a
  field error popover anchored to it showing the server message. Only transport errors
  roll back with an error toast.
- Pending per the mutation contract — `mutation.isPending` dims the edited cell; the rest of the table stays interactive.

## 7. Row expansion (master-detail)

- Chevron column (28px) when `getRowCanExpand`; chevron rotates 90° in 150ms.
- The detail panel spans all columns and renders its **own query** with its own section
  skeleton — expansion never blocks or refetches the table.
- Toggle button carries `aria-expanded`; expanded state is ephemeral (not in URL).

## 8. Export

Export respects current filters and visible columns. A server download, its own permission: [standards/import-export.md](standards/import-export.md). Never build a file from rendered rows.

## 9. Density, sticky header, pinned shadows

- Rows 40 px by default, 48 comfortable; layout is a server-side user preference. What is easy to get wrong, widths and phones: [standards/table-behaviours.md](standards/table-behaviours.md).
- Header is sticky (`position: sticky; top: 0`) inside the table's scroll container, on
  `--surface-2`, above body rows.
- Pinned columns cast an edge shadow ONLY while content is scrolled beneath them: an
  overlay gradient whose opacity toggles at 150ms — never animated `box-shadow`.

## 10. Loading, empty, error

HARD RULE: the table never renders with undefined data — it renders its skeleton until
the query resolves ([standards/loading-and-skeleton.md](standards/loading-and-skeleton.md)).

- Skeleton = real header + 10 ghost rows using the **actual `meta.width` column widths**
  at the current density. Never a spinner in the table frame.
- Filter/sort/search changes are view-state mutations: fresh skeleton or `isFetching` +
  `ContentDim`; page changes may keep previous data dimmed.
- Empty wiring per [standards/empty-states.md](standards/empty-states.md):
  `hasActiveFilters ? "no-results" : "no-data"`, 403 → `no-permission`, query error →
  `error-loading` with retry. The empty state renders inside the table frame below the
  real header, so the surface keeps its shape.

## 11. Virtualization

Mandatory above 100 rendered rows (`@tanstack/react-virtual`): fixed row height per
density, `overscan: 8`. Standard pages at `limit ≤ {{DEFAULT_PAGE_SIZE}}` don't need it; enabling `limit ≥ 100` or heavy expansion does.

## 12. Accessibility

Full contract in [standards/accessibility.md](standards/accessibility.md). Table specifics:
semantic `<table>` markup (`role="grid"` only when virtualization forces div layout) · sortable
headers are real `<button>`s and the `<th>` carries `aria-sort` · row checkboxes labeled with the
row's primary text ("Select {{RESOURCE}} Acme") · resize handles keyboard-operable · bulk bar
reachable in DOM order right after the table · result counts announced on settle.

## Anti-patterns

- `useState` for filters/page/sort — the URL is the source of truth.
- Client-side sorting or filtering of a server-paginated dataset.
- `useReactTable` or raw `@tanstack/react-table` imports in a page/feature file.
- `keepPreviousData` across a filter change on an analytics surface.
- Persisting filters in localStorage (breaks shareable URLs); storing selected row objects instead of ids.
- Spinner or blank frame where the table skeleton belongs; a second table component "just for this page".

See also: [standards/filters-and-search.md](standards/filters-and-search.md) · [standards/crud-surfaces.md](standards/crud-surfaces.md) ·
[standards/data-fetching.md](standards/data-fetching.md) · [standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) · [standards/empty-states.md](standards/empty-states.md) ·
[standards/accessibility.md](standards/accessibility.md) · [examples/admin-users-page.md](examples/admin-users-page.md)

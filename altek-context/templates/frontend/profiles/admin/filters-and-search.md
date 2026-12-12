# Filters & Search

How list surfaces in {{PROJECT_NAME}} filter and search. All filter state lives in
searchParams and applies **server-side** — the parsing hook, param schema, and
page-reset rule are defined in
[standards/data-table-standard.md](standards/data-table-standard.md) §2.

## One toolbar row

A list has ONE toolbar row: search on the left; on the right the view switch and a "Filters" button showing the active count, which opens the filter fields in a fold below the row. Chips stay visible with the fold closed. A lone filter with no search stays inline. First-run lists put the table at y ≈ 450 to 550; the first impression is the table.

HARD RULE: the first data row sits above y = 300 at 1440×900 and y = 340 at 1024×768, asserted by the scan on every list.

To hit it, move explanatory sentences out of the header: one description line (≤ 90 characters), the rest into the empty state or a tooltip. A list with no records and no active filter draws no toolbar, but keeps it while loading or failed.

## 1. Faceted filter bar

One popover per filterable column, driven by the column's `meta.filterVariant`:

| filterVariant | Control | URL serialization |
|---|---|---|
| `text` | debounced text input | `?name=acme` |
| `select` | single-select list | `?status=active` |
| `multi-select` | checkbox list **with counts** | `?status=active&status=locked` |
| `date-range` | `DateRangePicker` + presets | `?createdFrom=2026-08-01&createdTo=2026-08-16` |
| `number-range` | min/max inputs | `?totalMin=10&totalMax=500` |

- Date presets, always this set first: Today · Last 7 days · Last 30 days · This
  month · Custom.
- Facet counts come from the list endpoint's `meta.facets` — never computed
  client-side. Counts reflect the *other* active filters (drill-down semantics)
  and dim while refetching.
- Desktop applies instantly on change; popover stays open for multi-select.

## 2. Advanced filter builder

For power users: nested AND/OR groups of `field / operator / value` rows, opened
from a "Advanced" button at the end of the filter bar.

```ts
// src/components/data/filter-model.ts
type FilterOp =
  | "eq" | "neq" | "contains" | "gt" | "gte" | "lt" | "lte"
  | "in" | "between" | "isNull";
interface FilterRule  { f: string; o: FilterOp; v: unknown }
interface FilterGroup { l: "and" | "or"; r: Array<FilterRule | FilterGroup> }
// URL: ?adv=<encodeURIComponent(JSON.stringify(group))> — compact keys, one param
// e.g. {"l":"and","r":[{"f":"status","o":"eq","v":"active"}]}
```

- Fields and operators offered per column type; value inputs reuse the faceted
  controls (a `date-range` field gets the date picker, etc.).
- Parse `?adv=` with a Zod schema; an invalid payload is dropped with a toast
  ("Couldn't restore filters") — never a crash, never a half-applied model.
- URLs are capped at 2,000 chars; a model that exceeds this must be saved as a
  view instead (builder blocks apply and offers "Save as view").
- Saved views store the same serialized model (see
  [standards/data-table-standard.md](standards/data-table-standard.md) §4).

HARD RULE: the builder and the faceted bar edit the SAME filter model — never two
competing filter states on one table.

## 3. Global table search

```tsx
const [isPending, startTransition] = useTransition();
const onChange = useDebouncedCallback((value: string) => {
  startTransition(() => patch({ q: value || undefined })); // resets page to 1
}, 300);
```

- 300ms debounce, then the URL write inside `useTransition` — the input itself is
  local state and never lags a keystroke.
- Match highlight: wrap matches in the current page's visible text cells with
  `<mark>` (token-styled background, no layout shift). Client-side highlight only
  — matching itself is the server's job.
- Search input sits left in the toolbar, `/` focuses it, `Esc` clears then blurs.

## 4. Active-filter chip row

- One chip per active filter below the toolbar: `Status: active`, multi-select
  collapses to `Status: 2 selected`, ranges to `Total: 10–500`. Advanced model →
  one `Advanced (n rules)` chip that opens the builder.
- Every chip has a labeled remove button ("Remove filter Status: active") that
  deletes exactly that param. `Clear all` appears from 2 chips.
- Chips fade/scale in at 150ms (transform/opacity only). Clicking a chip's label
  reopens its popover.

## 5. Honest loading on filter change

HARD RULE: every filter, search, or sort change triggers honest loading — fresh
table skeleton or `isFetching` + `ContentDim`, and the result count, facet
counts, and pagination totals dim or skeleton with it. Stale numbers presented as
fresh are forbidden.

Mechanics live in
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md)
(view-state mutation clause) and
[standards/loading-and-skeleton.md](standards/loading-and-skeleton.md); the
`keepPreviousData` allowance and its analytics exception are defined there.

## 6. Mobile (<768px)

- The filter bar collapses to one `Filters` button with an active-count badge;
  it opens a `Sheet` listing every facet as an accordion section.
- Mobile is **staged apply**: edits accumulate, the sticky footer button reads
  "Show N results" (N live-updated from a count query) and applies on tap.
  A text "Reset" sits beside it.
- Search stays inline in the toolbar; chips scroll horizontally in one row.

## Filter details

- Filters are DATA handed to ONE filter-bar component: a page never hand-assembles selects and chips beside it. Each list keeps a tested adapter from URL strings to API types.
- A range travels as ONE value (`2026-01-01..2026-03-31`, `1000..`, `..500`), so chips, count and clear-all handle one key.
- The active count counts FIELDS, not values, and excludes the search box. A boolean filter has three states: an unticked box silently hides inactive staff.
- A view switch (active, archived, trash) and a scope ("All, Mine") are NOT filters: no chip, untouched by clear-all. A default that is itself a narrowing leaves no chip at rest.
- The clear button is named for what it clears: "Clear search", "Clear filters".
- A person-identifying term stays out of the URL ([standards/personal-data-on-screen.md](standards/personal-data-on-screen.md)). Search over code-like columns sends the raw string. Esc clears the term without leaving the box.
- `resultCount` is left out while refetching: a figure surviving a refetch is read as fresh. A filter that covers only loaded rows says so.
- Bar width is capped by field count: 1: 20 rem, 2: 42 rem, 3: 56 rem, 4+: full. One JS breakpoint picks ONE tree on a phone: two trees with one CSS-hidden hand every keyboard user the control twice.

## 7. Accessibility

- After each settled refetch, announce the result count through the single
  global `aria-live="polite"` announcer: "42 results". This is the normative home
  of the result-count announcement; the announcer itself is defined in
  [standards/accessibility.md](standards/accessibility.md).
- Filter popovers: focus moves in on open, `Esc` closes and returns focus to the
  trigger. Chip remove buttons are tab-reachable in row order.
- `<mark>` highlights must keep ≥4.5:1 text contrast in both themes.

## Anti-patterns

- Filter state in `useState` or Zustand — searchParams is the only home.
- Client-side facet counting or client-side filtering of server data.
- Two filter sources for one table (bar state + builder state kept separately).
- Showing stale result counts or pagination totals during refetch.
- Debouncing the URL write without `useTransition` (typing jank on slow trees).
- A filter drawer on desktop viewports — drawers are the mobile pattern here.
- Unlabeled chip remove buttons (icon-only with no accessible name).

See also: [standards/data-table-standard.md](standards/data-table-standard.md) ·
[standards/mutation-and-state-contract.md](standards/mutation-and-state-contract.md) ·
[standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[standards/accessibility.md](standards/accessibility.md) ·
[standards/responsive-and-mobile.md](standards/responsive-and-mobile.md) ·
[examples/admin-users-page.md](examples/admin-users-page.md)

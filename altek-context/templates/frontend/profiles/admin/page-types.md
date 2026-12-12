# Page Types

Every routed admin screen is exactly ONE of eight page types with a fixed anatomy; this doc owns the
catalog, the choice between types and each type's slots. What goes inside a page is
[standards/page-anatomy.md](standards/page-anatomy.md); which screens exist is
[standards/navigation-ia.md](standards/navigation-ia.md).

## Catalog

| Type | Is | Opens from | Example |
|---|---|---|---|
| **Hub** | the overview of one work area, or the app Home | the sidebar row; `/` | "Orders" overview |
| **List** | one collection to find, compare and act on | a tab or section, a hub card, an attention row | all orders |
| **Record** | one record: its state, its related records, its next step | "Open details" in the peek drawer, a deep link | one order |
| **Editor** | create or edit one record on a full page | a List or Record action when the form outgrows a Drawer | edit a product |
| **Settings** | configuration of the app or a feature — no collection | the Settings entry's section menu | payment settings |
| **Wizard** | ordered steps: later answers depend on earlier ones, or > 5 field groups | a create action | connect a payment provider |
| **Report** | read-only analysis over a date range | a section of its entry | revenue, last 90 days |
| **Result** | the outcome of a flow, or a route error | the end of an import or Wizard; the router | "Import finished", 404 |

- Overlays (Drawer, Modal, peek) are not pages: they carry no type and belong to the page they open on
  ([standards/crud-surfaces.md](standards/crud-surfaces.md)).
- A 403 renders in place of the denied page's body and keeps that route's type
  ([standards/role-simplification.md](standards/role-simplification.md)); `NotFoundPage` and
  `RouteErrorPage` are Results
  ([standards/routing-and-navigation.md](standards/routing-and-navigation.md) §Errors).

HARD RULE: a screen that fits no row is split or merged until each part fits one — no ninth type, no
hybrid: an attention queue makes a page a Hub, a date-range picker makes it a Report, never both.

## Anatomy per type

| Type | Header primary action (≤ 1) | Summary strip | Body, top → bottom | Side column | Footer |
|---|---|---|---|---|---|
| Hub | the entry's most frequent create, or none | — | attention queue → ≤ 4 KPIs → section shortcuts → recent activity ([standards/hub-pages.md](standards/hub-pages.md)) | — | — |
| List | the collection's create action | — | view switcher + filter bar → `DataTable` or card grid → empty state ([standards/data-table-standard.md](standards/data-table-standard.md)) | — | pagination |
| Record | the step the record's status calls for ("Approve refund"), else "Edit" | ≤ 4 facts | `SectionCard`s: needs action → key facts → related lists → folded secondary → Danger zone | outline, state card, record note — from a 52rem container ([standards/page-anatomy.md](standards/page-anatomy.md) §Width and side column) | — |
| Editor | none — Save is the page's primary | — | one `SectionCard` per field group, ≤ 5 groups | outline per [standards/crud-surfaces.md](standards/crud-surfaces.md) §Long edit pages | Cancel · Save |
| Settings | none — Save is the page's primary | — | `SectionCard layout="annotated"` (heading + description ⅓ left, fields ⅔ right from `--bp-md`) → autosave card → Danger zone | none — the section menu sits left ([standards/navigation-ia.md](standards/navigation-ia.md) §4) | Save, when text or number fields exist |
| Wizard | none — Next is the page's primary | — | `Stepper` → the current step's `SectionCard`s → review step last | — | Back · Next · on review "Create {{RESOURCE}}" |
| Report | none — `DateRangePicker` + Export (secondary) | — | ≤ 4 `KpiTile`s → `ChartFrame` row → breakdown table ([standards/dashboard-and-charts.md](standards/dashboard-and-charts.md)) | — | — |
| Result | none | — | outcome title → one-sentence reason → what happened (counts, ids) | — | ONE primary action to a safe place, ≤ 1 secondary |

- Record related lists: ≤ 10 items render in full inside their card; > 10 preview the first 5 rows with a
  footer link "View all <type>" to the List filtered by this record, and preview rows stay interactive.
- Wizard mechanics (per-step schemas, Back keeps values, review with edit-jumps):
  [standards/forms-and-validation.md](standards/forms-and-validation.md) §Multi-step wizard.
- A plain successful create ends with the mutation toast on the page it navigates to (the List or the
  new Record); a Result page exists only for outcomes a toast cannot carry — counts, partial failure, a
  follow-up step ("118 imported · 2 skipped — download the skips").

## Choosing the type

| Situation | Type | Threshold |
|---|---|---|
| A sidebar row's landing, or `/` | Hub | [standards/hub-pages.md](standards/hub-pages.md) §When an entry has a hub |
| Records sharing attributes that users scan and compare | List, table | ≥ 9 records expected; 6–8 → table by default |
| A collection that never exceeds 5 records, with varied or visual attributes (plans, environments) | List, cards | ≤ 5 records |
| One record with properties and related records | Record | related list > 10 → preview 5 + "View all" |
| Create or edit with ≤ 12 independent fields | no page — an overlay on its List or Record | inline 1 field · Modal ≤ 3 · Drawer 2–12 |
| Steps whose later answers depend on earlier ones, or > 5 field groups | Wizard | any field count; > 5 groups |
| > 12 fields or a multi-entity form, groups independent of each other | Editor | ≤ 5 groups |
| Editing an existing record that needs a page, however it was created | Editor | never a Wizard |
| Configuration without a collection | Settings | under the Settings entry |
| Trends over a date range, nothing to edit | Report | ≤ 4 KPIs |
| The end of a flow, an unknown URL, a crash | Result | — |

- The field numbers above are [standards/crud-surfaces.md](standards/crud-surfaces.md) §Surface decision
  table's, restated unchanged — this catalog adds only group-count, dependency and collection-size
  criteria; Cloudscape's single page 2–15 / wizard > 16 split is corroboration, never an override.

## Declaration: `handle.pageType`

```ts
// src/app/router.tsx
export type PageType =
  | "hub" | "list" | "record" | "editor" | "settings" | "wizard" | "report" | "result";
export type WidthTier = "narrow" | "default" | "full";   // standards/page-anatomy.md §Width and side column

export interface RouteHandle {
  pageType: PageType;                  // required on every leaf route that renders a page
  crumb?: (data: unknown) => string;   // breadcrumb label (standards/routing-and-navigation.md)
  width?: "default";                   // only a List or Report whose table has ≤ 5 columns
}

// features/{{DOMAIN_A}}/routes.tsx — handle on the STATIC route object, beside lazy()
export const {{DOMAIN_A}}Routes: RouteObject[] = [
  { path: "/{{DOMAIN_A}}", handle: { pageType: "hub" } satisfies RouteHandle,
    lazy: () => import("./pages/<Domain>HubPage") },
];
```

- `handle` sits on the static route object: the route skeleton is chosen before the chunk loads, and
  properties returned by `lazy()` exist only after the import. The lazy module exports `Component`
  (+ `loader`), never `handle`.
- `PageShell` reads the deepest match (`useMatches().at(-1)?.handle`) and derives the `PageSkeleton`
  variant, the header slot set and the width tier; the shell's route fallback reads the same field.
  Section skeletons inside `AsyncBoundary` stay explicit.
- The page file and component end with the type: `<Domain><Type>Page.tsx` (`OrdersListPage.tsx`,
  `OrderRecordPage.tsx`, `PaymentSettingsPage.tsx`).
- Gate: the custom ESLint rule `admin/require-page-type` in the PR gate
  ([development/dev-workflow.md](development/dev-workflow.md)) plus `tests/router.contract.test.ts`, which
  walks `router.routes` and fails on any leaf with `lazy`, `Component` or `element` but no
  `handle.pageType` — the `*` catch-all (`NotFoundPage`, `pageType: "result"`) included.

HARD RULE: every leaf route that renders a page declares `handle.pageType` on its static route object,
and `PageShell` derives skeleton, header slots and width from it — never from per-page props.

## Variants

Variants are route-handle flags on the static route object, read by the shell, never per-page props.

| Flag | Means |
|---|---|
| `bare` | A full-bleed screen with no bar, rail or tabs; gates, palette, skip link and the one `<main>` stay; one quiet link back |
| `inTabs` | The body alone under the entry's real title and tabs, so a fallback does not repeat the header |
| `shape: "board"` | A list that lands as a board: toolbar plus columns |
| `keepMounted` | The same component across `/new` → `/:id/edit` |

A Record under a tabbed entry is NOT nested in the tab layout: its `h1` is the record. Tabs that are links use `aria-current`; in-page tabs are for panels inside ONE page, never both in one row.

## Skeleton, width and phone layout

| Type | `PageSkeleton` variant | Width tier | < 768 px |
|---|---|---|---|
| Hub | `hub`: attention-row ghosts, `kpis` tiles, one card ghost per section | default | one column in body order; KPI tiles 2 × 2 |
| List | `list` | full | column priority or card-per-row ([standards/responsive-and-mobile.md](standards/responsive-and-mobile.md) §Tables and wide data); filters per [standards/filters-and-search.md](standards/filters-and-search.md) §6 |
| Record | `detail` | default | one column; side-column content after the last section, outline as the sticky `<select>` row |
| Editor | `form` (`fields` = the real field count) | narrow | one column; the footer bar sticks to the bottom |
| Settings | `form` | default, field column narrow | section menu → native grouped `<select>` ([standards/navigation-ia.md](standards/navigation-ia.md) §6) |
| Wizard | `form` under the real `Stepper` | narrow | `Stepper` collapses to "Step 2 of 4 · <label>" |
| Report | `dashboard` (`kpis` = the real tile count) | full | the dashboard grid ([standards/dashboard-and-charts.md](standards/dashboard-and-charts.md)) |
| Result | none | narrow | unchanged |

- `hub` is the one variant this catalog adds to `PageSkeleton`; the other variants and the ghost-count
  rule live in [standards/loading-and-skeleton.md](standards/loading-and-skeleton.md); what renders as
  real text while sections load: [standards/page-anatomy.md](standards/page-anatomy.md) §Section loading
  and errors.

HARD RULE: a Result renders from data already in hand — the mutation response or the router error — so
it has no query and no `PageSkeleton`; an outcome that must survive a reload (a background import) is
the Record of that job, not a Result.

<!-- IF:frontend.rendering=next -->
## Next App Router variant

There is no route `handle`: `PageShell` takes `pageType` as a required prop (the source of truth),
`generateMetadata` sets the title, and each segment's `loading.tsx` renders the type's `PageSkeleton`.
<!-- /IF -->

## Anti-patterns

- A route in `routes.tsx` without `pageType:`; `export const handle` in a lazy page module.
- `<Suspense fallback={<PageSkeleton variant="list" />}>` as the one fallback for every route;
  `variant="detail"` on a hub.
- A page file that hides its type (`UsersPage.tsx`) — name it `UsersListPage.tsx`.
- `<AttentionQueue` and `<DateRangePicker` in one page (a Hub/Report hybrid).
- A Wizard that edits an existing record; a Wizard for ≤ 5 independent groups one Editor holds.
- A card grid for a collection that grows past 5 records; a `DataTable` for 3 plans.
- `useQuery` or `<PageSkeleton` inside a Result page; a Result page for a plain successful create.

## Sources

Cloudscape — [create resource](https://cloudscape.design/patterns/resource-management/create/) · [view resources](https://cloudscape.design/patterns/resource-management/view/) · [details page as a hub](https://cloudscape.design/patterns/resource-management/details/details-page-as-hub/) · [service dashboard](https://cloudscape.design/patterns/general/service-dashboard/).
Catalogs and loading — [Ant Design Pro page templates](https://github.com/ant-design/ant-design-pro) · NN/g [wizards](https://www.nngroup.com/articles/wizards/) · NN/g [skeleton screens](https://www.nngroup.com/articles/skeleton-screens/) · Carbon [loading pattern](https://carbondesignsystem.com/patterns/loading-pattern/).
Routing — React Router [route object](https://reactrouter.com/start/data/route-object) · [useMatches](https://reactrouter.com/api/hooks/useMatches) · TanStack Router [static route data](https://tanstack.com/router/latest/docs/framework/react/guide/static-route-data) · Next.js [loading.js](https://nextjs.org/docs/app/api-reference/file-conventions/loading).

See also: [standards/page-anatomy.md](standards/page-anatomy.md) ·
[standards/hub-pages.md](standards/hub-pages.md) · [standards/navigation-ia.md](standards/navigation-ia.md) ·
[standards/crud-surfaces.md](standards/crud-surfaces.md) ·
[standards/loading-and-skeleton.md](standards/loading-and-skeleton.md) ·
[examples/admin-record-page.md](examples/admin-record-page.md)

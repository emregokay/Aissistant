# Kit props that are easy to miss

> Template note (delete on generation): instantiated as `standards/kit-easy-to-miss.md`. Verified in source at v3.39.0; re-check at each upgrade.

Three times in one session "the kit does not allow it" was said about a prop that existed: `notificationsPanel`, `expand`, `footer`. Reporting a capability as missing when it exists is the most expensive wrong, because work is planned on it.

HARD RULE: read the source before saying "the kit cannot". The generated surface file lists only explicitly typed props: `cva` variants (Button `variant` and `size`, `DefinitionItem.wide`) are NOT listed; read the component's `variants:` block.

## Props that gate rendering

An optional prop whose absence removes UI: nothing errors, and no test sees it. A template library rendered no create button because `onCreate` was not passed.

`onCreate`, `onRetry`, `error`, `href` and `renderLink`, `isLoading`, `reserveKey`, `onOpen`, `onSettings` (ProfileMenu: row absent when omitted), `onPickImage`, `onAttach` (BlockEditor: slash menu omits them), `onLimitChange` or `onSizeChange` (Pagination: no size select without one).

Mark these in the surface file. A feature's component checklist lists them, and the browser pass clicks each resulting control.

## By component

| Component | Easy to miss |
|---|---|
| Button | `loading` REPLACES the leading `icon`: give async buttons an icon, or they widen. `disabledReason` is the visible reason. `loading` sets native `disabled`, so a focusable pending lock stays local. Every size reads `--touch-floor`: 44 under a coarse pointer, unchanged under a fine one |
| SplitButton | Never repeats its primary in its menu; locks BOTH halves while pending |
| Drawer | `loading` + `skeleton` + `reserveKey`, keyed per RECORD TYPE. No close-lock or `resetKey` prop: the caller keys the remount |
| Modal | `isPending` locks Esc, × and outside press together |
| PopoverBody | `scrollLabel` names the body for when it scrolls with nothing inside that Tab lands on; omitted, it reads «Panel içeriği» |
| ConfirmDialog | `impact` mandatory; no `confirmDisabled` |
| ReasonDialog | `minLength` (reason required only when > 0), `maxLength` |
| DataTable | `caption` mandatory, and it names the box when the box becomes a scroll stop; `getRowId`, never an index; `sortMode` (`server`, the default, or `client`), with `sorting` + `onSortingChange`; `bulkActions`; `onRowClick` wins over `expandOnRowClick`; `renderSubRow`; `flashRowIds` + `useRowFlash`; `onRowIntent` (press and focus, not hover); `onRetry`; column `meta`: `label` (also names an empty header for a screen reader), `width`, `lines`, `fit`, `align`, `numeric`, `permission`, `pin`, `card` (`title`, `compact`, `corner`, `hidden`, below 768 px only); `selectionLabel` (the bulk bar's own sentence, «3 olay seçildi») and `frame={false}` (a table inside a panel that is its edge already), 3.59.0 |
| Pagination | `onSizeChange({ limit, page })` is one call for a size change, and the other two are then not called for it: what a URL writer needs ([standards/kit-pitfalls.md](standards/kit-pitfalls.md)) |
| `useScrollStop` | `useScrollStop(label, also?)` returns a callback ref for a local scroll box, so a box that renders only once its data has arrived is still found; `also` is the ref object a component already holds on the same box |
| KpiCard | `selected`, `trend` slot, `href` + `renderLink`, `error` + `onRetry`, `accent`, `countTo` requires `formatCount`. `style` reaches the root, but `.panel-enter` reads no `--i`: measured delay 0 on every tile. Only the chart classes stagger. `failedFigure="word"` (3.59.0) puts the error word where the figure goes, no dash, for a product whose failed tile shows «Yüklenemedi» and no figure |
| MetricGrid | Balances rows: 3+3, 2+2, a lone tile takes the row. `variant="strip"` (3.59.0): one frame, the figures parted by hairlines, the focus ring inside; at most six |
| Tabs | `onIntent`; `count` undefined (unknown) is not 0; can render only its strip |
| Stepper | `canVisit`, `Step.detail`, `Step.state` |
| FilterBar | `resultCount`. `isLoading` swaps the WHOLE bar for a skeleton: for option catalogues only, never for list fetching. It cannot fold its fields. `layout="inline"` (3.60.0): one toolbar row on a wide screen, a chip per filter that says its value and opens its list or its control, the value removed by a separate ×; `end` for the row's trailing controls (density, columns); `removeLabel` keeps the field's label in each remove button's name; `FilterField.required` for a period: no «Tümü», no × |
| EmptyState | `variant` required, `scopeLabel`, `size`; on `no-data` the default second sentence prints only beside an `action`, so an `action` that creates nothing passes its own `description` |
| ChartFrame | `summary`, `isEmpty` + `emptyMessage`, `truncatedNote`, `interactive`, `fit` (a donut inside an interactive frame needs `fit="content"`, or the ring has zero height) |
| Charts | Bar `layout`; WaterfallChart `upIs`, and `total` steps carry the running total; StackedBarChart `formatLabel` |
| SparklineSvg | A KPI's line without Recharts (3.59.0), for a product that charts nothing else: the props of `Sparkline` for what it draws and the same sentence to a screen reader (`sparklineDescription`); no animation, no hidden table |
| DetailPageSkeleton | `summary` (the record's one-sentence box) and `aside={n}` (a details panel of n terms on the right), 3.59.0; `figures={0}` and `tabs={0}` draw no strip |
| Combobox, SelectField | `allowCustom`; `isLoading` |
| SelectControl | `ariaLabel` names the trigger, the list and the clear button, and wins over a `<label for>`: beside a visible label write the same words, or the name fails WCAG 2.5.3 |
| SecretField | `allowCopy={false}` on a field somebody types into, a sign-in or a change of password: the copy button is on by default |
| MaskedValue | `revealable` |
| SensitiveFieldReveal | `revealSeconds` puts the mask back, counting on screen beside a «Gizle»; omitted, the value stays until the reader leaves. A second reveal is a second audited read. `onRevealed` and `onRevealError` replace its toasts. A watermark goes in `render` |
| DefinitionList | `labels="plain"` where a label has to be read: the default is 11 px uppercase, and an owner found drawers of it unreadable |
| FileUploadField | `acceptLabel` |
| CalendarEntry, CalendarView | `interactive`; `monthStatus`, `nonWorkingLabels` |
| UptimeBar, ObligationRow, PivotTable | `words`, `labels` |
| ChatPanel, ChatLauncher | `onReadUpTo`; `expand` |
| AppSidebar | `lockedFavouriteIds`, `header`, `footer`, `renderLink` |
| KanbanBoard | `onCardMove` is async: toast then rethrow so the board rolls the card back; per-card `locked` + `lockedReason`; `onLoadMore(columnId)`; `scopeLabel`; `headingLevel`: column titles are `h3` by default, and a board that is the page says `2`, or axe `heading-order` fires |

Anything that renders a link takes `renderLink(props)`: spread `href`, `className`, `children` onto the app's router link. Most optional props are typed `| undefined`, so the kit tolerates `exactOptionalPropertyTypes` consumers. `DataTable.emptyTitle`, `EmptyState.title`, `KpiCard.delta` and `ChartFrame.summary` are not: they take a conditional spread.

## Sortable columns

A sortable `DataTable` column needs an accessor key, or the kit draws no sort control: 20 columns on eight lists were silent with tests green. A contract test checks it.

## Pinning

Pinning the identifying column is the kit's documented way to say "do not compress": `--table-min-w` is set only for a pinned table. It also takes the table out of the cut an overflowing table gets: a pinned table scrolls on purpose, with its values whole.

See also: [standards/kit-lane.md](standards/kit-lane.md) · [standards/kit-pitfalls.md](standards/kit-pitfalls.md) · [standards/ui-kit-consumption.md](standards/ui-kit-consumption.md)

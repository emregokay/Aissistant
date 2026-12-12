# Table behaviours

[standards/data-table-standard.md](standards/data-table-standard.md) is the contract. This doc is what is easy to get wrong, each item a quiet data bug that shipped.

## Baseline first

A small panel ships the baseline: server paging, sort on the API's allow-list only, filters in the URL, skeleton rows, empty and error states, row actions, a keyboard path. Selection and bulk bar, expansion, pinning, saved views, column visibility and resize, density toggle, advanced filter builder and facet counts are OPT-IN: added through the table's props when a screen needs them, never beside it. Pagination renders only when `totalPages > 1` on a rarely-growing list.

## Identity

- `caption` is mandatory: a table without one is a heap of numbers to a screen reader.
- `getRowId` is a stable identity. An index slides the selection onto another row after a refetch.
- The first column identifies the record with name plus secondary line, never a raw id.
- A column without a label shows its raw id in the column menu.

## Every column declares its width

A table with no pinned column compresses ALL its columns proportionally, and a long text takes width from the badge beside it: "Invited" showed as "Invi…", "200" as "2…", on 33 table and column pairs.

- Every column declares a width in rem. The sum fits the frame at 1440.
- Pin the identifying column: the table then takes the SUM of widths as its minimum and scrolls inside its own box. The page never scrolls sideways.
- Pin `actions` right, so the row menu stays in frame at 1024 and 1280.
- A free-text cell clamps at 2 lines with the full text in `title`. One line plus an ellipsis eats the part that tells rows apart.
- Status and badge cells never truncate: column min-width = content width.
- Below 1280 px hide secondary columns; write the narrow query POSITIVELY (`belowDesktop`), so an environment without `matchMedia` counts as wide.
- A table that scrolls sideways with nothing focusable in it reaches no keyboard: make it fit.

## On a phone

Read one record: cards. Compare across rows: horizontal scroll inside the table's own box with the identity column pinned. Below 1024 px a card view opens by default unless the URL or the saved choice names a layout, and is rendered by the same table from the same column defs, never a second mobile list.

## Rows

HARD RULE: a table whose rows open something keeps `<tr>` semantics, with no `role="button"`. The primary cell holds a real link (a button when the target is an overlay) as the keyboard and new-tab path; row click is a pointer shortcut.

- A peek link opens the peek on a plain click only. A modified or middle click keeps the link's own behaviour.
- With `onRowClick`, the checkbox stops propagation. A press that ends a text selection is a drag, not a click.
- A press on a control inside the row belongs to that control.
- An expanded detail row is never styled as selected ([standards/state-vocabulary.md](standards/state-vocabulary.md)).
- Row success feedback: a 600 ms tone flash per written id. No row stagger or fade ever.
- Boolean cells render a check with `aria-label` "yes" or a dash with `aria-label` "no".

## Row actions

The 1 to 3 most frequent actions are visible text links in the last column, separated by " · "; a fourth graduates to a labelled overflow menu with an accessible name, at least 44 px tall on touch. A record's most frequent actions also sit visibly in its summary.

- Fewer than three actions never go in a menu. An action whose consequence must be spelled out never goes in a menu.
- Every action's accessible name carries the row subject: "View, Leave request IT-2026-0142".
- Permission-blocked is not rendered. State-blocked is disabled with its reason as text. In a menu, the destructive item follows a separator.

## Bulk

The bar's job is to say WHAT is selected: "The 20 requests on this page are selected · select all (128)". Saying "12 selected" for a page and for the whole filter is how someone approves a hundred requests they never saw.

- The qualifier is spoken only when a page boundary really exists. "Select all" is a link-weight control INSIDE the sentence.
- The bar has NO filled button (one lands under the cursor while ticking boxes) and does not confirm: the owning screen opens the dialog, since only it knows how much of the selection is locked.
- "Clear selection" locks while the operation runs. Partial failure keeps failed rows selected.
- Selection clears on scope or filter change and on success. Store ids, never row objects.

## Paging

- Offset paging for fixed sets. CURSOR paging (two directions, count loaded, never page numbers) for lists written while read: ledger, audit.
- The range text clips on the last page: "1,276-1,284", not "-1,300". Changing the page size returns to page 1.
- While loading, buttons disable and the strip stays: removing it pulls the page up under the pointer.
- At 375 px the numbers drop and "Previous / 3 / 52 / Next" stays.
- Previous data survives only a page step ([standards/skeleton-frame.md](standards/skeleton-frame.md)).

## URL state

One hook parses and writes list params.

- A value equal to its default is REMOVED from the URL.
- Every write except `setPage` resets the page to 1: page 7 of the old filter set is an empty page that reads as "no records".
- An invalid value falls back instead of throwing: `page=abc` → 1, `limit` clamped to 100.
- Writes use `replace`, so typing does not fill history.
- `clearFilters()` keeps shell params (scope, tab, open record).

## Errors

The table error state has Retry and the request id. When rows are on screen and a refresh fails, the rows STAY and a thin strip above carries the sentence and Retry. Error is checked BEFORE empty.

## Preferences and export

Column visibility, order and density are user preferences keyed by table id, following the user across devices. Row 40 px default, 48 comfortable. Sorting, filtering and paging are the server's job: a client re-sort sorts one page. Export: [standards/import-export.md](standards/import-export.md).

## Anti-patterns

- `role="button"` on a `<tr>`.
- `key={index}` on rows.
- A kebab holding the only action.
- A filled button in the bulk bar.
- `meta.width` in px on half the columns.

See also: [standards/data-table-standard.md](standards/data-table-standard.md) · [standards/filters-and-search.md](standards/filters-and-search.md) · [standards/state-vocabulary.md](standards/state-vocabulary.md)

# Keyboard and palette

Every screen is reachable by keyboard from one place, and no key collides with an editor. The only required global key is Cmd/Ctrl+K; `/` and a `?` overlay are optional and off by default.

## The listener

The shell owns the ONE listener, platform-specific: Meta on Apple, Ctrl elsewhere, never both; ignoring key repeat and IME composition; always `preventDefault`. A both-modifiers listener stole Ctrl+K ("delete to end of line") from every Mac text field. It steps aside when a target took the key (`defaultPrevented`). Single-letter shortcuts never fire inside a text field.

## The palette

| Group | Rule |
|---|---|
| Screens | "Entry › Section" from the nav catalog, with `keywords` (synonyms in the operator's language) |
| Records | From the features' own list APIs, server search from 2 characters, current term only, max 6 |
| Actions | OPEN a wizard or dialog, and never run anything |

- Items the caller lacks are absent, not disabled. Choosing a result focuses `<main>` of the new screen.
- It asks the server and does NOT re-filter: the server matches record numbers and synonyms.
- Top-anchored, not centred: a centred box slides the field as the result count changes.
- Empty query says "start typing", no result says "no results"; about 220 ms debounce; closing clears the term.
- A recognised barcode or record number becomes an action.

## Search trigger

A BUTTON that looks like an input and opens the palette: two real inputs leave the user unsure which got the typing.

## Other keys

| Where | Key |
|---|---|
| Editors | Cmd/Ctrl+S saves, wherever focus is |
| Quick create | Enter saves and closes; Cmd/Ctrl+Enter saves and stays |
| Search box | Esc clears the term and the URL param without leaving the box |
| Board | Space picks up, arrows move, Space drops, Esc cancels, Enter opens |
| Overlay | Esc closes one layer per press |

The skip link is first in tab order and focuses `main`. A row that opens something has a keyboard path.

## Composite widgets

A composite is ONE tab stop with a roving index: nav rails (each column its own nav with a DIFFERENT label), toolbars, trees (arrows, Right opens, Left closes or climbs, Home, End, type-ahead), boards, heatmaps. Forty rows must not cost forty tabs.

- Windowed structures keep `aria-level`, `aria-setsize`, `aria-posinset` on every node.
- An outline is built from the document model, never `querySelectorAll`.
- Focus stays in the input, and `aria-activedescendant` names the row: palette, select, slash menu.
- Never `scrollIntoView` in a nav: it scrolls the DOCUMENT. Write your own scroller's `scrollTop` once.
- A chord window is a timeout that the motion dial does not scale.

## Top bar

Five things in fixed positions: identity, scope, search, queues, sign-out. A queue icon is drawn only when it opens something: a button that focuses, depresses and does nothing is the worst. The identity block is not a button when it opens nothing. Approvals and notifications are separate icons. Sign-out is last, behind a separator, destructive tone. At 375 px the bar is menu, brand, search icon, bell, approvals, avatar, and never wraps.

## Sidebar

Three zones: fixed header, scrolling middle with `overscroll-behavior: contain`, fixed footer. Group headings are bold and non-clickable. Favourites are built by the component from ids; a pinned row sits in Favourites WITHOUT a star, since a star that refuses to act lies. A permission-less row is absent. Collapsed rail: labels to tooltips, headings to hairlines, counts to dots. Past twenty rows, type-to-filter beats scrolling; a department's own rail stays 5 to 6 rows.

## Tab title

The tab title is the screen's name (WCAG 2.4.2): `<screen> · <product>`, written by ONE effect, longest-prefix match of the path against what the signed-in person can SEE. A layout-level effect runs AFTER the children's and would overwrite a page's own title.

## Anti-patterns

- Two listeners for Cmd+K: they cancel out by mount order.
- A palette action that writes.
- A `/` shortcut stealing a slash in a filter box.
- Forty tab stops in a rail.

See also: [standards/admin-shell.md](standards/admin-shell.md) · [standards/widget-catalog.md](standards/widget-catalog.md) · [standards/accessibility.md](standards/accessibility.md)

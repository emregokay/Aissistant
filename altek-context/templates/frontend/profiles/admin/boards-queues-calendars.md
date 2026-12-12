# Boards, queues, calendars

> Template note (delete on generation): generate this doc when `frontend.boards` is true.

## Board

The board is a controlled view of what the server last said. A header that counts tiles turns the bottleneck into a normal-looking column and retires the reason the board exists.

- A column header shows the column's OWN total; when it differs from the cards drawn, it says "N shown". Each column is its own server query, so the count is real. Load more is explicit.
- Truncation is honest: a truncated board says so with what to narrow; statuses the board does not draw are named in a line linking to the list by the same filters.

## Moving a card

| Rule | Detail |
|---|---|
| When it moves | AFTER the server answers. In-flight moves are drawn at their target, marked "saving" only past the 200 ms guard, with the grip locked |
| Writing | Only the answer writes the card, with its new version |
| Refusal | The card goes back with motion and the board re-reads; 409 says one calm sentence ("someone else moved it") |
| Queue | Moves go through ONE queue in drop order, each picking its neighbour as it leaves |
| A card in a hand | What is drawn holds still: a re-read under a held card could write another card |
| Re-read | After a write and on window focus, never on a timer, not while a move is on its way. Never pass `isFetching` to the board |

A free-form pipeline may draw at once and PATCH with `{ status, version }`, rolling back with a toast: choose per board and record it.

## Without a drag

HARD RULE: every drag has a non-drag path. WCAG 2.5.7: keyboard support alone does not satisfy it.

Move mode: Space picks up, arrows or real buttons move, Space drops, Esc cancels, Enter opens, with live announcements of target and position. Touch has no HTML5 drag: the grip, a strip of real buttons and a "move to column" menu are the path. Below 768 px columns are walked one at a time (scroll-snap), never shrunk.

## Cards

Icon plus word for kind and priority, a due-day reading on the one severity scale, never colour alone. The subject is a name, never an id. A WIP overrun is text ("WIP 6/5 · exceeded"), not a red column. A locked card has no handle and a written reason. A column header may carry a one-line stage hint.

## Queues

A queue is ordered by a question: priority, waiting, SLA. Waiting time is not the SLA. A paused clock sorts BELOW running ones. Unassigned and masked-owner are different states.

## Calendars

- A bar cut at a week boundary gets a square corner, a chevron and a repeated label.
- Row height is pinned to the max per day, with a reserved "+N more" row. Nothing disappears without a count.
- The agenda list is the base layer the grid is drawn from: the only form a screen reader, a printout or a phone can read.
- An entry with no screen to open is plain text, not a dead button.
- `today` is the server answer's day. Late rows come first whichever month is open.
- A calendar of dues reads better as a day-grouped agenda than a grid.

## Heatmaps and grids

One tab stop with a roving index. The cursor cannot leave its range, so `tabIndex=0` is never orphaned. In a week-per-column grid Right maps to +7 days. Fixed-size cells keep their row labels sticky.

## Trails

A trail shows words (statuses, names, current board names, "deleted" when gone), NEVER a raw id.

## Anti-patterns

- A board that can only be dragged.
- `isFetching` dimming the board.
- A column count equal to the cards drawn.
- A calendar hiding entries with no count.

See also: [standards/accessibility.md](standards/accessibility.md) · [standards/widget-catalog.md](standards/widget-catalog.md) · [standards/responsive-and-mobile.md](standards/responsive-and-mobile.md)

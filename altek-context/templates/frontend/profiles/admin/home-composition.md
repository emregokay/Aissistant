# Home composition

A product has ONE Home, never one dashboard per department. Two department dashboards were each "the first thing the owner opens", and one specialist's rail held both; merging them into gated blocks let one screen serve a warehouse operator and an HR specialist differently.

## Blocks

Home is a fixed-order list of self-contained blocks. Each block:

1. Is rendered unconditionally.
2. Returns nothing without its permission and module.
3. Closes every query inside it with `enabled:`, so a role without the key issues zero requests.
4. Has its own query and skeleton, so one slow block never blanks the page.

A static check reads each block's `enabled:` line to prove it asks only the keys it declares: write each key as `const x = can(...)` and keep `enabled: a && b,` on one line.

## Persona

A persona (owner, manager, department head, field, employee) is derived from the managing keys held for others. It changes only ORDER and DENSITY: primary block full, at most one secondary block full, other departments compact. It never decides whether a gated block exists.

Section order is the same for every persona: feed (announcements, notifications) → calendar → own work → approvals and assigned tasks → persona blocks. Owners may put work first.

A number already shown in the summary block is hidden from compact department blocks. Personal self-service screens get no rail row: they are tiles on Home with a live hint ("Trainings, 2 pending").

## The management view

An owner's summary has three layers. The owner asked for "problems first, then analysis".

| Layer | Content |
|---|---|
| Needs attention | Derived from the same counters, danger before warning, each row a link to its list, drawn only after every counter settled, the KPI grid fixed in place with no reordering on load; one calm line when there is nothing |
| Today | KPI grid grouped by area, at most 4 cards per group |
| This month | Rows against the same days last month with a 6-month sparkline; no percentage from a zero base; good and bad colouring only where the meaning is clear |

Add "longest waiting" lists. A success plate only when at least one source was measured and nothing is unmeasured: a tall hollow card every calm morning costs more than the jump on a slow read.

## The first impression

The person opens this every morning, so measure it: no region blank, no jump, the attention card visible without scrolling at 1024×768. A bounded ambient zone may live behind the header band, never behind data.

## A sections block

The rail lists every entry, so a "Sections" block on Home is normally clutter. It is allowed only when each card carries a live line the rail cannot show.

## Anti-patterns

- `/hr/dashboard`, `/stock/dashboard`.
- A block hidden with CSS that still fetches.
- A persona check deciding whether a permission-gated block renders.
- A department card repeating the summary's number.

See also: [standards/hub-pages.md](standards/hub-pages.md) · [standards/honest-data.md](standards/honest-data.md) · [standards/access-on-screen.md](standards/access-on-screen.md)

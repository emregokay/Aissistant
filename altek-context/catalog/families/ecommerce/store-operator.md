# Store operator

> Template note (delete on generation): emitted for the back office of an e-commerce product. A dashboard is read as a to-do list first and a report second.

## What the operator needs on screen

The work queue and its count everywhere · a whole-set status filter · an order desk with reading-order sections and status-driven actions that state refund and restock · revenue with a stated definition and real deltas · units against revenue ranking · a low-stock list · a product form with VAT and gross price beside the net price, variant rows and a required cover image · category management · a read-only customer list.

## Pending-work badge

A nav entry may declare a pending-work badge: the count of records in the states that are somebody's job right now, defined once as a constant beside the status map. The shell fetches the status distribution on mount, on every route change and every 120 s only while the tab is visible. A failed poll is swallowed: a toast every two minutes for a background counter is noise. Screens refresh it after a mutation through one call.

## Dashboard

Blocks follow the order the operator asks questions: headline figures for the chosen window, each with a real delta → revenue flow beside the action queue → status distribution beside the pipeline funnel → recent records beside best sellers → low stock.

- Every chart element that corresponds to a filtered list is a link: a chart is a control, not a picture.
- Deltas compare with the previous window of the same length. With no baseline the delta is omitted.
- State on screen which statuses count as revenue.
- A fixed count of figures states its columns per breakpoint: `auto-fit` leaves an orphan tile.
- An empty low-stock table reads "No stock pressure: no product is at a critical level", not "No data".

## Order desk

Status chips with whole-set counts, search, a table, an order drawer in the URL: customer, address, items, totals, payment, with actions.

The actions on a record are one matrix ([standards/critical-actions.md](standards/critical-actions.md) §Record actions). The confirm body states what will actually happen: "Reject and refund: £48.00 goes back and 2 items are restocked. This cannot be undone."

## Products

- Edit happens in place in the drawer, with no view and edit toggle. "Dirty" compares the same payload-builder output that Save sends.
- A create page lists what is still missing as badges instead of a silently disabled button.
- Derived values (VAT, gross price) are shown disabled beside their inputs, so the operator sees the arithmetic.
- A product cannot be created without its cover image.

## Tables

Two facts per cell (customer over e-mail, order number over date) beat two columns, and keep an orders table at five columns instead of nine. A filter that covers only the rows already loaded says so: placeholder "Search this page", and chips carry no counts. Never let the UI claim more than the request asked for.

## Demo

A panel shown as a live demo in an iframe is a configuration, not a fork: auto-sign-in variables exist only on the demo host and never point at an account that can reach real data; the seed script refuses anything but localhost or a `*_demo` database; the topbar shows a "Demo" marker; the dataset is reset nightly; polling pauses on a hidden tab; `frame-ancestors` allow-lists the showcase origin.

See also: [standards/critical-actions.md](standards/critical-actions.md) · [standards/table-behaviours.md](standards/table-behaviours.md) · [standards/honest-data.md](standards/honest-data.md)

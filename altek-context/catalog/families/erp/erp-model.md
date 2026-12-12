# ERP model

> Template note (delete on generation): emitted for every ERP. Generic and anonymized; the product's own tables live in its `database/orm-models.md`.

## Two levels

`tenant_id` is the CUSTOMER: unit of isolation, subscription, billing. `legal_entity_id` is a company inside that customer. They never substitute for each other. A dedicated installation holds one tenant row and takes the same code path.

Document numbers, calendars, leave policies and periods are per company, and unique constraints lead with the numbering scope: global uniqueness collided on the second company in three tables.

A department is data (org units), not a module. Modules derive their department role, so a licensed unit can belong to another desk with no role of its own, and a restructuring is not a release.

## Money

Visibility is decided per role, not per screen. Encode the matrix as role templates plus a test that lists, per key, who holds it; a new money-bearing key fails until the matrix is updated.

| Role | Sees |
|---|---|
| Finance and accounting, owner, optional financial-oversight role | Money |
| The unit that does the work | The money of its own domain: fleet cost for fleet, shipment cost for logistics, event budget for marketing, exit settlement for HR |
| Every other unit head | None, including their own unit's spend |
| A person | Their own expenses and fines |

A unit head approves a claim from the approval inbox without seeing the person's monthly total. Confidential records hide the person from oversight roles. A screen whose data a role cannot receive is not in that role's menu.

A unit-scoped grant has no company dimension: reading `scope.companyIds ?? null` as "unlimited" handed a unit director the company fleet dashboard.

## Ledger as a projection

Source modules register adapters; a pull sync (every 5 minutes) reads rows changed since cursor minus 10 minutes of overlap, compares a fingerprint of the source's stated state, and writes an append-only entry.

| Source change | Ledger |
|---|---|
| Changed | A reversing row (all dimensions equal, amounts negated) plus the new state |
| Removed | The reversal only |

Reports sum every row; "live" means not reversed. Dimension ids carry no FK, so the ledger never blocks a source's delete path. A nightly full sync compares the ledger total per source × company × kind × currency with the source's own report, and opens ONE finding per difference.

## Employment

Employment is the source of truth for "works here". A person is not an employee, and an independent agent is not one either.

- An exit dated today or earlier takes effect in the request. A later one is planned: `end_date` set, status unchanged, and an hourly per-tenant job applies it through the same function as the manual path (compare-and-swap, assignments closed with an exclusive end, `employment.terminated` in the same transaction, account closed only if no other live contract).
- A start works the same for planned contracts.
- Leave accrual runs nightly and writes every missing period. "Today" is the company's calendar day: a request at 02:38 and at 03:01 once routed to different heads.
- The leaver's pending approvals reroute to the next approver on the event.

## State machines the screens show

| Entity | States |
|---|---|
| Leave request | Draft, sent, in review, correction asked, approved, rejected, cancellation asked, cancelled, withdrawn. Filter groups: pending, approved, rejected, cancelled |
| Expense claim | Draft → submitted → in approval → approved → payable → partly paid or paid. A background job writes the last step: poll every 2 s while decided but unwritten |
| Stock document | Draft → posted → reversed |
| Count | In progress → pending approval → approved |
| File | Uploading → scanning → clean or infected. Nothing is linked, sent or downloaded until clean |
| Posting period | Open → soft-closed → closed |
| Employment | Planned → active → exit planned → terminated |

## Stock on screen

Expiry banding: expired danger, ≤ 30 days warning, ≤ 90 days info, else neutral, each with icon and text, default sort expiry ascending. Quarantined lots show with a badge and are never filtered out. Over-capacity is drawn past the rail; no-capacity is hatched. A scanned code is never case-transformed. Money and quantities are decimal strings summed in the smallest unit.

## Self-service

- A request that needs a supporting document takes the file inside the same form, scanned on choose, and can also be added later.
- The server returns the return date ("back at work on Monday") and half-day parts: the client never counts days.
- Departure: the server lists blockers (unreturned assets, a vehicle) and the exception rule; the form states why a button stays closed.
- A sensitive value opens without a click for holders of the sensitive-read key, and the screen says the read is logged.

See also: [standards/approval-inbox.md](standards/approval-inbox.md) · [standards/access-on-screen.md](standards/access-on-screen.md) · [standards/critical-actions.md](standards/critical-actions.md)

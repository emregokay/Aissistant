# State machines

Five separate defects came from the same four omissions: a status with no key, a status with no timestamp, an unguarded write and a future date pretending to be a status.

## Choose per domain

| Variant | Use when |
|---|---|
| Strict transition map | The order matters and a wrong move costs money: orders, ledgers, approvals |
| Free-form pipeline with history | A person may move a record anywhere: a sales pipeline. Each change appends a history row |

Never an unguarded status.

## Rules

- A test iterates the map over EVERY enum value. A status without a key made `.includes` throw and answered 500 instead of 400.
- Every status write stamps its paired timestamp in the same save.
- A transition decided from a read reads under the row's lock, or is a compare-and-swap ([database/transactions.md](database/transactions.md) §Row locks): a sweep and a callback otherwise both pass the map.
- A DB CHECK pins state ↔ outcome ↔ timestamps.
- Transitions with side effects are hand-written service methods with a reason (≥ 10 characters) and an audit row plus an event in the same transaction, never generic CRUD.
- Repeating a reached transition is 422 `INVALID_STATE_TRANSITION` and writes nothing.
- A PATCH that changes nothing writes no version and no audit row.
- Customers write only `*Requested` states; staff decide.
- The map names at least one exit and its actor for every non-terminal status, and a test walks it. A record someone started and never finished once could not be cancelled by anyone.
- A staff override from a not-yet-due state obeys the same time window as the normal path. An on-behalf closing closed a next-week record and spent its credit.
- An `actions` flag on a detail response comes from the same pure function its command runs, for every role including one with no permission keys; a test asserts flag and command agree. A client's flags were once built from an empty key set: the manage menu never opened while the command worked.
- A record with publish preconditions answers 422 `PUBLISH_PRECONDITION_FAILED` with `details.unmet` (stable rule keys, EVERY unmet rule at once, the code listed in `DETAILS_EXPOSED_IN_PROD`) and re-checks on every child-collection write to a published record, writing nothing on refusal.

## A status another system owns

A row that mirrors another system's state machine is written from that system's events only. The command response and its event race, and two events from separate tasks can arrive reversed, so:

- Both paths upsert on the shared key; neither `create`s.
- A rank table holds every upstream status, and a lower rank than the stored one is ignored. Cumulative quantities never decrease.
- Derived rows (trade, ledger) come from `incoming − stored` in the upsert's transaction, and the command path never writes a cumulative value: writing a response's fill value zeroed the delta and lost the trade row.
- A state only the mirror has (a user's pause) is not overwritten by the upstream stop it caused.
- Test: replay an event stream shuffled and doubled; the rows match the ordered run. The same trap waits between a payment webhook and its redirect.

## Planned changes

HARD RULE: a future-dated change is a plan, not a status. Keep the status and store the date; a new enum value would change every "is active" query.

A scheduled job and the manual path call the same `putXIntoEffect` function, with compare-and-swap on the status.

## Dates

Compare by the business calendar day, not the UTC instant: a request at 02:38 and one at 03:01 went to different unit heads. The helper lives in [jobs/scheduler.md](jobs/scheduler.md) §Time zone and the business day.

## On screen

The Record's primary action is the next transition. A refused transition names what is missing. History reads as sentences, not field names.

## Anti-patterns

- `status: "SCHEDULED_TO_LEAVE"`.
- A status update through a generic PATCH.
- A map missing an enum value, caught only in production.

See also: [backend/services.md](backend/services.md) · [standards/error-handling.md](standards/error-handling.md)

# Period close and integrity checks

> Template note (delete on generation): generate this doc when `backend.ledgers` is true.

The product keeps ledgers or balances. Append-only history proves tamper evidence; it does not prove today's numbers are right.

## Periods

`posting_periods` per company and domain, unique (company, domain, period_start). Status `OPEN`, `SOFT_CLOSED`, `CLOSED`.

| Status | Posting |
|---|---|
| `OPEN` | Allowed. Backdating beyond 3 days needs a permission and a reason |
| `SOFT_CLOSED` (default 3 days) | Only with a late-posting permission and a reason; listed in the close report |
| `CLOSED` | 422 `PERIOD_CLOSED`. The only path is a reversal plus a correcting document in the open period |

- The period check reads the ledger's `occurred_at`, not `posted_at`.
- Reopening needs a permission, step-up, a reason and an audit row.

## Closing

Run the domain's integrity checks. An `OPEN` finding blocks unless acknowledged with a reason. Then snapshot balances, ledger sums, counts, late postings and findings, stored with their sha256.

## Integrity checks

A check recomputes from the source of truth and compares with the projection.

HARD RULE: an integrity check reads with a reporting role and writes only findings, job runs and notifications. A check that "fixes" data is a defect.

- Findings never disappear: `OPEN`, `ACKNOWLEDGED`, `RESOLVED`, `FALSE_POSITIVE`, a note on every change.
- `numeric` strings, no floats. A finding's company column is not an FK, so it survives what it describes.
- One unresolved finding per check and subject: a recurrence while `OPEN` or `ACKNOWLEDGED` writes nothing.

## Projections

- A projection is rebuilt or corrected by a reviewed path, never by a job silently overwriting it to match the ledger.
- A row referenced by any ledger row is deactivated, never hard-deleted.
- A nightly job compares the ledger total per source × company × kind × currency with the source's own report and opens one finding per difference.

## On screen

A close screen showing checks with their state, what blocks, and who acknowledged what; findings as a List with history; a closed period's snapshot readable forever.

## Anti-patterns

- A job that corrects a balance.
- Closing with no check run.
- Editing a posted row instead of reversing it.
- `posted_at` as the period key.

See also: [database/transactions.md](database/transactions.md) · [security/audit-and-reauth.md](security/audit-and-reauth.md)

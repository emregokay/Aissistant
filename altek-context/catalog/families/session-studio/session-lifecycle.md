# Session lifecycle

> Serves the backend package: from a provider's hours to a session that counts.

HARD RULE: a session reaches `COMPLETED` only with a `SessionConfirmation` row. Neither the provider alone nor a client's report alone completes it.
HARD RULE: `SessionConfirmation` is append-only evidence. Answer a mistaken confirmation with a dispute decision, never an edit.
HARD RULE: one calendar service is the conflict authority. Every write that occupies time takes the provider, client and room locks and asserts free inside the transaction; exclusion constraints are the backstop and map to 409 `SCHEDULE_CONFLICT`.
HARD RULE: the attendance signature is a flat PNG. Never collect or store stroke, pressure or timing, which may count as biometric data (unverified). It proves attendance and is not a legal e-signature (unverified).

Status changes and action flags: [patterns/state-machines.md](patterns/state-machines.md). Credits move only through [domain/credit-ledger.md](domain/credit-ledger.md). Retried writes: [standards/idempotency.md](standards/idempotency.md).

## Hours and slots

| Item | Rule | Default |
|---|---|---|
| Template | Weekly rules in minutes after local midnight plus dated exceptions; `UNAVAILABLE` beats `EXTRA`. A save replaces the whole template from `validFrom`, never retroactively, and never deletes a session: the answer lists what it leaves outside | — |
| Slot | Cut open windows by session length, step and buffer; drop past times, closed days, the provider's sessions and held slots; show a client no slot outside opening hours | 60 min, step 30, buffer 0 |

## Requests

| Check or state | Rule | Default |
|---|---|---|
| Window and load | Slot between minimum lead and horizon, else 422 `OUTSIDE_BOOKING_WINDOW`; `PENDING` and `COUNTERED` count together, and none may overlap, even with another provider | 3 h to 30 days; 3 open |
| Credits and hold | Bookable − open requests ≥ 1 under the client's credit lock, else 422 `INSUFFICIENT_CREDITS`; an installment overdue past the limit blocks new requests, and staff may exempt a client | 7 days overdue |
| `PENDING` | Holds the slot for everyone; first saved wins, the second gets 409 `SLOT_TAKEN`; expires at the earlier of creation + limit and slot start − 1 h | 24 h |
| `COUNTERED` | Frees the first slot; holds the counter slot until the earlier of offer + limit and that slot − 1 h | 12 h |
| `APPROVED`, `REJECTED` | Approval creates the session and reserves 1 credit in one transaction. Rejection needs a reason; the system closes open requests with a reason code on a closure, freeze, deactivation, package cancel or provider departure | — |

## Session states

| From → To | Trigger | Who |
|---|---|---|
| start → `PLANNED` | Request approved, direct session or series date | provider, staff, job |
| `PLANNED` ↔ `IN_PROGRESS` | Start from 15 minutes before start until end + 24 h; undo while nothing was recorded | provider |
| `IN_PROGRESS` → `COMPLETED` | Signature or PIN | provider's device, client |
| `IN_PROGRESS` ↔ `AWAITING_CONFIRMATION` | App answer requested; withdrawn while unanswered, then another method | provider |
| `PLANNED`, `IN_PROGRESS` → `AWAITING_CONFIRMATION` → `PLANNED` | Client reports done, after the end, within 24 h, when enabled; the provider may return it with a reason, and the desk reviews | client, provider |
| `AWAITING_CONFIRMATION` → `COMPLETED` | Client confirms, provider approves a report, or the timeout auto-confirms a provider's request | client, provider, job |
| `AWAITING_CONFIRMATION` → `DISPUTED` | Client answers "I did not take this session"; the credit stays reserved | client |
| `PLANNED` → `CANCELLED`, `NO_SHOW` | Rules below; no-show from start + 15 minutes until end + 24 h, later staff only | client, provider, staff |
| `IN_PROGRESS` → `CANCELLED` | Provider or business interruption only, free, single session; never the provider | staff |
| `PLANNED`, `IN_PROGRESS`, `AWAITING_CONFIRMATION` → `COMPLETED` | On the client's behalf, with reason and evidence, from the start window only: a next-week session was closed and its credit used | staff |
| `COMPLETED`, `NO_SHOW` → `DISPUTED` | Inside 72 h; owner or manager later, with a reason | client, staff |
| `DISPUTED` → prior status or `CANCELLED` | Rejected returns it; upheld cancels it and restores the credit | staff |

## Confirmation

| Method | Started by | Connection | Result | Evidence |
|---|---|---|---|---|
| `SIGNATURE` | Provider's device; the client signs the summary | none | completed at once | Validated PNG (60×20 to 2400×1200 px, at most 256 KB, no APNG, ink check) stored byte-identical to its SHA-256; statement text and version, device, server time |
| `PIN` | Provider's device; the client types it | required | completed at once | Attempt rows; instant notice to the client |
| `APP_ANSWER` | Provider requests, client answers; or client reports, provider answers | required | awaiting, then completed | The response |
| `AUTO` | Job at timeout, provider's request only | none | completed, marked | Rule and time; client told; disputable |
| `ON_BEHALF` | Staff | none | completed | Reason and evidence file |

- Proof level: integration tests at the API; no shipped client app has driven these methods yet.
- Methods: choose per session. Keep `SIGNATURE` on, the one method that works offline; a method off or unusable answers 422 `CONFIRMATION_METHOD_DISABLED` with its reason. App answer: reminders at 2 and 12 h, timeout 24 h, default action `auto_confirm`.
- PIN: 4 digits, verified on the server only. 5 wrong tries lock it for 15 minutes, at most 3 locks a day; more than 10 wrong tries in an hour turn the method off for that provider. Attempts commit before the refusal: [database/transactions.md](database/transactions.md).
- Dispute: one per session, never reopened; the window starts at `COMPLETED` or `NO_SHOW`; the credit stays used until decided; the reviewer sees method, time, device and signature; content is locked meanwhile.
- Unclosed: alert provider and desk 3 h after the end, action item at 24 h; never complete by itself. Edit sets and notes for 48 h, later with a correction key and a reason; date, time, client and provider never change.
- Reach: a provider reads a client as primary provider, through a planned session, or for 90 days after one. `privateNote` never reaches the client. Count sessions on the start's business day, disputed apart.

## Cancel, move, plan

| Case | Rule | Default |
|---|---|---|
| Client cancels | Preview free or late with the credit effect; late needs 409 `WARNING_ACK_REQUIRED` acknowledged; recompute at confirmation | 24 h free; late consumes |
| Provider, room or closed day | Always free; a provider's or room's reason comes from a closed list, never "client request"; a closed day's reschedule swaps the credit free | — |
| Client reschedules | A new request naming the old session; the credit moves inside the package, even at 0 bookable; free or late is decided at request time; cancel the old session on approval | — |
| Provider or staff moves; substitute | Client may decline until the start, then cancel free; no answer keeps the change | — |
| Past edit | Staff with a dedicated key, inside the window, with a reason; ask and notify the client nothing; write it to the session's history | 7 days |
| Direct session | Provider for own clients, warned outside availability; staff for any; client acceptance optional | off |
| Series | Weekly; each date takes a package by binding; skipped dates keep a reason; stop at the first date credits or package end cannot cover, never overdraft | 12 weeks |
| Trial | Belongs to a prospect with no account: no credit moves, signature only, no notification; the provider sees name and note, never contact data | — |

## Offline session (contract, no client has proven it yet)

| Item | Contract | Default |
|---|---|---|
| Batch | Per session: device time plus 1 to 100 operations, each with an app-minted `operationId` as primary key; a repeat changes nothing and answers the stored outcome: `APPLIED`, `REJECTED` with a closed reason, or `REVIEW` for staff; list refused and held items for the provider | — |
| Time | Judge by device time corrected for skew found at sync; a clock off by over 5 minutes, or a gap above the grace, goes to `REVIEW`. PIN, payment and booking stay online | 72 h |

## Anti-patterns

- `COMPLETED` written outside the confirmation paths; a credit consumed before it.
- A cancel that accepts `PLANNED` only: a started session nobody closed had no exit anywhere.
- A client's action flags built from an empty permission set: the manage menu could never open.
- A PIN check that throws inside the transaction: attempts roll back and guessing has no limit.

See also: [domain/credit-ledger.md](domain/credit-ledger.md) · [domain/progress-records.md](domain/progress-records.md) · [patterns/state-machines.md](patterns/state-machines.md) · [database/transactions.md](database/transactions.md) · [standards/idempotency.md](standards/idempotency.md)

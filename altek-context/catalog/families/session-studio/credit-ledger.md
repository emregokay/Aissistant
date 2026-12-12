# Credit ledger

> Serves the backend package: what a client prepaid, what is left, and the one writer of those numbers.

HARD RULE: `CreditLedgerEntry` is append-only, with a database trigger refusing UPDATE and DELETE. Correct a wrong entry with a reversing entry, never an edit.
HARD RULE: no balance column exists. Derive every count below from the ledger, inside the package row lock.
HARD RULE: one service writes the ledger, inside the caller's transaction. Session, calendar and sale code ask it; none writes an entry.

Every write takes the client's advisory key, then the package row lock, after any session or sale row the caller already holds: [database/transactions.md](database/transactions.md). A unique `idempotencyKey` on each entry means a repeated movement writes nothing twice: [standards/idempotency.md](standards/idempotency.md).

## Package

| Item | Rule | Default |
|---|---|---|
| Kinds | `SESSION_PACK` 1 to 200 credits; `SINGLE_SESSION` and `TRIAL_SESSION` 1; `TIME_PASS` none. The kind never changes after a sale | — |
| Credit | 1 credit pays for 1 session, whatever its length (15 to 180 minutes). `primaryProviderId` names who follows up; any provider may deliver the session | 60 minutes |
| Snapshots | Freeze `productSnapshot` and `termsSnapshot` at the sale. Per field, apply the value more favourable to the client of snapshot and current setting: freeze limits, free-cancel hours, late-cancel and no-show effects, reopen window, fee percent | — |
| Activation | At once, on first payment or on full payment; staff may change it per sale | first payment |
| Start | `SALE_DATE` on activation; `FIRST_SESSION` on the earliest linked session, locked once used, with a deadline from activation; `CUSTOM_DATE` waits as `PENDING_ACTIVATION` | `SALE_DATE`; 14 days; at most 90 days ahead |
| End | `endDate` = `baseEndDate` + `frozenDays` + `extendedDays`, the last valid day, inclusive; expiry runs the next day at 00:05 business time; validity 1 to 730 days | — |
| No sale | `MIGRATION` or `GIFT` needs a reason and earns no revenue; `totalCredits` holds what remains, `openingUsedCredits` only seeds numbering | — |

## Entries

| Type | Effect | Written when |
|---|---|---|
| `GRANT` | remaining + N | Activation; none on a time pass. A negative `GRANT` reverses an activation |
| `RESERVE` | reserved +1, bookable −1 | A session is planned |
| `RELEASE` | reserved −1, bookable +1 | Free cancel, a late cancel while the setting does not consume, rebind, package cancel |
| `CONSUME` | remaining −1, reserved −1 | The session reaches `COMPLETED`, in the same transaction |
| `LATE_CANCEL`, `NO_SHOW` | remaining −1, reserved −1 | By setting; both consume by default |
| `RESTORE` | remaining +1 | Dispute upheld, penalty waived |
| `ADJUST` | remaining ± n | Staff correction with a reason code; a transfer between clients is two linked rows; never below 0 bookable, never on a pending or cancelled package |
| `EXPIRE` | remaining − (remaining − reserved); a reversing row +N on reopen | Expiry job |
| `CANCEL` | remaining − what is left | Package cancel, after every open reservation is released |

## Derived values

| Value | From |
|---|---|
| `remainingCredits` | Signed sum of `GRANT`, `ADJUST`, `RESTORE`, `CONSUME`, `LATE_CANCEL`, `NO_SHOW`, `EXPIRE`, `CANCEL`; `RESERVE` and `RELEASE` excluded |
| `usedCredits` | `CONSUME` + `LATE_CANCEL` + `NO_SHOW` − `RESTORE` |
| `effectiveTotalCredits` | `totalCredits` + net `ADJUST` |
| `reservedCredits`, `bookableCredits` | Open `RESERVE` rows; remaining − reserved |
| `sequenceNo` | Consuming entries ranked by session start, closing time, session id, without restored sessions; denominator `effectiveTotalCredits`; a planned session shows used + its place among the planned |
| Display | "Used 12 · Remaining 8 (2 planned)" and "Session 7/20" |

## Binding and limits

| Rule | Value | Default |
|---|---|---|
| Binding | Candidates are `ACTIVE` packages of the session's kind whose period covers the day outside any freeze, with bookable ≥ 1. Soonest `endDate` wins; a tie goes to the earlier activation. Only a new date past `endDate` rebinds: `RELEASE` plus `RESERVE` in one transaction, refused when none fits | soonest end |
| Overdraft | Staff only, on the valid package with the latest end. The next activated package takes the planned sessions and settles consumed debt as a pair of `ADJUST` rows | off; cap 2 |
| Freeze | Never retroactive; only started freezes count. Creating it raises `frozenDays` and `endDate` at once; an early end or a cancelled schedule gives unused days back. Approval cancels planned sessions in the range with `RELEASE` and rejects pending requests | 7 to 30 days; 1 per package; client requests auto-approved |
| Expiry and reopen | `EXPIRE` burns unreserved credits only; a package with an open reservation stays `ACTIVE` until that session closes; `EXHAUSTED` and `FROZEN` packages do not expire. An extension inside the window writes the reversing `EXPIRE`; a `RESTORE` into an expired package inside it extends and reopens; outside it, write the row and warn staff | 30 days; 14 days grace |
| Notices | One notice per threshold crossing, plus a staff action item that closes on the next purchase | 2 credits; 7 days and 1 day before the end |
| Cancel | Refuse while a session of the package is in progress, awaiting confirmation or disputed, and for an `EXPIRED` package. Used value = `round(net × used ÷ total)` in one step; a time pass counts days without frozen ones. Quote paid − used value − fee; a negative result quotes 0 and names the shortfall | fee 0 % |

## Activation reversal

A voided payment that was the money behind an activation takes it back only when nothing stands on the package. One pure function decides.

| Result | Condition |
|---|---|
| Keep, first blocker in this order | `USED_CREDITS` (a closing entry exists, even a restored one) · `RESERVED_CREDITS` · `FREEZE` · `EXTENDED` · `NOT_ACTIVE` · `CREDITS_ADJUSTED` (`ADJUST`, `RESTORE`, `EXPIRE` or `CANCEL` on the ledger). Raise a staff action item |
| Roll back to `PENDING_ACTIVATION` | Clear activation and dates (`CUSTOM_DATE` keeps its start), write `GRANT −remaining`, re-sync the client's status |

The grant key counts reversals (`grant:<id>`, `grant:<id>:2`): a re-activation that reused the first key would grant nothing.

## Status

| From → To | Trigger |
|---|---|
| start → `PENDING_ACTIVATION` or `ACTIVE` | Sale made; `GRANT` written when the condition and the start date are met |
| `ACTIVE` → `PENDING_ACTIVATION` | Activation reversal |
| `ACTIVE` ↔ `FROZEN` | Freeze starts; ends on its date or early |
| `ACTIVE` ↔ `EXHAUSTED` | Remaining reaches 0; an `ADJUST` or `RESTORE` lifts it |
| `ACTIVE` ↔ `EXPIRED` | `endDate` passed; extension or `RESTORE` inside the window |
| `PENDING_ACTIVATION`, `ACTIVE`, `FROZEN`, `EXHAUSTED` → `CANCELLED` | Sale or package cancelled by staff |

## Anti-patterns

- `remainingCredits` or `usedCredits` as a stored column; UPDATE or DELETE on the ledger.
- A ledger write outside the one service, or without an `idempotencyKey`.
- Consuming a credit at planning time: planning reserves, closing consumes.
- Reading the current price or settings for a sold package instead of its snapshots.
- Undoing an activation by editing the package row, deleting the grant or writing an `ADJUST`, which moves the "Session 7/20" denominator.

See also: [domain/session-lifecycle.md](domain/session-lifecycle.md) · [domain/progress-records.md](domain/progress-records.md) · [database/transactions.md](database/transactions.md) · [standards/idempotency.md](standards/idempotency.md) · [patterns/state-machines.md](patterns/state-machines.md)

# Product family: Session studio

> Template note (delete on generation): instantiated as `domain/product-family.md` per `catalog/README.md`. Status **in-build**: one boutique one-to-one studio; backend and staff panel built and running on a dev server with demo data; both apps unbuilt, owned by another team. Nothing live yet.

## Identity

Back office and two apps for a business selling prepaid one-to-one sessions: the client buys credits and requests a slot from a provider's availability, the provider runs the session, and it counts only after the client confirms. The competitor is a messaging app, a paper signature sheet and a spreadsheet. The loop is session, credit, progress record, payment.

## When to pick this family

| Pick it | Pick something else |
|---|---|
| Prepaid sessions with a named provider: personal training, Pilates, tutoring, music lessons | Dated seats sold to the public: `travel-agency` |
| Provider publishes hours, client requests, provider approves or counters | Departments, stock, many companies: `erp` |
| One business, few branches, provider and client both on a phone | A public site whose product is the lead: `health-tourism`; agents and deals: `crm` |

## First decisions

| # | Question | Why it cannot wait |
|---|---|---|
| 1 | Which confirmation methods, and which can never be turned off? | Keep one that works offline; it shapes the session state machine and the evidence table |
| 2 | Does a late cancel or a no-show burn a credit? | Settings, frozen per sale in a terms snapshot; the client-favourable value applies |
| 3 | Is a package tied to a provider or usable with any? | Decides price, commission and how a provider's departure moves clients |
| 4 | Does a package activate at once, on first payment or on full payment? | A voided payment must be able to take the activation back |
| 5 | Are progress records special-category data? | Consent types, read logging, the hosting gate, what a report may show |
| 6 | Which clients may a provider read? | Primary provider, or a session inside a window (default 90 days); one reach service |
| 7 | Who builds the apps? | A separate team needs the coverage audit and per-operation docs first ([standards/external-clients.md](standards/external-clients.md)) |

## Surfaces

| Surface | Users | Template and profile | Lane | Density |
|---|---|---|---|---|
| Client app | Clients | mobile, `consumer` | — | Three taps to request |
| Provider app | Providers, on the floor | mobile, `enterprise`, live session offline | — | Three taps to close a session |
| Staff panel | Owner, manager, desk, accountant | frontend, `admin` | `altek-ui` | Dense, usable on a phone |
| Management area in the app | Staff on a phone | same routes, shorter session | — | Same keys, same gates |
| API, worker | — | backend, `backend.framework=nestjs`, no tenancy, no realtime | — | — |

## Core model

Full detail: [domain/credit-ledger.md](domain/credit-ledger.md), [domain/session-lifecycle.md](domain/session-lifecycle.md), [domain/progress-records.md](domain/progress-records.md).

| Entity | Rule |
|---|---|
| `Client` | Status active, frozen, lapsed, inactive; low credits, expiring, payment due and birthday are indicators, not statuses |
| `Product`, `ClientPackage` | Membership, session package, single, trial; a sale freezes product and terms snapshots |
| `CreditLedgerEntry` | Append-only; every balance is derived, none stored |
| `Availability`, `SessionRequest` | Weekly template plus exceptions; a pending request holds its slot; a counter frees it and holds another |
| `Session`, `SessionConfirmation`, `Dispute` | Completed only with an evidence row; one dispute per session, never reopened |
| `ProgressRecord` | Mirrors the paper form; draft, then published; corrections keep revisions |
| `Sale`, `Installment`, `Payment` | Never deleted; corrected by a void or refund |
| `ActionItem`, `Consent` | One live item per subject and type; one row per purpose and text version |

## Screens

| Family | Page type | Notes |
|---|---|---|
| Home | Hub | Today's flow, numbers, action items, quick actions from daily work to back office |
| Calendar | List (day, week, month, list) | A phone opens on the list unless the URL names a view: a day grid is 32 half-hours by every provider |
| Requests, Sessions, Disputes | List + drawer | Tabs for unclosed, waiting and returned; a dispute drawer shows the evidence |
| Client | Record | Tabs per concern; header gives credits once |
| Sale, Collections, Installments | Wizard, List | Contract signature, ceilings, approval above ceiling |
| Provider | Record | Availability, clients, performance; a departure wizard moves clients and sessions |
| Reports, Settings, Audit, Privacy requests | Report, Settings, List | Rules are parameters; privacy requests have due dates |

## UX rules of this family

- **The consequence before the press.** A cancel previews free or late and its credit effect; the server recomputes at confirmation.
- **Credits in one sentence:** "Used 12 · Remaining 8 (2 planned)"; "Session 7/20" is derived from ledger order, never stored.
- **A closing reads with the clock:** started, finished, confirmation asked, every answer, confirmed.
- **A request says how it ended** in one sentence from one pure function; "System" is never shown as the responder.
- **Past edits are staff-only,** inside a window (default 7 days), with a reason, silent to the client, written to the session's history.
- **Rules are parameters.** Windows and limits come from settings, never literals; every setting says who may change it.

A session counts only with a confirmation row ([domain/session-lifecycle.md](domain/session-lifecycle.md)), and a balance is never stored ([domain/credit-ledger.md](domain/credit-ledger.md)).

## Integrations and compliance

Everything regulatory here is (unverified) until confirmed against the official text.

| Topic | Consequence |
|---|---|
| Personal data law, special-category progress data | Explicit consent per purpose ([security/consent-gates.md](security/consent-gates.md)); every staff and provider read logged; values never in a notification, log, outbox payload, report or export; hosting decided before go-live |
| Attendance signature | A flat PNG with a stored hash, never strokes, pressure or timing (biometric risk); not a legal e-signature |
| Online sale | Hosted payment; withdrawal right; a session inside the withdrawal period needs the client's start consent; no store in-app purchase for a physical service |
| Commercial messages | Consent per channel, off by default; the national registry is a staff duty until an integration exists |
| SMS, push, payment | A port with a local driver until accounts exist; push text minimal |
| Staff confidentiality | A versioned pledge gate for everyone who reads client data |

## Build order

1. Identity, roles, settings registry, consents.
2. Products, packages, ledger.
3. Availability, requests, sessions, confirmations, disputes.
4. Progress records behind the consent gate.
5. Sales, installments, payments, activation and void rollback.
6. Notifications, action items, home, reports.
7. Coverage audit against the app screens, then the apps.
8. Later: ratings, group sessions, second branch, device imports.

## Anti-patterns

- A balance column; consuming a credit at planning time.
- Closing a session on the client's behalf before it started: a next-week session was closed and its credit used.
- A started session no role can cancel: unclosed sessions sat in a tab with no exit.
- A PIN check whose wrong answer rolls back its own attempt row.
- A client's action flags built from an empty permission set: the manage menu could never open.
- Undoing an activation by editing the package row, or reusing the grant's idempotency key so the second activation grants nothing.

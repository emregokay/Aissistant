# Quote engine (engine B)

> Template note (delete on generation): emitted when the product uses engine B. Examples use health
> tourism; study-abroad advising or a tour operator changes the catalog and the expert, never the mechanism.

No inventory. An expert evaluates, a multi-line quote goes out, logistics follow, and the relationship
continues after the sale. The shape is: lead → consultation → **expert evaluation** → quote → booking →
travel → service → follow-up.

## Model

| Entity | Fields that matter | Why |
|---|---|---|
| `Case` | contact, service interest, stage, coordinator, source | The file everything hangs on |
| `CaseDocument` | kind, file, uploaded by, reviewed by | Images and reports; access is logged on a special-category tenant |
| `Evaluation` | expert, verdict, missing information, decided at | Its own stop, not a sales stage |
| `Quote` | `caseId`, `version`, status, lines, total, currency, `validUntil`, `sentAt`, `acceptedAt` | Immutable once sent; a change is a new version |
| `QuoteLine` | kind (`SERVICE`, `TRAVEL`, `STAY`, `TRANSFER`, `INTERPRETER`), provider, price | Multi-line by nature |
| `Provider` | clinic, school or operator; tier; catalog | Intermediaries compare 2 to 4 providers per case |
| `TripPlan` | flight, stay, transfer, interpreter, dates | Coordination after acceptance |
| `FollowUp` | due date, kind, outcome | The sale is not the end: check-ups, second procedures, remote follow-up |

## Rules

- **Coordinator and expert are different people.** The product shows who may make a clinical or expert decision and
  records what is missing. A coordinator cannot complete an evaluation.
- **A quote has a version history.** On any screen: which version went out, which was accepted, what is inside it,
  when it expires, what happens next. A PDF in a chat thread is not quote management.
- **Tiered quotes.** An intermediary sends one case to 2 to 4 providers and offers the answers as tiers. A one-quote
  model cannot serve them.
- **Silence is a state.** A case with a sent quote and no reply is the biggest loss point; it gets its own attention
  row, its own timer, and a follow-up task the moment the timer ends. Test this in every demo.
- **Reports show revenue at risk**, by country and by service: open quotes × value, aged.
- **The response clock is visible.** Time since the lead arrived is shown on the row while it is unanswered. A target
  (commonly 5 minutes in working hours) is a tenant setting, not a claim in copy.

HARD RULE: a sent `Quote` is immutable; a change creates a new version and the previous one stays readable.

HARD RULE: an `Evaluation` is completed only by a user holding the expert permission, and a quote that depends on one
cannot be sent before it exists.

## Reminders

Default for appointments: 24 hours and 1 hour before, over the customer's consented channel, with confirm and reschedule
from the message. Claimed no-show reductions in the market have no primary source: measure yours.

## Screens

| Screen | Page type | Notes |
|---|---|---|
| Cases | List | Default sort is "waiting on us longest"; a column for the response clock |
| Case | Record | Summary: stage, coordinator, quote state, next step as the primary action |
| Evaluation | Drawer or Editor | Expert only; missing information is a checklist the coordinator sees |
| Quote | Record | Version list on the side; diff between versions in words |
| Quote comparison | Report | Providers side by side for one case |
| Follow-ups | List | Grouped by due date; overdue on top |

## Anti-patterns

- Editing a sent quote; a quote without `validUntil`.
- The evaluation as a sales stage anyone can move a card through.
- Stopping at the sale: no follow-up entity, no second-procedure path.
- Mixing engine A's matching into a product that has no inventory.

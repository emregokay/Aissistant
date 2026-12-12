# Progress records

> Serves the backend package: what a provider records about a client on the business's own paper form, and who may read it.

HARD RULE: the consent gate runs before any repository call on a progress record, request, appointment or photo, for staff, providers and the client alike: [security/consent-gates.md](security/consent-gates.md).
HARD RULE: no value, category or risk class reaches a notification, log line, error message, outbox payload, report, export or analytics event. Copy stays generic ("your result is ready"); reports show counts.
HARD RULE: the paper form is the specification. Field names, units, reference tables and the side-by-side layout come from it, and a prototype that disagrees loses.

Body data is special-category personal data (unverified). Keep values queryable for charts and comparison: protect them by volume and backup encryption, not field encryption; each photo is encrypted per file.

## Field catalog (first proven: body composition; another trade swaps this table)

| Group | Fields | Unit |
|---|---|---|
| Core | `weightKg`, `bodyFatPercent`, `muscleMassKg` (optional, not on the form), `heightCm` | kg, %, kg, cm |
| Skinfolds | biceps, triceps, subscapular, iliac crest | mm |
| Circumferences | neck, chest, arm left and right, waist, hip, thigh (one value), calf left and right | cm, 1 decimal |
| Computed | `bmi`, `waistHipRatio`, `whrRisk`, `bodyFatCategory` | server |
| Notes | `noteToClient`; `privateNote` never reaches the client | — |

## Computed values

| Value | Rule | Default |
|---|---|---|
| BMI | Weight (kg) / height (m)² | — |
| Waist-hip ratio | Waist / hip; `RISKY` strictly above the threshold for the client's sex | women 0.80, men 0.95 |
| Body fat suggestion | From the four skinfolds by Durnin-Womersley and Siri, with `bodyFatFormulaVersion` stored, manual method only; never under 17 years or without sex and birth date; warn above 72 years or for a sum under 15 or over 150 mm; a machine value wins | — |
| Category | Suggest from bands running contiguously from their lower bounds; the provider may override | the form's table |
| All of them | Pure functions fed from settings, never literals; the server recomputes whatever the client sends; a setting change applies to new and corrected records only; the business's expert confirms formulas and bands | — |

## Request and appointment

| Rule | Value | Default |
|---|---|---|
| `ProgressRequest` | `PENDING` → `SCHEDULED` → `COMPLETED` (record published); `PENDING` → `REJECTED` with a reason; `PENDING`, `SCHEDULED` → `CANCELLED` | — |
| `ProgressAppointment` | `PLANNED` → `COMPLETED`, `CANCELLED` or `NO_SHOW`; `NO_SHOW` → `PLANNED` the same day, with a reason | — |
| Open request | One per client, by partial unique index; a second answers 409 `PROGRESS_REQUEST_OPEN` | — |
| Who may request | Active account, live consent, client active or lapsed; an overdue payment does not block | — |
| Appointment | Goes through the calendar authority of [domain/session-lifecycle.md](domain/session-lifecycle.md); a conflict is always refused, outside availability warns; room required | 30 min; 15 to 90 in steps of 15 |
| Credit | Moves only when the setting is on, and never for a no-show: [domain/credit-ledger.md](domain/credit-ledger.md) | off |
| No-show | From start + 15 minutes; two in a row with no published record between raise an action item | — |
| Unresolved, unanswered | An appointment past its end alerts provider and desk, and the system never closes it; an unanswered request reminds the provider and raises a desk action item | 3 h; 12 h |

## Writing

| Step | Rule | Default |
|---|---|---|
| `ProgressRecord` | `DRAFT` → `PUBLISHED`; `archivedAt` is terminal; never back to `DRAFT` | — |
| Who and date | The client's providers, or staff with the all-clients key. A provider backdates up to the limit; older needs the key and a reason; a future date is refused; a second published record on one day needs acknowledgement | 7 days |
| Draft | Saves partially; visible to its author and the all-clients key only | — |
| Publish | Require date, provider, method, weight, waist, hip; device name and body fat for a machine method; body fat or all four skinfolds for manual; else 422 `PROGRESS_FIELDS_MISSING`. Complete an open request in the same transaction | — |
| Correct | Author inside the window: recompute, `version` up, old values into `ProgressRevision`; the audit row names changed fields only. Later: the key and a reason, else 422 `EDIT_WINDOW_CLOSED` | 48 h |
| Archive | The key and a reason; removes the record from every calculation, chart and table; no undo | — |
| Ranges | A hard range rejects the value even in a draft (400). Usual ranges and cross rules warn, are acknowledged at publish and audited by code: left-right difference over 3.0 cm, a large change against the previous record within 120 days, a ratio outside 0.50 to 1.50 whose parts are in range | settings |

## Comparison

| Item | Rule |
|---|---|
| Table | Last four published records side by side, as on the form; older ones page back. Per field, the change against the previous published, unarchived value; flag a different method or device |
| Direction | Down is good: weight, body fat, waist, hip, skinfolds, ratio. Up is good: muscle mass. Neutral: BMI, other circumferences |

## Reads and photos

| Reader or item | Condition | Evidence row |
|---|---|---|
| Client | Own records | none |
| Provider | Own client by reach ([domain/session-lifecycle.md](domain/session-lifecycle.md)) | yes; repeat reads merge within 30 minutes |
| Staff | A dedicated key, by default the owner only, with a reason on every look; the desk plans requests and never sees results | one per look |
| Photo | One per pose (`FRONT`, `SIDE`, `BACK`) per record, under `PROGRESS_PHOTOS` on top of `PROGRESS_DATA`; JPEG or PNG, at most 8 MB, re-encoded without EXIF or location | written before a signed link is minted, valid 5 minutes, bound to the session user |

Write the evidence row before data leaves the service; when it cannot be written, answer 503 and return nothing.

## Reminders and withdrawal

| Item | Rule | Default |
|---|---|---|
| Due | From the last published record, or first activation when none; active clients with live consent only. The action item hides while a request is open or an appointment planned, and returns when rejected, cancelled or missed; the counter never resets | every 28 days; repeat every 7, at most 2 |
| Once only | A notice ledger unique on kind, subject and key: a job that reruns never sends twice | — |
| Withdrawal | Cancel open requests and planned appointments with neutral copy, delete drafts, close published values and photos to everyone at once, stop reminders; a photo-only withdrawal touches photos alone; a new consent opens new records only. Then purge records, revisions and photos unless a legal hold applies | purge after 7 days |

## Anti-patterns

- A consent check in a controller or mapper, or after a repository call.
- A value, category or risk class in any sink the second HARD RULE names.
- A client-computed value trusted, a threshold literal in code, or old records recomputed after a setting change.
- A screen that drifted from the form: two thigh values where it has one, one ratio threshold where it has two.
- A correction with no revision row; a photo link minted before the evidence row.

See also: [security/consent-gates.md](security/consent-gates.md) · [domain/session-lifecycle.md](domain/session-lifecycle.md) · [domain/credit-ledger.md](domain/credit-ledger.md) · [patterns/state-machines.md](patterns/state-machines.md)

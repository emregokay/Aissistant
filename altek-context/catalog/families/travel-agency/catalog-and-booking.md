# Catalog and booking

> Template note (delete on generation): emitted for every travel agency product. The refund row ran against a stand-in provider only: no real provider has refused or timed out on it.

## Four kinds of product

Half of a typical wish list is not a sellable product, but a part of one. The kind decides behaviour.

| Kind | Is | Guide | Capacity | Sold alone |
|---|---|---|---|---|
| `TOUR` | Guided, vehicled, timed program | Required | Vehicle and guide limit | Yes |
| `ACTIVITY` | One experience, often a third-party operator | Optional | Operator's quota | Yes |
| `PACKAGE` | Several days, several tours and activities | Required | The intersection of all parts | Yes |
| `COMPONENT` | Meal, ticket, workshop, shopping stop, shipping | — | Usually unlimited | **No**, added to a tour |

Consequences: two activities on one day are allowed and clash-checked; a package lets the customer pick day by day; a
shopping stop is a component that lowers the price when selected.

Schema: `Family → Product → Variant → axis choices`. A few families with variants replace a dozen separate pages, and
both content work and code halve.

## Many axes, not a tree

A tour can be heritage, half-day, ship-compatible and shopping-free at once. It fits no single folder.

| Axis | Values (example) | Why it exists |
|---|---|---|
| Theme | heritage and craft, faith, taste, village life, outdoor, sea | The customer-facing main cut |
| Duration | half day (≤ 4 h), full day, several days | Does it fit the window |
| Departure type | port, hotel, multi-day | Who can buy it |
| Shopping mode | none, with stops | The technical form of the brand decision |
| Intensity | easy, moderate, active | Age and health warnings on diving, hiking |
| Group | private, small group, shared | Sets the price band |

Filters intersect. An axis lives as data, so a new value is not a deploy.

## Tour page

Hour-by-hour program · included and excluded · meeting point · component selection (meal, workshop, stops) · shopping
mode · a total that updates instantly · date, time and party size · capacity state · a voucher promise.

## Availability

| Input | Rule |
|---|---|
| Date and time | From `Departure` rows; closed days and blackout periods as data |
| Party size | Checked against remaining capacity at selection and again, on the server, at payment |
| Resource limit | A tour's capacity is the lesser of seats and assigned vehicle |
| Window | Products outside the departure window are not offered |
| Double booking | Same-day activities: time overlap blocks the cart with the reason |

HARD RULE: capacity is decremented only inside the booking transaction on the server, with a row lock or a
conditional update; the screen's availability is a hint, never the decision.

## Booking state machine

`PENDING_PAYMENT → CONFIRMED → COMPLETED`, `PENDING_CONFIRMATION → CONFIRMED`, with `CANCELLED`, `EXPIRED`, `NO_SHOW` as exits.
<!-- IF:modules.payments -->
A refund is no state of the booking: it is a row of its own (§Refund row), and a failed one never un-cancels.
<!-- /IF -->

| Payment mode | Flow |
|---|---|
| Full payment | Charge at booking; 3D Secure |
| Deposit | Charge a part; the balance by date or on arrival |
| Card-guaranteed pay on arrival | Pre-authorize, capture after the tour; a no-show path with its rule stated before payment. Confirm the provider really holds without capturing |

- Cancellation terms are shown before payment, per product, and snapshotted on the booking.
- A voucher is a PDF plus a page with a code; it renders on a phone with no app.
- Confirmation, reminder and cancel mails go through the outbox.

HARD RULE: every write to a booking or its money reads the booking under its row lock ([database/transactions.md](database/transactions.md) §Row locks): a duplicate callback, a second press and the hold sweep meet the first writer in line and read what it left.

<!-- IF:modules.payments -->
## Refund row

A refund is a row with its own state, written against one payment. The call to the provider follows [integrations/payments.md](integrations/payments.md) §Refund order; this is the row that carries it.

| State | Means | Moved by |
|---|---|---|
| `PENDING` | Written, not sent: a cancellation writes it in the booking's transaction and sends after the commit | The claim, or a person |
| `PROCESSING` | One sender holds it. The claim is the only way to the provider | The provider's answer, or a person |
| `SUCCEEDED` | The money went back; the booking's refunded total moves in the same transaction | Terminal |
| `FAILED` | The provider refused. Retried from the panel, under the refund key and its step-up | The claim, or a person |
| `VOID` | A person closed it: no money moved | Terminal |

- **The claim.** `updateMany` on `status in (PENDING, FAILED)` to `PROCESSING`, count 1 or stop: two presses of a retry send once. The write that records success is conditional on `PROCESSING` too, so a row a person closed during the call moves no money and logs `REFUND_CLOSED_WHILE_SENDING`.
- **`FAILED` holds its place.** What a payment can still return is its amount minus every row that is not `VOID`. A hand refund beside a failed row is refused, or the retry would pay twice.
- **Unanswered stays `PROCESSING`.** A timeout writes a note and no state: the money may have moved, so no button sends it again. Only a refusal is `FAILED`.
- **A person closes what no button can.** Outcome `SENT` (moves the refunded total) or `NOT_SENT` (`VOID`, gives the place back), under the same key and step-up as a refund, with a reason on the booking's notes. A row in `PROCESSING` answers 409 for 120 s after its last write, well past the provider's timeout: it is not a person's to close while a sender may hold it.
- **Money taken by hand goes back by hand.** A row on an `ON_SITE` payment never reaches the provider. A hand refund of it is `SUCCEEDED` when the person says so; a cancellation leaves it `PENDING` for a person to close, and the cancel mail says the team will be in touch.
- **Money above what was asked.** A success on a confirmed booking adds to what is paid, and whatever is above what the booking asked for today gets a row by itself, `createdBy: system`: an old payment page left open was paid too.
- A refund on a live booking is money given back, never owed again: what is due counts what was paid.

Fences: three callbacks count once; a retry pressed twice sends once; a timed-out row survives a retry and answers 409 too soon; `NOT_SENT` gives the place back and refuses a second close; a cash booking's cancel calls no provider.
<!-- /IF -->

## Group and custom requests

A group leader or a private request goes through a form, not checkout: party, date range, wishes → the agency prices it in
the panel → a sent offer → a deposit opens the booking. Offers use engine B's rule: immutable once sent, versioned.

## Pricing

- Member discount and coupons are rules on the price layer.
- Shopping-stop discount has a floor; it never goes under cost without an explicit setting.
- Net cost and margin fields live on the product and are permission-gated: staff selling a tour may not see them.
- Currency: charge per provider rules; show the customer's chosen currency with the rate date.

## Attribution

Every booking keeps source, campaign and partner from first touch. An affiliate link attributes clicks and sales, commission
is computed in a table, and a payout report closes the period.

## Anti-patterns

- Availability computed only in the browser.
- A package whose capacity ignores its least available part.
- Cancellation terms read from the current product instead of the booking's snapshot.
- Translating a price with no recorded rate.
- A `REFUNDED` booking state; a failed refund that re-opens a booking; a retry button on a refund nobody answered.

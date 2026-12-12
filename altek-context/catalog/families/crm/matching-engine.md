# Matching engine (engine A)

> Template note (delete on generation): emitted when the product uses engine A. Examples use real
> estate; a car dealer or off-plan seller changes the attribute set, never the mechanism.

Inventory exists, a customer has criteria, and the system says which meets which. One function works
both ways: a new listing searches requirements, a new requirement searches listings.

## Model

| Entity | Fields that matter | Why |
|---|---|---|
| `Listing` | `dealType`, `status` (`OPEN`, `RESERVED`, `CLOSED`, `EXPIRED`), price and currency, attributes, location ids, owner contact, listing agent, office, `authorityStartsAt`, `authorityEndsAt`, `exclusive` | Location is ids, never free text: matching depends on it |
| `ListingMedia` | file reference | Reuses the file module |
| `ListingExpense` | amount, kind, ledger link | Per-listing profitability comes from here |
| `Requirement` | `dealType`, budget min and max, ranges, locations (many), per-criterion `hardFilter` | "Up to 30M" is hard; "above the third floor" is a preference |
| `Match` | `listingId`, `requirementId`, `score`, `scoredAt`, `notifiedAt`, `dismissedAt` | A row because an alert goes once: no row means tell, a row means stay quiet |
| `Deal` | listing, buyer, seller, price, stage, expected close | Stages: `LEAD → VIEWING → OFFER → CONTRACT → CLOSED` or `LOST` |
| `DealCommission` | buyer and seller side rate, split lines (agent, office, royalty), cap state | Franchise economics live here |
| `ContractDate` | title deed, handover, rent start and end, deposit return, authority end | Every row spawns a reminder |

## The match

1. **Hard filter, eliminates.** Deal type equal; price in `[budgetMin, budgetMax × (1 + tolerance)]`; location in set;
   `status = OPEN`; every `hardFilter` criterion met.
2. **Score, ranks 0 to 100.** Room fit, size proximity, floor and age preferences, location precision (neighbourhood
   beats district), listing freshness.
3. **Budget tolerance is asymmetric.** The top bends 10 % for negotiation; the bottom does not bend at all: a listing far
   under budget belittles the customer.

| Trigger | Action |
|---|---|
| New or updated listing | Search requirements; alert the matched agents |
| New requirement | Search open listings; list for the agent |
| **Price drop** | Retry those eliminated by budget. The most valuable trigger, and most CRMs miss it |
| Status leaves `OPEN` | Stop matching; open matches close with a reason |

## Announcing a listing to buyers

Flow: a listing goes `OPEN` → matching runs → `Match` rows appear → consented buyers receive a listing card.

- Only those matched, never a whole list. Blasting lowers conversion and raises registry complaints.
- A hold window before sending, default 15 minutes: the agent can fix a wrong price or photo. Save-and-send-now
  cannot be undone, and one wrong price kills a listing.
- A daily digest option: five listings in one day are one mail. A tenant setting, on by default for busy offices.
- `Match.notifiedAt` is the idempotency key: the same listing never reaches the same person twice, through a redeploy,
  a queue retry or a manual trigger.
- A matched buyer with no consent gets nothing, and the agent **sees** "no consent" on the row: never a silent skip.
- Every message carries the agent's signature, the tenant's brand and a mandatory unsubscribe link that writes the
  consent row directly.

HARD RULE: a listing announcement waits out its hold window and sends once per `Match`; `notifiedAt` is set in
the same transaction as the outbox row.

## Alerts

| Alert | Rule | Goes to |
|---|---|---|
| A fitting listing appeared | new `Match`, `notifiedAt IS NULL` | agent, optionally the customer |
| Authority document ending | `authorityEndsAt` − 15 days | agent |
| Contract date near | `ContractDate` − N days | agent, office |
| Stale listing | `OPEN`, no viewing, N days | agent, as a price-revision suggestion |

## Screens

- **Matches** is a triage List: one row per match, score visible with its reasons in words, actions "Send", "Dismiss".
  A dismissal is stored so the row never returns unless the price changes.
- **Listing Record:** the facts, then matches, then expenses, then profitability (expenses against commission).
- **Requirement Record:** each criterion marked hard or preferred, editable in place.
- A score without its reasons is a defect: "12 km from the wanted district" beats "78".

## Anti-patterns

- Free-text location; one budget field; every criterion hard.
- Matching with no `Match` table, so the same alert fires on every run.
- Re-matching only on new listings and missing the price drop.
- A number as the only explanation of a match.

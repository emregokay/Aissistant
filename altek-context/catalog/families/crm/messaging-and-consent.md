# Messaging and consent

> Template note (delete on generation): emitted for every CRM. The legal statements are (unverified)
> summaries of secondary sources: confirm them against the official text before coding a gate on them.

Messages are the product's reach and its largest legal and cost risk. Consent ships in the first phase.

## Consent

| Field | Rule |
|---|---|
| `contactId`, `channel` | One row per channel (`EMAIL`, `SMS`, `WHATSAPP`, `CALL`) |
| `status` | `GRANTED`, `DENIED`, `UNKNOWN`. Unknown behaves as denied |
| `source`, `grantedAt` | Where the consent came from, kept for proof |
| `registryRef` | The national registry's reference, where one exists |

- An imported old customer list is not consent. It imports as `UNKNOWN`.
- Withdrawal through a message link writes this table directly; no human step.
- A consent gate never skips silently: the sender sees how many recipients were held back and why.

HARD RULE: no marketing message leaves without a `GRANTED` row for that contact and channel, checked at send time inside
the worker, not only when the audience was built.

## Sending

- WhatsApp goes through the official Cloud API: marketing means a pre-approved template plus the recipient's opt-in. Cold
  bulk sending burns the number; that is a platform rule, not a preference.
- Every send is an outbox row; provider failures retry with backoff; a permanent refusal marks the row and surfaces it.
- Message cost is visible to the tenant: per campaign and per month.

## The bulk send screen

A Wizard with a review step, never a single button:

1. Audience, as a saved filter over contacts.
2. Consent check: "412 selected · 37 without consent, held back · 375 will receive".
3. Template: approved templates only, with a preview filled from a real contact.
4. **Cost:** the estimate per channel and the total, in the tenant's currency, from the current rate table.
5. Send now or schedule. The result page shows counts and failures.

HARD RULE: a bulk send shows its estimated cost and its held-back count on the review step; a bulk action without them does
not ship.

## Templates

Multi-language from day one. Adding it later means rewriting the template system. A template holds per-locale bodies,
typed variables and a preview; a missing locale falls back visibly in the editor, never silently at send time.

## Lead intake

| Source | Mechanism |
|---|---|
| Site forms | Same API as any lead, with honeypot, elapsed-time check and bot verification |
| Ad lead forms | Webhook; signature verified; idempotent on the provider's lead id |
| Messaging | Inbound message creates or matches a contact by phone |
| Voice note | Transcription → intent → **draft** for the agent to confirm |

Every contact keeps `source` and campaign attribution from the first touch. Duplicate detection runs on normalized phone,
then e-mail; a likely duplicate is offered as a merge, never merged silently.

## Anti-patterns

- `canSend` decided once when the audience is built.
- A "send to all" button with no count and no cost.
- A template without a preview; a variable that renders empty.
- A retry that re-sends a delivered message: the idempotency key is the campaign and contact pair.

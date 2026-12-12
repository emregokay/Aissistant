# Payments

Money enters through a hosted checkout, and the rules below prevent the two defects that kept shipping: charging what the browser sent, and refunding twice.

## Charging

HARD RULE: never build a charge from a client price. Re-read price and tax from the catalog by identifiers, recompute, then convert.

- Success and cancel URLs come from env only. Currency comes from config, never the request.
- Convert to minor units only at the SDK call; everywhere else money is a decimal string ([standards/api-standards.md](standards/api-standards.md) §Wire formats).
- Return only the session id to the browser. Metadata carries ids only.
- Pin the SDK `apiVersion`: the account default silently changes response shapes.

## Order creation

An order exists only after payment is confirmed: create it from the webhook handler out of a server-side pending-checkout record (cart, address) that has a TTL. A browser redirect is never the confirmation.

## Idempotency

Every money-moving call passes a stable idempotency key derived from a document field (`refund-<order id>`), AND the handler first checks the refunded amount or the request flag. A retried approval click otherwise refunds twice. One helper issues refunds.

## Webhooks

- Transport per [integrations/webhooks-inbound.md](integrations/webhooks-inbound.md).
- A branch begins by checking whether its effect already happened, under the row's lock ([database/transactions.md](database/transactions.md) §Row locks), and answers 200.
- A unique index is the backstop, never the idempotency story, and a duplicate must not answer 500.

## Refund order

Provider refund first: money moves before the flag claims it. Then append to the order's refund list, restock, write status and timestamp, stamp the request's processed time.

- One sender: a conditional write claims the refund before the call, so two presses send once. The state check of §Idempotency alone leaves the gap between the check and the call open.
- No answer is not a no. A timeout or an abort may have moved the money: it is never recorded as a refusal and no button sends it again. A person who has looked at the provider's panel closes it, with a reason on the record.

## Pre-authorization

Hold-then-capture ("pay on arrival", no-show protection) is promised only after the provider confirms in writing that it holds without capturing. Some providers document it and still capture at authorization.

## Compliance

No card data touches this system. Keep it that way: no card field in any form, log or DTO, and no embedded payment form the provider does not host.

## Anti-patterns

- `amount: body.total`.
- Creating the order on the success redirect.
- `apiVersion` left to the account default.
- A refund with no prior state check; a timeout recorded as a failure with a retry button.
- Currency from a query parameter.

See also: [integrations/README.md](integrations/README.md) · [standards/idempotency.md](standards/idempotency.md) · [patterns/state-machines.md](patterns/state-machines.md)

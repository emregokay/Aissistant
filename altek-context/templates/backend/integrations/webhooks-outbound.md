# Outbound webhooks

We call someone else. The receiving side is a contract nobody else documents, so this doc is written for both sides. Resend and retry must not duplicate.

HARD RULE: an outbound webhook is delivered from an outbox topic, never from a request. A request that calls a third party directly loses retry, backoff and coalescing.

## Request

POST JSON with a 10 s timeout.

| Header | Value |
|---|---|
| `x-<app>-event` | Event name |
| `x-<app>-delivery` | Outbox message id, stable across retries |
| `x-<app>-timestamp` | Unix seconds |
| `x-<app>-signature` | `sha256=` + base64url(HMAC-SHA256(secret, `<timestamp>.<raw body>`)); sent unsigned only when the secret is empty |

## Receiver contract (hand this to the other side)

1. Recompute the signature over timestamp + raw body. Compare in constant time. The digest is base64url.
2. Reject old timestamps.
3. Dedupe on the delivery id: delivery is at-least-once.
4. Answer 2xx, optionally `{ id }`, which is stored as the external id.

## Outcomes

| Response | Handling |
|---|---|
| 2xx | Synced |
| 4xx except 429 | Permanent: `DEAD`, status `FAILED`, visible on the record |
| 429, 5xx, timeout, network | Backoff, `DEAD` after 10 attempts |
| Target row gone | `DEAD` |

At delivery, re-read the settings: disabled answers `NOT_CONFIGURED` with no retry.

## Payload

Additive changes only. Attachments are counted, never sent: the payload links back. Personal data goes only where the contract says, and the receiver is named in the data inventory.

## On screen

Sync status per record: `NOT_CONFIGURED`, `PENDING`, `SYNCED`, `FAILED`, with a resend. A resend uses the same delivery id. A test command sends a clearly marked test event through the same code.

## Provider-native variant

When the receiver turns no foreign webhook into a record, deliver through its REST API from the same outbox topic:

- Map to the provider's own shape: find the existing contact by phone digits, then e-mail.
- Custom fields are created on first use by name, ids cached per process and reloaded once on a 400 that names fields.
- A record that already has an external id is never sent again, so resend and retry cannot duplicate.
- A failing secondary call (a note) never fails the delivery.
- Error text holds the provider's problem detail without submitted values; 4xx except 429 is permanent.
- Budget the requests against the provider's limit. The token is a secret; a panel shows only whether it is set.

## Anti-patterns

- A webhook call inside a service method.
- A delivery id minted per attempt.
- Retrying a 400 forever.
- A secret shared with another integration.

See also: [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) · [integrations/README.md](integrations/README.md) ·
[security/secrets-management.md](security/secrets-management.md)

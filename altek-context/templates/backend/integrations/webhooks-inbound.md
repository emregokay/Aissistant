# Inbound webhooks

> Template note (delete on generation): generate this doc when `integrations.webhooks_inbound` is active.

One transport pipeline for every provider that calls us back. Provider docs in this
folder document their event types and secret key names; the mechanics below are shared.
Webhook routes carry no session — the signature IS the authentication, so they bypass
`AuthGuard` and CSRF (no auth cookie present) but keep a dedicated rate-limit tier.

## Raw-body mounting

HARD RULE: a webhook signature is verified over `request.rawBody`, the exact bytes the provider sent, kept by `NestFactory.create(…, { rawBody: true })`:
`JSON.parse` → re-stringify changes them.

```ts
@Post("webhooks/{{PROVIDER}}")
@Public()
@RateLimit("webhook")
@HttpCode(200)
@Returns(ackSchema)
async {{PROVIDER}}(@WebhookRequest() hook: { rawBody: Buffer; signature: string | undefined }) { /* verify, dedupe, ack */ }
// @WebhookRequest() is the one decorator that hands over the raw body and the signature header.
```

## Signature verification

HMAC over the raw buffer, compared timing-safe. When the provider signs a
timestamped payload (`${timestamp}.${rawBody}`), verify the timestamp too:
reject when `|now − timestamp| > 300s` (±5 min tolerance) → 401 `WEBHOOK_TIMESTAMP_SKEW`.

```ts
import { createHmac, timingSafeEqual } from "node:crypto";

export function verifyHmac(rawBody: Buffer, signatureHeader: string, secret: string): boolean {
  const expected = createHmac("sha256", secret).update(rawBody).digest("hex");
  const given = Buffer.from(signatureHeader, "utf8");
  const want = Buffer.from(expected, "utf8");
  return given.length === want.length && timingSafeEqual(given, want);
}
```

Failure → 401 via `Errors.unauthorized("WEBHOOK_SIGNATURE_INVALID")`. Never log the
secret or the signature value.

## Replay defense

Dedup on the provider's event id (fallback: `sha256(rawBody)` when no id exists):

```ts
const claimed = await redis.set(`webhook:{{PROVIDER}}:${eventId}`, "1", "EX", 86_400, "NX");
if (claimed === null) return success({ duplicate: true });   // ack, do not reprocess
```

- TTL 24h — providers retry within hours, not weeks.
- Redis down → fail open: proceed, and rely on the DB unique index
  `WebhookEvent(provider, eventId)` + idempotent handlers as the second line.

## Async-ack pipeline

HARD RULE: no business logic before the 200. Providers time out in seconds and retry
aggressively; slow handlers cause duplicate storms.

1. Verify signature + timestamp (above) → 401 on failure.
2. Persist a `WebhookEvent` row: `provider`, `eventId`, `type`, `payload` (JSON),
   `status = PENDING`, `attempts = 0`, `receivedAt`.
3. Respond `200` immediately (`success({ received: true })`).
4. Process out-of-band: the `webhooks.process-pending` registry job drains `PENDING`
   rows (../jobs/scheduler.md)<!-- IF:modules.queues -->, or enqueue
   `{ webhookEventId }` to a queue for sub-minute latency
   (../queues/architecture.md)<!-- /IF -->.

Handlers are per-`(provider, type)` functions resolved from a registry map; unknown
types mark the row `IGNORED` (still acked — never 4xx a provider for a new event type).

## Retry / dead-letter

Status column drives retries, same model as ../queues/workers.md:

- `PENDING → PROCESSED` on success; on error `attempts += 1`, `status = FAILED`,
  `errorText` recorded; the retry sweep moves `FAILED` back to `PENDING` after a
  cooldown.
- `attempts >= 8` → `status = DEAD` + alert (Sentry event + log tag
  `WEBHOOK_EVENT_DEAD`). Dead rows are inspected and manually requeued from the admin
  panel.

## Secrets & rotation

- One env key per provider: `<PROVIDER>_WEBHOOK_SECRET` (e.g. `STRIPE_WEBHOOK_SECRET`),
  parsed in `#config/env`. Never share a secret across providers.
- Rotation: accept two active secrets (`_WEBHOOK_SECRET`, `_WEBHOOK_SECRET_NEXT`) —
  verify against either, flip the provider to the new value, then remove the old key.

## Handler idempotency

HARD RULE: webhook handlers are idempotent — upserts and status-guarded updates only.
Dedup fails open (Redis outage) and providers redeliver; processing the same event
twice must be a no-op. See ../queues/workers.md for the pattern.

## Testing recipe

- Record real payloads (secrets scrubbed) into
  `test/fixtures/webhooks/<provider>/<type>.json` — providers' hand-written sample
  payloads drift from reality.
- Sign fixtures with the test secret at test time; POST the raw buffer via `app.inject()`.
- Assert: valid → 200 + one `WebhookEvent` row; same fixture replayed → 200 + still one
  row; tampered body → 401 + no row; skewed timestamp → 401.
- Handler tests run against the persisted row, not the HTTP layer — call the handler
  twice and assert identical end state.

## Anti-patterns

- A signature checked over the parsed and re-serialised body instead of `request.rawBody`.
- String `===` comparison of signatures (timing leak) — `timingSafeEqual` only.
- Business logic in the request handler before the 200.
- Returning 4xx/5xx for unknown event types — providers disable failing endpoints.

See also: [integrations/README.md](integrations/README.md),
<!-- IF:modules.jobs -->
[jobs/scheduler.md](jobs/scheduler.md),
<!-- /IF -->
<!-- IF:modules.queues -->
[queues/workers.md](queues/workers.md),
<!-- /IF -->
[standards/idempotency.md](standards/idempotency.md),
[security/http-security.md](security/http-security.md).

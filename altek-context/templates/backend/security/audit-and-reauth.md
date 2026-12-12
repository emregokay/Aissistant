# Audit & step-up reauth

> Template note (delete on generation): emitted only when `auth.admin_surface` is true —
> see this template's `MANIFEST.md`.

Four layers: `@Audit` (what changed), the `onResponse` access-log hook (who called which endpoint),
`recordSensitiveRead` (who read whose data) and `@RequireReauth()` (step-up password check).

## `@Audit`: admin mutation audit

Attach route-level to every admin **write** action. Writes the `SUCCESS` row only if the
handler responds 2xx; fire-and-forget (audit failure never blocks the response).

```ts
@Audit({
  action: "ORDER_CANCEL",                  // required — UPPER_SNAKE verb
  entity: "Order",                         // required
  entityIdFrom: "params.id",
  // metadataFrom?: (input, ctx) => Record<string, unknown>  — overrides the default metadata
  // bodyFields?: string[] (allow-list, default none) · includeBeforeAfter?: boolean (default true)
})
```

Recorded (`AuditLog` model): `actorType`, `userId`, `action`, `entity`, `entityId`, `result`,
`metadata` (JSON), `ip`, `userAgent`, `createdAt`. Indexes: `userId`, `entity`, `createdAt`,
`[action, createdAt]`.

| Column | Rule |
|---|---|
| `actorType` | `user` \| `system` \| `integration` (an inbound webhook or a service credential); a job, the outbox relay or a scheduler writes `system` with `userId` null — never the user who triggered it |
<!-- IF:auth.impersonation -->
| `impersonatedBy` | the real admin behind an impersonated session, from `ctx.actor.impersonatedBy`; the row's `actorType` is `support` |
<!-- /IF -->
| `entityId` | a plain id with NO foreign key — the row recording a deletion must survive it, and `RETENTION_AUDIT_LOG_DAYS` outlives the purge of the rows it names |
| `result` | `SUCCESS` \| `DENIED` \| `FAILED` (§Tamper-evident chain) |

`metadata` holds:

- Default: `method`, `path`, `params`, `query` (overridable via `metadataFrom`).
- `body` — only the fields on the route's `bodyFields` allow-list, then redacted (`password`,
  `token*`, `secret`, `otp` → `***`) on a copy; never mutate `@Validated` input. Key-name
  redaction misses content: a free-text field that IS the record's content (a request's
  `reason`, a note body) echoed into `metadata` becomes readable to every audit reader.
- `diff` — if the service sets `ctx.auditBeforeAfter = { before, after }`, only changed
  fields are stored (shallow diff); a classified or personal field appears by name only.

HARD RULE: never copy a classified or personal value into `metadata` — store field NAMES, ids
and small enums (status from/to, role). The value stays behind its permission and erasable; a
copy in an append-only, erasure-exempt table is neither.

Skip: `@Audit({ skipSuccess: true })` suppresses the SUCCESS row only (access log still written).
High-volume routes (autosave, typing, read receipts) and no-op mutations may skip; a refusal
on them is still written — `DENIED`/`FAILED` via `audit.recordDetached` from the
filter, because a guard refuses before `AuditInterceptor` runs.

Lost appends are a signal, not a log line: each failed detached append logs `AUDIT_APPEND_FAILED`
and increments `audit_append_failed_total{entity}`; `increase(audit_append_failed_total[15m]) > 0`
pages ([operations/security-operations.md](operations/security-operations.md)). Route tests
assert the rows the audit layer was ASKED to write per route (spy on the audit writer), not only
the rows that landed — a refused append leaves nothing to count.

## Access log: admin access trail

Logs **every** admin request (reads and guard refusals included) to an `ApiAccessLog` table: answers "who
viewed which endpoint". An `onResponse` hook writes it, because an interceptor never sees a refused request.

- Measures after the reply left: `statusCode` + `durationMs`; written fire-and-forget, never awaited.
- Recorded: `userId`, `method`, `path` (length-capped, secrets in path segments redacted),
  `routeKey` (e.g. `GET {{API_BASE}}{{API_VERSION_PREFIX}}{{ADMIN_PREFIX}}/orders/:id`),
  `statusCode`, `durationMs`, `ip`, `userAgent`, checked permission keys
  (`ctx.requiredPermission`, filled by `PermissionGuard`), sanitized query.

<!-- IF:auth.step_up_levels -->
## Step-up

This product gates by risk level: [security/step-up.md](security/step-up.md) replaces the password re-entry and the stateless token. `@Audit` and the access log below still apply.

<!-- /IF -->
<!-- IF:not auth.step_up_levels -->
## Step-up reauth (`@RequireReauth()`)

<!-- IF:auth.step_up_levels -->
This product has a second factor: levels from the permission key's risk, bound to the request,
replace everything in this section ([security/step-up.md](security/step-up.md)). Keep the
`DANGEROUS_PERMS` linkage below; delete the password flow and the token design at generation.
<!-- /IF -->
Dangerous admin actions (ban, delete, broadcast, restart, impersonate) require a recent
password re-confirmation:

1. Frontend opens a confirm dialog → user re-enters their password.
2. `POST {{API_BASE}}{{API_VERSION_PREFIX}}{{ADMIN_PREFIX}}/me/reauth` — verify via
   `#core/hash` (argon2id); on success `issueReauthToken(userId, scope?)` →
   `{ token, expiresAt }`.
3. Frontend adds the **`x-reauth-token: <token>`** header to the dangerous request.
4. `ReauthGuard`, through `@RequireReauth(requiredScope?)`, validates the token.

### Token design — HMAC, stateless, cluster-safe

```text
token   = base64url(payloadJson) + "." + base64url(hmacSha256(payloadEncoded, secret))
payload = { v: "r1", uid: string, scope: string | null, exp: number(ms), jti: string }
```

- **Secret:** `ADMIN_REAUTH_SECRET`, required by the role that serves it, min 32 chars
  (`openssl rand -hex 32`). Signatures compare with `crypto.timingSafeEqual`.
  The code: [examples/core-modules/tokens-and-reauth.md](examples/core-modules/tokens-and-reauth.md).
- **TTL:** `ADMIN_REAUTH_TTL_MS` env (default 600000 = 10 min).
- **Cluster-safe + restart-proof:** no server state; every instance verifies with the same
  secret, tokens survive reloads until `exp`. Individual revocation requires secret
  rotation — accept this trade-off consciously.
- Error codes (all 403, thrown as `Errors.forbidden(code)`): `REAUTH_REQUIRED`,
  `REAUTH_INVALID`, `REAUTH_EXPIRED`, `REAUTH_USER_MISMATCH`, `REAUTH_SCOPE_MISMATCH`.

## Which operations need reauth — DANGEROUS_PERMS linkage

HARD RULE: any mutation route gated by a permission in `DANGEROUS_PERMS`
(`security/rbac.md`) stacks `@RequireReauth()` AND `@Audit(...)`.

The API refuses to start when a write under one of these keys lacks `@RequireReauth()`
([backend/routing-and-validation.md](backend/routing-and-validation.md)), and the document marks each such route `x-reauth`.
The set lives in the permissions constants module as the single contract; the admin
frontend reads the same set to show confirm-dialog + reauth prompts. Typical members:
`users.ban.toggle`, `users.impersonate`, `system.restart`, `*.delete.any`, bulk operations.

<!-- /IF -->
## Route stacking order

Guards run in the fixed order of [backend/middlewares.md](backend/middlewares.md): `PermissionGuard` fills `ctx.requiredPermission` (logged by the access
log), `ReauthGuard` rejects before the expensive handler runs, and `AuditInterceptor` wraps the
handler. High-cost actions add a `@RateLimit` budget of their own.

## Tamper-evident chain

The audit table is hash-chained, append-only at the database level, and walked nightly:
[security/audit-chain.md](security/audit-chain.md). Failed and denied attempts are recorded
(`result`: `SUCCESS` \| `DENIED` \| `FAILED`).

- Two write paths: `audit.record(tx, …)` inside the business transaction (the row commits or
  rolls back with the change) and `audit.recordDetached(…)` for refused requests and
  non-sensitive reads (a failed audit write must not fail the request). Sensitive reads use
  `recordSensitiveRead` (awaited, fail-closed).

## Sensitive-read log — who read whose data

A read is not a change, so `@Audit` misses it, and the `onResponse` access-log hook names an endpoint, not
a record or its owner. The project keeps ONE registry of classified fields, `SENSITIVE_FIELDS`
(entity → field groups), listing at least government ids, bank account numbers and the special
categories of personal data (GDPR Art. 9 / KVKK Art. 6: health, biometrics, union membership).
Encrypt these fields at rest ([security/secrets-management.md](security/secrets-management.md))
and keep them out of default projections ([backend/repositories.md](backend/repositories.md)
§Include / select). Each read below writes a `SensitiveAccessLog` row:

| Read | Rows |
|---|---|
| A response that contains a registered field | one per record |
| Export or bulk read of personal data | one per record — an export of 2000 ids never leaves a single line |
<!-- IF:modules.uploads -->
| Download of a file in a higher class ([infrastructure/file-storage.md](infrastructure/file-storage.md)) | one per file, logged by kind + id, never by the uploaded file name |
<!-- /IF -->

`recordSensitiveRead(tx, ctx, { entity, entityId, fieldGroup, subjectUserId?, purpose })` is
the only writer:

- Order: permission → reachability (404) → record. A read ending in 403 or 404 is never recorded.
- Awaited and written BEFORE the bytes, URL or list leave. Fail-closed: a failed insert throws
  `Errors.serviceUnavailable()` (503 `SERVICE_UNAVAILABLE`) and the read does not happen. A
  sensitive read without evidence is the defect this log exists to prevent.
- Columns: `actorUserId` (the human), `impersonatedUserId` (whose session an impersonating admin
  used, else null), `subjectUserId` (whose data, null when many owners), `entity`, `entityId`,
  `fieldGroup`, `purpose` (required, min 10 chars), `requestId`, `createdAt`.
- Indexes: `(subjectUserId, createdAt)` and `(actorUserId, createdAt)` — the table grows with
  every sensitive read. Append-only, enforced as for `AuditLog` (§Tamper-evident chain).
- Reading the log needs its own permission and writes its own row; filters answer "who read MY
  data", not only "what did X read". It feeds `controls.sensitive-reads` and
  `controls.off-hours` ([security/internal-controls.md](security/internal-controls.md)).

## Anti-patterns

- Audit write awaited on the request path — fire-and-forget, except `recordSensitiveRead`,
  which is awaited by design.
- Raw bodies logged without redaction; full before/after objects stored instead of the diff.
- A job's or relay's action attributed to the user who triggered it — `actorType: system`.
- `audit_append_failed_total` missing, or a `catch` around the append that only logs.
- A sensitive read logged once per export instead of once per record, or before the 404 check.
- Reauth token in a query string or stored server-side — header only, stateless only.
<!-- IF:not auth.step_up_levels -->
- A step-up check that only a grep or the export runs: the boot refuses it.
<!-- /IF -->
- An audit table the application role can `UPDATE`; a chain verified by nobody.

See also: [security/rate-limit.md](security/rate-limit.md), [security/auth.md](security/auth.md),
<!-- IF:auth.rbac -->
[security/rbac.md](security/rbac.md),
<!-- /IF -->
[backend/middlewares.md](backend/middlewares.md).

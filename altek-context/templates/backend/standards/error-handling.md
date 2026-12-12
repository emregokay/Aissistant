# Error Handling

## AppError

One base class in `#core/errors` carries everything the global handler needs:

```ts
export type ErrorCode =
  | "BAD_REQUEST" | "VALIDATION_ERROR" | "UNAUTHORIZED" | "FORBIDDEN" | "NOT_FOUND"
  | "CONFLICT" | "UNPROCESSABLE" | "RATE_LIMITED" | "INTERNAL_ERROR" | "SERVICE_UNAVAILABLE";
  // … and the semantic codes of the catalog below: extend the union, never pass ad-hoc strings

export class AppError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: ErrorCode,
    message: string,                                     // {{PRIMARY_LOCALE}}, user-facing, from ERROR_MESSAGE
    readonly details?: unknown,
    readonly headers?: Readonly<Record<string, string>>, // written onto the response by the global handler
    readonly isOperational = true,
  ) { super(message); }
}
```

The full vocabulary, statuses and sentences: [examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md).

- **Operational** (`isOperational: true`): expected domain/API failures — validation,
  not found, conflict, auth. Deliberately thrown or translated (table below), safe to show
  the client.
- **Programmer / unknown** (`isOperational: false`, or a thrown value that falls through to
  the last row of the translation table): bugs. The global handler converts them to 500 and
  logs the stack.

## Errors factory

HARD RULE: services, guards and interceptors throw **only** via `Errors.*` from `#core/errors`;
never `throw new Error("string")`.

| Factory | HTTP | Code |
|---------|------|-----------|
| `Errors.badRequest(details?)` | 400 | `BAD_REQUEST` |
| `Errors.validation(details)` | 400 | `VALIDATION_ERROR` — takes `flattenIssues` output |
| `Errors.unauthorized(code?)` | 401 | `code ?? UNAUTHORIZED` (semantic 401 catalog below) |
| `Errors.forbidden(code?, details?)` | 403 | `code ?? FORBIDDEN` |
| `Errors.notFound(entity?)` | 404 | `NOT_FOUND`: the message from `ERROR_MESSAGE`, in {{PRIMARY_LOCALE}}; `entity` goes to `details` |
| `Errors.conflict(code?, details?)` | 409 | `code ?? CONFLICT` |
| `Errors.unprocessable(code?, details?)` | 422 | `code ?? UNPROCESSABLE` — business-rule violations |
| `Errors.invalidTransition(from, to)` | 422 | `INVALID_STATE_TRANSITION` — `details: { from, to }` outside production only (not in `DETAILS_EXPOSED_IN_PROD`) |
| `Errors.tooMany(retryAfterSeconds, code?)` | 429 | `code ?? RATE_LIMITED` — sets the `Retry-After` header from `retryAfterSeconds` |
| `Errors.internal()` | 500 | `INTERNAL_ERROR` — `isOperational: false` |
| `Errors.serviceUnavailable(dependency?)` | 503 | `SERVICE_UNAVAILABLE` — external dependency down |

Rate-limit tiers stay distinct by code, never through `details`: 429 `details` are stripped
in production.

## Semantic codes

`code` is a semantic UPPER_SNAKE string — clients branch on it, never on `message`.
Core catalog (extend the `ErrorCode` union alongside):

| Code | Status | Thrown by |
|------|--------|-----------|
| `TOKEN_EXPIRED` / `TOKEN_INVALID` / `TOKEN_MISSING` | 401 | `AuthGuard` (`security/auth.md`) |
| `SESSION_REVOKED` / `REFRESH_TOKEN_STALE` / `REFRESH_TOKEN_REUSED` | 401 | refresh rotation (`security/auth.md`) |
| `CSRF_TOKEN_INVALID` | 403 | `CsrfGuard` (`security/csrf.md`) |
| `STALE_VERSION` | 409 | optimistic-concurrency update (version mismatch) |
| `IDEMPOTENCY_KEY_REQUIRED` | 400 | `@Idempotent()` — header missing (`standards/idempotency.md`) |
| `IDEMPOTENCY_KEY_IN_FLIGHT` | 409 + `Retry-After` | `@Idempotent()` — concurrent duplicate |
| `IDEMPOTENCY_KEY_PAYLOAD_MISMATCH` | 422 | `@Idempotent()` — same key, different fingerprint |
| `DUPLICATE_KEY` | 409 | unique violation — `details.fields` **exposed in production** |
| `IN_USE` | 409 | referenced row — `details.count`, `details.reason` **exposed in production** |
| `PAYLOAD_TOO_LARGE` | 413 | body parser limit (`security/http-security.md`) |
| `INVALID_STATE_TRANSITION` | 422 | `assertTransition` (`backend/services.md`) |
<!-- IF:modules.multi_tenancy -->
| `TENANT_UNRESOLVED` | 401 | tenant resolver — no tenant on a tenant-scoped route (`architecture/multi-tenancy.md`) |
| `TENANT_MISMATCH` | 403 | tenant resolver — JWT claim and subdomain/header disagree |
| `TENANT_CONTEXT_MISSING` | 500, `isOperational: false` | `tenantDb()` called without a tenant — a bug, never a client error |
<!-- /IF -->
<!-- IF:backend.runtime_db_config -->
| `NOT_RUNTIME_MUTABLE` | 422 | config write to a key with `runtimeMutable: false` (`standards/configuration-and-env.md`) |
<!-- /IF -->
<!-- IF:modules.uploads -->
| `FILE_TOO_LARGE` | 413 | multipart limit (`infrastructure/file-storage.md`) |
<!-- /IF -->
<!-- IF:auth.rbac -->
| `PERMISSION_DENIED` | 403 | permission guard (`security/rbac.md`) |
<!-- /IF -->
<!-- IF:auth.step_up_levels -->
| `STEP_UP_REQUIRED` | 403 | `StepUpGuard`, `details.level` and `details.challenge` **exposed in production** (`security/step-up.md`) |
<!-- /IF -->
<!-- IF:auth.admin_surface -->
| `REAUTH_REQUIRED` / `REAUTH_INVALID` / `REAUTH_EXPIRED` / `REAUTH_USER_MISMATCH` / `REAUTH_SCOPE_MISMATCH` | 403 | reauth gate (`security/audit-and-reauth.md`) |
<!-- /IF -->
<!-- IF:backend.runtime_db_config -->
| `WRITES_DISABLED` | 423 | a write lock is closed (`standards/configuration-and-env.md`) |
<!-- /IF -->
<!-- IF:auth.enabled -->
| `USER_INACTIVE_OR_BANNED` | 403 | `AuthGuard`: the credential is valid, the account is not (`security/auth.md`) |
| `USER_LOCKED` | 403 | Sign-in: five wrong passwords in 15 minutes on this account (`security/account-flows.md` §Lockout) |
| `INVALID_CREDENTIALS` | 401 | login — one code for unknown email and wrong password (`security/account-flows.md`) |
| `LOGIN_RATE_LIMITED` | 429 + `Retry-After` | login limiter (`security/rate-limit.md`) |
<!-- /IF -->

**Extending with domain factories:** add a purpose-built factory when a client must
branch on a specific condition — e.g. `Errors.oauthLinkRequired(details)` → 409
`OAUTH_LINK_REQUIRED`, whose `details` drive the client's link flow, so the code is a
documented `DETAILS_EXPOSED_IN_PROD` opt-in (below). Each new factory needs: a unique code
added to the union, a fixed status, and a row in the catalog above.

## Global handler response

```json
{ "error": { "code": "NOT_FOUND", "message": "Record not found." } }
```

- **`details` in production:** a 5xx never sends `details`. A 4xx sends `details` only when
  its code is in `DETAILS_EXPOSED_IN_PROD`. Core members:
  - `VALIDATION_ERROR`: forms render `fieldErrors` inline, so blanket stripping disables
    server-side field errors on deploy.
  - `DUPLICATE_KEY`, `IN_USE`: the catalog rows marked **exposed in production**.
  - Documented opt-ins such as `OAUTH_LINK_REQUIRED`.
- Outside production, `details` pass through untouched.
- Every client sentence for a code must read correctly without `details`. In production
  that is the version a client gets for every code outside the set.

HARD RULE: adding a code to `DETAILS_EXPOSED_IN_PROD` is a data-exposure decision, reviewed
as such. Its `details` carry field names, numbers and machine tokens, never record
contents, file names or person names.

- **500 masking:** the 5xx `message` is the fixed `ERROR_MESSAGE.INTERNAL_ERROR`; the real message and stack go to the log only.
- `AppError.headers` are set on the response with the status (`Retry-After` from
  `Errors.tooMany`).
- Request correlation via the `X-Request-Id` response header — never in the body.

### Translation table — nothing reaches the client raw

The global handler converts every thrown value with this table before it logs or responds;
the first matching row wins. Only the last row is a bug.

| Thrown | Becomes |
|---|---|
| `AppError` | itself |
| `ZodError` that escaped `@Validated` | 400 `VALIDATION_ERROR` — `flattenIssues` ([standards/validation.md](standards/validation.md)) |
| Fastify's parse failure (`FST_ERR_CTP_INVALID_JSON_BODY` and kin) | 400 `BAD_REQUEST`, fixed message |
| Fastify's `FST_ERR_CTP_BODY_TOO_LARGE` | 413 `PAYLOAD_TOO_LARGE`, `details.maxBytes` |
| any other error with a numeric `status` 400–499 | that status, `BAD_REQUEST`, one fixed message per status — never the library's text |
| unique violation (Prisma `P2002`, or raw SQL `P2010` with SQLSTATE `23505`) | 409 `DUPLICATE_KEY`, `details.fields` = the public field names of `CONSTRAINT_FIELDS` (`#db/failure`), never values, column names or constraint names; an index not listed answers `[]` |
| update/delete target missing (Prisma `P2025`) | 404 `NOT_FOUND` |
| FK violation (Prisma `P2003`, PostgreSQL `23503`) on `DELETE` | 409 `IN_USE` |
| FK violation on any other method | 422 `UNPROCESSABLE`, `details.missing` = the FK field names |
<!-- IF:modules.uploads -->
| `@fastify/multipart` `FST_REQ_FILE_TOO_LARGE`, `FST_FILES_LIMIT` | 413 `FILE_TOO_LARGE`, `details.maxBytes` ([infrastructure/file-storage.md](infrastructure/file-storage.md)) |
<!-- /IF -->
| anything else | 500 `INTERNAL_ERROR`, `isOperational: false` |

<!-- IF:auth.enabled -->
HARD RULE: the ORM rows are a safety net. A flow that must not reveal existence, such as
register or email change, catches the unique violation in its service and returns the
uniform success response ([security/account-flows.md](security/account-flows.md)). It never
relies on the global `DUPLICATE_KEY`.
<!-- /IF -->

<!-- IF:backend.generic_crud -->
The generic CRUD service answers with the same codes and `details` shapes
([patterns/resource-pattern.md](patterns/resource-pattern.md)).
<!-- /IF -->

### Log levels in the handler

| Case | Level | Notes |
|------|-------|-------|
| `status >= 500` | ERROR | `UNHANDLED_ERROR` — with stack trace |
| 401 / 403 / 429 | WARN | `CLIENT_ERROR` — include `userId` when auth succeeded; supports security analysis and distinguishing app 403s from edge/WAF 403s |
| Other 4xx (400/404/409/413/422) | DEBUG | expected client errors, kept out of noise |

The logged `path` follows the query-string rule in [logging/logger.md](logging/logger.md).

HARD RULE: `Sentry.captureException` fires only when `!isOperational` — operational
errors are product behavior, not incidents (`logging/observability.md`).

## Rules

1. Throw **only** `Errors.*()`; never raw `Error` or ad-hoc status handling.
2. One failure shape for all errors — produced only by the global handler
   (`GlobalExceptionFilter`; no controller try/catch boilerplate). `HttpException` is forbidden: the filter is the only translation point.
3. Validation failures go through `Errors.validation(flattenIssues(err))` — `standards/validation.md`.
4. Do not double-log: services throw, the global handler logs.

See also: [standards/response-format.md](standards/response-format.md), [standards/validation.md](standards/validation.md),
[standards/idempotency.md](standards/idempotency.md), [logging/logger.md](logging/logger.md),
[logging/observability.md](logging/observability.md),
[security/rate-limit.md](security/rate-limit.md), [security/http-security.md](security/http-security.md),
<!-- IF:auth.enabled -->
[security/auth.md](security/auth.md),
<!-- /IF -->
[examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md).

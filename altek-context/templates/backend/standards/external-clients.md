# External clients

> Template note (delete on generation): generate this doc when `backend.external_clients` is true.

A phone app or another team consumes this API.

A backend whose staff panel was finished still served two thirds of what its apps needed: the first audit read 439 need rows, 291 covered, 93 partial and 55 missing, with no device registry, no version policy and no image route.

## Coverage audit

Before a separate client team starts, write one matrix from the generated OpenAPI file, never from memory of the routes: screen × need × endpoint × `COVERED`, `PARTIAL`, `MISSING` or `OUT`, plus a cross-cutting list. `OUT` names the decision or dependency that keeps a row out. Hand off at 0 `PARTIAL`, and re-run the audit when a screen spec moves.

## What a phone client needs beyond a panel's API

| Piece | Rule |
|---|---|
| Device registry | Bound to a live session; a push token dies with its session |
| App config | `GET public/app-config`: unauthenticated, cacheable 60 s, with versions, maintenance, features and server time |
| Client settings | One authenticated read of the parameters screen copy depends on (booking windows, code lifetimes): a screen never hard-codes a rule the server owns |
| File links | Re-mintable: a client asks again for an expired link and never stores one |
| Key list | Which writes require `Idempotency-Key`, in the OpenAPI file and in the audit ([standards/idempotency.md](standards/idempotency.md)) |

## Version and maintenance gate

A guard after the rate limit and before authentication reads `X-App-Platform` and `X-App-Version`:

- A build below the minimum answers 426 `APP_UPDATE_REQUIRED` `{ platform, minSupportedVersion, storeUrl }` before any credential is read, so a stale app that is signed out still learns it must update.
- Maintenance answers 503 `{ reason, readOnly, retryAfterSeconds }` with `Retry-After`; GET passes when the window is read-only.
- A request without the headers is never gated: the panel, scripts, tests. The operator's system routes are never refused, so a window can be lifted from a phone.
- A window is two instants that close by themselves, never a switch somebody must remember.
- A minimum above the latest published build is refused: it would lock everyone out.
- Both codes are listed in `DETAILS_EXPOSED_IN_PROD` ([standards/error-handling.md](standards/error-handling.md)).

## Operation docs are a gate

305 operations once had no text an outside team could read. `check:openapi-docs` runs in `verify` and fails on an operation the client calls with:

- no summary, a multi-line summary or one over 120 characters;
- an empty description;
- a description that does not name a required `Idempotency-Key` or step-up.

The summary names the audience and the screen code. The text is written in the source registration or decorator, never in the generated file, and each operation carries `x-permission`.

## Anti-patterns

- Handing a team the OpenAPI file with no coverage matrix.
- A version check behind authentication.
- A maintenance flag with no end instant.
- A screen hard-coding a window or limit the server decides.

See also: [standards/openapi.md](standards/openapi.md) · [standards/idempotency.md](standards/idempotency.md) · [standards/api-standards.md](standards/api-standards.md)

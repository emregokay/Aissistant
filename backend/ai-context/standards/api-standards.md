# API Standards

## Versioning and deprecation

- Base path: `/api`; versioned prefix: `/api/v1` —
  all public routes mount under it.
- Breaking changes get a new version prefix; the old version keeps working until
  formally deprecated. Never silently change an envelope or remove a field within a version.
- **Deprecation policy:** announce in changelog/docs, then the route emits
  `Deprecation: true` and `Sunset: <HTTP-date>` response headers (plus a `Link` header
  to the successor when one exists) for an agreed window before removal.

## HTTP methods

| Method | Use |
|--------|-----|
| GET | list, detail, search |
| POST | create, actions (`/tasks/:publicId/publish`) |
| PUT/PATCH | update (PATCH preferred for partial) |
| DELETE | delete (soft by default — `database/soft-delete-and-retention.md`) |

## URL and field conventions

- **Plural nouns** for collections: `/tasks`.
- **Slug vs opaque `publicId` — one rule:** human-browsable content resources
  are addressed by `slug`; user-generated or non-browsable resources by an opaque
  `publicId` (UUID). Internal numeric DB ids never appear in public URLs.
- **Nested** where ownership is natural: `/tasks/:slug/workouts`.
- **Field naming:** all JSON request/response fields and query params are `camelCase` —
  mappers translate from DB casing (`backend/mappers.md`).

## Wire formats

Applies in both directions, request and response. Mappers apply it on the way out
([../backend/mappers.md](../backend/mappers.md)); `#core/validation/rules` applies it on the way in
([validation.md](validation.md)).

| Value | On the wire | Never |
|---|---|---|
| Instant (`DateTime`) | ISO 8601 UTC string (`2026-08-16T12:00:00.000Z`) | epoch numbers, offset-less local strings |
| Business date (`@db.Date`: birth, due, effective date) | `YYYY-MM-DD`, no time, no zone | unsliced `.toISOString()` on a `@db.Date` value: UTC midnight shows as the previous day west of UTC |
| Money | decimal string at the column's scale (`"1250.50"`) + sibling `currency` (ISO 4217) | JSON number; `Number(...)` / `parseFloat` on a `Prisma.Decimal` |
| 64-bit integer (`BigInt` columns) | decimal string | JSON number, which is exact only up to 2^53 − 1 |

HARD RULE: money never exists as a JS `number` with a fraction. Server-side arithmetic uses `Prisma.Decimal`.

## Request conventions

- Query params: `page`, `limit`, `sortBy`, `sortOrder`, `search`, `include`, `lang` —
  validated per `standards/validation.md`; pagination per `standards/pagination.md`.
- Auth is dual-transport: `Authorization: Bearer <accessToken>` for mobile/other,
  httpOnly cookies for web platforms — decided by `X-App-Platform`, never UA sniffing
  (`security/auth.md`).
- Request id: `X-Request-Id` (optional; generated when absent, always echoed back).
- `Idempotency-Key` on retry-safe unsafe requests (POST payments, submissions):
  semantics, replay, and error codes in `standards/idempotency.md`.

## Client header contract

`X-App-Platform` (`IOS` / `ANDROID` / `WEB` / …) is always read — it selects the auth
transport. No UA-sniffing fallback: absent header means non-web (Bearer).

## Response conventions

- Every response is produced by the helpers in `#core/http/response` — envelope and
  pagination contract: `standards/response-format.md`.
- Errors: `{ error: { code, message, details? } }` — `standards/error-handling.md`.
- JSON content type throughout.

## OpenAPI

HARD RULE: a route without an OpenAPI registration does not exist — registration is
part of the route definition, not an afterthought (`standards/openapi.md`).

## Rules

1. One id-addressing strategy per resource type; document exceptions here.
2. New endpoints follow the decorator order of `backend/routing-and-validation.md`.
3. Never leak internal ids, raw DB rows, or unversioned routes into the public surface.
4. An unsliced `.toISOString()` on a `@db.Date` field and `Number(` on a Decimal are defects.

See also: [response-format.md](response-format.md), [error-handling.md](error-handling.md),
[validation.md](validation.md), [openapi.md](openapi.md), [idempotency.md](idempotency.md),
[../security/auth.md](../security/auth.md),
[../backend/routing-and-validation.md](../backend/routing-and-validation.md).

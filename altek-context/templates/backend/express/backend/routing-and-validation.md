# Routing and validation

## Route modules

- Versioned root `src/routes/v1/index.ts` mounts feature routers under
  `{{API_BASE}}{{API_VERSION_PREFIX}}` (`/{{RESOURCES}}`, `/{{DOMAIN_A}}`, …).
- Feature file `src/routes/v1/<domain>.routes.ts` — wiring ONLY:
  `router.METHOD(path, ...middlewares, controller)`. No logic in route files.
- The route file also carries the OpenAPI registration for each endpoint it mounts
  (registry call next to the route — [standards/openapi.md](standards/openapi.md)).

HARD RULE: a route without an OpenAPI registration does not exist.

## Canonical chain — public routes

`<tier>RateLimit → requiredAuth | optionalAuth → [idempotent()] → validate(schema) → controller`

```ts
import { validate } from "#core/middleware/validate.js";           // others: #core/middleware/*
import { createItemSchema } from "#validations/items/item.schema.js";

router.post("/items", writeRateLimit, requiredAuth, idempotent(), validate(createItemSchema), itemController.create);
```

`idempotent()` only on unsafe endpoints clients may retry ([standards/idempotency.md](standards/idempotency.md)).
Deviate from this order only with a documented inline reason.

<!-- IF:auth.admin_surface -->
## Admin chain

Router-level shared gate, then per-route authorization and audit:

```ts
router.use(adminRateLimit, requiredAuth, requireAdmin, withApiAccessLog);

router.patch(
  "{{ADMIN_PREFIX}}/users/:id/banned",
  requirePermission(PERMS.USERS_BAN_TOGGLE),   // RBAC key check — ../security/rbac.md
  requireReauth(),                             // step-up proof for dangerous actions
  validate(setBannedSchema),
  withAudit({ action: "USER_SET_BANNED", entity: "User", entityIdFrom: (req) => req.params.id }),
  adminUserController.setBanned,
);
```

HARD RULE: admin order is `adminRateLimit → requiredAuth → requireAdmin → withApiAccessLog → requirePermission → requireReauth → validate → withAudit → controller`.
Anonymous-capable routes are mounted BEFORE any router-level `requiredAuth`.
<!-- /IF -->

## Zod schemas

- File: `src/validations/<domain>/<domain>.schema.ts`. One exported object per
  operation: `{ body?, query?, params? }` — include only the parts the route has.
- Naming: `create<X>Schema`, `update<X>Schema`, `list<X>Schema`, `<x>ByIdSchema` —
  predictable, grep-friendly. Input DTO types exported beside the schema:
  `export type CreateItemInput = z.infer<typeof createItemSchema.body>`.
- Bodies use `z.strictObject()` — unknown keys rejected (mass-assignment kill switch).
  Query parts use `z.coerce`, booleans `zBooleanish` (never `z.coerce.boolean()`). Normalization lives in `.transform()` on the schema.
- Shared rules come from `#validations/rules`; the catalog and the normative conventions
  live in [standards/validation.md](standards/validation.md).

## validate middleware

- `validate({ body?, query?, params? })` parses each part and attaches
  `req.validated = { body, query, params }` (typed via declaration merging).
- Failures become `Errors.validation(details)` and flow to the global handler
  ([standards/error-handling.md](standards/error-handling.md)).
- Controllers read business input from `req.validated` ONLY ([backend/controllers.md](backend/controllers.md)).

<!-- IF:integrations.webhooks_inbound -->
## Webhook raw-body exception

Inbound webhooks verify an HMAC signature over the exact received bytes; the global
JSON parser destroys them. Mount webhook routers with a scoped raw parser:

```ts
app.use("{{API_BASE}}/webhooks/{{PROVIDER}}", express.raw({ type: "application/json" }), providerWebhookRouter);
```

This is the ONLY sanctioned deviation from the global parser chain.
Details: [integrations/webhooks-inbound.md](integrations/webhooks-inbound.md).
<!-- /IF -->

## File map (typical)

```text
src/routes/v1/index.ts                       # mounts feature routers
src/routes/v1/<domain>.routes.ts             # wiring + OpenAPI registration
src/routes/v1/admin/<domain>.routes.ts       # admin surface (if present)
src/validations/<domain>/<domain>.schema.ts  # Zod { body?, query?, params? }
src/validations/rules/*.ts                   # zPagination, zUuidParam, …
src/core/middleware/validate.ts              # validate() implementation
```

## Anti-patterns

- Logic in route files — queries, mapping, conditionals beyond wiring.
- `z.object()` for a request body — bodies are `z.strictObject()`.
- Re-implementing a shared rule (`zPagination`, `zUuidParam`) inline in a schema.
- Mounting a route without its OpenAPI registration.
- Reading `req.body`/`req.query` downstream of `validate` instead of `req.validated`.

See also: [standards/validation.md](standards/validation.md) ·
[standards/openapi.md](standards/openapi.md) ·
[standards/idempotency.md](standards/idempotency.md) ·
[backend/controllers.md](backend/controllers.md) · [backend/middlewares.md](backend/middlewares.md) ·
<!-- IF:auth.rbac -->
[security/rbac.md](security/rbac.md) ·
<!-- /IF -->
[security/rate-limit.md](security/rate-limit.md)

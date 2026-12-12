# Controllers (handlers)

## Purpose

Controllers are the HTTP layer only. No business logic. Each handler does exactly four things:

1. Extract input from `req.validated` (plus `req.context` — including `req.context.user` — where needed).
2. Call the service with meaningful input and `req.context` (`ctx`) as the LAST argument.
3. Map the raw/domain result to the API shape with a **mapper**.
4. Respond via a central response helper (`#core/http/response`).

## Handler template

```ts
import type { RequestHandler } from "express";
import { created } from "#core/http/response.js";
import { itemService } from "#services/items/item.service.js";
import { itemMapper } from "#mappers/items/item.mapper.js";

export const create: RequestHandler = async (req, res) => {
  const item = await itemService.create(req.validated.body, req.context);
  created(res, itemMapper.toResponse(item));
};
```

Express 5 auto-forwards rejected promises to the global error handler.
HARD RULE: no boilerplate try/catch in handlers. Call `next(error)` only in explicit
flows (e.g. converting a stream/callback error into the handler chain).

## Input extraction (`req.validated` only)

```ts
// Body only
await authService.register(req.validated.body, req.context);

// Params + body merged into one input object
await orderService.create({ itemId: req.validated.params.itemId, ...req.validated.body }, req.context);

// Authenticated user (set by auth middleware)
await authService.changePassword(req.context.user, req.validated.body, req.context);

// Query (list/filter endpoints)
await itemService.list(req.validated.query, req.context);
```

HARD RULE: never read business input from raw `req.body`/`req.query`/`req.params` —
only from `req.validated`, typed by `validate()` ([backend/routing-and-validation.md](backend/routing-and-validation.md)).

## Response helpers (the only allowed output path)

| Case | Helper | Status |
|------|--------|--------|
| Single resource | `success(res, data, meta?)` | 200 |
| Created resource | `created(res, data)` | 201 |
| Delete / no body | `noContent(res)` | 204 |
| Paginated list | `paginated(res, { data, page, limit, total })` | 200 |

```ts
export const list: RequestHandler = async (req, res) => {
  const result = await itemService.list(req.validated.query, req.context);
  paginated(res, { data: result.rows.map(itemMapper.toListItem), page: result.page, limit: result.limit, total: result.total });
};
```

Envelope details: [standards/response-format.md](standards/response-format.md).

## `req.context` (ctx)

Pass `req.context` to **every** service call as the last argument.
<!-- IF:backend.device_identity -->
Normative definition: [backend/identity-and-context.md](backend/identity-and-context.md).
<!-- /IF -->
Canonical shape:

```ts
interface RequestContext {
  requestId: string; user?: AuthUser; ip: string; locale: string;
  client?: { platform?: string; deviceIdHash?: string; geo?: GeoInfo };
  actor?: "system";                   // set only by systemContext (backend/services.md pattern 6)
}
```

## Rules

1. HARD RULE: never call a repository or the ORM client (`db`) from a controller — always go through a service.
2. Mapper applied in the controller — services return raw/domain data; documented exceptions live in [backend/services.md](backend/services.md).
3. Only central response helpers — no ad-hoc `res.json({...})` shapes.
4. Always pass `req.context` as the last service argument.
5. No try/catch boilerplate; rejected promises reach the global error handler on their own ([standards/error-handling.md](standards/error-handling.md)).

See also: [backend/routing-and-validation.md](backend/routing-and-validation.md) ·
[backend/services.md](backend/services.md) · [backend/mappers.md](backend/mappers.md) ·
<!-- IF:backend.device_identity -->
[backend/identity-and-context.md](backend/identity-and-context.md) ·
<!-- /IF -->
[standards/response-format.md](standards/response-format.md) ·
[standards/error-handling.md](standards/error-handling.md)

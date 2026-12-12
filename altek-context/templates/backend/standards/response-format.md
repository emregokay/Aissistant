# Response Format

All controllers respond through the helper module `#core/http/response`.

HARD RULE: a controller never writes to the Fastify reply; it returns what these helpers return. The envelope shape is
a contract with every client, and these helpers are its only producer.

## Helpers

```ts
// #core/http/response: helpers RETURN the envelope; the status comes from @HttpCode
export function success<T>(data: T, meta?: Record<string, unknown>): Envelope<T>; // @HttpCode(200)
export function created<T>(data: T): Envelope<T>;                                 // @HttpCode(201)
export function noContent(): undefined;                                           // @HttpCode(204), empty body
export function paginated<T>(input: { data: T[]; page: number; limit: number; total: number }): Paginated<T>; // @HttpCode(200)
```

```ts
return success(item);                    // { "data": { ... } }
return success(item, { cached: true });  // { "data": { ... }, "meta": { "cached": true } }
return created(item);                    // with @HttpCode(201): { "data": { ... } }
return noContent();                      // with @HttpCode(204): no body
```

`meta` is optional and free-form (counts, flags, timing hints). Omit it entirely when
empty — never send `meta: {}`.

### paginated

```json
{
  "data": [],
  "meta": {
    "pagination": {
      "page": 1, "limit": 20, "total": 100,
      "totalPages": 5, "hasNext": true, "hasPrev": false
    }
  }
}
```

Contract points:

- **`data` IS the array** — not `data.rows` or `data.items`. Clients iterate
  `response.data` directly.
- The six-field `meta.pagination` is fixed: `page`, `limit`, `total`, `totalPages`,
  `hasNext`, `hasPrev`. The last three are **derived by the helper** — callers pass only
  `page`, `limit`, `total`.
- Defaults and caps come from `standards/pagination.md`
  (`{{DEFAULT_PAGE_SIZE}}` / `{{MAX_PAGE_SIZE}}`).

HARD RULE: adding a new top-level envelope field is a breaking change — extend `meta`
instead.

## Controller + service + mapper flow

1. **Service** returns raw domain data (`{ rows, total }` for lists) — no mapping, no envelope.
2. **Controller** maps rows to public DTOs (`rows.map(mapper.toListItem)`), then calls
   the helper (`backend/mappers.md`).
3. The helper builds the full JSON envelope; the controller never assembles it by hand.

## Error responses

Failures never use these helpers. The global error handler produces
`{ "error": { "code", "message", "details?" } }` — see `standards/error-handling.md`.
Request correlation uses the `X-Request-Id` response header, not an envelope field.

## Dev-mode contract check

Outside production, the helpers optionally verify outgoing DTOs: when the route has a
registered response schema (the OpenAPI registry, `standards/openapi.md`), the helper
runs `safeParse` on `data` and logs a `CONTRACT_DRIFT` warn with route + field paths on
mismatch. It never throws and never runs in production — it is a drift alarm, not a
gate. This is how mapper output and the published OpenAPI document stay honest.

## Rules

1. Controllers use **only** these helpers; never `reply.send(…)`.
2. Every pageable list endpoint uses `paginated()` — no ad-hoc `{ rows, total }` bodies.
3. `data` shape is a mapper output (public DTO), never a raw DB row.
4. 204 means empty body — `noContent()` sends no JSON at all.
5. Envelope changes go through the OpenAPI registry and a version bump, never ad hoc.

See also: [backend/controllers.md](backend/controllers.md),
[backend/mappers.md](backend/mappers.md), [standards/pagination.md](standards/pagination.md),
[standards/error-handling.md](standards/error-handling.md), [standards/openapi.md](standards/openapi.md),
[examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md).

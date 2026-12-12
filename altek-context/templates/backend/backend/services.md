# Services

State machines, planned changes and transition rules: [patterns/state-machines.md](patterns/state-machines.md).

## Contract

All business logic lives in the service layer. A service method:

- receives meaningful input + `ctx: RequestContext` (`@Ctx()`, or `systemContext(...)` outside a request — pattern 6) as the **last** parameter,
- orchestrates repositories, integrations, cache, and events,
- throws only via the `Errors.*` factory (`#core/errors`),
- **returns raw/domain data** — API mapping happens in the controller ([backend/mappers.md](backend/mappers.md)).

HARD RULE: Service = business logic ONLY — no HTTP shapes (no status codes, no envelopes, no request or reply), no ORM imports.

Services are stateless `@Injectable()` singletons, resolved by constructor injection ([architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md)).

## Mandatory patterns

### 1. timeAsync instrumentation

HARD RULE: every public service method wraps its body in `timeAsync("SERVICE:<domain>.<method>", ...)` ([logging/performance.md](logging/performance.md)).

```ts
import { timeAsync } from "#core/logging/index.js";
import { Errors } from "#core/errors/index.js";
import { PrismaService } from "#db/index.js";
import type { RequestContext } from "#core/context/request-context.js";

@Injectable()
export class ItemService {
  constructor(private readonly prisma: PrismaService, private readonly items: ItemRepository) {}

  getBySlug(slug: string, ctx: RequestContext) {
    return timeAsync("SERVICE:item.getBySlug", async () => {
      const item = await this.items.findBySlug(this.prisma.db, slug, ctx);
      if (!item) throw Errors.notFound("Item");
      return item; // raw row — controller applies the mapper
    });
  }
}
```

### 2. withTx (transactions)

Atomic multi-writes, or reads that feed a write decision, run inside a transaction; the `tx` client is passed to repositories as their first argument (retry/timeout semantics: [database/transactions.md](database/transactions.md)):

```ts
import { withTx } from "#db/tx.js";

const order = await withTx(this.prisma.db, async (tx) => {
  const order = await orderRepository.create(tx, data);
  await itemRepository.decrementStock(tx, data.itemId, data.quantity);
  await outboxRepository.append(tx, { type: "ORDER_CREATED", payload: { orderId: order.publicId } });
  return order;
});
```

### 3. Errors factory

```ts
if (!item) throw Errors.notFound("Item");
if (!ctx.actor) throw Errors.unauthorized("TOKEN_MISSING");
if (existing) throw Errors.conflict("ITEM_ALREADY_EXISTS");
```

Never `throw new Error(...)`; the global handler only understands `AppError` ([standards/error-handling.md](standards/error-handling.md)).

### 4. Shared query helpers

`buildPagination`, `buildOrder`, `alive`, `published`, `active` come from the shared query-utils module — never re-implement per service. See [backend/repositories.md](backend/repositories.md).

### 5. Command shape: fetch → reach → state → act

Every method that changes data runs these four steps in this order:

| Step | Does | Fails with |
|---|---|---|
| Fetch | repository read by public id, scoped per [standards/list-query-contract.md](standards/list-query-contract.md) | `Errors.notFound` |
| Reach | may THIS caller perform THIS action on THIS row (tenant / owner / team / published) | per [security/http-security.md](security/http-security.md) §404 vs 403 |
| State | `assertTransition(<ENTITY>_TRANSITIONS, row.status, to)` | `Errors.invalidTransition(from, to)` → `422 INVALID_STATE_TRANSITION` |
| Act | `withTx`: writes (version check per [database/transactions.md](database/transactions.md)), outbox row | `409 STALE_VERSION` |

HARD RULE: reach runs before state. A caller who may not see the row must never learn which state it is in. Fetch runs first so that reach reads the row's stored owner, tenant and scope, never values sent by the client.

HARD RULE: a command whose effect reaches beyond the caller's own rows (global stop, global setting, broadcast) requires a platform permission. Without RBAC it is gated by an env allow-list of operator ids or stays CLI-only; re-authentication proves who is asking, not that they may ask. Each such route audits accepted and refused calls, and a test asserts an ordinary user gets 403 and the downstream receives no command. A kill switch once sat behind every consumer's own password.

<!-- IF:auth.rbac -->
- Under RBAC, reach is checked with `assertOwnership` ([security/rbac.md](security/rbac.md)).
<!-- /IF -->
<!-- IF:auth.admin_surface -->
- An audited write records its audit row inside the same Act `withTx` ([security/audit-and-reauth.md](security/audit-and-reauth.md)).
<!-- /IF -->
- Read-only checks run before `withTx`: existence of referenced ids.
<!-- IF:i18n.multi -->
  A locale in the payload is checked there too, against the allowlist in [standards/i18n-api.md](standards/i18n-api.md).
<!-- /IF -->
- An entity with a lifecycle declares its legal moves once, as data, in `<domain>.transitions.ts`: `export const ORDER_TRANSITIONS: Record<OrderStatus, readonly OrderStatus[]>`. Services call `assertTransition` (`#core/errors`) and never re-decide a move.

### 6. Services outside a request

Jobs, queue consumers, outbox handlers and scripts call the same services. Their `ctx` comes from `systemContext(source, runId)` in `#core/context` (e.g. `systemContext("job:orders.expire-stale", runId)`), which returns:

- `requestId: "<source>:<runId|eventId>"`
- `ip: "-"`
- `locale: "{{PRIMARY_LOCALE}}"`
- `actor: "system"`
- `user` unset

Logs and `timeAsync` spans still correlate through `requestId`.
<!-- IF:modules.multi_tenancy -->
Tenant-owned work passes the tenant as a third argument, `systemContext(source, runId, { tenantId })`; where the tenant comes from is owned by [architecture/multi-tenancy.md](architecture/multi-tenancy.md) › Work outside a request.
<!-- /IF -->

HARD RULE: a system context grants nothing by itself. Work done on behalf of a user (an export, an import, an approval side effect) carries that user's id and re-checks that user's permissions and reach before it reads rows. Never put a fabricated admin `user` on a system context.

## Domain query helper pattern (`<domain>.queries.ts`)

Validation happens in `@Validated` before the controller; anything beyond that — derived filters, default sort, mapping a validated query into repository `where`/`orderBy` shapes — lives in a per-domain helper (e.g. `services/reviews/reviews.queries.ts` exporting `buildReviewListQuery`). This keeps service files small and lets sibling services reuse the same query builder instead of drifting copies.

## Mapper location: controller by default, documented exceptions

Services return raw/domain data; controllers apply mappers. A small set of exceptions is allowed where the mapped payload is genuinely cross-cutting. Every exception MUST be recorded here:

| Service | Mapping | Reason |
|---------|---------|--------|
| `services/auth/auth.service.ts` | `authMapper.toLoginResponse` / `toMeResponse` | Cross-cutting user + tokens + session payload consumed identically by several controller paths |

Before adding a row, confirm mapper-in-controller is insufficient, then add it here AND in [backend/mappers.md](backend/mappers.md).

## Side effects (owned by the service layer)

- **Config reads:** tunables come from `#config/env` / the config registry (precedence env > DB > default) — never raw `process.env` ([standards/configuration-and-env.md](standards/configuration-and-env.md)).
- **Cache:** read-heavy paths use `cache.wrap` with namespaced keys; every mutation path invalidates the affected namespaces ([infrastructure/cache.md](infrastructure/cache.md)).
- **Events:**
  HARD RULE: must-deliver domain events are written to the outbox table INSIDE the same `withTx` as the state change ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)). Direct fire-and-forget publish (after COMMIT) is allowed only for ephemeral UI pings ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)).
<!-- IF:modules.realtime -->
  See [infrastructure/realtime.md](infrastructure/realtime.md).
<!-- /IF -->

## Example flow (paginated list)

```ts
async listByItem(itemId: string, query: ReviewListQuery, ctx: RequestContext) {
  return timeAsync("SERVICE:review.listByItem", async () => {
    const { page, limit, where, orderBy } = buildReviewListQuery(query); // reviews.queries.ts
    const { skip, take } = buildPagination(page, limit);

    const item = await itemRepository.findByPublicId(db, itemId);
    if (!item) throw Errors.notFound("Item");

    const [rows, total] = await Promise.all([
      reviewRepository.findByItemId(db, item.id, { where, orderBy, skip, take }),
      reviewRepository.countByItemId(db, item.id, where),
    ]);
    return { rows, total, page, limit }; // raw/domain — mapper + paginated() run in the controller
  }, {}, ctx);
}
```

## Rules

1. `ctx` is always the last parameter; pass it through to `timeAsync` and every log call.
2. Pass `db` (or the received `tx`) to every repository call — services never touch the ORM directly.
3. Return raw/domain data; the exceptions table above is the only escape hatch.
4. Query/filter derivation lives in `<domain>.queries.ts` helpers, not inline.
5. If a service reads from cache, it also owns invalidation on its mutation paths.

## Anti-patterns

- `import ... from "@prisma/client"`, or a request or reply object, in a service.
- `throw new Error(` — only `Errors.*`.
- `process.env.` in a service file.
- Publishing a must-deliver event outside the transaction instead of writing an outbox row.
- A `status ===` / `status !==` comparison that decides a transition in a service file instead of going through `assertTransition`.
- A job, consumer or script that builds its `ctx` by hand instead of calling `systemContext(source, runId)`.

See also: [backend/controllers.md](backend/controllers.md), [backend/repositories.md](backend/repositories.md), [backend/mappers.md](backend/mappers.md), [database/transactions.md](database/transactions.md), [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md), [logging/performance.md](logging/performance.md), [infrastructure/cache.md](infrastructure/cache.md), [standards/list-query-contract.md](standards/list-query-contract.md), [security/http-security.md](security/http-security.md)

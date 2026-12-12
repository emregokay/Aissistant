# Repositories

## Purpose

ALL database access lives in repositories. {{ORM_NAME}} is called nowhere else — not in controllers, not directly in services. Repositories are stateless `@Injectable()` singletons ([architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md)).

## `db` first parameter (transaction-injectable)

HARD RULE: every repository method takes `db: DbClient` as its FIRST parameter — the `tx` client when called inside `withTx`, otherwise the shared client.

```ts
import type { DbClient } from "#db/index.js";
```

- Default: `this.prisma.db`, from the injected `PrismaService` (the ONLY `new PrismaClient()` in the codebase — [database/data-access.md](database/data-access.md)).
- Inside `withTx`: the service passes the `tx` it received ([database/transactions.md](database/transactions.md)). No method binds its own client.

## Method naming conventions

| Operation | Naming | Examples |
|-----------|--------|----------|
| List | `findMany`, `findByX`, `listX` | `findByItemId`, `listActive` |
| Single | `findById`, `findBySlug`, `findByPublicId` | `findByPublicId` |
| Count | `count`, `countByX` | `countByItemId` |
| Create | `create`, `createMany` | `create` |
| Update | `update`, `updateMany` | `update` |
| Delete | `softDelete` (sets `deletedAt`); hard `delete` only where retention policy allows | `softDelete` |

## Common filters (shared query utils)

Visibility filters come from the shared query-utils module — apply them consistently:

```ts
where: alive(where)      // { ...where, deletedAt: null }
where: published(where)  // + status: "PUBLISHED"
where: active(where)     // + isActive: true

const { skip, take } = buildPagination(page, limit);            // caps take at {{MAX_PAGE_SIZE}}
const orderBy = buildOrder(sortField, sortDir, ["createdAt", "name"]); // allow-listed fields only
```

Soft-delete interplay: the shared client is composed with a `softDelete` `$extends` extension — which models are auto-filtered versus which need an explicit `alive()` is defined in [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md). Follow that doc; never stack both filters by guesswork.

## Include / select

- Accept `include`/`select` as parameters when callers need different projections; default to the minimal shape.
- Exclude sensitive columns (`passwordHash`, token hashes) via `select` at the query level when feasible; mappers strip the rest.
<!-- IF:auth.admin_surface -->
  The same `select` exclusion covers every field in `SENSITIVE_FIELDS` ([security/audit-and-reauth.md](security/audit-and-reauth.md)); fetching then hiding puts the value into query logs and crash dumps.
<!-- /IF -->
- N+1: list queries load relations via `include` in ONE query — never loop a per-row `findById`. Hot-path query shapes and the indexes they require: [database/indexing-and-performance.md](database/indexing-and-performance.md).

## Skeleton

```ts
import type { DbClient } from "#db/index.js";
import type { Prisma } from "#generated/prisma/client.js";

@Injectable()
export class ReviewRepository {
  async findByItemId(
    db: DbClient,
    itemId: bigint,
    opts: { skip: number; take: number; where?: Prisma.ReviewWhereInput; include?: Prisma.ReviewInclude },
  ) {
    return db.review.findMany({
      where: alive({ itemId, status: "ACTIVE", ...opts.where }),
      orderBy: { createdAt: "desc" },
      skip: opts.skip,
      take: opts.take,
      include: opts.include ?? { user: { select: { publicId: true, displayName: true } } },
    });
  }

  async countByItemId(db: DbClient, itemId: bigint, where?: Prisma.ReviewWhereInput) {
    return db.review.count({ where: alive({ itemId, status: "ACTIVE", ...where }) });
  }

  async create(tx: DbClient, data: Prisma.ReviewUncheckedCreateInput) {
    return tx.review.create({ data });
  }
}
```

## Rules

1. `db`/`tx` is always the first parameter.
2. No business logic — permissions, state machines, error decisions belong to services. Repositories return `null`/rows; they do not throw `Errors.*`.
3. Use the shared query utils (`alive`, `published`, `active`, `buildPagination`, `buildOrder`) — no hand-rolled copies.
4. Serialization is not your job — Date/date-only/Decimal/BigInt conversion for JSON happens in mappers ([standards/api-standards.md](standards/api-standards.md) §Wire formats).
5. Frequently filtered/sorted columns must be indexed in the schema ([database/orm-models.md](database/orm-models.md)).

## Anti-patterns

- `new PrismaClient` outside `#db/index` — greppable, always a defect.
- ORM imports in `services/**` or `controllers/**`.
- Per-row queries inside a loop (N+1) instead of `include`/`findMany` with `in`.
- A repository method with an optional trailing `db` parameter — position one, required, always.

See also: [backend/services.md](backend/services.md), [database/data-access.md](database/data-access.md), [database/transactions.md](database/transactions.md), [database/indexing-and-performance.md](database/indexing-and-performance.md), [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md), [database/orm-models.md](database/orm-models.md)

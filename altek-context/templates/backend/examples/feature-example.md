# Example: end-to-end feature, comments on {{RESOURCE}}

Reference walkthrough for "implement comments on {{RESOURCE}} (plural: {{RESOURCES}}): create, list, replies, delete". Sections follow the canonical feature order from [development/feature-checklist.md](development/feature-checklist.md); the comment table migration (`{{PUBLIC_ID_FIELD}}`, `resourceId`, `parentId`, `userId`, `content`, `replyCount`, `deletedAt`) is assumed applied. Replace the domain, keep the shape.<!-- IF:not auth.rbac --> This product has no permission keys, so each permission marker below is `@Authenticated()`.<!-- /IF -->

## Endpoints

| Method | Path | Access | Notes |
|---|---|---|---|
| POST | `{{API_BASE}}{{API_VERSION_PREFIX}}/{{RESOURCES}}/:id/comments` | `@RequirePermission(PERMS.COMMENT_WRITE)` | `@Idempotent({ replay: "reference" })`: clients retry |
| GET | `{{API_BASE}}{{API_VERSION_PREFIX}}/{{RESOURCES}}/:id/comments` | `@RequirePermission(PERMS.COMMENT_READ)` | Paginated list |
| DELETE | `{{API_BASE}}{{API_VERSION_PREFIX}}/comments/:id` | `@RequirePermission(PERMS.COMMENT_WRITE)` | Soft delete; owner or moderator |

## 1. Zod schemas: `src/modules/comments/comments.schema.ts`

```ts
import { z } from "zod";
import { zId, zListQuery } from "#core/validation/rules.js";

// Bodies are z.strictObject: unknown keys are REJECTED, and a plain z.object fails the boot.
export const createCommentSchema = z.strictObject({
  content: z.string().trim().min(1).max(2000),
  parentId: zId.optional(),                     // present → this comment is a reply
});
export const listCommentsSchema = zListQuery(["createdAt"]);

// Input types are INFERRED from schemas, never hand-written twin interfaces.
export type CreateCommentInput = z.infer<typeof createCommentSchema>;
export type ListCommentsQuery = z.infer<typeof listCommentsSchema>;
```

## 2. Response contract: `src/modules/comments/comments.mapper.ts`

HARD RULE: a route without an OpenAPI registration does not exist ([standards/openapi.md](standards/openapi.md)). The registration is `@Returns` with this schema.

```ts
export const commentResponseSchema = z.object({
  id: z.uuid(), content: z.string(), replyCount: z.int(), createdAt: z.iso.datetime(),
  user: publicUserSchema,
}).meta({ id: "CommentResponse" });
export type CommentResponseDto = z.infer<typeof commentResponseSchema>;

export const commentMapper = {
  toResponse: (c: CommentWithUser): CommentResponseDto => ({
    id: c.{{PUBLIC_ID_FIELD}},                  // internal numeric ids NEVER leave the API
    content: c.content, replyCount: c.replyCount,
    createdAt: c.createdAt.toISOString(), user: userMapper.toPublic(c.user),
  }),
};
```

## 3. Controller: `src/modules/comments/comments.controller.ts`

Thin. Input only through `@Validated`, state only through `@Ctx()`. Anything thrown reaches the filter: no try/catch. **The mapper is applied here**, never in the service.

```ts
@Controller()
export class CommentsController {
  constructor(private readonly comments: CommentsService) {}

  @Post("{{RESOURCES}}/:id/comments")
  @RequirePermission(PERMS.COMMENT_WRITE)
  @HttpCode(201)
  @Returns(commentResponseSchema, { status: 201 })
  @Idempotent({ replay: "reference" })   // the answer carries a person's words
  async create(@Validated(zIdParams, "params") params: IdParams, @Validated(createCommentSchema) body: CreateCommentInput,
               @Ctx() ctx: RequestContext) {
    return created(commentMapper.toResponse(await this.comments.create({ resourceId: params.id, ...body }, ctx)));
  }

  @Get("{{RESOURCES}}/:id/comments")
  @RequirePermission(PERMS.COMMENT_READ)
  @HttpCode(200)
  @Returns(commentResponseSchema, { list: "page" })
  async list(@Validated(zIdParams, "params") params: IdParams, @Validated(listCommentsSchema, "query") query: ListCommentsQuery,
             @Ctx() ctx: RequestContext) {
    const { rows, total } = await this.comments.listByResource(params.id, query, ctx);
    return paginated({ data: rows.map(commentMapper.toResponse), page: query.page, limit: query.limit, total });
  }

  @Delete("comments/:id")
  @RequirePermission(PERMS.COMMENT_WRITE)
  @HttpCode(204)
  @Returns(null)
  async remove(@Validated(zIdParams, "params") params: IdParams, @Ctx() ctx: RequestContext) {
    await this.comments.remove(params.id, ctx);
  }
}
```

## 4. Service: `src/modules/comments/comments.service.ts`

Business logic only: no HTTP shapes, no ORM imports; signature `method(input, ctx)`; wrapped in `timeAsync`; multi-write in `withTx`; throws only `Errors.*`; returns **raw rows**.

```ts
@Injectable()
export class CommentsService {
  private readonly cache = cache.withNamespace("comments:list");
  constructor(private readonly prisma: PrismaService, private readonly repo: CommentsRepository,
              private readonly resources: {{RESOURCE_CLASS}}Service, private readonly outbox: OutboxService) {}

  create(input: CreateCommentInput & { resourceId: string }, ctx: RequestContext) {
    return timeAsync("SERVICE:comments.create", () => withTx(this.prisma.db, async (tx) => {
      const resource = await this.resources.requireInReach(tx, input.resourceId, ctx);   // out of reach → 404
      const parent = input.parentId ? await this.repo.findByPublicId(tx, input.parentId, ctx) : null;
      if (input.parentId && !parent) throw Errors.notFound("Comment");
      const row = await this.repo.create(tx, { resourceId: resource.id, parentId: parent?.id ?? null,
        userId: ctx.actor!.id, content: input.content });   // a tenant-owned row also takes ctx.tenantId
      if (parent) await this.repo.incrementReplyCount(tx, parent.id);
      // Must-deliver event → outbox row in the SAME tx; its handler clears the cache after commit.
      await this.outbox.enqueue("comment.created", { commentId: row.{{PUBLIC_ID_FIELD}} }, tx);
      return row;                                // raw row: mapping is the controller's job
    }), { resourceId: input.resourceId });
  }
}
```

`listByResource(resourceId, query, ctx)`: `timeAsync("SERVICE:comments.listByResource", …)`: reach check on the resource, then repository find and count on `this.prisma.db` with the tenant scope in the query (reads, no tx); returns raw `{ rows, total }`.

`remove(id, ctx)`: `withTx`: load by public id (`Errors.notFound("Comment")`), owner check, where `ctx.actor.permissions.has(PERMS.COMMENT_MODERATE)` overrides it and an out-of-reach row is 404, soft delete, decrement the parent's `replyCount` if it is a reply, outbox `comment.deleted`.

## 5. Repository: `src/modules/comments/comments.repository.ts`

```ts
// ALL DB access; zero business rules. HARD RULE: `db: DbClient` is the FIRST parameter: callers inject the client or a `tx`.
@Injectable()
export class CommentsRepository {
  findByPublicId(db: DbClient, publicId: string, ctx: RequestContext) { /* where: { publicId, tenantId, deletedAt: null } */ }
  findByResource(db: DbClient, resourceId: bigint, q: ListCommentsQuery, ctx: RequestContext) { /* parentId null + buildPagination + buildOrder */ }
  countByResource(db: DbClient, resourceId: bigint, ctx: RequestContext) { /* same where */ }
  create(db: DbClient, data: CreateCommentRow) { /* include: { user: true } for the mapper */ }
  softDelete(db: DbClient, id: bigint) { /* sets deletedAt: never a hard delete */ }
  incrementReplyCount(db: DbClient, id: bigint) { /* … */ }
}
```

## 6. Module: `src/modules/comments/comments.module.ts`

```ts
@Module({ imports: [{{RESOURCE_CLASS}}Module], controllers: [CommentsController],
          providers: [CommentsService, CommentsRepository], exports: [CommentsService] })
export class CommentsModule {}
```

Registered in the root module of every role that resolves it ([architecture/nestjs-mapping.md](architecture/nestjs-mapping.md)). `index.ts` exports the module class and public types only.

## 7. Checklist decisions

| Item | Decision |
|---|---|
| Cache | namespace `comments:list`, a new row in `NAMESPACES`: an unlisted name does not compile; the `comment.created` handler clears it after commit ([infrastructure/cache.md](infrastructure/cache.md)) |
| Rate limit | the default write budget ([security/rate-limit.md](security/rate-limit.md)) |
| Permissions | two keys; `PERMS.COMMENT_MODERATE` overrides ownership in the service ([security/rbac.md](security/rbac.md)) |
| Audit, reauth | not required: no admin mutation |
| Idempotency | `@Idempotent()` on POST: client retries must not duplicate comments |
| Outbox | `comment.created`, `comment.deleted`: notification fan-out is must-deliver |

## 8. Tests

Unit (Vitest, repositories mocked): create throws `NOT_FOUND` for an unknown resource or parent; the reply path calls `incrementReplyCount`; remove rejects non-owners.

Integration (`app.inject()` + Testcontainers {{DB_ENGINE}}):

- Validation: empty or oversized content, unknown body key, bad uuid → 400 `VALIDATION_ERROR` with `details`.
- Auth: no credentials → 401 `TOKEN_MISSING`; a resource out of reach → 404; on a dual transport, happy path green in BOTH: `authAs(app, user, { via: "cookie" })` (sends the CSRF header too) and `{ via: "bearer" }`.
- Happy path: create → 201 `{ data }`; list → `{ data: [...], meta: { pagination } }` with all six pagination fields; a reply increments `replyCount`.
- Idempotency: a replayed `Idempotency-Key` with the same body → the stored answer + `Idempotency-Replayed: true`; same key, different body → 422 `IDEMPOTENCY_KEY_PAYLOAD_MISMATCH`.
- Soft delete: a deleted comment vanishes from lists; the row remains with `deletedAt` set.
- Outbox: create writes a `comment.created` row in the same tx.

See also: [development/feature-checklist.md](development/feature-checklist.md) · [backend/services.md](backend/services.md) · [backend/repositories.md](backend/repositories.md) · [standards/idempotency.md](standards/idempotency.md) · [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) · [examples/core-modules/README.md](examples/core-modules/README.md)

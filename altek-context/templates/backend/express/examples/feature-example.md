# Example: end-to-end feature — comments on {{RESOURCE}}

Reference walkthrough for "implement comments on {{RESOURCE}} (plural: {{RESOURCES}}):
create, list, replies, delete". Sections follow the canonical feature order from
[`development/feature-checklist.md`](development/feature-checklist.md); the comment
table migration (`publicId`, `resourceId`, `parentId`, `userId`, `content`, `status`,
`replyCount`, `deletedAt`) is assumed applied. Replace the domain, keep the shape.

## Endpoints

| Method | Path | Auth | Notes |
|--------|------|------|-------|
| POST | `{{API_BASE}}{{API_VERSION_PREFIX}}/{{RESOURCES}}/:slug/comments` | requiredAuth | `idempotent()` — clients may send `Idempotency-Key` |
| GET | `{{API_BASE}}{{API_VERSION_PREFIX}}/{{RESOURCES}}/:slug/comments` | optionalAuth | Paginated list |
| GET | `{{API_BASE}}{{API_VERSION_PREFIX}}/comments/:publicId/replies` | optionalAuth | Paginated replies |
| DELETE | `{{API_BASE}}{{API_VERSION_PREFIX}}/comments/:publicId` | requiredAuth | Soft delete; owner or moderator |

## 1. Zod schemas — `src/validations/comments/comment.schema.ts`

```ts
import { z } from "zod";
import { zSlugParam, zUuidParam, zPagination } from "#validations/rules.js";

// Bodies are z.strictObject — unknown keys are REJECTED (mass-assignment kill switch).
export const createCommentSchema = {
  params: z.object({ slug: zSlugParam }),
  body: z.strictObject({
    content: z.string().trim().min(1).max(2000),
    parentPublicId: z.uuid().optional(),        // present → this comment is a reply
  }),
};
export const listCommentsSchema = { params: z.object({ slug: zSlugParam }),
  query: zPagination };                         // zPagination uses z.coerce — query values arrive as strings
export const repliesSchema = { params: z.object({ publicId: zUuidParam }), query: zPagination };
export const deleteCommentSchema = { params: z.object({ publicId: zUuidParam }) };

// Input DTOs are INFERRED from schemas — never hand-written twin interfaces.
export type CreateCommentInput = z.infer<typeof createCommentSchema.body>;
export type ListCommentsQuery = z.infer<typeof listCommentsSchema.query>;
```

## 2. OpenAPI — `src/validations/comments/comment.openapi.ts`

HARD RULE: a route without an OpenAPI registration does not exist ([`standards/openapi.md`](standards/openapi.md)).

```ts
// imports: z (zod) · registry from #core/openapi/registry.js · createCommentSchema.
const commentResponse = z.object({ id: z.uuid(), content: z.string(), status: z.string(),
  replyCount: z.int(), createdAt: z.iso.datetime() })
  .meta({ id: "CommentResponse" });             // Zod v4 .meta(); mirrors CommentResponseDto (section 6)

registry.registerPath({
  method: "post", path: "{{API_VERSION_PREFIX}}/{{RESOURCES}}/{slug}/comments", tags: ["comments"],
  request: { params: createCommentSchema.params,
    body: { content: { "application/json": { schema: createCommentSchema.body } } } },
  responses: { 201: { description: "Created",
    content: { "application/json": { schema: z.object({ data: commentResponse }) } } } },
});
// Repeat registerPath for GET list / GET replies / DELETE — one per route, no exceptions.
```

## 3. Routes — `src/routes/v1/comment.routes.ts`

```ts
// Canonical public-write chain: <tier>RateLimit → auth → [idempotent()] → validate → controller.
router.post("/:slug/comments", writeRateLimit, requiredAuth, idempotent(),
  validate(createCommentSchema), commentController.create);
router.get("/:slug/comments", optionalAuth, validate(listCommentsSchema), commentController.listByParent);
router.get("/:publicId/replies", optionalAuth, validate(repliesSchema), commentController.listReplies);
router.delete("/:publicId", writeRateLimit, requiredAuth, validate(deleteCommentSchema), commentController.remove);
// Mount: router.use("/{{RESOURCES}}", ...) and router.use("/comments", ...) in routes/v1/index.ts.
```

## 4. Controller — `src/controllers/comments/comment.controller.ts`

Thin. Reads only `req.validated` + `req.context`. Express 5 auto-forwards rejected
promises to `errorHandler` — no try/catch. **The mapper is applied here**, never in the service.

```ts
import { created, paginated, noContent } from "#core/http/response.js";
import { commentService } from "#services/comments/comment.service.js";
import { commentMapper } from "#mappers/comments/comment.mapper.js";

export const commentController = {
  async create(req: Request, res: Response) {
    const { params, body } = req.validated;
    const comment = await commentService.create({ slug: params.slug, ...body }, req.context);
    created(res, commentMapper.toResponse(comment));          // 201 { data }
  },
  async listByParent(req: Request, res: Response) {
    const { params, query } = req.validated;
    const { rows, total } = await commentService.listByParent(params.slug, query, req.context);
    paginated(res, { data: rows.map(commentMapper.toResponse), page: query.page, limit: query.limit, total });
  },
  async remove(req: Request, res: Response) {
    await commentService.remove(req.validated.params.publicId, req.context);
    noContent(res);                                            // 204 — deletes return no body
  },
};
```

## 5. Service — `src/services/comments/comment.service.ts`

Business logic only: no HTTP shapes, no ORM imports, no `req`; signature `method(input, ctx)`;
wrapped in `timeAsync`; multi-write in `withTx`; throws only `Errors.*`; returns **raw entities**.

```ts
export const commentService = {
  create(input: CreateCommentInput & { slug: string }, ctx: RequestContext) {
    return timeAsync("SERVICE:comments.create", async () => {
      const userId = ctx.user!.id;                             // requiredAuth ran on this route
      const comment = await withTx(async (tx) => {
        const resource = await resourceRepository.findBySlug(tx, input.slug);
        if (!resource) throw Errors.notFound("{{RESOURCE_UPPER}}");
        let parent = null;
        if (input.parentPublicId) {
          parent = await commentRepository.findByPublicId(tx, input.parentPublicId);
          if (!parent) throw Errors.notFound("COMMENT");
        }
        const row = await commentRepository.create(tx,
          { resourceId: resource.id, parentId: parent?.id ?? null, userId, content: input.content });
        if (parent) await commentRepository.incrementReplyCount(tx, parent.id);
        // Must-deliver domain event → outbox row in the SAME tx (publish-after-commit).
        await outboxRepository.enqueue(tx, "comment.created", { commentId: row.publicId });
        return row;
      });
      // Invalidate AFTER commit — a rolled-back tx must never purge the cache.
      await commentCache.invalidatePrefix(`${input.slug}:`);
      return comment;                                          // raw entity — mapping is the controller's job
    }, { slug: input.slug }, ctx);
  },
};
```

`listByParent(slug, query, ctx)`: `timeAsync("SERVICE:comments.listByParent", ...)` —
resolve resource (`Errors.notFound`), `Promise.all` repository find + count with `db`
(reads, no tx), return raw `{ rows, total }`; hot lists MAY use `commentCache.wrap(key, ttlSec, fn)`.

`remove(publicId, ctx)`: `withTx` — load by publicId (`Errors.notFound("COMMENT")`),
ownership check (`Errors.forbidden()` unless the caller owns the comment),
<!-- IF:auth.rbac -->
`PERMS.COMMENT_MODERATE` overrides the ownership check,
<!-- /IF -->
`softDelete`, decrement parent `replyCount` if reply, outbox `comment.deleted`; after
commit, invalidate the `${slug}:` prefix.

## 6. Repository + mapper

```ts
// src/repositories/comments/comment.repository.ts — ALL DB access; zero business rules.
// HARD RULE: `db: DbClient` is the FIRST parameter — callers inject `db` or a `tx`.
findByPublicId(db: DbClient, publicId: string)               // where: { publicId, ...alive() }
findByParentResource(db: DbClient, resourceId: number, q: ListCommentsQuery)  // parentId null + alive() + buildPagination(q) + buildOrder
countByParentResource(db: DbClient, resourceId: number)      // findReplies/countReplies: same shape, keyed by parentId
create(db: DbClient, data: CreateCommentRow)                 // include: { user: true } for the mapper
softDelete(db: DbClient, id: number)                         // sets deletedAt + status — never a hard delete
incrementReplyCount(db: DbClient, id: number)
```

```ts
// src/mappers/comments/comment.mapper.ts
// HARD RULE: every mapper exports its DTO interface; internal numeric ids NEVER leave the API.
export interface CommentResponseDto {
  id: string;                                  // publicId exposed as `id`
  content: string; status: string; replyCount: number;
  createdAt: string;                           // Dates serialized explicitly to ISO
  user: PublicUserDto;
}
export const commentMapper = {
  toResponse: (c: CommentWithUser): CommentResponseDto => ({
    id: c.publicId, content: c.content, status: c.status, replyCount: c.replyCount,
    createdAt: c.createdAt.toISOString(), user: userMapper.toPublic(c.user),
  }),
};
```

## 7. Checklist decisions

| Item | Decision |
|---|---|
| Cache | list keys under `comments:<slug>:...:v1`; every mutation invalidates the `<slug>:` prefix after commit ([`infrastructure/cache.md`](infrastructure/cache.md)) |
| Rate-limit tier | `writeRateLimit` on POST/DELETE ([`security/rate-limit.md`](security/rate-limit.md)) |
<!-- IF:auth.rbac -->
| Permissions | owner-only delete; `PERMS.COMMENT_MODERATE` overrides ([`security/rbac.md`](security/rbac.md)) |
<!-- /IF -->
| Audit / reauth | not required — public surface, no admin mutation |
| Idempotency | `idempotent()` on POST — client retries must not duplicate comments |
| Outbox | `comment.created` / `comment.deleted` — notification fan-out is must-deliver |

## 8. Tests

Unit (Vitest, repositories mocked): create throws `NOT_FOUND` for unknown slug/parent;
reply path calls `incrementReplyCount`; remove rejects non-owners (forbidden).

Integration (Supertest + Testcontainers Postgres):

- Validation: empty/oversized content, unknown body key (strictObject), bad uuid → 422 with `details`.
- Auth: no credentials → 401 `TOKEN_MISSING`; another user's comment → 403; happy path green in
  BOTH transports — `authAs(app, user, { via: "cookie" })` (sends the CSRF header too) and `{ via: "bearer" }`.
- Happy path: create → 201 `{ data }`; list → `{ data: [...], meta: { pagination } }` with all
  six pagination fields; reply increments `replyCount`.
- Idempotency: replayed `Idempotency-Key` + same body → stored response + `Idempotency-Replayed: true`;
  same key + different body → 422 `IDEMPOTENCY_KEY_PAYLOAD_MISMATCH`.
- Soft delete: deleted comment vanishes from lists; row remains with `deletedAt` set (assert via raw `db`).
- Outbox: create writes a `comment.created` outbox row in the same tx.

See also: [development/feature-checklist.md](development/feature-checklist.md) ·
[backend/services.md](backend/services.md) · [backend/repositories.md](backend/repositories.md) ·
[standards/idempotency.md](standards/idempotency.md) · [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) ·
[examples/core-modules/README.md](examples/core-modules/README.md)

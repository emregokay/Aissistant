# Controllers

Controllers are the HTTP layer only: no business logic, no data access. Each handler does exactly four things:

1. receives validated input through `@Validated` parameters, plus `@Ctx()` when the service needs the request context;
2. calls ONE service method with `ctx` as the LAST argument;
3. maps the raw row(s) to the DTO with the module's mapper ([backend/mappers.md](backend/mappers.md));
4. returns the envelope from `success` / `created` / `paginated`, or nothing for 204.

## Handler template

```ts
import { Controller, Get, HttpCode, Patch } from "@nestjs/common";
import { RequirePermission } from "#core/security/decorators.js";
import { PERMS } from "#constants/permissions.js";
import { Returns } from "#core/http/returns.decorator.js";
import { Validated } from "#core/validation/validated.decorator.js";
import { Ctx } from "#core/context/ctx.decorator.js";
import type { RequestContext } from "#core/context/request-context.js";
import { paginated, success } from "#core/http/response.js";
import { zIdParams, type IdParams } from "#core/validation/rules.js";
import { {{RESOURCE}}Mapper, {{RESOURCE}}DetailSchema, {{RESOURCE}}ListItemSchema } from "./{{RESOURCES}}.mapper.js";
import { list{{RESOURCE_CLASS}}Schema, update{{RESOURCE_CLASS}}Schema, type List{{RESOURCE_CLASS}}Query, type Update{{RESOURCE_CLASS}}Input } from "./{{RESOURCES}}.schema.js";

@Controller("{{RESOURCES}}")
export class {{RESOURCE_CLASS}}Controller {
  constructor(private readonly service: {{RESOURCE_CLASS}}Service) {}

  @Get()
  @RequirePermission(PERMS.{{RESOURCE_UPPER}}_READ)
  @HttpCode(200)
  @Returns({{RESOURCE}}ListItemSchema, { list: "page" })
  async list(@Validated(list{{RESOURCE_CLASS}}Schema, "query") query: List{{RESOURCE_CLASS}}Query, @Ctx() ctx: RequestContext) {
    const { rows, total } = await this.service.list(query, ctx);
    return paginated({ data: rows.map({{RESOURCE}}Mapper.toListItem), page: query.page, limit: query.limit, total });
  }

  @Patch(":id")
  @RequirePermission(PERMS.{{RESOURCE_UPPER}}_WRITE)
  @HttpCode(200)
  @Returns({{RESOURCE}}DetailSchema)
  async update(
    @Validated(zIdParams, "params") params: IdParams,
    @Validated(update{{RESOURCE_CLASS}}Schema) body: Update{{RESOURCE_CLASS}}Input,
    @Ctx() ctx: RequestContext,
  ) {
    return success({{RESOURCE}}Mapper.toDetail(await this.service.update({ id: params.id, ...body }, ctx)));
  }
}
```

<!-- IF:not auth.rbac -->This product has no permission keys, so the marker is `@Authenticated()`. <!-- /IF -->No `try/catch`: anything thrown reaches `GlobalExceptionFilter` ([standards/error-handling.md](standards/error-handling.md)). Decorator order and route order: [backend/routing-and-validation.md](backend/routing-and-validation.md).

## Request context

`RequestContext` is built by the `onRequest` hook, stored in AsyncLocalStorage, enriched by the guards and injected with `@Ctx()`. Nothing else carries request state: no request-scoped provider, no property on the Fastify request. Its shape: [examples/core-modules/logger-and-time-async.md](examples/core-modules/logger-and-time-async.md).

| Decorator | Gives | Use when |
|---|---|---|
| `@Ctx()` | the whole `RequestContext` | every service call: `ctx` is the last argument of every service method |
| `@CurrentActor()` | `ctx.actor`, `401 TOKEN_MISSING` when absent | a handler that needs only the actor |

Jobs and outbox handlers build their own context with `systemContext(jobKey, tenantId, jobId?)`, entered with `runWithContext` ([backend/services.md](backend/services.md)).

## The ban on raw request objects

HARD RULE: `@Body()`, `@Query()`, `@Param()`, `@Headers()`, `@Req()` and `@Res()` do not appear in a domain controller. `@Validated` is the only entrance for business input; `@Ctx()` the only entrance for request state. The grep `@(Body|Query|Param|Headers|Req)\(` over `src/modules` must return nothing.

| Object | Allowed in | Rule |
|---|---|---|
<!-- IF:auth.transport in (cookie, dual) -->
| `@Res({ passthrough: true })` | `modules/identity`: login, refresh, logout | set, rotate or clear the auth cookies ([security/auth.md](security/auth.md)); the handler still returns the envelope |
<!-- /IF -->
<!-- IF:modules.realtime=sse -->
| `@Res()` | `modules/realtime`, the SSE stream | the SSE writer owns the reply ([infrastructure/realtime.md](infrastructure/realtime.md)) |
<!-- /IF -->
| One small decorator per kind of stream | `modules/files`, `modules/webhooks` | hands over a multipart stream, a byte stream or the raw body, and nothing else of the request ([infrastructure/file-storage.md](infrastructure/file-storage.md), [integrations/webhooks-inbound.md](integrations/webhooks-inbound.md)) |

## Response helpers (the only output path)

| Case | Helper | Status | Envelope |
|---|---|---|---|
| Single resource | `success(dto, meta?)` | 200 | `{ data }` |
| Created | `created(dto)` | 201 | `{ data }` |
| No body | `return;` with `@HttpCode(204)` | 204 | none |
| Offset list | `paginated({ data, page, limit, total })` | 200 | `{ data, meta: { pagination } }` |
| Cursor list | `cursorPage({ data, next })` | 200 | `{ data, meta: { cursor } }` |

The helper RETURNS the envelope; the handler returns it; the status comes from `@HttpCode`, because Nest answers POST with 201 by default ([standards/response-format.md](standards/response-format.md)).

## Rules

1. HARD RULE: a controller never injects `PrismaService`, a repository, `#infra/*` or another module's service: only its own module's service(s).
2. The mapper runs in the controller; services return rows.
3. Every handler declares its access marker and `@Returns`; the boot check enforces both ([backend/routing-and-validation.md](backend/routing-and-validation.md)).
4. A controller never reads a header, cookie or query string by hand.
5. Role names never appear in a handler; field-level gating uses `ctx.actor.permissions.has(key)`.
6. No `reply.status(…)`, no `throw new HttpException(…)`; errors are `Errors.*` thrown by services.

## Anti-patterns

- `@Body() body: CreateDto`: no DTO classes, no class-validator; Zod through `@Validated`.
- `return { data: row }`: raw row, raw envelope. Use the mapper and the helper.
- `@Res()` without `passthrough` on a JSON route: Nest stops serialising and the request hangs.
- `this.prisma.db.contact.findMany(…)` inside a controller.
- A second service call in one handler "to save a round trip": compose in the service.

See also: [backend/routing-and-validation.md](backend/routing-and-validation.md) · [backend/services.md](backend/services.md) · [backend/mappers.md](backend/mappers.md) · [backend/middlewares.md](backend/middlewares.md) · [standards/response-format.md](standards/response-format.md) · [standards/validation.md](standards/validation.md) · [standards/error-handling.md](standards/error-handling.md)

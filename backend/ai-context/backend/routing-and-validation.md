# Routing and validation

Routes are declared with Nest decorators on `@Controller()` classes: there are no route files and no router-level chains. Cross-cutting checks run as global guards and interceptors ([middlewares.md](middlewares.md)); input is parsed by `@Validated` parameters ([../standards/validation.md](../standards/validation.md)).

## Controllers are the route files

- `api` role: `app.setGlobalPrefix("/api/v1", { exclude: ["health", "ready", "metrics"] })`. Paths are resource-first: `@Controller("tasks")`.

HARD RULE: a route without `@Returns` does not exist: it is absent from `openapi/openapi.json`, clients cannot type it, and the boot check below fails ([../standards/openapi.md](../standards/openapi.md)).

## Decorator order per handler

Top-down, the stack reads as the request's journey. Keep this order on every handler:

```ts
@Controller("tasks")
export class TaskController {
  constructor(private readonly service: TaskService) {}

  @Post()                                       // 1. verb + sub-path
  @RequirePermission(PERMS.TASK_WRITE)     // 2. exactly one of @Public, @Authenticated, @RequirePermission
  @HttpCode(201)                                // 3. explicit status: never rely on the default
  @Returns(taskDetailSchema, { status: 201 })  // 4. response contract → OpenAPI
  @Idempotent()                                 // 5. @Idempotent, @Audit, @RateLimit when the route needs them
  async create(
    @Validated(createTaskSchema) body: CreateTaskInput,   // 6. inputs: params, query, body
    @Ctx() ctx: RequestContext,                 // 7. context LAST
  ) {
    return created(taskMapper.toDetail(await this.service.create(body, ctx)));
  }
}
```

| Decorator | Source | Normative doc |
|---|---|---|
| `@Public()`, `@Authenticated()`, `@RequirePermission(key)`, `@RateLimit(name)` and the step-up marker | `#core/security/decorators.js` | [../security/auth.md](../security/auth.md) · `security/rbac.md` · [../security/rate-limit.md](../security/rate-limit.md) |
| `@Returns(schema \| null, { status? })` | `#core/http/returns.decorator.js` | [../standards/openapi.md](../standards/openapi.md) |
| `@Idempotent()`, `@Audit({ action, entity, entityIdFrom })` | `#core/interceptors/decorators.js` | [../standards/idempotency.md](../standards/idempotency.md) · `security/audit-and-reauth.md` |
| `@Validated(schema, "body" \| "query" \| "params")` | `#core/validation/validated.decorator.js` | [../standards/validation.md](../standards/validation.md) |
| `@Ctx()`, `@CurrentActor()` | `#core/context/ctx.decorator.js` | [controllers.md](controllers.md) |

- `@Authenticated()` (credential required, no key) is allowed only on the self-service routes every signed-in person needs: their session, profile, devices, inbox and the realtime stream. Any other route names a key.
- `@Public()` routes: sign-in, refresh, password reset, invite acceptance, inbound webhooks, any public intake, and the probes outside the prefix. Each prefixed one carries an explicit `@RateLimit`.

## Route order

- Inside a controller, static segments come BEFORE parameterised ones: `export` before `:id`.

## Fail-closed boot check (`check:endpoint-coverage`)

`assertEndpointCoverage(app)` runs in `buildApp()` of `src/main.ts`, after `app.init()` and before `app.listen()`, so the entry, every test that builds the app and `npm run check:endpoint-coverage` in the `verify` chain all meet it. The code: [../examples/core-modules/route-contract.md](../examples/core-modules/route-contract.md). It walks the route table and fails the process when any route under the prefix:

1. carries none, or more than one, of `@Public()`, `@Authenticated()`, `@RequirePermission(key)`;
2. names a key absent from the permission catalog;
3. has no `@Returns`;
4. is `@Public()` without an explicit `@RateLimit`;

It also refuses a registered guard list that differs from `API_GUARD_CHAIN`, and a Fastify route that no controller declared: a route added with `fastify.get(…)` carries no marker at all.

HARD RULE: a route that fails the check never serves a request: the process does not start.

A check only `openapi:export` runs is not this check: the export refused routes the process went on serving, and nothing failed until a review read `main.ts`. The fence boots the real entry over a violating route and asserts it never listens ([../development/fence-tests.md](../development/fence-tests.md)).

## Schemas

- `src/modules/<domain>/<domain>.schema.ts` holds the Zod input schemas and their inferred types (`export type CreateTaskInput = z.infer<typeof createTaskSchema>`). Response schemas live in `<domain>.mapper.ts` ([mappers.md](mappers.md)).
- Bodies are `z.strictObject()`: unknown keys rejected. Query parts come from `zListQuery` ([../standards/list-query-contract.md](../standards/list-query-contract.md)); params from `zIdParams`.
- Shared rules come from `#core/validation/rules.js`, never re-implemented inline.
- A failed parse becomes `400 VALIDATION_ERROR` with `details` from `flattenIssues`, full dotted paths ([../standards/error-handling.md](../standards/error-handling.md)).

## Anti-patterns

- `@Body()`, `@Query()`, `@Param()` anywhere; `@Req()` or `@Res()` outside the sanctioned table in [controllers.md](controllers.md).
- A handler without `@Returns`, or a `POST` without `@HttpCode`.
- A parameterised route declared above a static sibling in the same controller.
- `@Public()` on a staff route "to test quickly"; `@Authenticated()` outside the self-service list.

See also: [controllers.md](controllers.md) · [middlewares.md](middlewares.md) · [../standards/validation.md](../standards/validation.md) · [../standards/openapi.md](../standards/openapi.md) · [../standards/idempotency.md](../standards/idempotency.md) · [../security/rate-limit.md](../security/rate-limit.md) · [../architecture/request-flow.md](../architecture/request-flow.md)

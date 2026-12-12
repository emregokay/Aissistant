# Architecture

Planlayıcı: Single-user personal weekly planner: time blocks (plan vs done), tasks and projects, a university course, a gym log with progression, nutrition and notes..

Architecture style: **modular-monolith**, chosen at init. Auth: JWT access and refresh ([../security/session-variants.md](../security/session-variants.md)). This doc defines the invariant layer contract; the section directly below shows how that contract maps to folders in the chosen style.

## The chosen style: modular monolith

One deployable; one Nest module per domain, with its layers beside each other, plus a fence: a module has one public surface.

```text
src/modules/<domain>/
  index.ts               # public API: exports the module class and public service types ONLY
  <domain>.module.ts   <domain>.controller.ts   <domain>.service.ts
  <domain>.repository.ts   <domain>.mapper.ts   <domain>.schema.ts
```

- HARD RULE: no cross-module deep imports. `#modules/orders/index.js` is the ONLY
  legal import surface; importing `#modules/orders/orders.repository.js` from another
  module is a lint error. Write it with the `regex` form:
  `patterns: [{ regex: "^#modules/[^/]+/(?!index\\.js$).+" }]`, never with `group`: `group`
  entries are gitignore-style, and a pattern that starts with `#` is read as a COMMENT and
  silently matches nothing. A negative test (a deliberate deep import must fail lint) proves
  the fence fires.
- Cross-module calls inject the other module's exported service, never its repository, never its table.
- Shared kernel stays global: `#core/*`, `#db/*`, `#infra/*`, `#config/*`.

## Layers

```text
HTTP request
  |
  v
guards, interceptors   global, in one fixed order: backend/middlewares.md
  |
  v
controller             @Validated input + @Ctx() -> service call -> mapper -> envelope helper
  |
  v
service                business logic ONLY: timeAsync, withTx, Errors.*, outbox writes
  |       \----> integrations · jobs · #infra/cache        (side effects)
  v
repository             ALL DB access: db: DbClient as first parameter
  |
  v
PrismaService          one client -> PostgreSQL
```

## Dependency rule

Dependencies point one way: `controller → service → repository`.

| Layer | May import | Must NEVER import |
|---|---|---|
| controllers | its own service, mapper, `#core/*` decorators and helpers | repositories, `#db/*`, `#infra/*`, another module's service |
| services | own repository, other modules' `index.js`, `#infra/*`, `#db/index`, `#core/*` | controllers, `fastify`, `@prisma/client` |
| repositories | `#db/*`, `#generated/prisma/*` | services, controllers, `#infra/*` |
| mappers | domain and DTO types, pure formatters | anything with side effects |
| `#core/*` | `#config/*`, `#db/*` | `#modules/*`: the kernel binds to modules through ports |

HARD RULE: integrations are called only from services and jobs, never from controllers, repositories, guards or mappers.

HARD RULE: a service contains business logic ONLY: no HTTP shapes, no request or reply, no ORM imports, no response helpers. Signature `method(input, ctx)`.

## Layer axioms (summary: each layer's own doc is normative)

- **Controllers** are thin: `@Validated` input + `@Ctx()`, one service call, the mapper, a helper. Anything thrown reaches the filter, so no try/catch. → [../backend/controllers.md](../backend/controllers.md)
- **Services** wrap logic in `timeAsync`, throw only `Errors.*`, own transaction boundaries via `withTx`. → [../backend/services.md](../backend/services.md)
- **Repositories** own ALL DB access; `db: DbClient` first makes every query tx-injectable. → [../backend/repositories.md](../backend/repositories.md)
- **Mappers** export explicit DTOs; `publicId` is exposed as `id`; secrets stripped. → [../backend/mappers.md](../backend/mappers.md)
- **Providers** are stateless `@Injectable()` singletons. → [dependency-injection-and-singletons.md](dependency-injection-and-singletons.md)

## What this backend does NOT have

Agents MUST NOT assume infrastructure that is absent. Removing an item is an architecture decision recorded here in the same change, not a silent doc edit.

- No GraphQL: REST only, under `/api/v1`.
- No Kubernetes: Docker-based single-host deploy ([../operations/docker.md](../operations/docker.md)).
- No microservices: one deployable. Process roles are in-repo (`architecture/process-roles.md`).
- No message broker, no queue and no scheduler yet: Redis is cache and rate-limit only.
- No web frontend, no admin surface, no RBAC: one user per account, the mobile app is the only client.
- No multi-tenancy, no payments, no realtime channel; sync is pull/push from the mobile outbox.
- No gRPC, no server-side rendering, no separate read database.

## Anti-patterns

- A controller importing a repository or `#db/*`.
- Business rules in controllers, repositories or guards.
- `#integrations/*` imported from a controller or a guard.
- Introducing anything from the "does NOT have" list without updating this doc and the INDEX in the same change.
- Restating layer rules in feature docs: link here instead.

See also: [nestjs-mapping.md](nestjs-mapping.md) · [request-flow.md](request-flow.md) · [folder-structure.md](folder-structure.md) · [../PROJECT_MAP.md](../PROJECT_MAP.md)

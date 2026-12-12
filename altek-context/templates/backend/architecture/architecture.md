# Architecture

{{PROJECT_NAME}}: {{ONE_LINE_DESCRIPTION}}.

Architecture style: **{{ARCH_STYLE}}**, chosen at init.<!-- IF:auth.enabled --> Auth: <!-- IF:not auth.session_model=server_session -->JWT access and refresh<!-- /IF --><!-- IF:auth.session_model=server_session -->a server-side session<!-- /IF --> ([security/session-variants.md](security/session-variants.md)).<!-- /IF --> This doc defines the invariant layer contract; the section directly below shows how that contract maps to folders in the chosen style.

<!-- GENERATOR: insert the chosen style's summary + folder mapping from the template's
architecture-styles.md here; discard the other three styles and this comment.
architecture-styles.md itself is template-only and is never emitted. -->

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
PrismaService          one client -> {{DB_ENGINE}}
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

- **Controllers** are thin: `@Validated` input + `@Ctx()`, one service call, the mapper, a helper. Anything thrown reaches the filter, so no try/catch. → [backend/controllers.md](backend/controllers.md)
- **Services** wrap logic in `timeAsync`, throw only `Errors.*`, own transaction boundaries via `withTx`. → [backend/services.md](backend/services.md)
- **Repositories** own ALL DB access; `db: DbClient` first makes every query tx-injectable. → [backend/repositories.md](backend/repositories.md)
- **Mappers** export explicit DTOs; `{{PUBLIC_ID_FIELD}}` is exposed as `id`; secrets stripped. → [backend/mappers.md](backend/mappers.md)
- **Providers** are stateless `@Injectable()` singletons. → [architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md)

<!-- IF:backend.multi_process -->
## Process roles

`{{PROCESS_TOPOLOGY}}`, one codebase, one entry `{{ENTRY_FILE}}`; `PROCESS_ROLE` picks the root module ([architecture/process-roles.md](architecture/process-roles.md)).
<!-- /IF -->

## What this backend does NOT have

Agents MUST NOT assume infrastructure that is absent. Removing an item is an architecture decision recorded here in the same change, not a silent doc edit.

<!-- GENERATOR: fill from the interview; delete bullets that do not apply, add ones that do. -->
- No GraphQL: REST only, under `{{API_BASE}}{{API_VERSION_PREFIX}}`.
- No Kubernetes: Docker-based single-host deploy ([operations/docker.md](operations/docker.md)).
- No microservices: one deployable. Process roles are in-repo ([architecture/process-roles.md](architecture/process-roles.md)).
- No message broker beyond Redis and BullMQ.
- No gRPC, no server-side rendering, no separate read database.

## Anti-patterns

- A controller importing a repository or `#db/*`.
- Business rules in controllers, repositories or guards.
- `#integrations/*` imported from a controller or a guard.
- Introducing anything from the "does NOT have" list without updating this doc and the INDEX in the same change.
- Restating layer rules in feature docs: link here instead.

See also: [architecture/nestjs-mapping.md](architecture/nestjs-mapping.md) · [architecture/request-flow.md](architecture/request-flow.md) · [architecture/folder-structure.md](architecture/folder-structure.md) · [architecture/multi-tenancy.md](architecture/multi-tenancy.md) · [PROJECT_MAP.md](PROJECT_MAP.md)

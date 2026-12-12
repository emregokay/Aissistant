# Architecture

{{PROJECT_NAME}} — {{ONE_LINE_DESCRIPTION}}.

Architecture style: **{{ARCH_STYLE}}** — chosen at init. This doc defines the
invariant layer contract; the section directly below shows how that contract maps to
folders in the chosen style.

<!-- GENERATOR: insert the chosen style's summary + folder mapping from the template's
architecture-styles.md here; discard the other three styles and this comment.
architecture-styles.md itself is template-only and is never emitted. -->

## Layers

```text
HTTP request
  |
  v
routes/          paths + middleware chain wiring — zero logic
  |
  v
controllers/     req.validated + req.context -> service call -> mapper -> response helper
  |
  v
services/        business logic ONLY — timeAsync, withTx, Errors.*, outbox writes
  |       \----> integrations/ · jobs/ · #infra/cache        (side effects)
  v
repositories/    ALL DB access — db: DbClient as first parameter
  |
  v
#db/client       module-singleton PrismaClient -> {{DB_ENGINE}}
```

## Dependency rule

Dependencies point one way: `routes → controllers → services → repositories`.

| Layer | May import | Must NEVER import |
|---|---|---|
| routes | controllers, `#core/middleware/*`, `#validations/*` | services, repositories, `#db/*` |
| controllers | services, mappers, `#core/http/response`, `#core/errors` | repositories, `#db/*`, `#integrations/*` |
| services | repositories, `#integrations/*`, `#infra/*`, `#db/client` (`db` handle), `#db/tx`, `#core/*` | controllers, `express`, `@prisma/client` |
| repositories | `#db/*` (types, shared filters) | services, controllers, `#integrations/*`, `#infra/*` |
| mappers | domain/DTO types, pure formatters | anything with side effects |

HARD RULE: integrations are called only from services and jobs — never from
controllers, repositories, middleware, or mappers.

HARD RULE: a service contains business logic ONLY — no HTTP shapes, no `req`, no ORM
imports, no response helpers. Signature `method(input, ctx)`.

## Layer axioms (summary — each layer's own doc is normative)

- **Controllers** are thin: extract `req.validated` + `req.context`, call the service,
  apply the mapper, respond via helpers. Express 5 auto-forwards rejected promises —
  no try/catch boilerplate. → [backend/controllers.md](backend/controllers.md)
- **Services** wrap logic in `timeAsync`, throw only `Errors.*`, own transaction
  boundaries via `withTx`. → [backend/services.md](backend/services.md)
- **Repositories** own ALL DB access; `db: DbClient` first param makes every query
  tx-injectable. → [backend/repositories.md](backend/repositories.md)
- **Mappers** export explicit DTO interfaces; `{{PUBLIC_ID_FIELD}}` is exposed as
  `id`; secrets stripped. → [backend/mappers.md](backend/mappers.md)
- **Singletons**: services and repositories are stateless exported const objects —
  Node's module cache is the registry. Construction seams and the rare DI-container
  escape hatch: [architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md).

## What this backend does NOT have

Agents MUST NOT assume infrastructure that is absent. This list is filled from
discovery at generation time. Removing an item is an architecture decision recorded
here in the same change — not a silent doc edit.

<!-- GENERATOR: fill from discovery; delete bullets that do not apply, add ones that do. -->
- No GraphQL — REST only, under `{{API_BASE}}{{API_VERSION_PREFIX}}`.
- No Kubernetes — Docker-based single-host deploy ([operations/docker.md](operations/docker.md)).
- No microservices — one deployable.
<!-- IF:backend.multi_process -->
  Process roles are in-repo ([architecture/process-roles.md](architecture/process-roles.md)).
<!-- /IF -->
- No message broker beyond Redis/BullMQ — no Kafka, no RabbitMQ.
- No gRPC, no server-side rendering, no separate read database.

## Anti-patterns

- A controller importing a repository or `#db/*` — layer skip; greppable as
  `#repositories/` inside `src/controllers/`.
- Business rules in controllers, repositories, or middleware.
- `#integrations/*` imported from a controller or middleware.
- Introducing anything from the "does NOT have" list without updating this doc and the
  INDEX in the same change.
- Restating layer rules in feature docs — link here instead (one normative home).

See also: [architecture/request-flow.md](architecture/request-flow.md), [architecture/folder-structure.md](architecture/folder-structure.md),
[architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md),
[architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md),
<!-- IF:backend.multi_process -->
[architecture/process-roles.md](architecture/process-roles.md),
<!-- /IF -->
[backend/services.md](backend/services.md), [development/feature-checklist.md](development/feature-checklist.md)

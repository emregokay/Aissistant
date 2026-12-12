# Folder structure

Quick layer-to-folder reference. The detailed directory map and domain inventory live
in [PROJECT_MAP.md](PROJECT_MAP.md) — when the structure changes, update
PROJECT_MAP.md first; this file only summarizes the layer contract.

## Layer rules (layer-first — the default layout)

| Layer | Folder | Responsibility |
|---|---|---|
| Route | `src/routes/{{API_VERSION_PREFIX}}/` | HTTP paths, middleware chain, controller wiring — no logic |
| Controller | `src/controllers/` | `req.validated` + `req.context` → service → mapper → response helper |
| Service | `src/services/` | Business logic ONLY; transactions, orchestration, outbox writes |
| Repository | `src/repositories/` | ORM/DB queries only; `db: DbClient` first param |
| Mapper | `src/mappers/` | Domain entity → explicit `XxxResponseDto` |
| Validation | `src/validations/` | Zod schemas + shared rules (`#validations/rules`) |
| Middleware | `src/core/middleware/` | validate, auth, csrf, rate limit, idempotency, context |
| Core | `src/core/` | Cross-cutting: errors, response helpers, logging, context, hash |
| Config | `src/config/` | `env.ts` — the ONLY `process.env` reader; config registry |
| DB plumbing | `src/db/` | `client.ts` (singleton), `tx.ts`, locks, shared filters |
| Integration | `src/integrations/` | External API clients — one folder per provider |
| Jobs | `src/jobs/` | Scheduled job handlers + registry, where the project has them |
| Queues | `src/queues/` | BullMQ queues + workers, where the project has them |
| Infra | `src/infra/` | Cache facade, realtime, file storage |
| Events | `src/events/` | Domain event definitions + outbox dispatcher |
| API docs | `src/docs/` | OpenAPI registry + per-route registrations |
| Tests | `tests/` | Vitest + Supertest suites, factories, Testcontainers setup |
| OpenAPI artifact | `openapi/` | Committed `openapi.json` — CI-regenerated, diff-checked |

<!-- GENERATOR: keep this section only when {{ARCH_STYLE}} is modular-monolith;
delete it (and this comment) otherwise. -->
## Module-first layout (modular monolith)

Domain code lives in `src/modules/<domain>/` with `index.ts` as the ONLY public import
surface; layers keep the same responsibilities as the table above. Shared kernel stays
global (`src/core/`, `src/db/`, `src/infra/`, `src/config/`, `src/events/`).

```text
src/modules/<domain>/
  index.ts   <domain>.controller.ts   <domain>.service.ts   <domain>.repository.ts
  <domain>.mapper.ts   <domain>.schema.ts   <domain>.routes.ts
```

HARD RULE: no cross-module deep imports — other modules import `#modules/<domain>/index.js` only.

## Import aliases

Defined in `package.json` `imports` (dev → `src`, prod → `dist`; specifiers end `.js`).
> Template note (delete on generation): confirm the real table against the repository.

| Alias | Target | Alias | Target |
|---|---|---|---|
| `#core/*` | `src/core/*` | `#validations/*` | `src/validations/*` |
| `#config/*` | `src/config/*` | `#infra/*` | `src/infra/*` |
| `#db/*` | `src/db/*` | `#jobs/*` | `src/jobs/*` |
| `#services/*` | `src/services/*` | `#integrations/*` | `src/integrations/*` |
| `#repositories/*` | `src/repositories/*` | | |

## Where does a new file go?

- Public endpoint → `src/routes/{{API_VERSION_PREFIX}}/<domain>.routes.ts` +
  `src/controllers/<domain>.controller.ts`
<!-- IF:auth.admin_surface -->
- Admin endpoint → `src/routes/{{API_VERSION_PREFIX}}{{ADMIN_PREFIX}}/<domain>.routes.ts`
<!-- /IF -->
- Zod schemas / DTO input types → `src/validations/<domain>.schema.ts`
- OpenAPI registration → `src/docs/` registry ([standards/openapi.md](standards/openapi.md))
<!-- IF:modules.jobs -->
- New scheduled job → `src/jobs/<domain>/` + registry entry ([jobs/scheduler.md](jobs/scheduler.md))
<!-- /IF -->
<!-- IF:modules.queues -->
- New queue worker → `src/queues/` ([queues/workers.md](queues/workers.md))
<!-- /IF -->
- New domain event → `src/events/` + outbox write in the service
  ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md))
- New env var → `src/config/env.ts` schema ([standards/configuration-and-env.md](standards/configuration-and-env.md))
- Shared pure helper → `src/core/utils/` — pure functions only, no I/O
- Test → `tests/<area>/<domain>.test.ts`; factories → `tests/factories/`

## Legacy / stub folders — warning

During discovery, flag folders that exist but are empty, deprecated, or
aliased-but-unused (e.g. a `#queues/*` alias with no active queue). Document them
explicitly HERE so agents neither put new code in dead directories nor assume
infrastructure that does not exist (see the "does NOT have" list in
[architecture/architecture.md](architecture/architecture.md)).

<!-- GENERATOR: list discovered dead/stub folders here, or state "None found". -->

See also: [PROJECT_MAP.md](PROJECT_MAP.md), [architecture/architecture.md](architecture/architecture.md),
[architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md),
[development/clean-code-and-structure.md](development/clean-code-and-structure.md)

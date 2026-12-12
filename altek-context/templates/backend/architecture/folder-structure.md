# Folder structure

Quick layer-to-folder reference. The detailed directory map and domain inventory live in [PROJECT_MAP.md](PROJECT_MAP.md): when the structure changes, update PROJECT_MAP.md first; this file only summarizes the contract.

## Module-first layout

Domain code lives in `src/modules/<domain>/`: a domain folder is a Nest module, whatever the style.

```text
src/modules/<domain>/
  index.ts   <domain>.module.ts   <domain>.controller.ts   <domain>.service.ts
  <domain>.repository.ts   <domain>.mapper.ts   <domain>.schema.ts
```

<!-- IF:backend.arch_style=modular-monolith -->
HARD RULE: no cross-module deep imports: `index.ts` is the only public surface, and other modules import `#modules/<domain>/index.js` only.
<!-- /IF -->

| Concern | Folder | Responsibility |
|---|---|---|
| Controller | `<domain>.controller.ts` | `@Validated` input + `@Ctx()` → service → mapper → envelope helper |
| Service | `<domain>.service.ts` | Business logic ONLY; transactions, orchestration, outbox writes |
| Repository | `<domain>.repository.ts` | ORM queries only; `db: DbClient` first param |
| Mapper | `<domain>.mapper.ts` | Row → DTO + its response schema |
| Schema | `<domain>.schema.ts` | Zod input schemas and inferred types |
| Roles | `src/roles/` | One root module per process role; composes domain modules, nothing else |
| Kernel | `src/core/` | errors, http, validation, context, security (guards, markers, masker), interceptors, logging |
| Config | `src/config/` | `env.ts`, the ONLY `process.env` reader; config registry |
| DB plumbing | `src/db/` | `prisma.service.ts` (one client), `tx.ts`, `query-utils.ts`, `tenancy.ts` |
| Constants | `src/constants/` | permission catalog, roles, cache namespaces |
| Infra | `src/infra/` | Redis, cache facade, realtime hub, file storage, mail |
| Integrations | `src/integrations/` | External API clients: one folder per provider |
| Jobs | `src/jobs/` | Scheduler + `defineJob` registry |
| Queues | `src/queues/` | BullMQ queues + workers |
| Events | `src/events/` | Outbox writer, relay, consumer registry |
| Tests | `tests/` | Vitest + `app.inject()` suites, fences, factories, Testcontainers setup |
| OpenAPI artifact | `openapi/` | Committed `openapi.json`: exported from a fresh boot, diff-checked |

## Import aliases

Defined in `package.json` `imports` (dev → `src`, prod → `dist`; specifiers end `.js`).

| Alias | Target | Alias | Target |
|---|---|---|---|
| `#core/*` | `src/core/*` | `#modules/*` | `src/modules/*` |
| `#config/*` | `src/config/*` | `#infra/*` | `src/infra/*` |
| `#db/*` | `src/db/*` | `#jobs/*` | `src/jobs/*` |
| `#constants/*` | `src/constants/*` | `#integrations/*` | `src/integrations/*` |
| `#generated/*` | `src/generated/*` | | |

## Where does a new file go?

- New endpoint → the owning module's controller; a new domain → a new `src/modules/<domain>/` and a row in [PROJECT_MAP.md](PROJECT_MAP.md)
- Staff management endpoint → `@Controller("admin/<domain>")` in the owning module
- Zod schemas, input types → `<domain>.schema.ts`
- OpenAPI contract → `@Returns` on the handler ([standards/openapi.md](standards/openapi.md))
- New scheduled job → `src/jobs/` entry + handler in the module ([jobs/scheduler.md](jobs/scheduler.md))
- New queue worker → `src/queues/` ([queues/workers.md](queues/workers.md))
- New domain event → `src/events/` + outbox write in the service ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md))
- New env var → `src/config/env.ts` schema ([standards/configuration-and-env.md](standards/configuration-and-env.md))
- Shared pure helper → `src/core/utils/`: pure functions only, no I/O
- Test → `tests/<area>/<domain>.test.ts`; factories → `tests/factories/`

## Legacy or stub folders

<!-- GENERATOR: list discovered dead or stub folders here, or state "None found". -->

See also: [PROJECT_MAP.md](PROJECT_MAP.md) · [architecture/architecture.md](architecture/architecture.md) · [architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md) · [development/clean-code-and-structure.md](development/clean-code-and-structure.md)

# Architecture styles (template-only)

HARD RULE: this file is read at init and NEVER emitted into a generated `ai-context/`.
The generator resolves `{{ARCH_STYLE}}` (interview Q4, default `layered-monolith`),
copies ONLY the chosen style's summary + mapping into `architecture.md`, and discards
the rest of this file.

All four styles keep every pinned contract unchanged: response envelope, `Errors.*`,
`validate` + `req.validated`, `RequestContext` as last `ctx` argument, repositories
with `db: DbClient` first, stateless module singletons, the feature order. A style
changes WHERE code lives — never WHAT a layer may do.

## 1. layered-monolith (default)

The baseline every other doc in this kit assumes. One deployable; one folder per layer.

- `src/routes/`, `src/controllers/`, `src/services/`, `src/repositories/`,
  `src/mappers/`, `src/validations/` — cross-cutting in `src/core/`, data plumbing in `src/db/`.
- Cheapest to navigate, generate, and onboard. Pick this when in doubt.

## 2. modular-monolith

One deployable; one folder per DOMAIN, layers nested inside each module.

```text
src/modules/<domain>/
  index.ts               # public API — exports the service + public types ONLY
  <domain>.controller.ts
  <domain>.service.ts
  <domain>.repository.ts
  <domain>.mapper.ts
  <domain>.schema.ts
  <domain>.routes.ts
```

- HARD RULE: no cross-module deep imports. `#modules/orders/index.js` is the ONLY
  legal import surface; importing `#modules/orders/orders.repository.js` from another
  module is a lint error. Write it with the `regex` form —
  `patterns: [{ regex: "^#modules/[^/]+/(?!index\\.js$).+" }]` — never with `group`: `group`
  entries are gitignore-style, and a pattern that starts with `#` is read as a COMMENT and
  silently matches nothing. A negative test (a deliberate deep import must fail lint) proves
  the fence fires.
- Cross-module calls go service → other module's public service, never repo-to-repo.
- Shared kernel stays global: `#core/*`, `#db/*`, `#infra/*`, `#config/*`.

## 3. hexagonal (ports & adapters)

Services are use-cases behind ports; repositories and integrations are adapters.

| Hexagon term | Folder | Notes |
|---|---|---|
| Use-case | `src/services/` | contracts unchanged: `method(input, ctx)`, `timeAsync`, `Errors.*` |
| Port (interface) | `src/services/ports/` | plain TS interfaces, e.g. `ItemStorePort`, `PaymentPort` |
| Driven adapter — DB | `src/repositories/` | implements a store port; still `db: DbClient` first |
| Driven adapter — external | `src/integrations/` | implements provider ports |
| Driving adapter — HTTP | `src/routes/` + `src/controllers/` | thin as ever |
| Wiring | `src/composition.ts` | `makeXService(deps)` factories bind adapters to ports |

- Services import PORTS, never adapters; `src/composition.ts` is the only file where
  both sides meet (see [architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md)).

## 4. cqrs-lite

Write and read paths split inside the service layer; everything else stays layered.

- `src/services/<domain>/commands/*.ts` — writes: `withTx`, outbox rows, `Errors.*`.
- `src/services/<domain>/queries/*.ts` — reads: no transactions, cache-friendly.
- Repositories may split: `<domain>.repository.ts` (writes) + `<domain>.queries.ts`
  (read models, heavy joins).
- Mappers live on the QUERY side; commands return ids / minimal state.
- Same envelope and DTO contracts — clients cannot tell the style is CQRS.
- No event sourcing, no separate read database — that is beyond "lite", out of scope.

## Invariant contracts across styles

| Contract | layered | modular | hexagonal | cqrs-lite |
|---|---|---|---|---|
| Controller (thin) | `src/controllers/` | `src/modules/<d>/` | driving adapter in `src/controllers/` | `src/controllers/` |
| Service `method(input, ctx)` | `src/services/` | `src/modules/<d>/` | use-case behind port | `commands/` + `queries/` |
| Repository (`db: DbClient` first) | `src/repositories/` | `src/modules/<d>/` | driven adapter | `.repository.ts` + `.queries.ts` |
| Mapper (explicit DTO) | `src/mappers/` | `src/modules/<d>/` | beside use-cases | query side only |
| Zod schemas | `src/validations/` | `<d>.schema.ts` in module | `src/validations/` | `src/validations/` |
| `#core/*` / `#db/*` / `#infra/*` | shared | shared kernel — never per-module | shared | shared |

## Decision heuristic

| Signal | Pick |
|---|---|
| 1–3 devs, ≤7 domains, CRUD-dominant | layered-monolith |
| ≥8 domains OR ≥2 teams owning separate domains | modular-monolith |
| Provider churn: integrations you must swap/fake often; long-lived core domain | hexagonal |
| Reads and writes diverge hard (reporting, feeds) OR event-heavy write side | cqrs-lite |

Tie-breaker: choose the leftmost (simplest) style that fits. Never pick a style for a
problem the project does not have yet.

HARD RULE: switching styles after generation is a documented migration — decision
record + folder moves + `architecture.md`/`folder-structure.md`/PROJECT_MAP/INDEX
updated in one change. Two styles coexisting in `src/` is drift, not transition.

See also: [architecture/architecture.md](architecture/architecture.md), [architecture/folder-structure.md](architecture/folder-structure.md),
[architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md)

# Architecture styles (template-only)

HARD RULE: this file is read at init and NEVER emitted into a generated `ai-context/`.
The generator resolves `{{ARCH_STYLE}}` (interview Q4, default `layered-monolith`),
copies ONLY the chosen style's summary + mapping into `architecture.md`, and discards
the rest of this file.

All four styles keep every pinned contract unchanged: response envelope, `Errors.*`, `@Validated`,
`RequestContext` as last `ctx` argument, repositories with `db: DbClient` first, stateless `@Injectable()`
providers, the feature order. A domain folder is a Nest module in all of them. A style changes what may
reach what, and where a file sits inside the module: never WHAT a layer may do.

## 1. layered-monolith (default)

One deployable; one Nest module per domain, with its layers beside each other. A module may import any other module and inject its exported providers.

```text
src/modules/<domain>/
  <domain>.module.ts   <domain>.controller.ts   <domain>.service.ts
  <domain>.repository.ts   <domain>.mapper.ts   <domain>.schema.ts
```

- Cross-cutting in `src/core/`, data plumbing in `src/db/`.
- Cheapest to navigate, generate, and onboard. Pick this when in doubt.

## 2. modular-monolith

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

## 3. hexagonal (ports & adapters)

Services are use-cases behind ports; repositories and integrations are adapters.

| Hexagon term | Where | Notes |
|---|---|---|
| Use-case | `<domain>.service.ts` | contracts unchanged: `method(input, ctx)`, `timeAsync`, `Errors.*` |
| Port (interface + token) | `<domain>.ports.ts` | a TS interface and a `Symbol`, e.g. `ITEM_STORE`, `PAYMENT_PORT` |
| Driven adapter, DB | `<domain>.repository.ts` | implements a store port; still `db: DbClient` first |
| Driven adapter, external | `src/integrations/` | implements provider ports |
| Driving adapter, HTTP | `<domain>.controller.ts` | thin as ever |
| Wiring | `<domain>.module.ts` | `{ provide: ITEM_STORE, useExisting: ItemRepository }` |

- Services inject PORTS through their token, never adapters; the module is the only place both sides meet ([architecture/dependency-injection-and-singletons.md](architecture/dependency-injection-and-singletons.md)).

## 4. cqrs-lite

Write and read paths split inside the module; everything else stays layered.

- `src/modules/<domain>/commands/*.ts`: writes: `withTx`, outbox rows, `Errors.*`.
- `src/modules/<domain>/queries/*.ts`: reads: no transactions, cache-friendly.
- Repositories may split: `<domain>.repository.ts` (writes) + `<domain>.queries.ts` (read models, heavy joins).
- Mappers live on the QUERY side; commands return ids or minimal state.
- Same envelope and DTO contracts: clients cannot tell the style is CQRS.
- No event sourcing, no separate read database: that is beyond "lite", out of scope.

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

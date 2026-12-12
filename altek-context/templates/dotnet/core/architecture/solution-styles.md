# Solution styles (template-only)

HARD RULE: this file is read at init and NEVER emitted into a generated `ai-context/`. The generator
resolves `{{DOTNET_LAYOUT}}` (discovery or interview; default `clean` for `engine`, `vertical-slice` for
`service`), copies ONLY the chosen style's section and its column of the mapping table into
[architecture/architecture.md](architecture/architecture.md) §1, and discards the rest of this file.

Every style keeps the architecture.md §2 contract: Host → adapters → Application → Domain, ports in
Application, composition root in Host `Program.cs`, `Result` codes, options validated on start,
`TimeProvider`, the architecture-test project. A style changes WHERE code lives — never WHAT a layer may do.

## 1. clean (default for `engine`)

One project per layer plus one project per external-system family.

- Projects: `{{ROOT_NAMESPACE}}.Domain` · `.Application` · `.Infrastructure` · `.Adapters.<Vendor>` · `.Host`.
- Application folders are subsystems (`Orders/`, `Risk/`, `MarketData/`); ports in `Application/Ports/`.
- A new external system = a new `Adapters.<Vendor>` project referencing Application only; Application
  and Domain are untouched. The paper/simulation twin is its own project behind the same port.

## 2. vertical-slice (default for `service`)

Application is organised by use case, not by service class; every slice owns its request, handler,
validator and response. Project references stay the build-time gate, so the slice spans two projects.

```text
src/{{ROOT_NAMESPACE}}.Application/Features/<Area>/<UseCase>/
  <UseCase>Command.cs  <UseCase>Handler.cs  <UseCase>Validator.cs  <UseCase>Response.cs
src/{{ROOT_NAMESPACE}}.Host/Endpoints/<Area>/<UseCase>Endpoint.cs  <UseCase>Request.cs  # ≤ 30 lines
```

- Projects: `Domain` · `Application` · `Infrastructure` · `Host`; no `*Service` classes — the handler is
  the use case; ports an area needs sit in `Features/<Area>/Ports/`.
- The bound `<UseCase>Request` record stays in Host (`AddValidation()` covers only the calling assembly)
  and maps via `ToCommand()`; `<UseCase>Validator` holds the state rules, the endpoint holds no logic.
- Shared code moves to `Application/Shared/` only when ≥ 3 slices contain it; domain rules move to Domain.

HARD RULE: a slice namespace (`*.Features.<Area>.<UseCase>`) never depends on another slice's namespace;
arch rule 8 `SliceIsolation` joins rules 1–7 of the architecture-test project.

## 3. modular-monolith

One deployable, one module per bounded context, slices inside each module.

- `src/Modules/<Module>/{{ROOT_NAMESPACE}}.Modules.<Module>` (types `internal`, `InternalsVisibleTo` its
  own tests only) + `{{ROOT_NAMESPACE}}.Modules.<Module>.Contracts` (public commands, queries, events, DTOs).
- Module folders `Domain/`, `Features/`, `Ports/`, `Infrastructure/`; layer edges tested at namespace level.
- Host references every module's `Add<Module>Module()`; a module references only other modules' `.Contracts`.
- One database schema per module; a module never reads another module's tables. Cross-module writes go
  through integration events published via an outbox; synchronous calls only through Contracts.

HARD RULE: no project references another module's implementation project; arch rule `ModuleIsolation`.

## 4. minimal-layered

- Two projects for prototypes and internal tools: `{{ROOT_NAMESPACE}}.Domain` + `{{ROOT_NAMESPACE}}.Host`;
  Host holds `Endpoints/`, `Features/`, `Ports/` and `Infrastructure/` folders in place of projects.
- Layer edges hold at namespace level (no `Features` → `Infrastructure` edge), same ArchUnitNET rules.
- Upgrade trigger: > 10 endpoints, a second external system, or a second team → migrate to
  `vertical-slice` (service) or `clean` (engine) as a documented migration.

## Decision table

| Signal | Pick |
|---|---|
| `engine` profile; rich domain; ≥ 2 external systems to swap or fake (venues, feeds, stores) | `clean` |
| `service` profile; request-centric API; one bounded context; 1–2 teams | `vertical-slice` |
| ≥ 2 bounded contexts with separate data, or ≥ 2 teams owning separate areas | `modular-monolith` |
| prototype or internal tool; < 10 endpoints; no external system beyond one database | `minimal-layered` |
| several rows match | the simplest style that fits; microservices are never the starting point |

## Mapping

`<M>` = `{{ROOT_NAMESPACE}}.Modules.<Module>`; `<UC>` = `<UseCase>`; slice paths are inside `.Application`.

| Contract | clean | vertical-slice | modular-monolith | minimal-layered |
|---|---|---|---|---|
| Domain types | `.Domain` | `.Domain` | `<M>/Domain/` | `.Domain` |
| Use cases | `.Application/<Subsystem>/` | `Features/<Area>/<UC>/` | `<M>/Features/` | `Host/Features/` |
| Ports | `.Application/Ports/` | `Features/<Area>/Ports/` | `<M>/Ports/` | `Host/Ports/` |
| Adapters | `.Infrastructure`, `.Adapters.*` | same | `<M>/Infrastructure/` | `Host/Infrastructure/` |
| Public surface | ports | `Host/Endpoints/<Area>/` | `<M>.Contracts` | `Host/Endpoints/` |
| Composition root | `Host/Program.cs` | same | same + `Add<M>Module()` | same |
| Arch rules | rules 1–7 | + `SliceIsolation` | + `ModuleIsolation` | rules 1–7 by namespace |

HARD RULE: switching styles after generation is a documented migration — ADR + project moves +
`architecture.md`, `project-structure.md`, `PROJECT_MAP.md` and `INDEX.md` updated in one change. Two
styles coexisting under `src/` is drift, not transition.

## Sources

- Jimmy Bogard, vertical slice architecture — https://www.jimmybogard.com/vertical-slice-architecture/
- Milan Jovanović, what is a modular monolith —
  https://www.milanjovanovic.tech/blog/what-is-a-modular-monolith
- Milan Jovanović, architecture tests —
  https://www.milanjovanovic.tech/blog/enforcing-software-architecture-with-architecture-tests
- ArchUnitNET — https://github.com/TNG/ArchUnitNET

See also: [architecture/architecture.md](architecture/architecture.md) ·
[architecture/project-structure.md](architecture/project-structure.md) ·
[quality/testing-integration.md](quality/testing-integration.md)

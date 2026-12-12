# Architecture

Records the solution style of {{PROJECT_NAME}}, the layer contract every style maps onto, the
dependency direction and the composition root. NOT here: folder and file layout
([architecture/project-structure.md](architecture/project-structure.md)), DI lifetimes
([standards/dependency-injection.md](standards/dependency-injection.md)), runtime pipelines (§5 links).

## 1. Architecture record

| Field | Value |
|---|---|
| Project | {{PROJECT_NAME}} — {{ONE_LINE_DESCRIPTION}} |
| Profile | `{{DOTNET_PROFILE}}` — `engine` (in-process pipeline host) or `service` (ASP.NET Core API) |
| Solution style | `{{DOTNET_LAYOUT}}` — `clean` · `vertical-slice` · `modular-monolith` · `minimal-layered` |
| Solution | `{{SOLUTION_NAME}}.slnx` · `{{ROOT_NAMESPACE}}` · `{{DOTNET_TFM}}` · C# {{CSHARP_VERSION}} |
| Style decision | ADR `docs/decisions/0001-solution-style.md` (MADR) |

Platform pins and upgrade cadence: [standards/platform-baseline.md](standards/platform-baseline.md).

<!-- GENERATOR: insert the chosen style's section and mapping column from the template's solution-styles.md
below this comment; discard the other styles and this comment. solution-styles.md is never emitted. -->

## 2. Layer contract

| Layer | Holds | May reference |
|---|---|---|
| Domain | entities, value objects, enums, domain events, `Result` + code catalog, invariants | BCL only |
| Application | use cases, stages, ports, options types, validators, state machines | Domain, abstractions |
| Adapters, Infrastructure | port implementations: DB, messaging, venues | Application, vendor SDKs |
| Host | `Program.cs`, DI composition, endpoints, hosted services, gRPC services | every project |

- Vendor names (`Npgsql`, `StackExchange.Redis`, `Confluent.Kafka`, a venue SDK) appear only in adapter
  projects and Host registration code; Application speaks in port names.
- Domain guards its invariants: state changes go through a method returning `Result`
  ([standards/error-handling.md](standards/error-handling.md)); public setters on state fields are forbidden.
- Cross-layer types (`Result`, ids, money and time primitives) live in Domain — never in `Common`/`Shared`.

HARD RULE: dependency direction is Host → adapters → Application → Domain; a forbidden edge is absent
from the `ProjectReference` graph, so `dotnet build` fails before any test runs.

HARD RULE: Domain carries zero `PackageReference`; Application references only
`Microsoft.Extensions.*.Abstractions` packages plus `Microsoft.Extensions.Options` (`IOptions<T>`,
`[OptionsValidator]` partials) — no ORM, broker client, web framework or vendor SDK.

## 3. Dependency rules enforced twice

| Gate | Mechanism | Fails when |
|---|---|---|
| Build | `ProjectReference` graph = the §2 arrow; `InternalsVisibleTo` → own tests only | forbidden edge |
| Test | `{{ROOT_NAMESPACE}}.ArchitectureTests` (ArchUnitNET 0.13.x, xUnitV3) | namespace edge or name |

| # | Rule asserted by the architecture tests (one `[Fact]` each) |
|---|---|
| 1 | Domain depends on no Application, Infrastructure, adapter or Host type |
| 2 | Application depends on no Infrastructure, adapter or Host type |
| 3 | Adapter projects do not depend on each other |
| 4 | No type outside Host depends on a Host type |
| 5 | Types depending on `IServiceCollection` reside in Host or are named `DependencyInjection` |
| 6 | Types in `*.Application.Ports` are interfaces named `I*`; `*Handler`, `*Rule`, `*Adapter` are `sealed` |
| 7 | Every `src/` project is loaded by the `ArchLoader`; a new project joins loader and rules in its PR |

```csharp
// tests/{{ROOT_NAMESPACE}}.ArchitectureTests/LayerRules.cs — contract of one rule
private static readonly Architecture Arch = new ArchLoader()
    .LoadAssemblies(DomainAssembly, ApplicationAssembly, InfrastructureAssembly, HostAssembly).Build();
[Fact]
public void Application_Dependencies_ExcludeInfrastructure() =>
    Types().That().ResideInAssembly(ApplicationAssembly)
        .Should().NotDependOnAny(Types().That().ResideInAssembly(InfrastructureAssembly))
        .Check(Arch);
```

## 4. Composition root

| Rule | Value |
|---|---|
| Root | `src/{{ROOT_NAMESPACE}}.Host/Program.cs` — the only `CreateApplicationBuilder`/`CreateBuilder` |
| Registration | one `static class DependencyInjection` per project with one `Add<Project>(…)` method |
| Call order | `AddApplication()` → `AddInfrastructure(…)` → `Add<Vendor>Adapter(…)` → `builder.AddHost()` |
| Host-only | `AddHost()` in Host `DependencyInjection.cs`: options binding, hosted services, health checks |
| Adapter selection | keyed services or a resolver registered in Host; no `switch` on config in Application |
| Construction | `new` of a service, stage or adapter only in tests, benchmarks, Host-registered factories |

HARD RULE: `services.Add*` calls exist only in Host `Program.cs` and the `DependencyInjection` classes it
calls; `IServiceProvider`, `GetService`/`GetRequiredService` in Domain or Application are forbidden.
Lifetimes and scope validation: [standards/dependency-injection.md](standards/dependency-injection.md).

## 5. Ports and adapters

| Port kind | Declared in | Interface | Implementation |
|---|---|---|---|
| Driven (outbound) | `Application/Ports/` | `I<Capability><Role>` | `<Technology><Capability><Role>` |
| Driving (inbound) | `Application/<Subsystem>/` | `I<UseCase>Service` or handler | Application |
| Test double | `tests/**/Fakes/` | — | `Fake<Capability><Role>`, hand-written |

- `<Role>` ∈ `Repository` · `Publisher` · `Adapter` · `Source`; `Port` when none fits. One port per
  capability, never per technology: `IOrderRepository` → `PostgresOrderRepository`,
  `IOrderEventPublisher` → `RedisOrderEventPublisher`.
- A simulation/paper twin implements the same port as the live adapter and is selected in Host by
  configuration; nothing behind the port can tell which one is bound.

HARD RULE: a port signature exposes only Domain/Application types — a vendor SDK type (client, DTO,
exception) in a port method or property fails review.

<!-- IF:dotnet.profile=engine -->
Engine mapping: ingress adapters write into bounded channels; Application stages own all mutable state
(one writer per state); adapters emit events and never set state
([standards/state-machines-and-results.md](standards/state-machines-and-results.md)). Stages and channel
policy: [architecture/engine-pipeline.md](architecture/engine-pipeline.md); per-event code:
[architecture/hot-path.md](architecture/hot-path.md).
<!-- /IF -->
<!-- IF:dotnet.profile=service -->
Service mapping: an endpoint is a Host adapter — bind a Host request record → `ToCommand()` → one
Application use case → map `Result` to a response; no business logic or repository call inside an
endpoint. Middleware order: [architecture/request-pipeline.md](architecture/request-pipeline.md);
response contract: [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md).
<!-- /IF -->

## 6. Absences and known deviations

<!-- GENERATOR: fill from discovery; delete bullets that do not apply; keep the table header when empty. -->
- No microservices — one deployable per Host project; modules or slices live in this solution.
- No second composition root — tests build their own graph with fakes, never a second `Program.cs`.

| Violated rule (today) | Location | Removal task / date |
|---|---|---|

Agents MUST NOT assume absent infrastructure; removing a bullet or a row is an ADR in the same change.

## Anti-patterns

- `<ProjectReference Include="..\{{ROOT_NAMESPACE}}.Infrastructure` in the Application csproj — add a port.
- `using {{ROOT_NAMESPACE}}.Infrastructure` or `using StackExchange.Redis` in Application — go through a port.
- `new OrderService(` / `new PostgresOrderRepository(` outside `tests/`, `benchmarks/`, Host factories — DI.
- `GetRequiredService<` or an `IServiceProvider` parameter in Application or Domain — constructor injection.
- `IPostgresOrderRepository`, `IRedisPublisher` — a port named after its technology; name the capability.
- `Include="NetArchTest.Rules"` — dormant since 2021; use `TngTech.ArchUnitNET`.

## Sources

- Milan Jovanović, enforcing architecture with tests —
  https://www.milanjovanovic.tech/blog/enforcing-software-architecture-with-architecture-tests
- Milan Jovanović, what is a modular monolith —
  https://www.milanjovanovic.tech/blog/what-is-a-modular-monolith
- Jimmy Bogard, vertical slice architecture — https://www.jimmybogard.com/vertical-slice-architecture/
- ArchUnitNET (TNG) — https://github.com/TNG/ArchUnitNET
- .NET dependency injection guidelines —
  https://learn.microsoft.com/en-us/dotnet/core/extensions/dependency-injection-guidelines

See also: [architecture/project-structure.md](architecture/project-structure.md) ·
[standards/dependency-injection.md](standards/dependency-injection.md) ·
[quality/testing-integration.md](quality/testing-integration.md) · [PROJECT_MAP.md](PROJECT_MAP.md)

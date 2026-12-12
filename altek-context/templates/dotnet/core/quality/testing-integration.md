# Testing (integration, snapshot, architecture, mutation)

Tests that exercise the real host, real dependencies in containers, serialized contracts, the dependency
graph and the test suite itself. It is NOT the home of the unit-test contract, stack pins and coverage gate
([quality/testing.md](quality/testing.md)), of the architecture rules the arch tests assert
([architecture/architecture.md](architecture/architecture.md) §3), of load and benchmark gates
([quality/benchmarking.md](quality/benchmarking.md)) or of the CI job order
([build/ci-pipeline.md](build/ci-pipeline.md)).

## 1. Test kinds and where they live

| Kind | Project / artifact | Tool (pin 2026-09-28) | Runs |
|---|---|---|---|
| Host-level | `{{ROOT_NAMESPACE}}.IntegrationTests` | `WebApplicationFactory` / host builder | PR |
| Real dependency | same project, collection fixtures | Testcontainers 4.15.0 + Respawn 7.0.0 | PR |
| Snapshot | unit or integration projects, `*.verified.*` files | Verify.XunitV3 / .TUnit 33.1.5 | PR |
| Architecture | `{{ROOT_NAMESPACE}}.ArchitectureTests` | TngTech.ArchUnitNET 0.13.4 + `.xUnitV3` | PR |
| Mutation | `stryker-config.json` + `dotnet stryker` local tool | Stryker.NET 5.0.0 | PR `--since`; nightly |
| Load / soak | `tests/load/k6/`, `benchmarks/{{ROOT_NAMESPACE}}.Load/` | k6 or NBomber 6.6.0 — decision in the benchmarking doc | nightly |

All test projects follow the props of [quality/testing.md](quality/testing.md) §2 and run in one
`dotnet test --solution` invocation; the integration project finishes in ≤ 10 min on a PR (template
budget) and needs a Docker socket on the runner ([build/ci-pipeline.md](build/ci-pipeline.md)).

## 2. Host-level tests

The host under test is the real composition root; a test replaces only ports that reach outside the
process (venue, payment provider, mail, third-party HTTP). Pipeline, validation, authorization, error
mapping, options validation and the DI graph stay real. The test
`ServiceProviderTests.Host_BuildsAndResolvesAllHostedServices` builds the real registrations with scope
validation on and resolves every `IHostedService`
([standards/dependency-injection.md](standards/dependency-injection.md)).

<!-- IF:dotnet.profile=service -->
| Rule | Value |
|---|---|
| Factory | `WebApplicationFactory<Program>` (Mvc.Testing 10.0.12) + `public partial class Program` |
| Replacement | `ConfigureTestServices` + `Replace(ServiceDescriptor…)` for external ports only |
| Client | `factory.CreateClient()`; authenticated calls use a test auth scheme registered in the factory |
| Assertions | status code + `ProblemDetails` body for every failure path; response DTO by snapshot (§4) |
| Database | the `{{DB_ENGINE}}` container of §3 — never `UseInMemoryDatabase`, never SQLite standing in |
<!-- IF:dotnet.grpc -->
| gRPC | `GrpcChannel.ForAddress(Server.BaseAddress, new() { HttpHandler = Server.CreateHandler() })` |
<!-- /IF -->
<!-- /IF -->
<!-- IF:dotnet.profile=engine -->
| Rule | Value |
|---|---|
| Builder | `Program.CreateBuilder(args)` returns the real host builder; `Main` adds only `Build().Run()` |
| Replacement | `TimeProvider` → `FakeTimeProvider`; execution and feed ports → paper twin or `Fake*` |
| Drive | write events to the ingress channel, `Advance` the clock, read actions from the egress channel |
| Fault modes | every failure mode of each external port; trading: reject, partial fill, duplicate fill, out-of-order fill, late ack, disconnect mid-order |
| Assertion | owner state after each mode plus the emitted semantic code; one test per mode |
| Replay | ≥ 3 journals (normal, burst, outage) through the pipeline; action-stream hash = golden hash |

Journal format and determinism prerequisites are owned by
[architecture/engine-pipeline.md](architecture/engine-pipeline.md); every production incident adds a journal.
<!-- /IF -->

HARD RULE: `ConfigureTestServices` (or the builder replacement) swaps external ports only; a test that
replaces the pipeline, a validator, the authorization policy or the database provider is a defect.

- Chaos strategies ([standards/resilience.md](standards/resilience.md), rates from `ChaosOptions`) stay off
  in PR runs, whose assertions are deterministic; the nightly load run
  ([quality/benchmarking.md](quality/benchmarking.md) §6) enables them and still meets its error threshold.

## 3. Real dependencies: Testcontainers and Respawn

| Rule | Value |
|---|---|
| Modules | `Testcontainers.PostgreSql`, `.Redis`, `.Kafka`, `.RabbitMq` — one module per dependency |
| Image | `WithImage("<engine>:<major>")` pinned to the production major; `latest` forbidden |
| Lifetime | one container per `ICollectionFixture<T>`; `IAsyncLifetime` starts and disposes it |
| Reuse | `WithReuse(true)` only on developer machines; off in CI, where the Ryuk reaper cleans up |
| Schema | production migrations (`MigrateAsync()` or the migration bundle) run once per fixture |
| Reset | `Respawner.CreateAsync(conn, options)` once per fixture; `ResetAsync(conn)` before each test |
| Isolation | tests never share rows; ids come from builders, never from hard-coded seed data |

```csharp
public sealed class ApiFactory : WebApplicationFactory<Program>, IAsyncLifetime     // contract
{
    private readonly PostgreSqlContainer _db = new PostgreSqlBuilder("postgres:17").Build();
    private Respawner _respawner = null!;

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.ConfigureAppConfiguration((_, c) => c.AddInMemoryCollection(       // last source wins
            [new("ConnectionStrings:Main", _db.GetConnectionString())]));
        builder.ConfigureTestServices(s =>
            s.Replace(ServiceDescriptor.Singleton<IPaymentPort, FakePaymentPort>()));  // external port only
    }

    public async ValueTask InitializeAsync()
    {
        await _db.StartAsync();
        await Migrations.ApplyAsync(_db.GetConnectionString());   // production migrations, once
        await using var conn = new NpgsqlConnection(_db.GetConnectionString());
        await conn.OpenAsync();
        _respawner = await Respawner.CreateAsync(conn,
            new RespawnerOptions { DbAdapter = DbAdapter.Postgres });
    }

    public async Task ResetAsync()                            // called from each test's Arrange
    {
        await using var conn = new NpgsqlConnection(_db.GetConnectionString());
        await conn.OpenAsync();
        await _respawner.ResetAsync(conn);
    }

    public override async ValueTask DisposeAsync() { await base.DisposeAsync(); await _db.DisposeAsync(); }
}
```

HARD RULE: integration tests run against the real dependency in a container; `UseInMemoryDatabase(` and a
substitute engine are forbidden.

HARD RULE: the schema is created once per fixture by the production migrations; data is reset with
Respawn, never by `EnsureCreated`, `EnsureDeleted` or re-running migrations per test.

## 4. Snapshot tests (Verify)

| Rule | Value |
|---|---|
| Package | `Verify.XunitV3` (or `Verify.TUnit`); `await Verify(result)` with the test's cancellation token |
| Files | `*.verified.*` committed; `*.received.*` git-ignored; `eol=lf` per the repo-layout doc |
| Scrubbing | ids, timestamps, machine names, versions (`ScrubInlineGuids`, `ScrubMember`) |
| Targets | OpenAPI document, `ProblemDetails` bodies, serialized events, gRPC responses, generated SQL |
| Review | a changed `.verified.` file is reviewed as a contract change and named in the PR description |
| Licence | maintenance fee for revenue-generating organisations on versions after 2026-09-01; ADR |

HARD RULE: `*.received.*` files are never committed, and a `.verified.` file is never edited by hand —
the code changes or the scrubber changes.

## 5. Architecture tests (ArchUnitNET)

- Project `tests/{{ROOT_NAMESPACE}}.ArchitectureTests`, packages `TngTech.ArchUnitNET` and
  `TngTech.ArchUnitNET.xUnitV3` (`.TUnit` for TUnit); one `[Fact]` per rule of
  [architecture/architecture.md](architecture/architecture.md) §3.
- One static `Architecture` built by `ArchLoader` over every `src/` assembly; a new project joins the loader
  and the rules in the PR that creates it.
- `NetArchTest.Rules` is forbidden ([build/dependencies-nuget.md](build/dependencies-nuget.md) §5).

HARD RULE: the architecture-test project is a required check on every PR; a failing rule is fixed in the
code, never relaxed in the test.

## 6. Mutation testing (Stryker.NET)

| `stryker-config.json` key | Value |
|---|---|
| `thresholds` | `{ "high": 80, "low": 60, "break": 60 }` — `break` is never 0 |
| `project` / `test-projects` | Domain and Application projects; their `.Tests` projects |
| `mutation-level` | `Standard` |
| `reporters` | `["markdown", "html"]` on PRs; `["dashboard"]` added on the nightly run |
| PR run | `dotnet stryker --since:main` when `src/*.Domain/**` or `src/*.Application/**` changed |
| Nightly | full run on `main`; a score below `break` fails the job and opens an issue |

## 7. Test data

- Builders per aggregate (`OrderRequestBuilder`, `AccountBuilder`) live in `Support/` of the test project
  that uses them and yield a valid object by default; a builder or fake used by ≥ 2 test projects moves to
  `{{ROOT_NAMESPACE}}.Tests.Shared` ([architecture/project-structure.md](architecture/project-structure.md)
  §2) — a test project never references another test project.
- Random values come from Bogus with `UseSeed(<constant>)`; a failure is reproducible from the printed seed.
- No production data, no customer names, no real credentials in fixtures — synthetic values only; money is
  `decimal`, time is the fixture's `FakeTimeProvider` start instant.

## Anti-patterns

- `new PostgreSqlBuilder()` — the parameterless constructor is `[Obsolete]` (CS0618); pass the image.
- `UseInMemoryDatabase(`, `UseSqlite("DataSource=:memory:"` standing in for `{{DB_ENGINE}}`.
- `EnsureCreated(` / `EnsureDeleted(` in a fixture; `MigrateAsync(` inside a test method.
- `WithReuse(true)` reaching CI; `WithImage("postgres:latest")`; a container started per test.
- `RemoveAll<IValidator` or `RemoveAll<IAuthorizationHandler` in a test factory — the pipeline stays real.
- `*.received.txt` in a commit; a `.verified.` diff with a raw `Guid` or timestamp.
- `Include="NetArchTest.Rules"`; an `ArchLoader` missing a `src/` assembly.
- `"break": 0` in `stryker-config.json`; `dotnet stryker` without `--since` on a PR.
- `new Faker()` without a seed; `Guid.NewGuid()` as an expected value; fixtures loaded from a production dump.
- `Task.Delay(` waiting for a container or worker — `WaitToReadAsync` or the container wait strategy.

## Sources

- ASP.NET Core integration tests — https://learn.microsoft.com/en-us/aspnet/core/test/integration-tests
- Testcontainers for .NET — https://dotnet.testcontainers.org/
- Respawn — https://github.com/jbogard/Respawn
- Verify — https://github.com/VerifyTests/Verify · maintenance fee —
  https://github.com/VerifyTests/Verify/blob/main/docs/maintenance-fee.md
- ArchUnitNET — https://github.com/TNG/ArchUnitNET
- Stryker.NET configuration — https://stryker-mutator.io/docs/stryker-net/configuration/
- Bogus — https://github.com/bchavez/Bogus · AutoFixture — https://github.com/AutoFixture/AutoFixture
- EF Core: applying migrations —
  https://learn.microsoft.com/en-us/ef/core/managing-schemas/migrations/applying
- `dotnet test` (MTP mode) — https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-test-mtp
- FoundationDB simulation testing (replay determinism) — https://apple.github.io/foundationdb/testing.html

See also: [quality/testing.md](quality/testing.md) ·
[architecture/architecture.md](architecture/architecture.md) ·
[standards/dependency-injection.md](standards/dependency-injection.md) ·
[quality/benchmarking.md](quality/benchmarking.md) · [build/ci-pipeline.md](build/ci-pipeline.md) ·
[build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md)

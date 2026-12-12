# AI rules — agent contract

The contract an agent follows for any task ("add X", "fix Y", "make Z faster"): what to read, where a change
lives, what to reuse, what to grep and which docs to update in the same change. The definition of done is
[development/feature-checklist.md](development/feature-checklist.md); every rule stays in its linked owner.

## 0. Pre-flight reading (in order)

| Read | When |
|---|---|
| [INDEX.md](INDEX.md) → [PROJECT_MAP.md](PROJECT_MAP.md) → [feature-checklist](development/feature-checklist.md) | always: the routing row; where things live; the steps about to run |
| [architecture](architecture/architecture.md) §2, §6 · [project-structure](architecture/project-structure.md) §6 | always: layers; known deviations; where the new file goes |
| [error-handling](standards/error-handling.md) · [examples/feature-example.md](examples/feature-example.md) | always: the outcome contract (`Result`, codes); the end-to-end reference walk |
| [async-discipline](standards/async-discipline.md) · [hosting-and-lifecycle](standards/hosting-and-lifecycle.md) · [configuration-and-options](standards/configuration-and-options.md) | async code or IO; a worker; configuration |
| [logging](standards/logging.md) · [observability](standards/observability.md) · [resilience](standards/resilience.md) · [serialization](standards/serialization.md) | logs, metrics, traces; an outbound call; a wire type |
<!-- IF:dotnet.grpc -->
| [grpc](standards/grpc.md) | a `.proto` file or gRPC service |
<!-- /IF -->
<!-- IF:dotnet.profile=engine -->
| [engine-pipeline](architecture/engine-pipeline.md) · [concurrency-and-channels](standards/concurrency-and-channels.md) · [state-machines-and-results](standards/state-machines-and-results.md) | a stage, channel or state |
| [hot-path](architecture/hot-path.md) · [memory-and-allocation](standards/memory-and-allocation.md) · [async-hot-path](standards/async-hot-path.md) · [latency-measurement](standards/latency-measurement.md) · [time-and-money](standards/time-and-money.md) | per-event code, time or money |
<!-- IF:dotnet.trading -->
| [order-lifecycle](domain/order-lifecycle.md) · [pre-trade-risk](domain/pre-trade-risk.md) · [execution-adapters](domain/execution-adapters.md) · [strategy-evaluator](domain/strategy-evaluator.md) | orders, risk, venues, strategies |
<!-- /IF -->
<!-- IF:dotnet.simd -->
| [vectorization](standards/vectorization.md) | a vectorized loop |
<!-- /IF -->
<!-- /IF -->
<!-- IF:dotnet.profile=service -->
| [request-pipeline](architecture/request-pipeline.md) · [endpoints-and-validation](standards/endpoints-and-validation.md) · [openapi](standards/openapi.md) · [traffic-controls](standards/traffic-controls.md) | an endpoint |
<!-- IF:auth.enabled -->
| [auth](security/auth.md) | authentication or a policy |
<!-- /IF -->
<!-- IF:dotnet.data=efcore -->
| [ef-core](data/ef-core.md) · [transactions-and-outbox](data/transactions-and-outbox.md) | an entity, query or migration |
<!-- /IF -->
<!-- IF:dotnet.data=dapper -->
| [dapper-and-npgsql](data/dapper-and-npgsql.md) · [transactions-and-outbox](data/transactions-and-outbox.md) | a query |
<!-- /IF -->
<!-- IF:dotnet.messaging -->
| [messaging-and-jobs](standards/messaging-and-jobs.md) | a message consumer or publisher |
<!-- /IF -->
<!-- IF:dotnet.jobs -->
| [messaging-and-jobs](standards/messaging-and-jobs.md) | a scheduled or background job |
<!-- /IF -->
<!-- /IF -->

## 1. Place the change, then work in order

| The change is | Project | Constraint |
|---|---|---|
| invariant, value, enum, event, `Result` code | `{{ROOT_NAMESPACE}}.Domain` | zero `PackageReference` |
| use case, stage, rule, port, state machine | `{{ROOT_NAMESPACE}}.Application` | packages per [architecture](architecture/architecture.md) §2 |
| options type + `[OptionsValidator]` partial | beside its first reader (Application or Infrastructure) | bound in Host only ([config §2](standards/configuration-and-options.md)) |
| call to a DB, queue, venue, vendor SDK | `.Infrastructure` or `.Adapters.<Vendor>` | behind a port |
| DI, worker, endpoint, gRPC service | `{{ROOT_NAMESPACE}}.Host` | `DependencyInjection` class |
| test, fake, benchmark | `tests/`, `benchmarks/` | never a second composition root |

- Order: Domain → Application → Adapter → Host (DI + options) → tests → benchmarks (per-event code or a
  performance claim) → docs sync; never start in `Program.cs`; one commit per subsystem, in dependency order.

HARD RULE: a `ProjectReference` or `using` that [architecture/architecture.md](architecture/architecture.md)
§2 forbids is never added to make a task compile; the task adds a port instead.

## 2. Existing building blocks first

| Need | Use | Never |
|---|---|---|
| an expected failure | `Result`/`Result<T>` + catalog code | new exception type, `(bool, string)` tuple |
| config value | options type + `[OptionsValidator]` + `ValidateOnStart` | `IConfiguration[...]` outside Host |
| now, delay, timer, timestamp | injected `TimeProvider` | `DateTime.UtcNow`, `Task.Delay(ms)`, `new Timer` |
| producer/consumer hand-off | the existing channel or stage contract | `ConcurrentQueue` + polling loop |
| a log line | `[LoggerMessage]` method in the subsystem `Log` class | `LogInformation($"...")` |
| long-running work | `BackgroundService` | `Task.Run(async () => ...)` |
| outbound HTTP/gRPC call | typed client + resilience pipeline | `new HttpClient()`, hand-rolled retry |
| a vendor call | the existing `I<Capability><Role>` port | vendor-named interface, SDK type in a port |
| a test double | hand-written `Fake<Capability><Role>` or NSubstitute | Moq, a fake hitting the network |
| JSON | source-generated `JsonSerializerContext` | reflection serializer without a context |

- Grep the role before creating a type (`grep -rn "record Result" src/`, `grep -rn "TimeProvider" src/`,
  `grep -rln "Options$" src/`); a hit means reuse, never a sibling.

HARD RULE: the solution has one `Result` family, one `TimeProvider` registration, one options pattern and
one channel/stage contract; an agent never introduces a parallel version of any of them.

## 3. Definition of done

Every change runs the ordered steps of [development/feature-checklist.md](development/feature-checklist.md);
tests are mandatory ([quality/testing.md](quality/testing.md) §6). This file keeps no second checklist.

## 4. Ban-list grep before the build

The build enforces most bans ([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md));
the grep runs first and also covers bans no analyzer has. Expected: 0 hits in `src/`; bootstrap exceptions
in `Program.cs` carry `// why:`.

```bash
grep -rnE 'DateTime(Offset)?\.(Utc)?Now|async void|\.Result\b|\.Wait\(\)|GetResult\(\)' src/  # async, clock
grep -rnE 'Task\.Run\(|Thread\.Sleep\(|Task\.Delay\([0-9]|Console\.Write|Log\w+\(\$"' src/     # hosting, log
grep -rnE 'IConfiguration|GetSection\(|GetValue<' src/*.Domain src/*.Application           # config §1
grep -rnE 'services\.Add|Add(Singleton|Scoped|Transient)<' src/ | grep -vE 'Host/|DependencyInjection'
grep -rnE 'catch \(Exception( \w+)?\)|catch \{' src/*.Domain src/*.Application             # errors
grep -rn '#pragma warning disable' src/ tests/ | grep -v '// why:'                          # analyzers §6
grep -nE 'Include="Moq"|Include="FluentAssertions" Version="8' Directory.Packages.props     # testing
<!-- IF:dotnet.profile=engine -->
grep -rnE 'new Random\(\)|Random\.Shared|(float|double) \w*(Price|Qty|Quantity|Amount)' src/  # seed, money
<!-- /IF -->
```

HARD RULE: the greps return zero hits in the files a task touched before the PR is opened; a pre-existing hit
elsewhere is listed in the PR description, never fixed silently and never copied.

<!-- IF:dotnet.profile=engine -->
## 5. Measurement on the hot path

- Per-event code also passes the grep of [architecture/hot-path.md](architecture/hot-path.md) §5, ships the
  evidence of [quality/benchmarking.md](quality/benchmarking.md) §1 and keeps the latency line format of
  [standards/latency-measurement.md](standards/latency-measurement.md); "make X faster" commits the
  benchmark and its baseline numbers first, then changes code.

HARD RULE: a change inside per-event code carries benchmark numbers; an optimization of cold code without a
profile or benchmark reference is reverted to the simpler form.
<!-- /IF -->

## 6. Context sync (same change)

| Change | Update |
|---|---|
| new doc | [INDEX.md](INDEX.md) numbering + routing row |
| new project, folder, entry point, run command | [PROJECT_MAP.md](PROJECT_MAP.md) |
| new `Result` code | the code catalog ([errors §3](standards/error-handling.md)) |
| new options type, key, env var NAME | catalog in [config §5](standards/configuration-and-options.md) |
| library, tool or style decision | ADR `docs/decisions/NNNN-<kebab>.md` ([docs](development/documentation.md)) |
| a rule knowingly left violated | "Known deviations" row in the owning doc: file, reason, removal date |
| a rule added or changed | owner doc → feature-checklist → INDEX summary (in order) |
<!-- IF:dotnet.profile=engine -->
| new stage or channel | stage/channel tables in [engine-pipeline](architecture/engine-pipeline.md) |
<!-- IF:dotnet.trading -->
| new risk rule, transition or venue adapter | the catalog in the owning `domain/` doc |
<!-- /IF -->
<!-- /IF -->
<!-- IF:dotnet.profile=service -->
| new or changed endpoint | regenerated OpenAPI document ([openapi](standards/openapi.md)) |
<!-- /IF -->

HARD RULE: a task that changes a contract described in `ai-context/` updates that doc in the same change;
"docs later" is a defect.

## 7. Stop and ask

| Situation | Action |
|---|---|
| the task needs a forbidden layer edge or breaks a `HARD RULE` | stop; propose the port or the ADR |
| a secret, credential or connection string is needed | stop; name the env var; never paste a value |
| a new NuGet package, analyzer or tool | stop unless licence, CPM entry and lock file land in the same PR |
| a `Result` code's meaning changes or a code is removed | stop — consumers outside this repo parse it |
| a "Known deviations" row blocks the task | stop; its removal task is the fix, not a wider exception |
| the docs contradict the code | stop; report file and line; the code is reality until the doc is fixed |

## Anti-patterns

- Starting in `Program.cs` — DI wired before the Domain type exists.
- `public sealed record OrderError(string Message)` — a second error family beside `Result`.
- `IConfiguration` or `GetSection(` in Application; `new XOptions { Timeout = 5 }` instead of binding.
- `Task.Run(async () =>` to "make it async"; `Thread.Sleep(` to "wait for the channel".
- `LogInformation($"Order {id} accepted")` — belongs in a `[LoggerMessage]` method.
- `<ProjectReference Include="..\{{ROOT_NAMESPACE}}.Infrastructure` added to Application to reach a repo.
- `// TODO: update docs`, `// TODO: add tests`; `<NoWarn>` to silence a warning the change introduced.
- "should be faster" in a PR description with no benchmark table.

## Sources

- .NET dependency injection guidelines — https://learn.microsoft.com/en-us/dotnet/core/extensions/dependency-injection-guidelines
- Options pattern — https://learn.microsoft.com/en-us/dotnet/core/extensions/options
- TimeProvider overview — https://learn.microsoft.com/en-us/dotnet/standard/datetime/timeprovider-overview
- D. Fowler, async guidance — https://github.com/davidfowl/AspNetCoreDiagnosticScenarios/blob/master/AsyncGuidance.md
- BannedApiAnalyzers (BannedApiAnalyzers.Help.md) — https://github.com/dotnet/roslyn-analyzers
- Milan Jovanović, Result pattern — https://www.milanjovanovic.tech/blog/functional-error-handling-in-dotnet-with-the-result-pattern
- ADR / MADR — https://adr.github.io/

See also: [development/feature-checklist.md](development/feature-checklist.md) · [INDEX.md](INDEX.md) ·
[examples/feature-example.md](examples/feature-example.md) · [quality/testing.md](quality/testing.md) ·
[quality/benchmarking.md](quality/benchmarking.md)

# {{PROJECT_NAME}} — .NET AI Context

{{ONE_LINE_DESCRIPTION}} · C# {{CSHARP_VERSION}} on `{{DOTNET_TFM}}` · solution `{{SOLUTION_NAME}}`.
**{{DOTNET_PROFILE}}** profile · layout **{{DOTNET_LAYOUT}}** · logging {{LOGGING_STACK}} · tests {{TEST_FRAMEWORK}}.

## Reading order

Read in order before coding.

> Template note (delete on generation): other-profile and false-condition entries are pruned; renumber, no gaps.

1. [PROJECT_MAP.md](PROJECT_MAP.md) — real solution tree, projects, entry points, commands, counts

### Architecture
2. [architecture/architecture.md](architecture/architecture.md) — chosen layout, dependency direction, composition root
3. [architecture/project-structure.md](architecture/project-structure.md) — solution tree, project naming, file rules

### Platform & style
4. [standards/platform-baseline.md](standards/platform-baseline.md) — TFM, C# and SDK pins, support dates, features
5. [standards/coding-style.md](standards/coding-style.md) — naming, file-scoped namespaces, `sealed`, money and time
6. [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) — analyzers, severities, banned APIs
7. [standards/async-discipline.md](standards/async-discipline.md) — no `async void`, no sync-over-async, cancellation
8. [standards/error-handling.md](standards/error-handling.md) — `Result` vs exceptions, `PREFIX_*` codes, rethrow

### Runtime standards
9. [standards/dependency-injection.md](standards/dependency-injection.md) — lifetimes, captive dependencies, scopes
10. [standards/configuration-and-options.md](standards/configuration-and-options.md) — validated options, dead config
11. [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) — hosted services, shutdown drain, health
12. [standards/logging.md](standards/logging.md) — `[LoggerMessage]` templates, levels, correlation, redaction
13. [standards/observability.md](standards/observability.md) — OpenTelemetry wiring, meter naming, cardinality
14. [standards/resilience.md](standards/resilience.md) — HTTP resilience handler, Polly v8, timeouts, retries
15. [standards/serialization.md](standards/serialization.md) — source-generated JSON, decimal wire contract
16. [standards/grpc.md](standards/grpc.md) — one proto source, deadlines, streaming *(conditional: dotnet.grpc)*

### Engine profile
17. [architecture/engine-pipeline.md](architecture/engine-pipeline.md) — stages, one writer, replay *(engine profile)*
18. [architecture/hot-path.md](architecture/hot-path.md) — per-event code: no IO, logs or boxing *(engine profile)*
19. [standards/memory-and-allocation.md](standards/memory-and-allocation.md) — zero-alloc, pools *(engine profile)*
20. [standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md) — Server GC + DATAS *(engine profile)*
21. [standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) — channels, locks *(engine profile)*
22. [standards/async-hot-path.md](standards/async-hot-path.md) — sync fast paths, pooled sources *(engine profile)*
23. [standards/time-and-money.md](standards/time-and-money.md) — event stamps, `decimal` rounding *(engine profile)*
24. [standards/latency-measurement.md](standards/latency-measurement.md) — percentiles, budgets *(engine profile)*
25. [standards/state-machines-and-results.md](standards/state-machines-and-results.md) — transitions *(engine profile)*
26. [standards/vectorization.md](standards/vectorization.md) — SIMD loops *(engine profile · conditional: dotnet.simd)*
27. [domain/order-lifecycle.md](domain/order-lifecycle.md) — OMS states *(engine profile · conditional: dotnet.trading)*
28. [domain/pre-trade-risk.md](domain/pre-trade-risk.md) — risk chain *(engine profile · conditional: dotnet.trading)*
29. [domain/execution-adapters.md](domain/execution-adapters.md) — venue ports *(engine profile · conditional: dotnet.trading)*
30. [domain/strategy-evaluator.md](domain/strategy-evaluator.md) — two speeds, the exit latch, a rule set as a contract *(engine profile · conditional: dotnet.trading)*

### Service profile
31. [architecture/request-pipeline.md](architecture/request-pipeline.md) — middleware order *(service profile)*
32. [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) — RFC 9457 errors *(service profile)*
33. [standards/openapi.md](standards/openapi.md) — one generator, build-time document, CI diff *(service profile)*
34. [standards/traffic-controls.md](standards/traffic-controls.md) — rate limits, timeouts, caching *(service profile)*
35. [security/auth.md](security/auth.md) — JWT/OIDC, policies, CORS *(service profile · conditional: auth.enabled)*
36. [data/ef-core.md](data/ef-core.md) — pooling, migrations *(service profile · conditional: dotnet.data=efcore)*
37. [data/dapper-and-npgsql.md](data/dapper-and-npgsql.md) — parameterized SQL *(service profile · conditional: dotnet.data=dapper)*
38. [data/transactions-and-outbox.md](data/transactions-and-outbox.md) — unit of work, outbox *(service profile · conditional: dotnet.data)*
39. [standards/messaging-and-jobs.md](standards/messaging-and-jobs.md) — consumers, jobs *(service profile · conditional: dotnet.messaging or dotnet.jobs)*

### Security
40. [security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) — secret sources, audit, locks, SBOM

### Build
41. [build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md) — root files, props, `global.json`
42. [build/dependencies-nuget.md](build/dependencies-nuget.md) — central package management, exact versions
43. [build/ci-pipeline.md](build/ci-pipeline.md) — PR gate: locked restore, `-warnaserror`, format, tests
44. [build/release-and-versioning.md](build/release-and-versioning.md) — git-derived versions, reproducible builds
45. [build/containers-and-deployment.md](build/containers-and-deployment.md) — container publish, non-root, systemd

### Quality
46. [quality/testing.md](quality/testing.md) — xUnit v3 on MTP, NSubstitute, `FakeTimeProvider`, coverage gate
47. [quality/testing-integration.md](quality/testing-integration.md) — Testcontainers, snapshots, arch tests
48. [quality/benchmarking.md](quality/benchmarking.md) — BenchmarkDotNet rules, `benchmarks/`, regression gate

### Development
49. [development/ai-rules.md](development/ai-rules.md) — agent contract: read order, reuse, grep, context sync
50. [development/feature-checklist.md](development/feature-checklist.md) — definition of done, ordered steps
51. [development/documentation.md](development/documentation.md) — XML docs, ADRs, README and CHANGELOG

### Examples
52. [examples/README.md](examples/README.md) — how examples are copied and renamed, never re-designed
53. [examples/directory-build-props.md](examples/directory-build-props.md) — reference root build files and pins
54. [examples/result-and-options.md](examples/result-and-options.md) — reference `Result`, options, log partial
55. [examples/feature-example.md](examples/feature-example.md) — one feature through every layer, with tests
56. [examples/runtimeconfig-engine.md](examples/runtimeconfig-engine.md) — engine host runtime knobs *(engine profile)*
57. [examples/order-state-machine.md](examples/order-state-machine.md) — `Order` + tests *(engine profile · conditional: dotnet.trading)*
58. [examples/program-cs-reference.md](examples/program-cs-reference.md) — the service `Program.cs` *(service profile)*

## Rules (summary)

- **Platform:** every project targets `{{DOTNET_TFM}}` with `LangVersion` {{CSHARP_VERSION}}.0 — never `latest`,
  `preview` or a csproj override ([standards/platform-baseline.md](standards/platform-baseline.md)).
- **Layers:** Host → adapters → Application → Domain in references and arch tests; `services.Add*` only in
  `Program.cs` and its `DependencyInjection` classes ([architecture/architecture.md](architecture/architecture.md)).
- **Style:** file-scoped namespaces; classes `sealed` unless subclassed; money is `decimal`, the wall clock is
  read only through `TimeProvider` ([standards/coding-style.md](standards/coding-style.md)).
- **Async:** no `async void` or `.Result`/`.Wait()`; `CancellationToken` flows into every IO call; long-running
  loops are hosted services, never `Task.Run(` ([standards/async-discipline.md](standards/async-discipline.md)).
- **Errors:** expected outcomes return `Result`/`Result<T>` with a `PREFIX_*` code; a `throw` for a business
  reject is a defect ([standards/error-handling.md](standards/error-handling.md)).
- **Options:** every options type has a validator and `ValidateOnStart`; `IConfiguration` is read only in Host;
  every bound option is read ([standards/configuration-and-options.md](standards/configuration-and-options.md)).
- **Logging:** `[LoggerMessage]` templates, never interpolation; the chain id is a structured property; secrets
  are never logged ([standards/logging.md](standards/logging.md)).
- **Engine hot path:** per event no IO, no Information log, no LINQ, boxing or steady-state allocation
  ([architecture/hot-path.md](architecture/hot-path.md)); inter-stage channels bounded with a declared `FullMode`,
  one writer per state ([architecture/engine-pipeline.md](architecture/engine-pipeline.md)) *(engine profile)*
- **Service endpoints:** minimal APIs; an endpoint binds, calls one use case and maps the `Result`
  ([architecture/request-pipeline.md](architecture/request-pipeline.md)); errors are `application/problem+json`
  ([standards/endpoints-and-validation.md](standards/endpoints-and-validation.md)); no undocumented endpoint
  ([standards/openapi.md](standards/openapi.md)) *(service profile)*
- **Done:** tests ship with the change and the architecture tests stay green; a changed contract updates its
  `ai-context/` doc in the same change ([development/feature-checklist.md](development/feature-checklist.md)).

## Task routing (read-what-when)

| Task | Read first (in order) |
|---|---|
| First task in this repo | [PROJECT_MAP.md](PROJECT_MAP.md) → [architecture/architecture.md](architecture/architecture.md) → [development/ai-rules.md](development/ai-rules.md) → [examples/feature-example.md](examples/feature-example.md) |
| New feature | [development/ai-rules.md](development/ai-rules.md) → [architecture/project-structure.md](architecture/project-structure.md) → [examples/feature-example.md](examples/feature-example.md) → [development/feature-checklist.md](development/feature-checklist.md) |
| New endpoint *(service profile)* | [architecture/request-pipeline.md](architecture/request-pipeline.md) → [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) → [standards/openapi.md](standards/openapi.md) → [examples/program-cs-reference.md](examples/program-cs-reference.md) |
| New hosted service or pipeline stage | [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) → engine: [architecture/engine-pipeline.md](architecture/engine-pipeline.md) → [architecture/hot-path.md](architecture/hot-path.md) → [examples/feature-example.md](examples/feature-example.md) |
| New options type or config key | [standards/configuration-and-options.md](standards/configuration-and-options.md) → [examples/result-and-options.md](examples/result-and-options.md) → [security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) |
| New channel, event or message | engine: [standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) → [standards/state-machines-and-results.md](standards/state-machines-and-results.md) · service: [standards/messaging-and-jobs.md](standards/messaging-and-jobs.md) → [data/transactions-and-outbox.md](data/transactions-and-outbox.md) · both: [standards/serialization.md](standards/serialization.md) |
| Data model change *(service profile)* | [data/ef-core.md](data/ef-core.md) or [data/dapper-and-npgsql.md](data/dapper-and-npgsql.md) → [data/transactions-and-outbox.md](data/transactions-and-outbox.md) → [quality/testing-integration.md](quality/testing-integration.md) |
| Order, risk or venue change *(conditional: dotnet.trading)* | [domain/order-lifecycle.md](domain/order-lifecycle.md) → [domain/pre-trade-risk.md](domain/pre-trade-risk.md) → [domain/execution-adapters.md](domain/execution-adapters.md) → [domain/strategy-evaluator.md](domain/strategy-evaluator.md) → [examples/order-state-machine.md](examples/order-state-machine.md) |
| Auth or permission change *(conditional: auth.enabled)* | [security/auth.md](security/auth.md) → [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) → [architecture/request-pipeline.md](architecture/request-pipeline.md) |
| gRPC contract change *(conditional: dotnet.grpc)* | [standards/grpc.md](standards/grpc.md) → [standards/serialization.md](standards/serialization.md) → [quality/testing-integration.md](quality/testing-integration.md) |
| Performance issue | [quality/benchmarking.md](quality/benchmarking.md) → engine: [standards/latency-measurement.md](standards/latency-measurement.md) → [architecture/hot-path.md](architecture/hot-path.md) → [standards/memory-and-allocation.md](standards/memory-and-allocation.md) · service: [standards/traffic-controls.md](standards/traffic-controls.md) → [standards/observability.md](standards/observability.md) |
| Test gap | [quality/testing.md](quality/testing.md) → [quality/testing-integration.md](quality/testing-integration.md) → [development/feature-checklist.md](development/feature-checklist.md) |
| New package, tool or .NET upgrade | [build/dependencies-nuget.md](build/dependencies-nuget.md) → [security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) → [standards/platform-baseline.md](standards/platform-baseline.md) |
| Code-style or analyzer change | [standards/coding-style.md](standards/coding-style.md) → [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) → [build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md) |
| Deploy change | [build/containers-and-deployment.md](build/containers-and-deployment.md) → [build/ci-pipeline.md](build/ci-pipeline.md) → [build/release-and-versioning.md](build/release-and-versioning.md) → engine: [examples/runtimeconfig-engine.md](examples/runtimeconfig-engine.md) |

---

Generated with altek-context v{{KIT_VERSION}} on {{GENERATED_DATE}}

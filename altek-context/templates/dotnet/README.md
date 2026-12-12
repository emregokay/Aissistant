# .NET template (kit documentation — never emitted)

Template tree the orchestrator uses to generate a project-specific `ai-context/` rulebook for a **C# / .NET**
repository: an in-process high-performance **engine** (event pipelines, trading cores, stream processors) or an
ASP.NET Core **service** (Web API / gRPC). This README documents the kit; it is never copied into a generated repo.

## Baseline stack (pins verified 2026-09-28)

- **Platform:** .NET 10 LTS (`net10.0`, GA 2025-11-11, support ends 2028-11-14) · C# 14 · SDK band `10.0.1xx`
  pinned in `global.json` · `.slnx` · central package management. `net8.0` only as legacy, with a migration
  task dated before its 2026-11-10 end of support.
- **Build gates** (`Directory.Build.props`): `Nullable`, `ImplicitUsings`, `TreatWarningsAsErrors`,
  `AnalysisLevel` `latest-Recommended`, `EnforceCodeStyleInBuild`, `UseArtifactsOutput`; analyzers Meziantou
  3.0.290, Roslynator 5.0.0, VS Threading 18.7.23, BannedApiAnalyzers 5.6.0 (StyleCop not adopted); MinVer 8.0.0.
- **Runtime:** Generic Host and `Microsoft.Extensions.*` 10.x; MEL + `[LoggerMessage]` + OpenTelemetry 1.19.1
  (Serilog variant via `dotnet.logging=serilog`); `Microsoft.Extensions.Http.Resilience` 10.10.0 with Polly
  8.8.0; System.Text.Json source generation; gRPC 2.84.0; Aspire 13.5 optional.
- **Quality:** xUnit v3 4.0.1 on Microsoft.Testing.Platform 2.4.1 (TUnit 1.70.1 variant), NSubstitute 6.2.0,
  AwesomeAssertions 9.6.0 (Shouldly alternative; FluentAssertions ≥ 8 needs a commercial licence),
  Testcontainers 4.15.0, ArchUnitNET 0.13.4, Verify, Stryker.NET 5.0.0, BenchmarkDotNet 0.15.8.
- **Service adds** minimal APIs, `Microsoft.AspNetCore.OpenApi` 10.0.12 + Scalar, EF Core 10.0.12 (Dapper
  2.1.89 + Npgsql 10.0.3 alternative). **Engine adds** Server GC + DATAS, bounded channels, dedicated threads
  for hot stages, HdrHistogram 2.5.0.

## What the tree covers

- `core/` (every repo): architecture record and project structure; platform, style, analyzers, async, errors;
  DI, options, hosting, logging, observability, resilience, serialization, gRPC; secrets and supply chain;
  root build files, NuGet policy, CI, release, containers; unit and integration tests, benchmarks; agent
  contract, feature checklist, documentation; examples (root build files, `Result` + options).
- `profiles/engine/`: pipeline and hot-path contracts, allocation, GC and runtime config, concurrency, async on
  the hot path, time and money, latency measurement, state machines; SIMD and the trading domain (orders,
  pre-trade risk, execution adapters) as conditional docs; engine examples.
- `profiles/service/`: request pipeline, endpoints and validation, OpenAPI, traffic controls, auth, EF Core or
  Dapper, transactions and outbox, messaging and jobs; service examples.

## Mechanics

- **Assembly:** core + ONE profile (`dotnet.profile`, interview N0), flattened to `ai-context/<dir>/x.md`; on a
  path collision the profile file wins. [MANIFEST.md](MANIFEST.md) is the single source of file mapping and
  conditions; [INDEX.md](INDEX.md) and [PROJECT_MAP.md](PROJECT_MAP.md) are the generated-INDEX and fill-in
  map templates.
- **Conditions:** file-level in MANIFEST (`dotnet.grpc`, `dotnet.simd`, `dotnet.trading`, `auth.enabled`,
  `dotnet.data`, `dotnet.messaging or dotnet.jobs`); block-level `<!-- IF:key --> … <!-- /IF -->` for the
  profile, logging stack, test framework, TFM, layout, data access, messaging, AOT and Aspire. Keys:
  [../../DISCOVERY.md](../../DISCOVERY.md); tokens: [../../PLACEHOLDERS.md](../../PLACEHOLDERS.md).
- **Solution style:** [core/architecture/solution-styles.md](core/architecture/solution-styles.md) is
  template-only; `architecture/architecture.md` records `{{DOTNET_LAYOUT}}` (default `clean` for engine,
  `vertical-slice` for service) and keeps only that style's section.

## Examples policy

Examples are copyable reference implementations, never a second home for rules: every value in them is owned
by a standards doc, agents copy a block and rename (`{{ROOT_NAMESPACE}}`, subsystem names, `PREFIX_*` codes)
instead of re-designing it, and a generic example is replaced by one derived from real code once the repo has
a mature feature ([core/examples/README.md](core/examples/README.md)). `examples/feature-example.md` exists
once per profile: a pipeline stage for engine, endpoint → handler → repository for service.

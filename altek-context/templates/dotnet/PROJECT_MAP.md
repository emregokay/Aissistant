# Project Map ({{PROJECT_NAME}})

> Repo root: `{{REPO_ROOT}}` · solution `{{SOLUTION_NAME}}.slnx` · `{{DOTNET_TFM}}` / C# {{CSHARP_VERSION}} ·
> profile **{{DOTNET_PROFILE}}** · layout **{{DOTNET_LAYOUT}}**.
> This file records what EXISTS; where things belong is ruled by
> [architecture/project-structure.md](architecture/project-structure.md). A new project, folder, entry point or
> command updates this file in the same change ([development/ai-rules.md](development/ai-rules.md) §6).

## Repository tree

<!-- fill from discovery: real names only; delete absent rows, add project-specific ones; flag empty or legacy stubs -->

```text
{{REPO_ROOT}}/
├── {{SOLUTION_NAME}}.slnx              # the only solution file
├── global.json                         # SDK pin + test runner
├── Directory.Build.props · Directory.Build.targets · Directory.Packages.props
├── .editorconfig · .globalconfig · nuget.config · .gitattributes · .config/dotnet-tools.json
├── build/                              # BannedSymbols.txt, shared props, CI scripts
├── contracts/proto/                    # .proto sources (gRPC repositories only)
├── src/
│   ├── {{ROOT_NAMESPACE}}.Domain/
│   ├── {{ROOT_NAMESPACE}}.Application/
│   ├── {{ROOT_NAMESPACE}}.Infrastructure/
│   ├── {{ROOT_NAMESPACE}}.Adapters.<Vendor>/
│   └── {{ROOT_NAMESPACE}}.Host/        # Program.cs — the composition root
├── tests/
│   ├── {{ROOT_NAMESPACE}}.<Project>.Tests/
│   ├── {{ROOT_NAMESPACE}}.IntegrationTests/
│   └── {{ROOT_NAMESPACE}}.ArchitectureTests/
├── benchmarks/{{ROOT_NAMESPACE}}.Benchmarks/
├── docs/decisions/                     # ADRs
├── .github/workflows/                  # ci, audit, bench, stryker, release, docs
└── artifacts/                          # build output, git-ignored
```

## Projects

<!-- fill from discovery: one row per project listed by `dotnet sln list`; References read from each csproj -->

| Project | Kind | References | Owns |
|---|---|---|---|
| `{{ROOT_NAMESPACE}}.Domain` | class library | — | entities, value objects, `Result` codes |
| `{{ROOT_NAMESPACE}}.Application` | class library | Domain | use cases, ports, options types |
| `{{ROOT_NAMESPACE}}.Infrastructure` | class library | Application | … |
| `{{ROOT_NAMESPACE}}.Adapters.<Vendor>` | class library | Application | … |
| `{{ROOT_NAMESPACE}}.Host` | executable (`Sdk.Web` / `Sdk.Worker`) | every `src/` project | composition root |
| `{{ROOT_NAMESPACE}}.<Project>.Tests` | test (MTP) | the mirrored project | unit tests |
| `{{ROOT_NAMESPACE}}.IntegrationTests` | test (MTP) | Host | real dependencies in containers |
| `{{ROOT_NAMESPACE}}.ArchitectureTests` | test (MTP) | every `src/` project | dependency rules |
| `{{ROOT_NAMESPACE}}.Benchmarks` | executable | measured `src/` projects | micro-benchmarks |

## Platform and toolchain

<!-- fill from discovery: exact values from global.json, Directory.Build.props, Directory.Packages.props -->

| Item | Value | Read from |
|---|---|---|
| Target framework · C# | `{{DOTNET_TFM}}` · `{{CSHARP_VERSION}}.0` | `Directory.Build.props` |
| SDK | … (exact `sdk.version`) | `global.json` |
| Test platform · framework | Microsoft.Testing.Platform · {{TEST_FRAMEWORK}} | `global.json`, `Directory.Packages.props` |
| Logging | {{LOGGING_STACK}} | Host `Program.cs` |
| Versioning tool | … | `Directory.Packages.props` |
| Deployment target | … (container image or systemd unit) | [build/containers-and-deployment.md](build/containers-and-deployment.md) |
| Database · gRPC role · broker · scheduler | … (`none` for an absent boundary) | Infrastructure and Host registration |

## Entry points

<!-- fill from discovery: every executable and everything it starts -->

| Entry | Starts | Notes |
|---|---|---|
| `src/{{ROOT_NAMESPACE}}.Host/Program.cs` | the Generic Host | the only composition root |
| `src/{{ROOT_NAMESPACE}}.Host/Workers/` | … hosted services | one row per worker below |
| `benchmarks/{{ROOT_NAMESPACE}}.Benchmarks/Program.cs` | BenchmarkDotNet switcher | Release only |
<!-- IF:dotnet.profile=service -->
| Kestrel | HTTP on port `{{HTTP_PORT}}`, API under `{{API_BASE}}{{API_VERSION_PREFIX}}` | middleware order and groups: [architecture/request-pipeline.md](architecture/request-pipeline.md) |
<!-- /IF -->
<!-- IF:dotnet.profile=engine -->
| Pipeline threads | … stages (inventory: [architecture/engine-pipeline.md](architecture/engine-pipeline.md), not repeated here) | budget {{LATENCY_BUDGET_US}} µs ([standards/latency-measurement.md](standards/latency-measurement.md)) |
<!-- /IF -->

## Commands

<!-- fill from discovery: replace with the repository's real commands; keep the CI forms -->

| Purpose | Command |
|---|---|
| Tools | `dotnet tool restore` |
| Restore | `dotnet restore --locked-mode` |
| Build | `dotnet build -c Release --no-restore -warnaserror` |
| Format / lint | `dotnet format --verify-no-changes --severity warn` |
| Test | `dotnet test --solution {{SOLUTION_NAME}}.slnx` |
| Coverage | `dotnet test --solution {{SOLUTION_NAME}}.slnx --coverage --coverage-output-format cobertura` |
| Run | `dotnet run --project src/{{ROOT_NAMESPACE}}.Host` |
| Benchmarks | `dotnet run -c Release --project benchmarks/{{ROOT_NAMESPACE}}.Benchmarks -- --filter '*'` |
| Outdated packages | `dotnet package list --outdated --include-transitive` |
| SBOM | `dotnet CycloneDX {{SOLUTION_NAME}}.slnx -o artifacts/sbom --json` |
| Container image | `dotnet publish src/{{ROOT_NAMESPACE}}.Host -c Release /t:PublishContainer` |
<!-- IF:dotnet.data=efcore -->
| New migration | `dotnet ef migrations add <VerbSubject> --project src/{{ROOT_NAMESPACE}}.Infrastructure --startup-project src/{{ROOT_NAMESPACE}}.Host` |
<!-- /IF -->

Gate order and flags: [build/ci-pipeline.md](build/ci-pipeline.md).

## Subsystem map

<!-- fill from discovery: one row per subsystem (engine) or feature area (service) -->

| Subsystem | Domain · Application folders | Adapter / Infrastructure | Host surface | Notes |
|---|---|---|---|---|
| **{{DOMAIN_A}}** | … | … | … | … |
| **{{DOMAIN_B}}** | … | … | … | … |

## Counts

<!-- fill from discovery: COUNTED from source, never guessed; refresh in the change that moves a number -->

| Item | Count | Counted from |
|---|---|---|
| Projects (src · tests · benchmarks) | … | `dotnet sln list` |
| Hosted services | … | `AddHostedService<` in Host |
| Options types | … | configuration catalog ([standards/configuration-and-options.md](standards/configuration-and-options.md) §5) |
| `Result` codes | … | code catalog ([standards/error-handling.md](standards/error-handling.md) §3) |
| ADRs | … | `docs/decisions/` |
<!-- IF:dotnet.profile=service -->
| Endpoints | … | `MapGet(`/`MapPost(`/`MapPut(`/`MapPatch(`/`MapDelete(` in Host |
<!-- /IF -->
<!-- IF:dotnet.data=efcore -->
| Migrations | … | `src/{{ROOT_NAMESPACE}}.Infrastructure/Migrations/` |
<!-- /IF -->
<!-- IF:dotnet.profile=engine -->
| Stages · channels | … | stage and channel tables of [architecture/engine-pipeline.md](architecture/engine-pipeline.md) |
<!-- /IF -->
<!-- IF:dotnet.grpc -->
| Proto files · RPC services | … | `contracts/proto/` |
<!-- /IF -->

## Known deviations

A rule the code knowingly violates keeps its text in the doc that owns it; the violation is a row of that
doc's `## Known deviations` table ([development/ai-rules.md](development/ai-rules.md) §6). Docs carrying one:
… <!-- fill from discovery: links to every doc with a Known deviations table, or "none" -->

See also: [architecture/project-structure.md](architecture/project-structure.md) ·
[architecture/architecture.md](architecture/architecture.md) ·
[build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md)

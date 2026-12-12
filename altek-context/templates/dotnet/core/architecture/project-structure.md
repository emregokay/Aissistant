# Project structure

Solution tree, project naming, folders in a project, file rules and build output for `{{SOLUTION_NAME}}`.
NOT here: dependency rules ([architecture/architecture.md](architecture/architecture.md)), root build-file
content ([build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md)), the per-project
inventory ([PROJECT_MAP.md](PROJECT_MAP.md)).

## 1. Solution tree

```text
{{REPO_ROOT}}/
├── {{SOLUTION_NAME}}.slnx                  # the only solution file; no .sln beside it
├── global.json · Directory.Build.props · Directory.Build.targets · Directory.Packages.props
├── .editorconfig · .globalconfig · nuget.config · .config/dotnet-tools.json · .gitattributes
├── build/                                  # shared props/targets, BannedSymbols.txt, CI scripts
├── src/{{ROOT_NAMESPACE}}.Domain/  ·  .Application/  ·  .Infrastructure/  ·  .Adapters.<Vendor>/  ·  .Host/
├── tests/{{ROOT_NAMESPACE}}.<Project>.Tests/  ·  .IntegrationTests/  ·  .ArchitectureTests/
├── benchmarks/{{ROOT_NAMESPACE}}.Benchmarks/
├── docs/decisions/                         # ADRs NNNN-kebab-title.md, numbered without gaps
└── artifacts/                              # build output (UseArtifactsOutput), git-ignored
```

<!-- IF:dotnet.grpc -->
`contracts/proto/` at the repository (or monorepo) root holds every `.proto`, referenced through
`<Protobuf Include>`; a copied proto file is a defect ([standards/grpc.md](standards/grpc.md)).
<!-- /IF -->

HARD RULE: `src/`, `tests/`, `benchmarks/`, `docs/`, `build/`, `artifacts/` and (with `.proto` contracts)
`contracts/` are the only top-level code folders; a project outside `src/`, `tests/` or `benchmarks/` is not
in the solution and not built by CI.

## 2. Project naming

| Project | SDK | Kind | Notes |
|---|---|---|---|
| `{{ROOT_NAMESPACE}}.Domain` | `Microsoft.NET.Sdk` | class library | zero `PackageReference` |
| `{{ROOT_NAMESPACE}}.Application` | `Microsoft.NET.Sdk` | class library | ports, use cases, options types |
| `{{ROOT_NAMESPACE}}.Infrastructure` | `Microsoft.NET.Sdk` | class library | persistence, messaging |
| `{{ROOT_NAMESPACE}}.Adapters.<Vendor>` | `Microsoft.NET.Sdk` | class library | one external-system family |
| `{{ROOT_NAMESPACE}}.Host` | `Microsoft.NET.Sdk.Web` / `.Worker` | executable | composition root |
| `{{ROOT_NAMESPACE}}.<Project>.Tests` | `Microsoft.NET.Sdk` | test (MTP) | mirrors one `src/` project |
| `{{ROOT_NAMESPACE}}.IntegrationTests` | `Microsoft.NET.Sdk` | test (MTP) | Testcontainers, test host |
| `{{ROOT_NAMESPACE}}.ArchitectureTests` | `Microsoft.NET.Sdk` | test (MTP) | ArchUnitNET rules |
| `{{ROOT_NAMESPACE}}.Benchmarks` | `Microsoft.NET.Sdk` | executable | BenchmarkDotNet |

<!-- IF:dotnet.layout=modular-monolith -->
Modules add `src/Modules/<Module>/{{ROOT_NAMESPACE}}.Modules.<Module>` (implementation, `internal` types)
and `{{ROOT_NAMESPACE}}.Modules.<Module>.Contracts` (public surface); tests are `.Modules.<Module>.Tests`.
<!-- /IF -->

- Host SDK: `Microsoft.NET.Sdk.Web` when it listens on any port — HTTP, gRPC or just the management
  port of [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §5 — else `.Worker`.
- `AssemblyName` = `RootNamespace` = folder name = csproj file name; none set explicitly (SDK-derived).
- A project name carries its layer, never its technology: `.Infrastructure`, not `.Postgres`; only an
  adapter project carries a vendor: `.Adapters.<Vendor>`.
- Tests mirror `src/`: `tests/{{ROOT_NAMESPACE}}.Application.Tests/Orders/OrderServiceTests.cs`
  tests `src/{{ROOT_NAMESPACE}}.Application/Orders/OrderService.cs`; hand-written port fakes live
  in `Fakes/` of the using test project; `{{ROOT_NAMESPACE}}.Tests.Shared` only when ≥ 2 projects share one.
- Benchmarks mirror the same way: `benchmarks/{{ROOT_NAMESPACE}}.Benchmarks/<Subsystem>/<Type>Benchmarks.cs`.

## 3. Folders inside a project

| Rule | Value |
|---|---|
| Unit | one folder per responsibility or subsystem (`Orders/`, `Risk/`, `MarketData/`), never per type kind |
| Structural folders | `Ports/`, `Rules/` (Application); `Fakes/` (tests) |
| Host folders | `Endpoints/`, `Http/`, `Grpc/`, `Workers/`, `Consumers/`, `Jobs/` — each only when used |
| `Shared/` | only for code used by ≥ 3 sibling folders; anything else stays with its single user |
| Depth, size | ≤ 3 levels below the project root; > 25 files in one folder → split by responsibility |
| Namespace | equals the folder path: `dotnet_style_namespace_match_folder = true`, IDE0130 as warning |
| Interfaces | ports in `Ports/`; any other interface sits beside its implementation in the same folder |

HARD RULE: folders named after a type kind — `Services/`, `Interfaces/`, `Models/`, `Helpers/`, `Utils/`,
`Common/`, `Managers/`, `Misc/` — are forbidden under `src/`; code is grouped by what it is for.

## 4. Files

| Rule | Value |
|---|---|
| Public types per file | 1; file name = type name (`OrderService.cs`) |
| Exception a | enums used by one subsystem only may share `<Subsystem>Enums.cs` |
| Exception b | ≤ 6 records of one message/event family in `<Family>Events.cs` or `<Family>Messages.cs` |
| Exception c | the non-generic + generic pair of one name (`Result`, `Result<T>`) in `Result.cs` |
| Exception d | `partial` companion files `<Type>.Log.cs` (`[LoggerMessage]`), `<Type>.Validation.cs` |
| Exception e | generated code (`*.g.cs`, `*.designer.cs`, protobuf output) — never edited by hand |
| File size | ≤ 500 lines including usings; a larger file splits by responsibility |
| Names | PascalCase; no folder-echoing prefix (`Orders/OrdersOrderService.cs`); tests `<Type>Tests.cs` |

Method and type size limits: [standards/coding-style.md](standards/coding-style.md).

HARD RULE: one public type per file and file name = type name; the only exceptions are a–e above.

## 5. Build output

| Setting | Value |
|---|---|
| Location | `artifacts/<type>/<project>/<pivot>/`, `<type>` ∈ `bin` · `obj` · `publish` · `package` |
| Pivot | configuration, plus TFM and RID when more than one is built |
| Enabled by | `UseArtifactsOutput=true` in `Directory.Build.props`, never in a csproj |
| Git | `artifacts/` git-ignored; no `bin/`, `obj/`, `publish/` under `src/`, `tests/` or `benchmarks/` |

HARD RULE: `artifacts/` is the only build output; a committed `bin/`, `obj/` or `publish/` folder is a defect.

## 6. Where a new file goes

| Adding | Location |
|---|---|
| Entity, value object, enum, domain event, `Result` code | `src/{{ROOT_NAMESPACE}}.Domain/<Subsystem>/` (`Codes.cs`) |
| Use case, pipeline stage, rule | `src/{{ROOT_NAMESPACE}}.Application/<Subsystem>/` (rules in `Rules/`) |
| Port interface | `src/{{ROOT_NAMESPACE}}.Application/Ports/I<Capability><Role>.cs` |
| Port implementation | `src/{{ROOT_NAMESPACE}}.Infrastructure/<Technology>/` or `.Adapters.<Vendor>/` |
| Options type + validator | `<Section>Options.cs` + `<Section>OptionsValidator.cs` beside the first reader |
| Hosted service / worker | `src/{{ROOT_NAMESPACE}}.Host/Workers/` |

Options contract: [standards/configuration-and-options.md](standards/configuration-and-options.md);
workers: [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md).

<!-- IF:dotnet.profile=service -->
- Endpoint: `src/{{ROOT_NAMESPACE}}.Host/Endpoints/<Area>/<UseCase>Endpoint.cs` + its bound
  `<UseCase>Request.cs` record ([architecture/request-pipeline.md](architecture/request-pipeline.md)); edge
  codes in `Host/Http/Codes.cs`.
<!-- /IF -->
<!-- IF:dotnet.messaging or dotnet.jobs -->
- Consumer: `src/{{ROOT_NAMESPACE}}.Host/Consumers/<Area>/<Message>Consumer.cs`; job:
  `Host/Jobs/<Name>Job.cs` registered in `Host/Jobs/JobRegistry.cs`
  ([standards/messaging-and-jobs.md](standards/messaging-and-jobs.md)).
<!-- /IF -->
<!-- IF:dotnet.grpc -->
- gRPC service: `src/{{ROOT_NAMESPACE}}.Host/Grpc/<Area>GrpcService.cs`; mapping in
  `Host/Grpc/Mapping/` ([standards/grpc.md](standards/grpc.md)).
<!-- /IF -->
<!-- IF:dotnet.data=efcore -->
- EF Core migration: `src/{{ROOT_NAMESPACE}}.Infrastructure/Migrations/` ([data/ef-core.md](data/ef-core.md)).
<!-- /IF -->
<!-- IF:dotnet.profile=engine -->
- New venue or feed: a new `src/{{ROOT_NAMESPACE}}.Adapters.<Vendor>` project; Application and Domain
  stay untouched ([architecture/engine-pipeline.md](architecture/engine-pipeline.md)).
<!-- /IF -->

## Anti-patterns

- `Helpers/`, `Utils/`, `Common/`, `Services/`, `Interfaces/`, `Models/` under `src/` — group by subsystem.
- Two `public` types in one file (outside a–e); `Class1.cs`; file name ≠ type name — split or rename.
- A namespace that differs from its folder path (IDE0130) — match the folder.
- `bin/`, `obj/` or `publish/` tracked by git; `<UseArtifactsOutput>` in a csproj — props file only.
- `{{SOLUTION_NAME}}.sln` committed beside `{{SOLUTION_NAME}}.slnx` — keep `.slnx` only.
- `<ProjectReference Include="..\..\tests\` from a `src/` project — tests reference `src/`, never the reverse.

## Sources

- Customize your build by directory (`Directory.Build.props`/`.targets`) —
  https://learn.microsoft.com/en-us/visualstudio/msbuild/customize-by-directory
- Artifacts output layout — https://learn.microsoft.com/en-us/dotnet/core/sdk/artifacts-output
- .NET project SDK overview — https://learn.microsoft.com/en-us/dotnet/core/project-sdk/overview
- Introducing `.slnx` support in the .NET CLI —
  https://devblogs.microsoft.com/dotnet/introducing-slnx-support-dotnet-cli/
- `dotnet new` SDK templates (`buildprops`, `editorconfig`, `sln --format slnx`) —
  https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-new-sdk-templates

See also: [architecture/architecture.md](architecture/architecture.md) ·
[build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md) ·
[standards/coding-style.md](standards/coding-style.md) · [quality/testing.md](quality/testing.md) ·
[PROJECT_MAP.md](PROJECT_MAP.md)

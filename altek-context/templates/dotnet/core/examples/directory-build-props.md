# Example: root build files

Reference content of the root build files of `{{SOLUTION_NAME}}`; each block is copied to the path in its
heading. Every value is owned by a doc in the file map below; this example restates no rule of its own.

## 1. File map

| Path (from `{{REPO_ROOT}}`) | § | Values owned by |
|---|---|---|
| `Directory.Build.props` | 2 | [standards/platform-baseline.md](standards/platform-baseline.md) · [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) · [development/documentation.md](development/documentation.md) · [security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) · [build/release-and-versioning.md](build/release-and-versioning.md) |
| `Directory.Build.targets` | 3 | [build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md) (guard) · supply-chain (lock file, audit job) |
| `tests/Directory.Build.props` | 4 | [quality/testing.md](quality/testing.md) · analyzers (test relaxations) |
| `Directory.Packages.props` | 5 | [build/dependencies-nuget.md](build/dependencies-nuget.md) (policy, pin catalog) · analyzers (analyzer set) |
| `global.json` | 6 | platform-baseline |
| `.editorconfig` | 7 | [standards/coding-style.md](standards/coding-style.md) (style options) |
| `.globalconfig` | — | analyzers §4: one `dotnet_diagnostic.<ID>.severity` line per non-IDE row (IDE ids: §7) |
| `build/BannedSymbols*.txt` | 8 | analyzers §5 |

HARD RULE: these files are copied with their property set, attribute set and block order intact; a value
changes only in the same PR as the owner doc that defines it.

## 2. `Directory.Build.props`

```xml
<Project>
  <PropertyGroup Label="Platform">
    <TargetFramework>{{DOTNET_TFM}}</TargetFramework>
    <LangVersion>{{CSHARP_VERSION}}.0</LangVersion>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
  </PropertyGroup>
  <PropertyGroup Label="Project kind, derived from the project name">
    <IsTestProject Condition="$(MSBuildProjectName.EndsWith('Tests'))">true</IsTestProject>
    <IsBenchmarkProject Condition="$(MSBuildProjectName.EndsWith('.Benchmarks'))">true</IsBenchmarkProject>
    <IsPackable>false</IsPackable>            <!-- a packable library sets true in its own csproj -->
  </PropertyGroup>
  <PropertyGroup Label="Analysis gates">
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
    <AnalysisLevel>latest-Recommended</AnalysisLevel>   <!-- a csproj may raise it, never lower it -->
    <EnforceCodeStyleInBuild>true</EnforceCodeStyleInBuild>
    <WarningsNotAsErrors>NU1901;NU1902</WarningsNotAsErrors>   <!-- cleared by the audit job, §3 -->
    <GenerateDocumentationFile Condition="'$(IsTestProject)' != 'true'
                               and '$(IsBenchmarkProject)' != 'true'">true</GenerateDocumentationFile>
  </PropertyGroup>
  <PropertyGroup Label="Output and package audit">
    <UseArtifactsOutput>true</UseArtifactsOutput>
    <NuGetAudit>true</NuGetAudit>
    <NuGetAuditMode>all</NuGetAuditMode>
    <NuGetAuditLevel>low</NuGetAuditLevel>
    <WarningsAsErrors>$(WarningsAsErrors);NU1903;NU1904;NU1905</WarningsAsErrors>
  </PropertyGroup>
  <PropertyGroup Label="Reproducible builds">
    <Deterministic>true</Deterministic>
    <ContinuousIntegrationBuild
      Condition="'$(GITHUB_ACTIONS)' == 'true' or '$(TF_BUILD)' == 'true'">true</ContinuousIntegrationBuild>
    <EmbedUntrackedSources>true</EmbedUntrackedSources>
    <PublishRepositoryUrl>true</PublishRepositoryUrl>
    <DebugType>embedded</DebugType>
  </PropertyGroup>
  <ItemGroup Label="Analyzer inputs">
    <AdditionalFiles Include="$(MSBuildThisFileDirectory)build/BannedSymbols.txt" Link="BannedSymbols.txt" />
    <GlobalAnalyzerConfigFiles Include="$(MSBuildThisFileDirectory)build/CodeAnalysis.host.globalconfig"
                               Condition="$(MSBuildProjectName.EndsWith('.Host'))" />
<!-- IF:dotnet.profile=engine -->
    <AdditionalFiles Include="$(MSBuildThisFileDirectory)build/BannedSymbols.HotPath.txt"
                     Condition="'$(IsHotPathProject)' == 'true'" Link="BannedSymbols.HotPath.txt" />
<!-- /IF -->
  </ItemGroup>
</Project>
```

- Project kind is derived from the name before the csproj is read; a csproj flips only opt-in switches such
  as `IsPackable`, and the item conditions above see them: items evaluate after all properties.
- An engine Host and a packable library raise the analysis level in their own csproj — a project may raise
  it, never lower it: `<PropertyGroup><AnalysisLevel>latest-All</AnalysisLevel></PropertyGroup>`.

## 3. `Directory.Build.targets`

```xml
<Project>
  <PropertyGroup>
    <RestorePackagesWithLockFile Condition="'$(IsPackable)' != 'true'">true</RestorePackagesWithLockFile>
    <WarningsNotAsErrors Condition="'$(AuditPipeline)' == 'true'" />   <!-- daily audit: NU1901/2 fail -->
  </PropertyGroup>
  <Target Name="GuardRootBuildGates" BeforeTargets="CoreCompile"
          Condition="'$(TreatWarningsAsErrors)' != 'true' or '$(Nullable)' != 'enable'
                     or '$(EnforceCodeStyleInBuild)' != 'true'
                     or '$(LangVersion)' == 'latest' or '$(LangVersion)' == 'preview'">
    <Error Text="$(MSBuildProjectName) lowers a root build gate: see build/repo-layout-and-build-props.md" />
  </Target>
</Project>
```

- A property condition reads csproj values only here (evaluated after every csproj); the daily audit job
  runs `dotnet restore --locked-mode -p:AuditPipeline=true` ([build/ci-pipeline.md](build/ci-pipeline.md)).

HARD RULE: `GuardRootBuildGates` is part of the file; removing it, renaming it or giving it
`Condition="false"` fails review.

## 4. `tests/Directory.Build.props`

```xml
<Project>
  <Import
    Project="$([MSBuild]::GetPathOfFileAbove('Directory.Build.props', '$(MSBuildThisFileDirectory)../'))" />
  <PropertyGroup Condition="'$(IsTestProject)' == 'true'">   <!-- set by name in the root props -->
    <OutputType>Exe</OutputType>                          <!-- MTP test projects are executables -->
    <UseMicrosoftTestingPlatformRunner>true</UseMicrosoftTestingPlatformRunner>
  </PropertyGroup>
  <ItemGroup Condition="'$(IsTestProject)' == 'true'">
    <PackageReference Include="xunit.v3" />
    <PackageReference Include="Microsoft.Testing.Extensions.CodeCoverage" />
    <PackageReference Include="NSubstitute" />
    <PackageReference Include="NSubstitute.Analyzers.CSharp" PrivateAssets="all" />
    <PackageReference Include="AwesomeAssertions" />
    <PackageReference Include="Microsoft.Extensions.TimeProvider.Testing" />
  </ItemGroup>
  <ItemGroup>                                             <!-- every project under tests/ -->
    <AdditionalFiles Include="$(MSBuildThisFileDirectory)../build/BannedSymbols.Tests.txt" />
    <GlobalAnalyzerConfigFiles Include="$(MSBuildThisFileDirectory)../build/CodeAnalysis.test.globalconfig" />
  </ItemGroup>
</Project>
```

- `xunit.v3` is the default `{{TEST_FRAMEWORK}}`; `Microsoft.NET.Test.Sdk` and `coverlet.collector` never
  appear in an MTP repository ([quality/testing.md](quality/testing.md)). A class library under `tests/`
  (`{{ROOT_NAMESPACE}}.Tests.Shared`) is not a test project by name and receives only the analyzer files.
- `build/CodeAnalysis.test.globalconfig` = `is_global = true`, `global_level = 200` (beats the root
  `.globalconfig` at 100), CS1591 and CA1707 `none`; `CodeAnalysis.host.globalconfig` (§2) = the same header
  and CS1591 `none`. Both are registered explicitly: only a file named `.globalconfig` is discovered.
<!-- IF:dotnet.test_framework=tunit -->
- TUnit repositories: `TUnit` replaces the `xunit.v3` row, the `UseMicrosoftTestingPlatformRunner` line is
  deleted and `AwesomeAssertions` is dropped for the built-in `Assert.That`.
<!-- /IF -->

HARD RULE: the first element of every nested `Directory.Build.props` is the `<Import>` of the parent; a
nested props file without it silently replaces every root default.

## 5. `Directory.Packages.props`

```xml
<Project>
  <!-- every package version of the solution; pins verified on nuget.org 2026-09-28 -->
  <PropertyGroup>
    <ManagePackageVersionsCentrally>true</ManagePackageVersionsCentrally>
    <CentralPackageTransitivePinningEnabled>true</CentralPackageTransitivePinningEnabled>
    <CentralPackageVersionOverrideEnabled>false</CentralPackageVersionOverrideEnabled>
  </PropertyGroup>
  <ItemGroup Label="Every project: analyzers and the one versioning tool">
    <GlobalPackageReference Include="Meziantou.Analyzer" Version="3.0.290" />
    <GlobalPackageReference Include="Microsoft.VisualStudio.Threading.Analyzers" Version="18.7.23" />
    <GlobalPackageReference Include="Roslynator.Analyzers" Version="5.0.0" />
    <GlobalPackageReference Include="Microsoft.CodeAnalysis.BannedApiAnalyzers" Version="5.6.0" />
    <GlobalPackageReference Include="MinVer" Version="8.0.0" />
  </ItemGroup>
  <ItemGroup Label="Runtime 10.0.x, extensions 10.MM.0, OpenTelemetry">
    <PackageVersion Include="Microsoft.Extensions.Hosting" Version="10.0.12" />
    <PackageVersion Include="Microsoft.Extensions.TimeProvider.Testing" Version="10.10.0" />
    <PackageVersion Include="OpenTelemetry.Extensions.Hosting" Version="1.19.1" />
    <PackageVersion Include="OpenTelemetry.Exporter.OpenTelemetryProtocol" Version="1.19.1" />
  </ItemGroup>
  <ItemGroup Label="Tests and benchmarks">
    <PackageVersion Include="xunit.v3" Version="4.0.1" />
    <PackageVersion Include="Microsoft.Testing.Extensions.CodeCoverage" Version="18.11.2" />
    <PackageVersion Include="NSubstitute" Version="6.2.0" />
    <PackageVersion Include="NSubstitute.Analyzers.CSharp" Version="1.0.17" />
    <PackageVersion Include="AwesomeAssertions" Version="9.6.0" />
    <PackageVersion Include="TngTech.ArchUnitNET" Version="0.13.4" />
    <PackageVersion Include="TngTech.ArchUnitNET.xUnitV3" Version="0.13.4" />
    <PackageVersion Include="Testcontainers" Version="4.15.0" />
    <PackageVersion Include="BenchmarkDotNet" Version="0.15.8" />
  </ItemGroup>
<!-- IF:dotnet.profile=service -->
  <ItemGroup Label="Service">
    <PackageVersion Include="Microsoft.AspNetCore.OpenApi" Version="10.0.12" />
    <PackageVersion Include="Microsoft.Extensions.ApiDescription.Server" Version="10.0.12" /> <!-- unverified -->
    <PackageVersion Include="Microsoft.Extensions.Http.Resilience" Version="10.10.0" />
    <PackageVersion Include="Scalar.AspNetCore" Version="2.17.10" />
    <PackageVersion Include="Asp.Versioning.Http" Version="10.2.3" />
    <PackageVersion Include="NetEscapades.AspNetCore.SecurityHeaders" Version="1.3.1" />
    <PackageVersion Include="Microsoft.AspNetCore.Mvc.Testing" Version="10.0.12" />
  </ItemGroup>
<!-- /IF -->
  <!-- gRPC, EF Core, Dapper, Testcontainers modules, Respawn, Serilog: rows from build/dependencies-nuget.md §3 -->
</Project>
```

- `GlobalPackageReference` implies `PrivateAssets="all"`; the rows are the floor of a fresh repository.

## 6. `global.json`

```json
{
  "sdk": { "version": "10.0.100", "rollForward": "disable", "allowPrerelease": false },
  "test": { "runner": "Microsoft.Testing.Platform" }
}
```

`10.0.100` stands for the full current patch of the `10.0.1xx` band; `disable` because `packages.lock.json`
is committed (a library-only repository without lock files uses `latestPatch`).

## 7. `.editorconfig` (excerpt)

```ini
root = true

[*]
charset = utf-8
end_of_line = lf
indent_style = space
indent_size = 4
insert_final_newline = true
trim_trailing_whitespace = true

[*.cs]
max_line_length = 120
csharp_new_line_before_open_brace = all
csharp_prefer_braces = true:warning
csharp_using_directive_placement = outside_namespace:warning
dotnet_sort_system_directives_first = true
csharp_style_namespace_declarations = file_scoped:warning
dotnet_style_namespace_match_folder = true:warning
dotnet_style_predefined_type_for_locals_parameters_members = true:warning
csharp_style_var_for_built_in_types = false:warning
csharp_style_var_when_type_is_apparent = true:warning
csharp_style_var_elsewhere = false:suggestion
csharp_style_prefer_primary_constructors = true:silent
dotnet_style_prefer_collection_expression = when_types_loosely_match:warning

[*.g.cs]
generated_code = true
```

- Naming: `dotnet_naming_symbols`/`_style`/`_rule` triples per row of coding-style §1 (`const` → PascalCase,
  `static` → `s_camelCase`, field → `_camelCase`, interface → `I`), `const`/`static` first.
- This file is the single home of IDE style severities — the `value:warning` suffix (honoured at build
  since .NET 9) and the naming-rule severity; `.globalconfig` never repeats an IDE id and holds the
  `dotnet_diagnostic.<ID>.severity` line of every other id.

## 8. `build/BannedSymbols.txt` and `build/BannedSymbols.Tests.txt`

```text
M:System.DateTime.get_Now;Use TimeProvider.GetUtcNow()
M:System.DateTime.get_UtcNow;Use TimeProvider.GetUtcNow()
M:System.DateTimeOffset.get_Now;Use TimeProvider.GetUtcNow()
M:System.DateTimeOffset.get_UtcNow;Use TimeProvider.GetUtcNow()
T:System.Console;Use ILogger<T> (Program.cs bootstrap: #pragma RS0030 with // why:)
P:System.Threading.Tasks.Task`1.Result;await the task
M:System.Threading.Tasks.Task.Wait;await the task
M:System.Threading.Tasks.Task.Wait(System.Threading.CancellationToken);await the task
M:System.Threading.Tasks.Task.Wait(System.Int32);await the task
M:System.Threading.Tasks.Task.Wait(System.Int32,System.Threading.CancellationToken);await the task
M:System.Threading.Tasks.Task.Wait(System.TimeSpan);await the task
M:System.Threading.Tasks.Task.Wait(System.TimeSpan,System.Threading.CancellationToken);await the task
M:System.Threading.Thread.Sleep(System.Int32);Use Task.Delay(delay, timeProvider, ct)
M:System.Threading.Thread.Sleep(System.TimeSpan);Use Task.Delay(delay, timeProvider, ct)
M:System.GC.Collect;Never in application code
M:System.GC.Collect(System.Int32);Never in application code
M:System.GC.Collect(System.Int32,System.GCCollectionMode);Never in application code
M:System.GC.Collect(System.Int32,System.GCCollectionMode,System.Boolean);Never in application code
M:System.GC.Collect(System.Int32,System.GCCollectionMode,System.Boolean,System.Boolean);Never in application code
T:System.Reflection.Emit.ILGenerator;No dynamic code (trimming and AOT)
```

`build/BannedSymbols.Tests.txt` (test projects, registered in §4):

```text
M:System.Threading.Tasks.Task.Delay(System.Int32);Use FakeTimeProvider.Advance
M:System.Threading.Tasks.Task.Delay(System.Int32,System.Threading.CancellationToken);Use FakeTimeProvider.Advance
M:System.Threading.Tasks.Task.Delay(System.TimeSpan);Use FakeTimeProvider.Advance
M:System.Threading.Tasks.Task.Delay(System.TimeSpan,System.Threading.CancellationToken);Use FakeTimeProvider.Advance
```

- Line format is `<DocumentationCommentId>;<message>`; a method id without a parameter list bans only the
  parameterless overload, so every overload is its own line. Entries are owned by
  [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) §5; this is the complete file.
<!-- IF:dotnet.profile=engine -->
- `build/BannedSymbols.HotPath.txt` (§2; for projects that set `IsHotPathProject`, i.e. hold a `.HotPath`
  namespace — [architecture/hot-path.md](architecture/hot-path.md)) carries that list's hot-path entries:
  `T:System.Linq.Enumerable`, `T:System.Random` and the `System.String.Format` / `Concat` overloads.
<!-- /IF -->

HARD RULE: `BannedSymbols.txt` is registered from the root props for every project; a project-level
`<AdditionalFiles Remove=` or a copy of the file with fewer lines is a defect.

## Anti-patterns

- `<TreatWarningsAsErrors>`, `<Nullable>`, `<LangVersion>` or `<UseArtifactsOutput>` in a `.csproj`, or
  an `<AnalysisLevel>` there other than `latest-All` — root-only; `GuardRootBuildGates` fails a lowered
  gate, review catches the rest.
- `<ContinuousIntegrationBuild>true</ContinuousIntegrationBuild>` without the CI condition.
- `<RestorePackagesWithLockFile>` in `Directory.Build.props` — `IsPackable` is unknown there; `.targets`.
- `<PackageReference Include="xunit.v3" Version="4.0.1" />` — versions live in `Directory.Packages.props`.
- `<GlobalPackageReference Include="Nerdbank.GitVersioning" />` next to `MinVer` — one versioning tool.
- `dotnet_diagnostic.CA1848.severity = warning` inside `.editorconfig` — severities go to `.globalconfig`.
- A `tests/Directory.Build.props` whose first element is a `<PropertyGroup>` — the parent import is missing.
- `M:System.Threading.Tasks.Task.Wait` as the only `Wait` line — the other five overloads stay unbanned.

## Sources

- Customize your build — https://learn.microsoft.com/en-us/visualstudio/msbuild/customize-by-directory
- MSBuild properties for SDK projects — https://learn.microsoft.com/en-us/dotnet/core/project-sdk/msbuild-props
- Central Package Management — https://learn.microsoft.com/en-us/nuget/consume-packages/central-package-management
- global.json — https://learn.microsoft.com/en-us/dotnet/core/tools/global-json
- Analyzer configuration files (`global_level`) — https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/configuration-files
- BannedApiAnalyzers help (`BannedSymbols.txt` format) — https://github.com/dotnet/roslyn-analyzers
- Source Link and deterministic builds — https://github.com/dotnet/sourcelink
- Auditing package dependencies — https://learn.microsoft.com/en-us/nuget/concepts/auditing-packages
- Lock files — https://learn.microsoft.com/en-us/nuget/consume-packages/package-references-in-project-files
- xUnit.net v3 on MTP — https://xunit.net/docs/getting-started/v3/microsoft-testing-platform

See also: [build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md) ·
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) ·
[standards/platform-baseline.md](standards/platform-baseline.md) ·
[build/dependencies-nuget.md](build/dependencies-nuget.md)

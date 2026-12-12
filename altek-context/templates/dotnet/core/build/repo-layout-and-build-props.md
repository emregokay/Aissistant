# Repository layout and build props

The root files of the solution: which exist, what each one owns, and what may never move into a project
file. It is NOT the home of package version policy
([build/dependencies-nuget.md](build/dependencies-nuget.md)), analyzer severities
([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md)), project naming
([architecture/project-structure.md](architecture/project-structure.md)) or the full reference files
([examples/directory-build-props.md](examples/directory-build-props.md)).

## 1. Root file catalog

| File (at `{{REPO_ROOT}}`) | Owns | Scaffold |
|---|---|---|
| `global.json` | SDK pin, roll-forward, test runner | `dotnet new globaljson --roll-forward disable` |
| `Directory.Build.props` | early build defaults — properties only | `dotnet new buildprops` |
| `Directory.Build.targets` | late overrides and custom targets | `dotnet new buildtargets` |
| `Directory.Packages.props` | every package version (CPM) | `dotnet new packagesprops` |
| `.editorconfig` | formatting, style options, naming rules | `dotnet new editorconfig` |
| `.globalconfig` | analyzer severities (`is_global = true`) | hand-written |
| `nuget.config` | sources, mapping, audit sources, signature trust | `dotnet new nugetconfig` |
| `.config/dotnet-tools.json` | pinned local tools | `dotnet new tool-manifest` |
| `{{SOLUTION_NAME}}.slnx` | the ONE solution file | `dotnet new sln --format slnx` |
| `.gitignore` | template output + `artifacts/`, `*.received.*`, `.idea/`, `*.user` | `dotnet new gitignore` |
| `.gitattributes` | `* text=auto`; `*.sh`/`*.verified.*` `eol=lf`; images and keys `binary` | hand-written |
| `README.md` · `CHANGELOG.md` · `LICENSE` | documentation minimums | — |

README and CHANGELOG contents: [development/documentation.md](development/documentation.md).
`*.verified.*` also sets `working-tree-encoding=UTF-8`; no Git LFS; a binary > 5 MB needs an ADR line.

HARD RULE: every file in the catalog exists at the repository root; a build property set in one of them is
never lowered, disabled or redefined in a `.csproj`.

## 2. Top-level folders

| Folder | Content | Rule |
|---|---|---|
| `src/` | one folder per project, `{{ROOT_NAMESPACE}}.<Layer>` | naming per project-structure doc |
| `tests/` | `<Project>.Tests`, `{{ROOT_NAMESPACE}}.IntegrationTests`, `{{ROOT_NAMESPACE}}.ArchitectureTests`, `tests/load/k6/` scripts | `IsTestProject` by name |
| `benchmarks/` | `{{ROOT_NAMESPACE}}.Benchmarks[.<Subsystem>]`, `{{ROOT_NAMESPACE}}.Load` (NBomber) | Release-only (benchmarking doc) |
| `build/` | `CodeAnalysis.{test,host}.globalconfig`, `BannedSymbols*.txt`, CI scripts (`check-*.sh`), shared `.targets` | imported from root |
| `docs/` | `decisions/NNNN-title.md` ADRs (MADR); `openapi/*.json` (service); DocFX articles | DocFX output (`_site/`, `api/`) git-ignored |
<!-- IF:dotnet.grpc -->
| `contracts/proto/` | `.proto` sources ([standards/grpc.md](standards/grpc.md)) | never copied |
<!-- /IF -->
| `artifacts/` | all build output (`UseArtifactsOutput`) | git-ignored |
| `.github/` | workflows, `dependabot.yml`, `CODEOWNERS` | CI contract |

Owners: [architecture/project-structure.md](architecture/project-structure.md) ·
[quality/benchmarking.md](quality/benchmarking.md) · [development/documentation.md](development/documentation.md) ·
[build/ci-pipeline.md](build/ci-pipeline.md). No other top-level code folder exists; `bin/`, `obj/`,
`packages/` and `TestResults/` never appear in the tree.

## 3. `global.json`

Its content (`sdk.version`, `rollForward`, `allowPrerelease`, `test.runner`) is owned by
[standards/platform-baseline.md](standards/platform-baseline.md) §3 — `rollForward: disable` in every repo
that commits `packages.lock.json`; the reference file is
[examples/directory-build-props.md](examples/directory-build-props.md) §6. The SDK version moves only
through the dependency bot's `dotnet-sdk` PR
([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) §7).

## 4. `Directory.Build.props` and `Directory.Build.targets`

```xml
<Project>                                             <!-- Directory.Build.props: properties only -->
  <PropertyGroup>
    <TargetFramework>{{DOTNET_TFM}}</TargetFramework>
    <LangVersion>{{CSHARP_VERSION}}.0</LangVersion>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
    <AnalysisLevel>latest-Recommended</AnalysisLevel> <!-- engine hosts, packable libs: latest-All in their csproj -->
    <EnforceCodeStyleInBuild>true</EnforceCodeStyleInBuild>
    <UseArtifactsOutput>true</UseArtifactsOutput>
    <IsPackable>false</IsPackable>
    <IsTestProject Condition="$(MSBuildProjectName.EndsWith('Tests'))">true</IsTestProject>
  </PropertyGroup>
</Project>
```

| Rule | Value |
|---|---|
| Split | `.props` = properties, evaluated before the project; `.targets` = targets and overrides, after |
| `TargetFramework`, `LangVersion` | values, multi-targeting and forbidden forms: [standards/platform-baseline.md](standards/platform-baseline.md) §2 |
| Blocks | analyzer · audit · release blocks hold the values of their owner docs (below) |
| Folder override | `tests/Directory.Build.props` begins with an `<Import>` of the parent (below) |
| Per-project | a `.csproj` holds only `Sdk`, `OutputType`, opt-in switches (`IsPackable`, a raised `AnalysisLevel`), references and items |

Block owners: [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) ·
[security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) ·
[build/release-and-versioning.md](build/release-and-versioning.md). Parent import:
`$([MSBuild]::GetPathOfFileAbove('Directory.Build.props', '$(MSBuildThisFileDirectory)../'))`.

HARD RULE: `LangVersion`, `TreatWarningsAsErrors`, `Nullable`, `AnalysisLevel`, `EnforceCodeStyleInBuild`
and `UseArtifactsOutput` live in `Directory.Build.props` only; a `.csproj` that sets any of them fails review.

## 5. `Directory.Packages.props` (central package management)

- `<ManagePackageVersionsCentrally>true</ManagePackageVersionsCentrally>`; one `<PackageVersion>` row per
  package; analyzers and the versioning tool are `<GlobalPackageReference>` rows.
- `CentralPackageTransitivePinningEnabled` is `true` for applications and `false` for packable libraries;
  `CentralPackageVersionOverrideEnabled` is `false`.
- Versions, floating versions, licenses, pruning: [build/dependencies-nuget.md](build/dependencies-nuget.md).

HARD RULE: a `<PackageReference>` with a `Version=` attribute is forbidden while CPM is enabled (NU1008).

## 6. `.editorconfig`, `.globalconfig`, `nuget.config`, tool manifest

| File | Rule |
|---|---|
| `.editorconfig` | `root = true`; formatting, `csharp_style_*`/`dotnet_style_*` options with their IDE severity suffix, naming rules |
| `.globalconfig` | `is_global = true`, `global_level = 100`; `dotnet_diagnostic.<ID>.severity` rows only, no IDE id |
| `build/CodeAnalysis.test.globalconfig` · `…host.globalconfig` | `global_level = 200`; `GlobalAnalyzerConfigFiles` for `tests/` / `.Host` projects |
| `nuget.config` | `<clear/>` + one source, `<auditSources>`, `<packageSourceMapping>`, signature trust |
| `.config/dotnet-tools.json` | pinned tools, `dotnet tool restore` in CI; `-g` installs forbidden |

Precedence: CLI `-warnaserror` > `.editorconfig` > `.globalconfig` > analyzer defaults. Severity values:
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md); source mapping:
[build/dependencies-nuget.md](build/dependencies-nuget.md); signature trust and audit sources:
[security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md).

| Local tool | Pin (2026-09-28) | Used by |
|---|---|---|
| `dotnet-reportgenerator-globaltool` | 5.5.11 | coverage report |
| `dotnet-stryker` | 5.0.0 | mutation gate |
| `CycloneDX` | 6.2.0 | SBOM |
<!-- IF:dotnet.data=efcore -->
| `dotnet-ef` | 10.0.12 (unverified) | migrations ([data/ef-core.md](data/ef-core.md)) |
<!-- /IF -->

Tool owners: [quality/testing.md](quality/testing.md) ·
[quality/testing-integration.md](quality/testing-integration.md) ·
[security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md).

## 7. Solution file and artifacts output

- The solution is `{{SOLUTION_NAME}}.slnx` (XML; SDK ≥ 9.0.200, the default of `dotnet new sln` in the
  .NET 10 SDK). An existing `.sln` is converted once with `dotnet sln migrate` and deleted.
- Solution folders mirror the top-level folders (`src`, `tests`, `benchmarks`); every project on disk is in
  the solution and every solution entry exists on disk (`dotnet sln list` = `find … -name '*.csproj'`).
- `UseArtifactsOutput=true` puts every output under `artifacts/<type>/<project>/<pivot>` — `bin`, `obj`,
  `publish`, `package`; the property is honoured only from `Directory.Build.props`, never from a `.csproj`;
  `ArtifactsPath` overrides the location for out-of-tree builds only.

HARD RULE: exactly one solution file, `.slnx`; a `.sln` next to it is forbidden.

## Anti-patterns

- `<TreatWarningsAsErrors>false`, `<Nullable>disable`, `<AnalysisLevel>` or `<LangVersion>` in a `.csproj`.
- `<LangVersion>latest` / `<LangVersion>preview` anywhere; `<AnalysisMode>` next to `<AnalysisLevel>`.
- `<PackageReference Include="…" Version="…"` while `Directory.Packages.props` exists.
- `<UseArtifactsOutput>` in a `.csproj`; `bin/` or `obj/` tracked by git.
- `{{SOLUTION_NAME}}.sln` beside `{{SOLUTION_NAME}}.slnx`; a project on disk missing from the solution.
- `global.json` without `sdk.version`; `"rollForward": "latestMajor"`; `"allowPrerelease": true`.
- `.editorconfig` without `root = true`; severities in `.editorconfig` that duplicate `.globalconfig` rows.
- `dotnet tool install -g` in a workflow; a tool used in CI that is missing from `dotnet-tools.json`.
- A second `Directory.Build.props` that does not `<Import>` the parent — it silently replaces every default.

## Sources

- Customize your build — https://learn.microsoft.com/en-us/visualstudio/msbuild/customize-by-directory
- Artifacts output layout — https://learn.microsoft.com/en-us/dotnet/core/sdk/artifacts-output
- global.json overview — https://learn.microsoft.com/en-us/dotnet/core/tools/global-json
- CPM — https://learn.microsoft.com/en-us/nuget/consume-packages/central-package-management
- SDK MSBuild properties — https://learn.microsoft.com/en-us/dotnet/core/project-sdk/msbuild-props
- Configure C# language version —
  https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/configure-language-version
- Analyzer configuration files —
  https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/configuration-files
- nuget.config reference — https://learn.microsoft.com/en-us/nuget/reference/nuget-config-file
- .NET local tools — https://learn.microsoft.com/en-us/dotnet/core/tools/local-tools-how-to-use
- `dotnet new` SDK templates — https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-new-sdk-templates
- Introducing slnx support — https://devblogs.microsoft.com/dotnet/introducing-slnx-support-dotnet-cli/
- Verify snapshot `.gitattributes` guidance — https://github.com/VerifyTests/Verify

See also: [build/dependencies-nuget.md](build/dependencies-nuget.md) ·
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) ·
[standards/platform-baseline.md](standards/platform-baseline.md) ·
[architecture/project-structure.md](architecture/project-structure.md) ·
[build/ci-pipeline.md](build/ci-pipeline.md) ·
[examples/directory-build-props.md](examples/directory-build-props.md)

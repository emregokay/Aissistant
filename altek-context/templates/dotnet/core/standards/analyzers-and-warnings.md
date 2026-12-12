# Analyzers and warnings

Which analyzers run on every build, where their severities live, which APIs are banned and how a warning
may be suppressed. The style rules themselves are owned by
[standards/coding-style.md](standards/coding-style.md); the complete `Directory.Build.props` by
[examples/directory-build-props.md](examples/directory-build-props.md); NuGet audit warnings (NU19xx) by
[security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md).

## 1. Build gates (`Directory.Build.props`)

```xml
<PropertyGroup>
  <Nullable>enable</Nullable>
  <ImplicitUsings>enable</ImplicitUsings>
  <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
  <AnalysisLevel>latest-Recommended</AnalysisLevel>   <!-- engine hosts, packable libs: latest-All in their csproj -->
  <EnforceCodeStyleInBuild>true</EnforceCodeStyleInBuild>
</PropertyGroup>
<ItemGroup>
  <AdditionalFiles Include="$(MSBuildThisFileDirectory)build/BannedSymbols.txt" Link="BannedSymbols.txt" />
</ItemGroup>
```

| Property | Value | Rule |
|---|---|---|
| `TreatWarningsAsErrors` | `true` | set once at the root; a csproj never sets `false` |
| `AnalysisLevel` | `latest-Recommended` at the root; an engine host or packable library raises it to `latest-All` in its own csproj | compound form only; a project may raise the level, never lower it |
| `AnalysisMode`, `EnableNETAnalyzers` | absent | superseded by the compound `AnalysisLevel` |
| NetAnalyzers `PackageReference` | absent | SDK-bundled on .NET 5+; the package turns the SDK copy off |
| `EnforceCodeStyleInBuild` | `true` | IDExxxx rules fail `dotnet build`, not only the IDE |
| `WarningsNotAsErrors` | `NU1901;NU1902` at most (separate audit pipeline) | never an analyzer id |
| Rule-set pin (`10.0-Recommended`) | not used | allowed only with a dated upgrade task |

HARD RULE: `TreatWarningsAsErrors`, `AnalysisLevel` and `EnforceCodeStyleInBuild` are set in the root
`Directory.Build.props` and never lowered in a csproj, a `Directory.Build.props` below the root or CI.

HARD RULE: a `PackageReference` to `Microsoft.CodeAnalysis.NetAnalyzers`, or `<EnableNETAnalyzers>` in
any props/csproj, is a defect.

## 2. Configuration files

| File | Holds | Precedence |
|---|---|---|
| `.editorconfig` (`root = true`) | style options with `:severity`, naming — the IDE ids | beats `.globalconfig` |
| `.globalconfig` (`is_global = true`) | `dotnet_diagnostic.<ID>.severity` lines: CA, CS, MA, VSTHRD, RCS, RS, xUnit | `global_level = 100` |
| `build/CodeAnalysis.test.globalconfig` | test relaxations (CS1591, CA1707 `none`) | `global_level = 200`, test props |
| `build/CodeAnalysis.host.globalconfig` | CS1591 `none` for the `*.Host` project | `global_level = 200`, root props |
| `build/BannedSymbols.txt` (+ `.Tests`, `.HotPath`) | banned API lists (§5) | `AdditionalFiles` |
| CLI `-warnaserror` | CI build only | beats every file |

- One severity per id in one file: IDE ids get theirs only from the `.editorconfig` option form
  (`option = value:severity`, honoured at build since .NET 9); every other id only from a `dotnet_diagnostic`
  line in `.globalconfig`. The two `build/CodeAnalysis.*.globalconfig` files are the only relaxations.
- `dotnet format --verify-no-changes --severity warn` is the formatting gate; developers run `dotnet format`
  before committing. Wiring: [build/ci-pipeline.md](build/ci-pipeline.md).

## 3. Analyzer packages (versions verified 2026-09-28)

| Package | Version | Ids | Status |
|---|---|---|---|
| Microsoft.CodeAnalysis.NetAnalyzers | SDK 10.0.x | CA | required, implicit; never a `PackageReference` |
| Roslyn IDE style rules | SDK | IDE | required via `EnforceCodeStyleInBuild` |
| Meziantou.Analyzer | 3.0.290 | MA | required |
| Microsoft.VisualStudio.Threading.Analyzers | 18.7.23 | VSTHRD | required; VSTHRD001/010/011/012 `none` |
| Roslynator.Analyzers | 5.0.0 | RCS | required; opt-in ids in `.globalconfig`; `.Formatting` not used |
| Microsoft.CodeAnalysis.BannedApiAnalyzers | 5.6.0 | RS0030 | required |
| Microsoft.CodeAnalysis.PublicApiAnalyzers | 5.6.0 | RS0016/RS0017 | packable libraries only |
| xunit.analyzers / NSubstitute.Analyzers.CSharp | 2.1.0 / 1.0.17 | xUnit / NS | test projects |
| SonarAnalyzer.CSharp | 10.34.0 | S | optional, after SSAL licence review |
| StyleCop.Analyzers | 1.1.118 (2019-04-29) | SA | forbidden — dormant since 2019 |

- Registration: `GlobalPackageReference` in `Directory.Packages.props` with `PrivateAssets="all"`
  ([build/dependencies-nuget.md](build/dependencies-nuget.md)); a csproj never adds an analyzer package.

HARD RULE: `StyleCop.Analyzers` is forbidden; IDE rules plus `dotnet format` cover its scope.

## 4. Severity escalations (`.globalconfig`)

| Id | Rule | Severity |
|---|---|---|
| CA1852 | seal internal types | warning |
| CA2254 / CA2017 / CA2023 | static log template / placeholder count / braces | error |
| CA1848 | use `[LoggerMessage]` delegates | warning |
| CA2007 / MA0004 | `ConfigureAwait(false)` | warning in packable libraries only; `none` elsewhere |
| CA2200 | rethrow with `throw;` | error |
| VSTHRD100 / VSTHRD002 | `async void` / sync-over-async | error |
| VSTHRD110 / VSTHRD200 / VSTHRD114 | unobserved task / `Async` suffix / null `Task` | error |
| MA0032 / MA0040 | forward the `CancellationToken` | error |
| MA0134 | observe fire-and-forget tasks | error |
| RS0030 | banned API used | error |
| xUnit1030 / xUnit1051 | no `ConfigureAwait` in tests / use `TestContext` token | warning |
| CS1591 | missing XML doc | warning in shipped projects; `none` in tests, benchmarks, hosts |

- Rule semantics are owned elsewhere: async by [standards/async-discipline.md](standards/async-discipline.md),
  logging by [standards/logging.md](standards/logging.md). This table only fixes severities.
- IDE0130, IDE0161, IDE1006 and IDE0300–IDE0305 are `warning` through the `.editorconfig` options of
  [standards/coding-style.md](standards/coding-style.md); a `dotnet_diagnostic.IDE*` line here is a defect.

<!-- IF:dotnet.profile=engine -->
### Engine: performance rules as errors

Engine hosts raise `AnalysisLevel` to `latest-All` in their csproj, and these ids are `error`: CA1848
(`LoggerMessage`), CA1849 (async call in async method), CA1859 (concrete types), CA1860 (`Count`/`Length`
over `Any()`), CA1861 (constant arrays as arguments), CA1869 (cache `JsonSerializerOptions`), CA1870 (cache
`SearchValues`), CA1873 (expensive logging arguments). Each id gets its own `dotnet_diagnostic` line; the
category form (`dotnet_analyzer_diagnostic.category-Performance.severity`) would escalate every CA18xx and
is not used.
Bans that analyzers cannot express (LINQ, closures, boxing per event) are owned by
[architecture/hot-path.md](architecture/hot-path.md).
<!-- /IF -->

## 5. Banned APIs (`build/BannedSymbols*.txt`)

| File | Banned — every overload is its own line | Message |
|---|---|---|
| `BannedSymbols.txt` | `M:System.DateTime.get_Now`, `get_UtcNow`; the same two on `DateTimeOffset` | `TimeProvider.GetUtcNow()` |
| same | `T:System.Console` | `ILogger<T>`; `Program.cs` bootstrap: `#pragma` RS0030 + `// why:` |
| same | ``P:System.Threading.Tasks.Task`1.Result``, every `Task.Wait` overload | await the task |
| same | `Thread.Sleep(Int32)`, `Thread.Sleep(TimeSpan)` | `Task.Delay(delay, timeProvider, ct)` |
| same | every `GC.Collect` overload; `T:System.Reflection.Emit.ILGenerator` | never in application code |
| `BannedSymbols.Tests.txt` | every `Task.Delay` overload without a `TimeProvider` | `FakeTimeProvider.Advance` |

- Line format `<DocumentationCommentId>;<message>`; an id without a parameter list bans only the
  parameterless overload. Literal files:
  [examples/directory-build-props.md](examples/directory-build-props.md) §8.
<!-- IF:dotnet.profile=engine -->
- A project holding a `.HotPath` namespace sets `<IsHotPathProject>true</IsHotPathProject>`, which adds
  `build/BannedSymbols.HotPath.txt`: `T:System.Linq.Enumerable`, `T:System.Random` and every
  `String.Format`/`String.Concat` overload ([architecture/hot-path.md](architecture/hot-path.md)).
<!-- /IF -->

HARD RULE: an entry leaves a `build/BannedSymbols*.txt` file only through an ADR; no project opts out.

## 6. Suppression policy

| Mechanism | Allowed scope | Required form |
|---|---|---|
| `#pragma warning disable/restore <ID>` | one statement or member | `// why: <reason>` on the disable line |
| `[SuppressMessage("Cat", "ID", Justification = "...")]` | one member or type | non-empty `Justification` |
| `.globalconfig` severity `none` | repo-wide policy | comment line above: reason, date, owner |
| `<NoWarn>` in a csproj | never for analyzer ids | relaxations go through `build/CodeAnalysis.*.globalconfig` |
| Repo-wide `WarningsNotAsErrors` | NU1901/NU1902 only (§1) | — |

HARD RULE: every suppression names a single id and carries a justification (`// why:` or `Justification`);
a bare `#pragma warning disable`, `[SuppressMessage]` without `Justification`, or a `<NoWarn>` carrying an
analyzer id fails review.

- A suppression is a local exception, not a policy change: the third suppression of the same id in one
  project triggers a `.globalconfig` decision (keep as error, or `none` with a dated reason).
- Generated code is excluded with `<auto-generated/>` headers or `generated_code = true` in `.editorconfig`,
  never with suppressions in hand-written files.

## Anti-patterns

- `<TreatWarningsAsErrors>false</TreatWarningsAsErrors>` or `<AnalysisLevel>none` in any csproj.
- `<AnalysisMode>`, `<EnableNETAnalyzers>`, `PackageReference Include="Microsoft.CodeAnalysis.NetAnalyzers"`.
- `PackageReference Include="StyleCop.Analyzers"`; an analyzer `PackageReference` inside a csproj
  (belongs in `Directory.Packages.props` as `GlobalPackageReference`).
- `#pragma warning disable CA1031` with no `// why:`; `[SuppressMessage]` without `Justification`.
- `<NoWarn>CA1848;IDE0161</NoWarn>`, `<NoWarn>CS1591</NoWarn>` — relax in `build/CodeAnalysis.*.globalconfig`.
- `dotnet_diagnostic.IDE0161.severity` in `.globalconfig`; `dotnet_diagnostic.CA1848.severity` in
  `.editorconfig` — one home per id kind (§2).
- `dotnet_diagnostic.CA2007.severity = warning` in a Host or app-internal project.
- A project without `BannedSymbols.txt` in `AdditionalFiles`; `DateTime.Now` compiled without RS0030.

## Sources

- Code analysis overview (AnalysisLevel, SDK analyzers) —
  https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/overview
- MSBuild properties (AnalysisLevel, EnforceCodeStyleInBuild) —
  https://learn.microsoft.com/en-us/dotnet/core/project-sdk/msbuild-props
- Analyzer configuration files (.editorconfig, .globalconfig) —
  https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/configuration-files
- Compiler options: errors and warnings —
  https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/compiler-options/errors-warnings
- Performance rules CA18xx —
  https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/quality-rules/performance-warnings
- CA2007 — https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/quality-rules/ca2007
- BannedApiAnalyzers help (BannedApiAnalyzers.Help.md) — https://github.com/dotnet/roslyn-analyzers
- Meziantou.Analyzer — https://github.com/meziantou/Meziantou.Analyzer
- Roslynator — https://github.com/dotnet/roslynator
- vs-threading analyzers (VSTHRD) — https://microsoft.github.io/vs-threading/analyzers/index.html
- SonarAnalyzer.CSharp — https://github.com/SonarSource/sonar-dotnet
- StyleCop.Analyzers on NuGet (last stable 2019) — https://www.nuget.org/packages/StyleCop.Analyzers
- dotnet format — https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-format

See also: [standards/coding-style.md](standards/coding-style.md) ·
[standards/platform-baseline.md](standards/platform-baseline.md) ·
[standards/async-discipline.md](standards/async-discipline.md) ·
[standards/logging.md](standards/logging.md) ·
[build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md) ·
[examples/directory-build-props.md](examples/directory-build-props.md)

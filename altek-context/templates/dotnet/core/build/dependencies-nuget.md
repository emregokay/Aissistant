# Dependencies and NuGet policy

Which packages may enter the dependency graph, how every version is pinned and moved, where packages
resolve from and which licenses are allowed. It is NOT the home of the root file shapes
([build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md)), of audit, lock files
and signature trust ([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md)) or of
the analyzer package set ([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md)).

## 1. Central package management in practice

| Rule | Value |
|---|---|
| Version source | one `<PackageVersion>` row per package id in `Directory.Packages.props`; nowhere else |
| Version form | exact (`10.0.12`); no floating (`10.*`), no range (`[10.0,11.0)`), no `-preview`/`-rc` on `main` |
| Transitive fix (apps) | a `<PackageVersion>` row with no `<PackageReference>` pins the transitive package |
| Transitive fix (libraries) | bump the direct dependency, or add a direct reference (it becomes a nuspec dependency) |
| `VersionOverride` | disabled; a project that needs another version is a defect — align the graph or split it |
| Global packages | analyzers and the versioning tool only, as `<GlobalPackageReference PrivateAssets="all">` |
| Adding a package | `<PackageVersion>` row + `<PackageReference>` + regenerated `packages.lock.json` in ONE PR |
| Removing a package | the row leaves with the last reference; an orphan `<PackageVersion>` row fails review |

HARD RULE: every version is an exact version in `Directory.Packages.props`; floating versions, version
ranges, wildcards and prerelease versions on `main` are forbidden.

## 2. Version policy: what moves together

| Set | Members | Rule |
|---|---|---|
| Runtime-aligned (`10.0.x`) | `Microsoft.Extensions.Hosting`, `Microsoft.AspNetCore.*`, `Microsoft.EntityFrameworkCore.*` | one patch across the set; moves with `global.json` on Patch Tuesday |
| Extensions line (`10.MM.0`) | `Microsoft.Extensions.Http.Resilience`, `.Telemetry`, `.TimeProvider.Testing`, `.Caching.Hybrid` | one version; monthly |
| gRPC | `Grpc.AspNetCore`, `Grpc.Net.Client`, `Grpc.Net.ClientFactory`, `Grpc.Tools` | one version |
| OpenTelemetry | core packages share one version; `OpenTelemetry.Instrumentation.*` share one version | per bot PR |
| Test platform | `xunit.v3`, `xunit.analyzers`, `Microsoft.Testing.*` | the MTP version the xunit.v3 release names |
| Aspire | `Aspire.Hosting.*`, `Aspire.AppHost.Sdk` | one version; minors never mixed |
| Everything else | — | exact pin; bot PR after the 7-day cooldown |

- Majors of analyzers and test frameworks arrive as dependency-bot PRs
  ([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) §7) and merge within
  30 days; new warnings are fixed in that PR, never suppressed
  ([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md)).
- `dotnet package list --outdated --include-transitive` runs in the daily `audit` job
  ([build/ci-pipeline.md](build/ci-pipeline.md)); its output is the job summary.
- A pin older than 24 months (`HdrHistogram` 2.5.0, 2017-09-29; `AutoFixture` 4.18.1, 2023-11-28;
  `NSubstitute.Analyzers.CSharp` 1.0.17, 2024-02-11) carries an ADR line stating why it stays and what
  replaces it.
- A prerelease version is evaluated on a branch and removed before merge; `main` never carries one.

## 3. Baseline pin catalog (nuget.org, verified 2026-09-28)

| Package | Pin | Note |
|---|---|---|
| `Microsoft.Extensions.Hosting` · `Microsoft.AspNetCore.OpenApi` | 10.0.12 | runtime-aligned set |
| `Scalar.AspNetCore` · `Asp.Versioning.Http` · `NetEscapades.AspNetCore.SecurityHeaders` | 2.17.10 · 10.2.3 · 1.3.1 | service; `Microsoft.Extensions.ApiDescription.Server` runtime-aligned (unverified) |
| `Microsoft.Extensions.Http.Resilience` · `Microsoft.Extensions.TimeProvider.Testing` | 10.10.0 | `Polly.Core` 8.8.0 |
| `Grpc.AspNetCore` · `Grpc.Net.Client` · `Grpc.Tools` | 2.84.0 | `Google.Protobuf` 3.36.2 |
| `OpenTelemetry` · `OpenTelemetry.Exporter.OpenTelemetryProtocol` | 1.19.1 | instrumentation 1.19.0 |
| `Microsoft.EntityFrameworkCore` · `Npgsql.EntityFrameworkCore.PostgreSQL` | 10.0.12 · 10.0.3 | `Dapper` 2.1.89 |
| `xunit.v3` · `xunit.analyzers` · `Microsoft.Testing.Platform` | 4.0.1 · 2.1.0 · 2.4.1 | coverage ext. 18.11.2 |
| `TUnit` | 1.70.1 | `dotnet.test_framework=tunit` |
| `NSubstitute` · `AwesomeAssertions` · `Shouldly` | 6.2.0 · 9.6.0 · 4.3.0 | `NSubstitute.Analyzers.CSharp` 1.0.17 |
| `Testcontainers` · `Respawn` · `Bogus` · `Verify.XunitV3` | 4.15.0 · 7.0.0 · 35.6.5 · 33.1.5 | |
| `TngTech.ArchUnitNET` · `BenchmarkDotNet` | 0.13.4 · 0.15.8 | 0.16.0-preview skipped |
| `Meziantou.Analyzer` · `Roslynator.Analyzers` · `Microsoft.VisualStudio.Threading.Analyzers` · `Microsoft.CodeAnalysis.BannedApiAnalyzers` | 3.0.290 · 5.0.0 · 18.7.23 · 5.6.0 | global |
| `MinVer` · `CycloneDX` · `dotnet-reportgenerator-globaltool` · `dotnet-stryker` | 8.0.0 · 6.2.0 · 5.5.11 · 5.0.0 | MinVer global; the rest in the tool manifest |
| `Serilog` · `Serilog.AspNetCore` | 4.4.0 · 10.0.0 | `dotnet.logging=serilog` only |
| `Aspire.Hosting.AppHost` · `Aspire.AppHost.Sdk` | 13.5.4 | needs the .NET 10 SDK |
| `MessagePack` · `protobuf-net` · `StackExchange.Redis` | 3.1.10 · 3.4.30 · 3.3.1 | Redis 3.x = RESP3 default |

The catalog seeds `Directory.Packages.props` (reference file:
[examples/directory-build-props.md](examples/directory-build-props.md)); the bot moves it forward. A pin
below the catalog on `{{GENERATED_DATE}}` is a dated upgrade task, not a policy.

## 4. Allowed licenses

| Tier | License expressions | Rule |
|---|---|---|
| Allowed | `MIT`, `Apache-2.0`, `BSD-2-Clause`, `BSD-3-Clause`, `0BSD`, `ISC`, `MS-PL`, `PostgreSQL` (Npgsql), `CC0-1.0`, `Unlicense` | no review |
| Review (ADR) | `MPL-2.0`; `LGPL-2.1`/`LGPL-3.0` (unmodified, loaded as an assembly); `LicenseRef-*` custom texts (Sonar Source-Available); commercial keys; maintenance-fee terms (Verify) | ADR names the terms and the payer |
| Forbidden | `GPL-*`, `AGPL-*`, `SSPL-*`, `BUSL-*`; no license metadata (`licenseUrl` only or none) | never, directly or transitively |

- Gate: `build/check-licenses.sh` reads `components[].licenses` from the CycloneDX SBOM of the `audit`
  job ([build/ci-pipeline.md](build/ci-pipeline.md)) and fails on an expression outside the allowed
  tier unless `build/licenses.json` lists the package id with its ADR number.
- A commercial key (`MT_LICENSE` for MassTransit ≥ 9, the Xceed key for FluentAssertions ≥ 8) lives in
  the CI secret store — name only in the repo
  ([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md)).

HARD RULE: a package whose license is outside the allowed tier enters the graph — directly or
transitively — only with an accepted ADR; a forbidden-tier license never enters.

## 5. Package status catalog

| Package | Status | Reason | Use instead |
|---|---|---|---|
| `Moq` | forbidden | SponsorLink in 4.20.0 (2023-08) hashed developer emails | `NSubstitute`, `FakeItEasy` |
| `FluentAssertions` ≥ 8 | forbidden without key | commercial (Xceed) since 8.0.0 (2025-01-14) | `AwesomeAssertions`; 7.x frozen |
| `StyleCop.Analyzers` | forbidden | last stable 1.1.118 (2019-04-29) | IDE rules + `dotnet format` |
| `NetArchTest.Rules` | forbidden | 1.3.2 (2021-05-23), unmaintained | `TngTech.ArchUnitNET` |
| `coverlet.collector` · `coverlet.msbuild` · `Microsoft.NET.Test.Sdk` | forbidden | VSTest-only; break MTP mode | `Microsoft.Testing.Extensions.CodeCoverage`, `coverlet.MTP` |
| `Microsoft.CodeAnalysis.NetAnalyzers` | forbidden | disables the SDK-bundled analyzers | nothing — SDK-bundled |
| `MassTransit` ≥ 9 | ADR-gated | license key required | `WolverineFx` 6.40.0; `MassTransit` 8.5.10 (vendor-unsupported) |
| `Verify.*` released after 2026-09-01 | ADR-gated | maintenance fee for revenue orgs ≥ US$10k | fee recorded; `Verify` stays |
| `HdrHistogram` 2.5.0 | ADR-gated | frozen since 2017-09-29 | `System.Diagnostics.Metrics` histograms |
| `Newtonsoft.Json` | transitive only | serializer decision | `System.Text.Json` ([standards/serialization.md](standards/serialization.md)) |

HARD RULE: a forbidden-row package never appears in `Directory.Packages.props` or a `<PackageReference>`.

HARD RULE: one library per concern — a second JSON serializer, mocking library, assertion library, DI
container, versioning tool, ORM or Result type is forbidden; each choice has an ADR
([development/documentation.md](development/documentation.md)).

## 6. Sources and mapping (`nuget.config`)

```xml
<packageSources>
  <clear />
  <add key="nuget.org" value="https://api.nuget.org/v3/index.json" />
  <add key="internal" value="https://<feed-host>/v3/index.json" />   <!-- only with internal packages -->
</packageSources>
<packageSourceMapping>
  <packageSource key="nuget.org"><package pattern="*" /></packageSource>
  <packageSource key="internal"><package pattern="{{ROOT_NAMESPACE}}.*" /></packageSource>
</packageSourceMapping>
```

| Rule | Value |
|---|---|
| Sources | `<clear/>` then nuget.org; an internal feed only when the repository consumes internal packages |
| Mapping | mandatory with > 1 source (NU1507 fails the build); the internal feed maps prefixes, never `*` |
| Prefix | internal packages start with `{{ROOT_NAMESPACE}}.`; that prefix never resolves from nuget.org |
| Local feeds | `file://` or folder sources are forbidden in the committed file (user-level `nuget.config` only) |
| Trust | `signatureValidationMode`, `trustedSigners`, `auditSources`: [security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) |

HARD RULE: with more than one package source, every package id resolves through `packageSourceMapping`
to exactly one source; a wildcard pattern on a source other than nuget.org is forbidden.

## 7. Pruning and framework-provided packages

- `RestoreEnablePackagePruning` keeps its `net10.0` default (`true`); NU1510 (a reference the shared
  framework already provides) fails the CI build under `-warnaserror` — remove the row and reference.
- Framework-provided on `{{DOTNET_TFM}}`: `System.Text.Json`, `System.Threading.Channels`,
  `System.IO.Pipelines`, `System.Memory`, `Microsoft.Bcl.TimeProvider`, `Microsoft.Bcl.AsyncInterfaces`;
  a `<PackageVersion>` row for them exists only while a project targets `netstandard2.0` or `net8.0`.
- A `<PackageReference>` whose types no source file uses is a dead dependency; the reviewer reads the
  graph delta (`dotnet package list --include-transitive`) of every dependency PR.

## Anti-patterns

- `Version="10.*"`, `Version="[10.0,11.0)"`, `-preview.` or `-rc.` in `Directory.Packages.props` on `main`.
- `VersionOverride="` in a `.csproj`; `<CentralPackageVersionOverrideEnabled>true`.
- `Include="Moq"`, `Include="FluentAssertions" Version="8`, `Include="StyleCop.Analyzers"`,
  `Include="NetArchTest.Rules"`, `Include="coverlet.collector"`, `Include="Microsoft.NET.Test.Sdk"`,
  `Include="Microsoft.CodeAnalysis.NetAnalyzers"`.
- `Include="MassTransit" Version="9` or `Include="HdrHistogram"` without an ADR line in `build/licenses.json`.
- Two sources in `nuget.config` without `<packageSourceMapping>`; `<package pattern="*"` under the internal feed.
- `<PackageVersion Include="System.Text.Json"` in a `net10.0`-only repository; `<NoWarn>NU1510`;
  `<RestoreEnablePackagePruning>false`.
- `Grpc.AspNetCore` and `Grpc.Tools`, or two `OpenTelemetry.*` core packages, at different versions.
- A `<PackageReference>` added without its `<PackageVersion>` row and lock-file change in the same PR.
- A package with `licenseUrl` only (no `PackageLicenseExpression`) admitted without an ADR.

## Sources

- Central Package Management — https://learn.microsoft.com/en-us/nuget/consume-packages/central-package-management
- PackageReference: floating versions, pruning, lock files —
  https://learn.microsoft.com/en-us/nuget/consume-packages/package-references-in-project-files
- NuGet security best practices — https://learn.microsoft.com/en-us/nuget/concepts/security-best-practices
- nuget.config reference — https://learn.microsoft.com/en-us/nuget/reference/nuget-config-file
- What's new in the .NET 10 SDK (package pruning) — https://learn.microsoft.com/en-us/dotnet/core/whats-new/dotnet-10/sdk
- Code analysis overview (NetAnalyzers package vs SDK analyzers) —
  https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/overview
- MTP code coverage (collector compatibility) —
  https://learn.microsoft.com/en-us/dotnet/core/testing/microsoft-testing-platform-code-coverage
- Moq SponsorLink issue #1372 — https://github.com/devlooped/moq/issues/1372
- Xceed FluentAssertions licensing — https://xceed.com/products/unit-testing/fluent-assertions/
- AwesomeAssertions — https://github.com/AwesomeAssertions/AwesomeAssertions
- MassTransit license agreement — https://massient.com/license
- Verify maintenance fee — https://github.com/VerifyTests/Verify/blob/main/docs/maintenance-fee.md
- StyleCop.Analyzers on NuGet — https://www.nuget.org/packages/StyleCop.Analyzers
- ArchUnitNET — https://github.com/TNG/ArchUnitNET
- CycloneDX for .NET (SBOM with license data) — https://github.com/CycloneDX/cyclonedx-dotnet
- Dependabot options —
  https://docs.github.com/en/code-security/dependabot/working-with-dependabot/dependabot-options-reference

See also: [build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md) ·
[security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) ·
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) ·
[standards/platform-baseline.md](standards/platform-baseline.md) ·
[build/ci-pipeline.md](build/ci-pipeline.md) ·
[examples/directory-build-props.md](examples/directory-build-props.md)

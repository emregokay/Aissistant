# Platform baseline

Which runtime, SDK band and C# language version every project in this repository compiles against, when
those pins move, and which language features are allowed. It does not own the rest of
`Directory.Build.props` ([build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md)),
analyzer settings ([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md)) or
package version policy ([build/dependencies-nuget.md](build/dependencies-nuget.md)).

## 1. Release line and support (verified 2026-09-28)

| Version | GA | Type | End of support | Stance in this repository |
|---|---|---|---|---|
| .NET 8 | 2023-11-14 | LTS | 2026-11-10 | legacy only; migration task dated before EOS |
| .NET 9 | 2024-11-12 | STS | 2026-11-10 | forbidden for every project |
| .NET 10 | 2025-11-11 | LTS | 2028-11-14 | **baseline** — `net10.0`, C# 14 |
| .NET 11 | November 2026 (RC1 2026-09-08) | STS | 2028-11-14 expected (unverified) | evaluate only |

- Even-numbered releases are LTS (36 months); odd-numbered releases are STS (24 months). An STS release is
  never a production target: its window closes before the next LTS is one year old.
- .NET 8 and .NET 9 end on the same day. A repository still on `net8.0` carries one migration task with a
  due date before 2026-11-10 and no feature work that widens the gap.
- The .NET 11 end-of-support day is derived from the STS rule, not published; confirm it at GA.

HARD RULE: every production project targets `{{DOTNET_TFM}}`; `net9.0`, `net11.0` and any preview TFM
are forbidden under `src/`.

## 2. Pins

| Pin | Value | Rule |
|---|---|---|
| Target framework | `{{DOTNET_TFM}}` | one value, set in `Directory.Build.props`; no csproj override |
| Language version | `{{CSHARP_VERSION}}.0` | numeric pin in `Directory.Build.props`; never `latest` |
| SDK band | `10.0.1xx` (full patch) | `global.json` `sdk.version`, committed; CI reads it |
| Runtime patch | current `10.0.x` | base image / host runtime; adopted ≤ 30 days after Patch Tuesday |

```xml
<!-- Directory.Build.props — platform block only; full file: examples/directory-build-props.md -->
<PropertyGroup>
  <TargetFramework>{{DOTNET_TFM}}</TargetFramework>
  <LangVersion>{{CSHARP_VERSION}}.0</LangVersion>
</PropertyGroup>
```

- `LangVersion` never exceeds the TFM's default (C# 14 on `net10.0`): a newer language on an older runtime
  is unsupported and fails on missing BCL types. Omitting `LangVersion` yields the same version on a
  single-TFM repo; the explicit pin exists so the value is greppable and survives multi-targeting.
- Multi-targeting (`<TargetFrameworks>net8.0;net10.0</TargetFrameworks>`) is allowed only in a packable
  library (`IsPackable=true`); it keeps one numeric `LangVersion` across targets.

HARD RULE: `<LangVersion>latest</LangVersion>`, `<LangVersion>preview</LangVersion>`,
`<LangVersion>latestMajor</LangVersion>` and `<EnablePreviewFeatures>true</EnablePreviewFeatures>` are
forbidden in every props and csproj file.

## 3. `global.json`

```json
{
  "sdk": { "version": "10.0.100", "rollForward": "disable", "allowPrerelease": false },
  "test": { "runner": "Microsoft.Testing.Platform" }
}
```

| Field | Value | Why |
|---|---|---|
| `sdk.version` | full `10.0.1xx` patch (`100` = band placeholder) | one feature band on every machine |
| `rollForward` | `disable` (apps commit `packages.lock.json`); `latestPatch` only without lock files | lock files need one exact SDK |
| `allowPrerelease` | `false` | a preview SDK never builds `main` |
| `test.runner` | `Microsoft.Testing.Platform` | runner switch — [quality/testing.md](quality/testing.md) |

HARD RULE: `global.json` is committed at the repository root and CI passes it to `setup-dotnet`
(`global-json-file: global.json`); a CI matrix never selects the SDK by hand.

## 4. Language features

| Feature | Since | Verdict |
|---|---|---|
| Collection expressions, primary constructors, `required` | C# 11–12 | use — policy in coding-style |
| `params ReadOnlySpan<T>`, `System.Threading.Lock`, `allows ref struct`, partial properties | C# 13 | use |
| `field` keyword, extension members, first-class `Span<T>` conversions, `?.=` assignment | C# 14 | use |
| Union types, `closed` hierarchies, `with(...)` arguments, extension indexers | C# 15 | forbidden |
| Memory-safety preview; any API marked `[RequiresPreviewFeatures]` | preview | forbidden |
| `Decimal32/64/128` (IEEE decimal types) | .NET 11 | forbidden — money stays `decimal` |

- C# 15 rows unlock only when the baseline moves to the next LTS (`net12.0`); `net11.0` is STS and never
  the baseline (§1).
- `field` replaces hand-written backing fields for guarded setters; an existing identifier named `field`
  is renamed or written `@field` in the same PR that raises `LangVersion` to 14.
- Choices among allowed features (`var`, records, primary constructors, collection expressions) are owned
  by [standards/coding-style.md](standards/coding-style.md).

## 5. Upgrade cadence

| Event | Action | Deadline |
|---|---|---|
| Patch Tuesday (monthly) | bump `global.json` patch and the container base tag; full CI run | 30 days |
| New LTS GA (even Novembers) | open the migration epic; adopt after the first patch | 90 days after GA |
| LTS end of support | every project migrated; CI fails a build on an EOS TFM | before the EOS date |
| Every November | re-verify §1 against the support-policy page; update this doc | same month |
| Analyzer / test-framework majors | dependency-bot PRs (policy: build/dependencies-nuget.md) | monthly job |

HARD RULE: a TFM bump, a `LangVersion` bump and an SDK-band bump each land in their own PR containing
only `global.json`, `Directory.Build.props`, CI and the fixes they force.

<!-- IF:dotnet.tfm=net8.0 -->
## Known deviation: `net8.0`

This repository still targets `net8.0` (C# 12). Support ends 2026-11-10; the migration to `net10.0` is
tracked with that due date. C# 13/14 rows in §4 are unavailable; `LangVersion` stays `12.0` until then.
<!-- /IF -->
<!-- IF:dotnet.tfm=net9.0 -->
## Known deviation: `net9.0`

This repository targets the STS release `net9.0` (C# 13), which ends 2026-11-10 together with .NET 8. The
move to `net10.0` is a single PR (§5) scheduled before that date; no new project may target `net9.0`.
<!-- /IF -->
<!-- IF:dotnet.aspire -->
## Aspire line

Aspire 13.x (13.5.4, 2026-09-15) is the AppHost line; it requires the .NET 10 SDK and orchestrates apps
targeting `net8.0` or later. Aspire 9.x is used only while the AppHost cannot run on the .NET 10 SDK.
<!-- /IF -->

## Anti-patterns

- `<TargetFramework>net9.0</TargetFramework>` / `net11.0` / `net10.0-preview` — `{{DOTNET_TFM}}`.
- `<LangVersion>latest</LangVersion>`, `<LangVersion>preview</LangVersion>` — `{{CSHARP_VERSION}}.0`.
- `<EnablePreviewFeatures>true</EnablePreviewFeatures>`, `[RequiresPreviewFeatures]` in `src/`.
- `<TargetFrameworks>` in a host or app-internal library — multi-targeting is for packable libraries.
- A `global.json` without `sdk.version`, or with `"rollForward": "latestMajor"`.
- `dotnet-version: 10.0.x` in a workflow instead of `global-json-file: global.json`.
- `mcr.microsoft.com/dotnet/aspnet:8.0` / `:9.0` base images on a `net10.0` repo.
- A support date typed from memory (`2028-11-10`) — copy §1, which is re-verified every November.

## Sources

- .NET and .NET Core support policy — https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core
- Configure C# language version —
  https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/configure-language-version
- global.json overview — https://learn.microsoft.com/en-us/dotnet/core/tools/global-json
- What's new in C# 14 — https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-14
- What's new in C# 13 — https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-13
- What's new in C# 15 — https://learn.microsoft.com/en-us/dotnet/csharp/whats-new/csharp-15
- Announcing .NET 11 Release Candidate 1 — https://devblogs.microsoft.com/dotnet/dotnet-11-rc-1/
- MSBuild properties for .NET SDK projects —
  https://learn.microsoft.com/en-us/dotnet/core/project-sdk/msbuild-props
- Aspire prerequisites — https://aspire.dev/get-started/prerequisites/
- actions/setup-dotnet — https://github.com/actions/setup-dotnet

See also: [build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md) ·
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) ·
[standards/coding-style.md](standards/coding-style.md) ·
[build/dependencies-nuget.md](build/dependencies-nuget.md) · [build/ci-pipeline.md](build/ci-pipeline.md) ·
[examples/directory-build-props.md](examples/directory-build-props.md)

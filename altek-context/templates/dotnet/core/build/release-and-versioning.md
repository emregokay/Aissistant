# Release and versioning

How a version number is computed, what makes a build reproducible, what a packable library must prove
before it ships, and how a release is cut and tagged. It is NOT the home of the CHANGELOG format
([development/documentation.md](development/documentation.md)), of workflow step order
([build/ci-pipeline.md](build/ci-pipeline.md)), of image contents
([build/containers-and-deployment.md](build/containers-and-deployment.md)) or of provenance and signing
([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md)).

## 1. Versioning tool decision

| Criterion | MinVer 8.0.0 (default) | Nerdbank.GitVersioning 3.10.94 | GitVersion 6.8.2 |
|---|---|---|---|
| Source of truth | git tags `v*` | `version.json` + commit height | branch strategy in `GitVersion.yml` |
| Configuration | `MinVerTagPrefix=v` only | one `version.json` per repo or folder | full configuration file |
| Between tags | `<next>-alpha.0.<height>` | `X.Y.<height>` — unique per commit | branch-dependent |
| Needs | full clone (`fetch-depth: 0`) | full clone; `nbgv` local tool | full clone |
| Pick when | trunk-based; release = tag | every untagged build needs a unique deterministic version | GitFlow with long-lived release branches |

- Exactly one tool, registered as `<GlobalPackageReference>`
  ([build/dependencies-nuget.md](build/dependencies-nuget.md)); the choice is an ADR
  ([development/documentation.md](development/documentation.md)).
- `Directory.Build.props` sets `<MinVerTagPrefix>v</MinVerTagPrefix>` and `<MinVerMinimumMajorMinor>` to
  the next planned minor, so `main` builds after `v1.2.3` report `1.3.0-alpha.0.<height>`.
- The tool writes `Version`, `PackageVersion`, `AssemblyVersion` (`MAJOR.0.0.0`), `FileVersion`
  (`MAJOR.MINOR.PATCH.0`) and `InformationalVersion` (`<version>+<sha>`, the sha from SourceLink).

HARD RULE: exactly one versioning tool computes every version from git; `Version`, `VersionPrefix`,
`VersionSuffix`, `PackageVersion`, `AssemblyVersion` and `FileVersion` are never hand-written in a props
or project file.

## 2. Version semantics (SemVer 2.0.0)

| Bump | Trigger | Evidence |
|---|---|---|
| MAJOR | removed or changed public API of a packable library; incompatible wire contract (proto, JSON); removed configuration key; schema change needing downtime | `**BREAKING**` or `Removed` entry; CP0001/CP0002 |
| MINOR | additive API, endpoint, RPC, option, event | `Added` entries |
| PATCH | fixes, dependency updates, internal refactors | `Fixed` / `Security` entries |
| Prerelease | `-rc.N` release candidates; `-alpha.0.N` only from untagged builds | tag `v1.3.0-rc.1` |
| `0.x` | MINOR may break | ends with the first production deploy → `1.0.0` |

- Services and engines version like libraries; their "public API" is the HTTP/gRPC contract, the
  configuration keys and the emitted events.
- Build metadata (`+sha`) never appears in a tag; `InformationalVersion` carries it.
- The running version reaches telemetry as the `service.version` resource attribute from
  `InformationalVersion` (wiring: [standards/observability.md](standards/observability.md)).

## 3. Reproducible builds: Deterministic, SourceLink, CIB

```xml
<PropertyGroup>                                   <!-- Directory.Build.props: release block -->
  <Deterministic>true</Deterministic>
  <ContinuousIntegrationBuild
    Condition="'$(GITHUB_ACTIONS)' == 'true' or '$(TF_BUILD)' == 'true'">true</ContinuousIntegrationBuild>
  <PublishRepositoryUrl>true</PublishRepositoryUrl>
  <EmbedUntrackedSources>true</EmbedUntrackedSources>
  <DebugType>embedded</DebugType>
  <IncludeSourceRevisionInInformationalVersion>true</IncludeSourceRevisionInInformationalVersion>
</PropertyGroup>
```

| Property | Effect | Rule |
|---|---|---|
| `Deterministic` | identical inputs → byte-identical assemblies (SDK default) | stated explicitly; never `false` |
| `ContinuousIntegrationBuild` | maps local paths to `/_/` so PDB paths resolve through SourceLink | CI only — unconditional `true` breaks local debugging |
| SourceLink | built into SDK 8+ for GitHub, Azure DevOps, GitLab, Bitbucket | no `Microsoft.SourceLink.*` package |
| `PublishRepositoryUrl` | repository URL and commit in the nuspec; feeds the OCI image labels | required for packages and images |
| `EmbedUntrackedSources` | generated sources travel inside the PDB | required (source generators) |
| `DebugType=embedded` | PDB inside the assembly | default; public nuget.org packages use `portable` + `IncludeSymbols` + `SymbolPackageFormat=snupkg` |

- Proof: `release.yml` builds the tagged commit twice (`-p:ArtifactsPath=artifacts` and
  `artifacts-b`) and compares `sha256sum` of every produced assembly; one difference fails the release.
- The CI command line passes `-p:ContinuousIntegrationBuild=true` explicitly
  ([build/ci-pipeline.md](build/ci-pipeline.md)); the props condition covers other CI providers.

HARD RULE: `ContinuousIntegrationBuild` is `true` only under a CI condition (`GITHUB_ACTIONS`,
`TF_BUILD`) or on the CI command line; an unconditional value in a props or project file is forbidden.

## 4. Packable libraries: package validation and public API

| Property (`IsPackable=true` projects only) | Value |
|---|---|
| `EnablePackageValidation` | `true` |
| `PackageValidationBaselineVersion` | the last released stable version; bumped in the release PR |
| `GenerateCompatibilitySuppressionFile` | `true` only in the MAJOR-bump PR that creates `CompatibilitySuppressions.xml` |
| `PackageLicenseExpression` · `PackageReadmeFile` · `PackageProjectUrl` · `RepositoryUrl` | required |
| `PublicAPI.Shipped.txt` / `PublicAPI.Unshipped.txt` | Unshipped moves to Shipped in the release PR |

- CP0001 (type missing) and CP0002 (member missing) are errors; the fix is restoring the API or bumping
  MAJOR — never a suppression in a non-major PR. `CompatibilitySuppressions.xml` is deleted after each
  MAJOR release.
- The analyzer behind `PublicAPI.*.txt`: [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md).
- Push: `dotnet nuget push artifacts/package/*.nupkg --api-key $NUGET_API_KEY --skip-duplicate`;
  `NUGET_API_KEY` is a scoped key (push only, glob `{{ROOT_NAMESPACE}}.*`, expiry ≤ 365 days) in the
  CI secret store.

HARD RULE: every `IsPackable=true` project validates against the last released baseline; a CP000x error
is fixed or the MAJOR is bumped — it is never suppressed outside a major-bump PR.

## 5. Cutting a release: changelog, tag, artifacts

| Step | Action | Artifact |
|---|---|---|
| 1 Release PR | `[Unreleased]` → `## [X.Y.Z] - YYYY-MM-DD`; bump `PackageValidationBaselineVersion`; Unshipped → Shipped | `CHANGELOG.md` |
| 2 Merge | squash-merge; `ci.yml` green on the merge commit | — |
| 3 Tag | `git tag -a vX.Y.Z -m vX.Y.Z <merge-sha>` then `git push origin vX.Y.Z` | `refs/tags/vX.Y.Z` |
| 4 Build | `release.yml` on the tagged commit: nupkg + snupkg, image, SBOM, provenance | `artifacts/package`, `<registry>/<name>:X.Y.Z` |
| 5 Release | `gh release create vX.Y.Z --verify-tag --notes-file <section>` + nupkg and SBOM attachments | GitHub Release |
| 6 After | raise `MinVerMinimumMajorMinor`; deploy per environment | — |

| Tag rule | Value |
|---|---|
| Format | `vMAJOR.MINOR.PATCH[-rc.N]`, annotated; on `main` or a `release/X.Y` branch, never on a feature branch |
| Immutability | a tag is never moved or deleted; a defective release is followed by `vX.Y.(Z+1)` |
| Withdrawal | the GitHub Release is marked yanked with a link to the fix; the package is unlisted, never deleted |
| Hotfix | branch `release/X.Y` from `vX.Y.Z`; tag `vX.Y.(Z+1)` there; cherry-pick to `main` |
| Untagged `main` | `X.(Y+1).0-alpha.0.N` artifacts go to the internal feed or staging registry only |
| Image tags | `X.Y.Z`, `X.Y`, `sha-<7>`; a deployment never references a moving `latest` |
| Release notes | the changelog section verbatim; never generated from `git log` |

HARD RULE: a version is released once — tags are never moved or deleted; a defective release gets a
new patch version.

HARD RULE: every published artifact (nupkg, image, SBOM) is built by `release.yml` from the tagged
commit; an artifact built on a developer machine is never pushed.

HARD RULE: a `**BREAKING**` or `Removed` changelog entry requires a MAJOR bump (MINOR while `0.x`); the
release PR that cuts such a version without the bump fails review.

## Anti-patterns

- `<Version>`, `<VersionPrefix>`, `<VersionSuffix>`, `<AssemblyVersion>` or `<FileVersion>` in a `.csproj` or props.
- `MinVer` together with `Nerdbank.GitVersioning` or `GitVersion.MsBuild` in `Directory.Packages.props`.
- `<ContinuousIntegrationBuild>true</ContinuousIntegrationBuild>` without a `Condition`; `<Deterministic>false`.
- `<PackageReference Include="Microsoft.SourceLink.GitHub"` on SDK ≥ 8 — it is built in.
- `fetch-depth: 1` (or absent) in a job that packs or publishes — the version degrades to `0.0.0-alpha.0.N`.
- `git tag -f`, `git push --force origin refs/tags/`, `git push --delete origin v`.
- `CompatibilitySuppressions.xml` changed in a PR whose bump is not MAJOR; an `IsPackable=true` project
  without `EnablePackageValidation`.
- `dotnet nuget push` outside `release.yml`; `--api-key` followed by a literal value.
- `ContainerImageTags=latest` as the only tag; a deployment manifest referencing `:latest`.
- Release notes containing `git log --oneline` output; a tag created before the changelog section exists.

## Sources

- MinVer — https://github.com/adamralph/minver
- Nerdbank.GitVersioning — https://github.com/dotnet/Nerdbank.GitVersioning
- GitVersion — https://gitversion.net/docs/
- Semantic Versioning 2.0.0 — https://semver.org/spec/v2.0.0.html
- Source Link guidance — https://learn.microsoft.com/en-us/dotnet/standard/library-guidance/sourcelink
- dotnet/sourcelink — https://github.com/dotnet/sourcelink
- Deterministic builds — https://github.com/clairernovotny/DeterministicBuilds
- DotNet.ReproducibleBuilds — https://www.nuget.org/packages/DotNet.ReproducibleBuilds
- Package validation — https://learn.microsoft.com/en-us/dotnet/fundamentals/apicompat/package-validation/overview
- Baseline version validator —
  https://learn.microsoft.com/en-us/dotnet/fundamentals/apicompat/package-validation/baseline-version-validator
- PublicApiAnalyzers —
  https://github.com/dotnet/roslyn-analyzers/blob/main/src/PublicApiAnalyzers/PublicApiAnalyzers.Help.md
- Version vs VersionSuffix vs PackageVersion (Andrew Lock) —
  https://andrewlock.net/version-vs-versionsuffix-vs-packageversion-what-do-they-all-mean/
- MSBuild properties for SDK projects — https://learn.microsoft.com/en-us/dotnet/core/project-sdk/msbuild-props
- Container publish configuration (image tags, labels) —
  https://learn.microsoft.com/en-us/dotnet/core/containers/publish-configuration
- Scoped NuGet API keys — https://learn.microsoft.com/en-us/nuget/nuget-org/scoped-api-keys
- Keep a Changelog 1.1.0 — https://keepachangelog.com/en/1.1.0/
- Managing releases in a repository —
  https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository

See also: [build/ci-pipeline.md](build/ci-pipeline.md) ·
[build/dependencies-nuget.md](build/dependencies-nuget.md) ·
[build/containers-and-deployment.md](build/containers-and-deployment.md) ·
[security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) ·
[development/documentation.md](development/documentation.md) ·
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md)

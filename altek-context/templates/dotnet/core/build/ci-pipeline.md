# CI pipeline

The GitHub Actions contract: which workflows exist, the exact step order of the pull-request gate, what
fails it, what runs on a schedule and how caches are keyed. It is NOT the home of action pinning,
permissions, provenance and signing ([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md)),
of coverage or mutation thresholds ([quality/testing.md](quality/testing.md),
[quality/testing-integration.md](quality/testing-integration.md)), of benchmark thresholds
([quality/benchmarking.md](quality/benchmarking.md)) or of versions and release artifacts
([build/release-and-versioning.md](build/release-and-versioning.md)).

## 1. Workflow catalog

| Workflow | Trigger | Jobs | Required check |
|---|---|---|---|
| `ci.yml` | `pull_request`; `push` to `main` | `build-test`, `secret-scan` | yes — both |
| `audit.yml` | daily 06:00 UTC; `workflow_dispatch` | `audit` | no — failure opens an issue (`gh issue create`) |
| `bench.yml` | `push` to `main`; nightly 02:00 UTC; PR labelled `perf`; `workflow_dispatch` | `bench` (dedicated runner) | no — alert + issue |
| `stryker.yml` | nightly 03:00 UTC; PR touching `src/*.Domain/**` or `src/*.Application/**` | `mutation` | PR run: yes |
| `load.yml` | nightly 04:00 UTC; service PR touching an endpoint (smoke stage) | `load` — self-hosted runner, non-production deployment ([quality/benchmarking.md](quality/benchmarking.md) §6) | no — issue on breach |
| `release.yml` | `push` of tag `v*` | `build`, `publish-packages`, `publish-image`, `github-release` | environment `production` |
| `docs.yml` | PR touching `docs/**` or `src/**/*.cs` (build only); tag `v*` (build + Pages deploy) | `docfx` | no |

| Rule | Value |
|---|---|
| Shared steps | one composite action `.github/actions/dotnet-setup/` (checkout, SDK, tool restore); never copied |
| Concurrency | `ci.yml`: group = workflow + branch ref, `cancel-in-progress: true`; never on `release.yml` |
| Timeouts | `build-test` 30 min · `audit` 20 · `mutation` 180 · `bench` 120 · `load` 60 (engine soak 540); the 360-min default is never relied on |
| Runners | `ubuntu-latest` (Docker present for Testcontainers); `windows-latest` only when the product ships on Windows |
| SDK | from `global.json` via `global-json-file` ([standards/platform-baseline.md](standards/platform-baseline.md)) |
| Env on every job | `DOTNET_NOLOGO: 1`, `DOTNET_CLI_TELEMETRY_OPTOUT: 1`, `DOTNET_SKIP_FIRST_TIME_EXPERIENCE: 1` |
| Branch protection | `main`: required checks = `build-test`, `secret-scan`; no direct pushes; squash merge |

HARD RULE: `build-test` and `secret-scan` are required status checks on `main`; a `paths:` or
`paths-ignore:` filter, a label condition or `continue-on-error` on either is forbidden.

## 2. The pull-request gate (`build-test`)

```yaml
jobs:
  build-test:
    runs-on: ubuntu-latest
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@<40-char-sha>            # v4 — tags are needed by the versioning tool
        with: { fetch-depth: 0 }
      - uses: actions/setup-dotnet@<40-char-sha>        # v6
        with: { global-json-file: global.json, cache: true, cache-dependency-path: '**/packages.lock.json' }
      - run: dotnet tool restore
      - run: dotnet restore --locked-mode
      - run: dotnet build --configuration Release --no-restore -warnaserror -p:ContinuousIntegrationBuild=true
      - run: dotnet format --verify-no-changes --no-restore --severity warn
      - run: >
          dotnet test --no-build --configuration Release --solution {{SOLUTION_NAME}}.slnx
          --coverage --coverage-output-format cobertura --report-trx
          --results-directory artifacts/test-results --minimum-expected-tests 1
      - run: >
          dotnet reportgenerator -reports:'artifacts/test-results/**/*.cobertura.xml'
          -targetdir:artifacts/coverage -reporttypes:'Html;MarkdownSummaryGithub;Cobertura'
      - run: ./build/check-coverage.sh artifacts/coverage/Cobertura.xml
      - uses: actions/upload-artifact@<40-char-sha>     # v4 — test-results + coverage, retention-days: 14
```

| Step | Fails when | Notes |
|---|---|---|
| `restore --locked-mode` | lock drift (NU1004); NU1903/NU1904/NU1905 | one restore per job |
| `build -warnaserror` | any compiler, analyzer, NuGet or MSBuild warning (CS/CA/IDE/NU/MSB) | CI only; local builds rely on `TreatWarningsAsErrors` |
| `format --verify-no-changes` | any whitespace, style or analyzer fix pending | severity and scope: [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) |
| `test` (MTP mode) | exit 2 failures · 3 aborted · 8 zero tests · 9 below `--minimum-expected-tests` | `--solution`, never a `.dll`/`.sln` path |
| `ArchitectureTests` project | any dependency-direction rule fails | same solution run; one `[Fact]` per rule of the architecture doc §3 |
| `check-coverage.sh` | any row of the coverage table ([quality/testing.md](quality/testing.md) §5) is missed | script until MTP exit 14 thresholds are GA |
| Job summary | — | `MarkdownSummaryGithub` appended to `$GITHUB_STEP_SUMMARY`; TRX uploaded |

- `TreatWarningsAsErrors` covers compiler, analyzer and NuGet (NU) warnings; `-warnaserror` adds every other
  MSBuild task, so MSB3277 (version conflict) fails the gate as NU1510 (pruned reference) already does.
- Integration tests (Testcontainers, `WebApplicationFactory`) run in the same solution run; `WithReuse`
  is off on CI ([quality/testing-integration.md](quality/testing-integration.md)).
- Coverage comes from `Microsoft.Testing.Extensions.CodeCoverage`; `--collect:"XPlat Code Coverage"`
  and `--logger trx` are VSTest flags and do not exist in MTP mode.

HARD RULE: after the single `dotnet restore --locked-mode` and `dotnet build`, every later step passes
`--no-restore` or `--no-build`; the tested binaries are the `-warnaserror` binaries.

HARD RULE: `dotnet test` runs in MTP mode against `--solution` (or `--project` for one module); a
positional `.dll`, `.csproj` or `.sln` path is forbidden, and exit codes 2, 3, 8 and 9 fail the job.

## 3. Profile and module gates (steps appended to `build-test`)

<!-- IF:dotnet.data=efcore -->
- `dotnet ef migrations has-pending-model-changes --project src/{{ROOT_NAMESPACE}}.Infrastructure
  --startup-project src/{{ROOT_NAMESPACE}}.Host` after the build; a pending change fails the job
  ([data/ef-core.md](data/ef-core.md)).
<!-- /IF -->
<!-- IF:dotnet.profile=service -->
- OpenAPI: the build-time document lands in `artifacts/openapi/`;
  `git diff --no-index --exit-code docs/openapi artifacts/openapi` fails the job on an unreviewed contract
  change ([standards/openapi.md](standards/openapi.md)).
<!-- /IF -->
<!-- IF:dotnet.profile=engine -->
- Mandatory unit coverage (every risk rule, every state transition, idempotency, adapter fills) is part of
  the test run and fails it ([quality/testing.md](quality/testing.md)).
- Replay determinism: the journal replay tests of
  [quality/testing-integration.md](quality/testing-integration.md) §2 run in the same solution run; an
  action-stream hash that differs from the golden hash fails.
- Zero-allocation claims are proven in `bench.yml` (`Allocated = 0 B`), never in the PR gate.
<!-- /IF -->

## 4. Scheduled jobs

| Job | Command | Fails on | Threshold owner |
|---|---|---|---|
| `audit` | `dotnet restore --locked-mode -p:AuditPipeline=true` | NU1901–NU1905 (all as errors) | [security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) |
| `audit` | `dotnet CycloneDX {{SOLUTION_NAME}}.slnx -o artifacts/sbom --json` → `build/check-licenses.sh` | license outside the allow list | [build/dependencies-nuget.md](build/dependencies-nuget.md) |
| `audit` | `trivy fs --exit-code 1 --severity HIGH,CRITICAL .` | HIGH/CRITICAL finding | secrets doc |
| `audit` | `dotnet package list --outdated --include-transitive` → job summary | never (report) | deps doc |
| `mutation` | `dotnet stryker` (nightly full; `--since:main` on PR) | score below `break` | [quality/testing-integration.md](quality/testing-integration.md) |
| `bench` | `dotnet run -c Release --project benchmarks/<Name>.Benchmarks -- --filter '*' --exporters json` | mean regression above the threshold; `Allocated` > 0 B on zero-alloc claims | [quality/benchmarking.md](quality/benchmarking.md) |

- `-p:AuditPipeline=true` empties `WarningsNotAsErrors` (`NU1901;NU1902` on every other build) in
  `Directory.Build.targets`, so low and moderate advisories fail this job only
  ([examples/directory-build-props.md](examples/directory-build-props.md) §3).
- `bench` runs on `runs-on: [self-hosted, bench]`; the baseline is the last `main` run, stored as the
  workflow artifact `bench-baseline` (retention 90 days) or on `gh-pages` through `github-action-benchmark`
  (`tool: benchmarkdotnet`, `fail-on-alert: true`); PR runs compare and never overwrite the baseline.
- A regression on `main` opens an issue labelled `perf-regression` in the same run; benchmarks never
  block a PR.

HARD RULE: `bench.yml` runs on a dedicated runner label, never on a shared hosted runner; a result
produced on a shared runner is never a baseline.

## 5. Caching

| Cache | Key | Rule |
|---|---|---|
| NuGet packages | `setup-dotnet` `cache: true`; `runner.os` + hash of `**/packages.lock.json` | library-only repos key on `**/Directory.Packages.props` |
| Local tools | same NuGet cache (tool packages restore to the same folder) | — |
| `artifacts/`, `bin/`, `obj/` | never cached | a stale incremental build hides new analyzer findings |
| Docker layers | not needed — `PublishContainer` builds without a Dockerfile | — |
| Bench baseline | workflow artifact or `gh-pages` | never `actions/cache` |

- A cache miss is never a failure: `--locked-mode` restores the identical graph with or without a cache.

## 6. Release jobs (`release.yml`, tag `v*`)

| Job | Steps | Owner |
|---|---|---|
| `build` | the §2 steps on the tagged commit | this doc |
| `publish-packages` | `dotnet pack --no-build -c Release -o artifacts/package` → `dotnet nuget push … --skip-duplicate` | [build/release-and-versioning.md](build/release-and-versioning.md) |
| `publish-image` | `dotnet publish src/{{ROOT_NAMESPACE}}.Host -c Release /t:PublishContainer -p:ContainerRegistry=ghcr.io` → attest → sign | [build/containers-and-deployment.md](build/containers-and-deployment.md), secrets doc |
| `github-release` | `gh release create v<version> --verify-tag --notes-file …` + SBOM and nupkg attachments | release doc |

- Permissions: `publish-*` jobs get `packages: write`, `id-token: write`, `attestations: write`; every
  other job `contents: read` (secrets doc). The publish jobs wait for the `production` environment approval.

## Anti-patterns

- `dotnet test` without `--no-build` after a build step; `dotnet build` without `-warnaserror` in `ci.yml`.
- `dotnet test path/to/X.dll`, `dotnet test X.sln` (positional), `--collect:"XPlat Code Coverage"`, `--logger trx`.
- `TestingPlatformDotnetTestSupport` or `TestingPlatformShowTestsFailure` in a `.csproj` (VSTest-era).
- `continue-on-error: true`, `if: always()` or `|| true` on a gate step; `-p:TreatWarningsAsErrors=false`,
  `--nowarn` or `-p:NoWarn=` on a workflow command line.
- `paths:` / `paths-ignore:` on `ci.yml`; `if: github.actor != 'dependabot[bot]'` skipping a gate.
- `runs-on: ubuntu-latest` in `bench.yml`; a baseline JSON produced on a hosted runner.
- `cache: true` without `cache-dependency-path`; `actions/cache` with `path: artifacts/` or `obj/`.
- A job without `timeout-minutes`; `fetch-depth: 1` (or absent) in a job that computes the version.
- A second `dotnet restore` inside a job; `dotnet restore` without `--locked-mode`.

## Sources

- actions/setup-dotnet — https://github.com/actions/setup-dotnet
- Building and testing .NET (GitHub Docs) —
  https://docs.github.com/en/actions/use-cases-and-examples/building-and-testing/building-and-testing-net
- `dotnet test` with Microsoft.Testing.Platform — https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-test-mtp
- Testing with `dotnet test` (VSTest vs MTP modes) —
  https://learn.microsoft.com/en-us/dotnet/core/testing/unit-testing-with-dotnet-test
- MTP exit codes — https://learn.microsoft.com/en-us/dotnet/core/testing/microsoft-testing-platform-troubleshooting
- MTP code coverage — https://learn.microsoft.com/en-us/dotnet/core/testing/microsoft-testing-platform-code-coverage
- ReportGenerator — https://github.com/danielpalme/ReportGenerator
- dotnet format — https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-format
- Compiler options: errors and warnings (`-warnaserror`) —
  https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/compiler-options/errors-warnings
- NuGet errors and warnings (`TreatWarningsAsErrors` covers NU warnings) —
  https://learn.microsoft.com/en-us/nuget/reference/errors-and-warnings
- github-action-benchmark — https://github.com/benchmark-action/github-action-benchmark
- ResultsComparer — https://github.com/dotnet/performance/blob/main/src/tools/ResultsComparer/README.md
- Stryker.NET configuration — https://stryker-mutator.io/docs/stryker-net/configuration/
- Applying EF Core migrations (`has-pending-model-changes`) —
  https://learn.microsoft.com/en-us/ef/core/managing-schemas/migrations/applying
- SDK container publish — https://learn.microsoft.com/en-us/dotnet/core/containers/sdk-publish
- Security hardening for GitHub Actions —
  https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions
- .NET local tools — https://learn.microsoft.com/en-us/dotnet/core/tools/local-tools-how-to-use

See also: [build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md) ·
[build/dependencies-nuget.md](build/dependencies-nuget.md) ·
[build/release-and-versioning.md](build/release-and-versioning.md) ·
[security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) ·
[quality/testing.md](quality/testing.md) · [quality/benchmarking.md](quality/benchmarking.md)

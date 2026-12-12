# Documentation

The documentation artifacts of the repository: compiled XML doc files, the optional API reference site,
Architecture Decision Records, `README.md` and `CHANGELOG.md`. Which members carry doc comments and how
comments are worded is owned by [standards/coding-style.md](standards/coding-style.md) §6; analyzer
severities by [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md); the
`ai-context/` sync duty by [development/ai-rules.md](development/ai-rules.md).

## 1. Catalog

| Artifact | Location | Format / owner | Updated |
|---|---|---|---|
| XML doc comments | source of shipped projects | `///` + `<summary>` etc. | same PR as the member |
| API reference site | `docfx.json` + `docs/` → `_site/` | DocFX (§3) | release tag |
| ADRs | `docs/decisions/NNNN-kebab-title.md` | MADR (§4) | with the deciding change |
| `README.md` | repository root | §5 sections | commands or prerequisites change |
| `CHANGELOG.md` | repository root | Keep a Changelog 1.1.0 (§6) | same PR as the change |
| Code catalog | one file | [standards/error-handling.md](standards/error-handling.md) | with the code |
| `ai-context/` rulebook | root | [development/ai-rules.md](development/ai-rules.md) | per its sync rules |
<!-- IF:dotnet.profile=service -->
| OpenAPI document | `docs/openapi/*.json` (served at `/openapi/v1.json`) | [standards/openapi.md](standards/openapi.md) | per endpoint |
<!-- /IF -->
<!-- IF:dotnet.grpc -->
| Proto contracts | `contracts/proto/` | [standards/grpc.md](standards/grpc.md) | proto change process |
<!-- /IF -->

## 2. XML documentation files

| Project kind | `GenerateDocumentationFile` | CS1591 | Reason |
|---|---|---|---|
| Domain, Application, contracts, `IsPackable=true` | `true` | warning → error | public surface = contract |
| Infrastructure / adapters | `true` | warning → error | a type nobody documents is `internal` |
| Host | `true` | `none` | service: XML text flows into OpenAPI |
| `*.Tests`, `*.IntegrationTests`, `*.Benchmarks` | `false` | `none` | no consumers |

- The property is set once in the root `Directory.Build.props`, conditioned on `IsTestProject` and
  `IsBenchmarkProject` (reference block: [examples/directory-build-props.md](examples/directory-build-props.md)
  §2); a `.csproj` never overrides it.
- CS1591 `none` for Host projects comes from `build/CodeAnalysis.host.globalconfig`, registered like the
  test relaxations (severities: [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) §4).
- Malformed-doc warnings stay at default severity in every project that generates a doc file: CS1570
  (bad XML), CS1572/CS1573 (`<param>` mismatch), CS1574 (unresolved `cref`), CS1711/CS1712
  (`<typeparam>` mismatch). `TreatWarningsAsErrors` turns them into build failures.
- Implementations and overrides use `<inheritdoc/>`; the text lives once, on the port interface or base.
- `<exception cref="...">` lists every exception the member throws directly; `Result` failures are
  described by their code in the catalog, not in `<exception>`.
- Port interfaces and channel-facing types state thread safety and cancellation behaviour in
  `<remarks>` (`Thread-safe: yes|no`, what happens on a cancelled token).
- A public member of a shipped project whose only honest summary restates its name is made `internal`
  or `private`; documentation is never written to silence CS1591.

HARD RULE: CS1591 is silenced only through the test/benchmark/host scope above; `<NoWarn>CS1591</NoWarn>`
in a `.csproj` or in the root props is forbidden.

HARD RULE: generated documentation output (`<Assembly>.xml`, `_site/`, `api/`) is never committed.

## 3. API reference site (DocFX, optional)

| Trigger | Requirement |
|---|---|
| Any project has `IsPackable=true`, or a port assembly is consumed by ≥ 2 other repositories | required |
| Otherwise | optional; XML doc files alone are the reference |

- Tool: `docfx` pinned in `.config/dotnet-tools.json` (version unverified; verify at adoption), restored
  with `dotnet tool restore`; global installs are forbidden
  ([build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md)).
- Layout: `docfx.json` at the root (`metadata.src` = `src/**/*.csproj` → `api/`; `build.content` =
  `api/**.yml` + `docs/**.md`); `docs/index.md`, `docs/toc.yml`, `docs/articles/*.md`; output `_site/`.
- Build: `dotnet docfx docfx.json --warningsAsErrors`; an unresolved `xref` or missing file fails the job.
- Publish: a `docs.yml` workflow (job contract in [build/ci-pipeline.md](build/ci-pipeline.md)) deploys
  `_site` to GitHub Pages on release tags only; pull requests build without deploying.

## 4. Architecture Decision Records

| Rule | Value |
|---|---|
| Path | `docs/decisions/NNNN-kebab-title.md`, 4 digits, numbered without gaps |
| First record | `0001-solution-style.md` ([architecture/architecture.md](architecture/architecture.md)) |
| Format | MADR: front matter `status`, `date`, `decision-makers`; headings below |
| Status values | `proposed` · `accepted` · `rejected` · `deprecated` · `superseded by ADR-NNNN` |
| Scope | one decision per file; ≤ 100 lines; ≥ 2 considered options |
| Reference | the rulebook doc the decision affects names the ADR number |

```markdown
---
status: accepted
date: {{GENERATED_DATE}}
decision-makers: <names or roles>
---
# Use xunit.v3 on Microsoft.Testing.Platform for all test projects
## Context and Problem Statement
## Decision Drivers
## Considered Options
## Decision Outcome
### Consequences
### Confirmation
## Pros and Cons of the Options
## More Information
```

Decisions that require an ADR before the change merges:

| Decision | Examples |
|---|---|
| Solution style, layer boundaries | `{{DOTNET_LAYOUT}}`, a new project kind, a new port assembly |
| Every library or tool this rulebook names | test, assertion, mocking, versioning, `Result`, logging, data |
| New runtime NuGet dependency in Domain or Application | anything outside `Microsoft.Extensions.*` |
| Relaxing a gate | `BannedSymbols.txt` entry removed, deviation row deleted, coverage lowered |
| Pin kept past 24 months, licence change | frozen packages, commercial licence (FluentAssertions ≥ 8) |
| Binary > 5 MB in git | fixtures, models |

HARD RULE: an ADR with status `accepted` is never edited except to change its status line; a changed
decision is a new ADR that names the one it supersedes.

HARD RULE: a library or tool choice named in this rulebook has an accepted ADR before its package enters
`Directory.Packages.props`.

## 5. README minimums

| Section | Content | Limit |
|---|---|---|
| Title + description | `# {{PROJECT_NAME}}` and `{{ONE_LINE_DESCRIPTION}}` | 1 line |
| Prerequisites | SDK version as pinned in `global.json`; Docker when Testcontainers run | ≤ 5 bullets |
| Build / test / run | the command list below | ≤ 5 commands |
| Configuration | env var NAMES with purpose; values live in user-secrets or the vault | table |
| Where things are | link `ai-context/PROJECT_MAP.md`; no second tree | 1 line |
| Further reading | links to `ai-context/INDEX.md`, `docs/decisions/`, `CHANGELOG.md` | ≤ 3 links |

- Commands: `dotnet tool restore` · `dotnet restore --locked-mode` · `dotnet build` · `dotnet test` ·
  `dotnet run --project src/{{ROOT_NAMESPACE}}.Host`.
- Build and test commands are byte-identical to the CI steps in
  [build/ci-pipeline.md](build/ci-pipeline.md); a README command that CI does not run is a defect.
- Total length ≤ 120 lines; longer material goes to `docs/` or the rulebook.

HARD RULE: `README.md` and `CHANGELOG.md` contain env var NAMES only — never values, tokens,
connection strings or `appsettings` excerpts with secrets.

## 6. CHANGELOG

- Format: Keep a Changelog 1.1.0 — `## [Unreleased]` first, then `## [1.4.0] - 2026-09-28` per release,
  groups `Added` · `Changed` · `Deprecated` · `Removed` · `Fixed` · `Security`, compare links at the end.
- User-visible change = public API, endpoint, proto message, configuration key, observable behaviour,
  or a dependency whose licence changed. Each such change adds one line under `[Unreleased]`.
- Breaking entries start with `**BREAKING**` and link the ADR or migration note.
- Each line names the artifact (`IExecutionPort.SubmitAsync`, `Risk:MaxNotional`, `POST /v1/orders`), never
  "misc fixes" or "update deps".
- Cutting `[Unreleased]` into a versioned section, tagging and GitHub Release notes are owned by
  [build/release-and-versioning.md](build/release-and-versioning.md); `Removed`/`**BREAKING**` entries
  are what make the next version a major.

HARD RULE: a PR that changes a public API, configuration key, endpoint, proto message or dependency
updates `[Unreleased]` in the same PR; entries are never reconstructed from `git log` at release time.

## Anti-patterns

- `<NoWarn>CS1591</NoWarn>` in a `.csproj` — scope CS1591 through the globalconfig for tests/host only.
- `<GenerateDocumentationFile>` in a `.csproj` — root `Directory.Build.props` only.
- `/// <summary>Gets or sets the order id.</summary>` — describe the contract or make the member `internal`.
- A `<summary>` on an implementation duplicating the interface text — `<inheritdoc/>`.
- `_site/`, `api/*.yml` or `*.xml` doc files in git — build output, ignored.
- `docs/decisions/0007-*.md` edited after `status: accepted` — new ADR with `superseded by ADR-0007`.
- `0003-misc.md`, two decisions in one ADR, or a gap in numbering.
- `export API_KEY=...` or a connection string in README — names only.
- `- misc fixes` / `- bump packages` in CHANGELOG — name the member, key, endpoint or package.

## Sources

1. MSBuild properties for SDK projects (`GenerateDocumentationFile`) —
   https://learn.microsoft.com/en-us/dotnet/core/project-sdk/msbuild-props
2. C# compiler options: errors and warnings (`TreatWarningsAsErrors`, `NoWarn`) —
   https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/compiler-options/errors-warnings
3. C# coding conventions (comments and XML documentation) —
   https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/coding-style/coding-conventions
4. ASP.NET Core OpenAPI documents (XML comments merged when doc files are generated) —
   https://learn.microsoft.com/en-us/aspnet/core/fundamentals/openapi/aspnetcore-openapi
5. DocFX — https://dotnet.github.io/docfx/
6. Architecture Decision Records — https://adr.github.io/ · MADR — https://adr.github.io/madr/
7. Keep a Changelog 1.1.0 — https://keepachangelog.com/en/1.1.0/

See also: [standards/coding-style.md](standards/coding-style.md) ·
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) ·
[build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md) ·
[build/release-and-versioning.md](build/release-and-versioning.md) ·
[development/ai-rules.md](development/ai-rules.md) ·
[development/feature-checklist.md](development/feature-checklist.md)

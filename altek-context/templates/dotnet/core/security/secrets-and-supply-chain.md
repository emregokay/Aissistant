# Secrets and supply chain

Where secrets live per environment, and how third-party code (packages, actions, images) is audited,
locked, signed and scanned before it ships. It is NOT the home of options binding and provider precedence
([standards/configuration-and-options.md](standards/configuration-and-options.md)), of package version
policy ([build/dependencies-nuget.md](build/dependencies-nuget.md)) or of CI job order
([build/ci-pipeline.md](build/ci-pipeline.md)).

## 1. Control catalog

| Control | Artifact | Fails when |
|---|---|---|
| Secret storage | user-secrets · env vars · managed vault | a value appears in a committed file |
| Secret scan | gitleaks pre-commit + CI job, GitHub push protection | gitleaks exit code 1 |
| Package audit | `NuGetAudit` (`Mode=all`, `Level=low`) | NU1903 / NU1904 / NU1905 |
| Lock + locked restore | `packages.lock.json` + `dotnet restore --locked-mode` | lock drift (NU1004) |
| Package trust | `signatureValidationMode=require` + `trustedSigners` in `nuget.config` | NU3008 (tampered) |
| Action pinning | 40-char commit SHA + `# vX.Y.Z`, Dependabot weekly | any `@vN` tag reference |
| Provenance | CycloneDX SBOM + `attest-build-provenance` per release | `gh attestation verify` fails |
| Image sign + scan | `cosign sign` by digest; `trivy image --exit-code 1` | verify fails; HIGH/CRITICAL |
| Update bot | Dependabot (`nuget`, `dotnet-sdk`, `github-actions`) or Renovate | pin > 24 months, no ADR |

## 2. Secrets: where they live

| Environment | Store | Mechanism |
|---|---|---|
| Development | `dotnet user-secrets` (`<UserSecretsId>` in the Host csproj) | per-user `secrets.json` |
| CI / test | the CI secret store | env vars `SECTION__KEY` (`__` = `:`) |
| Staging / Production | managed vault (Key Vault or platform store) | `AddAzureKeyVault(uri, credential)` |
| Containers / systemd | orchestrator secret or root-only `EnvironmentFile=` | env vars, never in the image |

- The vault provider is added in `Program.cs` inside `if (!builder.Environment.IsDevelopment())` with
  `DefaultAzureCredential`; `--` in a vault secret name maps to `:`.
- Secrets bind into options like any other value
  ([standards/configuration-and-options.md](standards/configuration-and-options.md)); docs list env var
  NAMES and meanings only.
- Rotation: every credential ≤ 90 days; a credential is replaced, never extended.
- Least privilege: the migration identity owns schema changes; the runtime identity has DML only.
- Secrets never reach a log line: parameters carrying credentials are classified and redacted
  ([standards/logging.md](standards/logging.md)).
- Committed secret = incident: rotate first, then purge history, then add a gitleaks rule for the pattern.

HARD RULE: no secret value in `appsettings*.json`, `launchSettings.json`, `*.csproj`, `Dockerfile`,
`docker-compose*.yml`, test fixtures or source — names only.

HARD RULE: the vault provider is registered only outside Development; Development uses user-secrets.

## 3. Package audit

`Directory.Build.props` sets `<NuGetAudit>true</NuGetAudit>`, `<NuGetAuditMode>all</NuGetAuditMode>`,
`<NuGetAuditLevel>low</NuGetAuditLevel>`,
`<WarningsAsErrors>$(WarningsAsErrors);NU1903;NU1904;NU1905</WarningsAsErrors>` and
`<WarningsNotAsErrors>NU1901;NU1902</WarningsNotAsErrors>` — explicit, never the TFM-dependent defaults.
`Directory.Build.targets` empties `WarningsNotAsErrors` under `-p:AuditPipeline=true` (the daily `audit`
job); reference blocks: [examples/directory-build-props.md](examples/directory-build-props.md) §2–§3.

| Code | Severity | Policy |
|---|---|---|
| NU1901 / NU1902 | low / moderate | warning on developer and PR builds; error in the daily `audit` job |
| NU1903 / NU1904 | high / critical | error everywhere |
| NU1905 | no audit source | error — `<auditSources>` in `nuget.config` names the nuget.org index |

- A suppression is `<NuGetAuditSuppress Include="https://github.com/advisories/GHSA-…" />` plus the
  comment `<!-- why: … · owner: … · expires: YYYY-MM-DD -->` (expiry ≤ 90 days, then removed).
- `dotnet package update --vulnerable` (.NET 10 SDK) is the first response to a new advisory.

HARD RULE: `<NuGetAudit>false</NuGetAudit>` and `<NuGetAuditMode>direct</NuGetAuditMode>` are forbidden.

## 4. Lock files, locked mode, package trust

| Project kind | `packages.lock.json` | Restore |
|---|---|---|
| App / host / worker / tests | committed (`RestorePackagesWithLockFile=true`) | `--locked-mode` in CI |
| Packable library (`IsPackable=true`) | not committed | normal restore |

- Lock files require the SDK pin `rollForward: disable` in `global.json`
  ([build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md)); an SDK change
  regenerates the lock file in its own PR.
- Scanners build the transitive graph from `packages.lock.json` / `*.deps.json`, not from
  `Directory.Packages.props` — a missing lock file hides transitive vulnerabilities.
- `nuget.config` sets `<config><add key="signatureValidationMode" value="require" /></config>` and a
  non-empty `<trustedSigners>`: `repository name="nuget.org"` with `serviceIndex`, current certificate
  fingerprints and an `<owners>` list; one `author` entry per internal signing certificate;
  `allowUntrustedRoot="false"`.
- Source list and `packageSourceMapping`: [build/dependencies-nuget.md](build/dependencies-nuget.md).

HARD RULE: CI restores with `dotnet restore --locked-mode`; a lock drift fails the build.

## 5. SBOM, provenance, signing, scanning

| Step | Command / artifact | When |
|---|---|---|
| SBOM | `dotnet CycloneDX {{SOLUTION_NAME}}.slnx -o artifacts/sbom --json` | every release build |
| Provenance | `actions/attest-build-provenance@<sha> # v4` | every artifact and image |
| Verify | `gh attestation verify <artifact> --repo <owner/repo>` | deploy job, before rollout |
| Image signature | `cosign sign --yes <image>@sha256:<digest>`; SBOM via `cosign attest` | image publish |
| Image admission | `cosign verify --certificate-identity <wf> --certificate-oidc-issuer <issuer>` | deploy |
| Scan | `trivy image --exit-code 1 --severity HIGH,CRITICAL <image>`; `trivy fs .` | images; repo in the daily `audit` job |

- CycloneDX tool 6.2.0 (2026-04-27) is pinned in `.config/dotnet-tools.json`; the SBOM is attached to the
  release and, for images, attested with `--type cyclonedx`.
- Provenance job permissions: `id-token: write`, `attestations: write`, `contents: read`; the OIDC issuer
  for GitHub-hosted builds is `https://token.actions.githubusercontent.com`.
- Target SLSA Build L2 for every artifact, L3 (hardened, reusable workflow) for release images.
- A scanner ignore entry carries an advisory URL and an expiry date ≤ 90 days.
- Reproducibility flags are owned by [build/release-and-versioning.md](build/release-and-versioning.md);
  base image and non-root user by [build/containers-and-deployment.md](build/containers-and-deployment.md).

## 6. Secret scanning

- Pre-commit: `gitleaks git --pre-commit --staged` (hook installed by the repo's setup script).
- CI: a `gitleaks` job on every PR and on `main`; exit code 1 fails the check.
- `.gitleaks.toml` holds project rules (vault names, API key prefixes); every `.gitleaksignore` fingerprint
  carries a one-line justification.
- GitHub push protection is enabled on the repository; a bypass is audited and reviewed within 1 business day.
- `secret-scan` is a required status check that no label or path filter skips
  ([build/ci-pipeline.md](build/ci-pipeline.md) §1 owns the rule).

## 7. Dependency update bot and action pinning

| `.github/dependabot.yml` entry | Interval | Groups / notes |
|---|---|---|
| `nuget` (`directory: /`) | weekly | groups `Microsoft.*` + `System.*`, `OpenTelemetry*`, test packages |
| `dotnet-sdk` | weekly | moves `global.json` `sdk.version` |
| `github-actions` | weekly | refreshes SHA pins |
| `cooldown: { default-days: 7 }` | — | applies to every ecosystem |

- Renovate is the accepted alternative; it must cover `Directory.Packages.props`, `global.json`,
  `.config/dotnet-tools.json` and lock files.
- Every third-party action is pinned to a full 40-character commit SHA followed by `# vX.Y.Z`; workflow
  `permissions:` defaults to `contents: read`, elevated per job only.
- `pull_request_target` is forbidden; untrusted inputs reach steps through `env:`, never inline `${{ }}`.

HARD RULE: `uses: owner/action@v4` (a tag) is forbidden; only SHA-pinned actions run.

## Anti-patterns

- `"Password="`, `"ApiKey": "` or `Password=` in a connection string inside `appsettings*.json`.
- `AddAzureKeyVault(` outside an `!IsDevelopment()` guard; `secrets.json` copied into the repo.
- `<NuGetAudit>false`; `<NuGetAuditMode>direct`; `NuGetAuditSuppress` without `why / owner / expires`.
- `dotnet restore` without `--locked-mode` in a CI workflow; `packages.lock.json` in `.gitignore`.
- `signatureValidationMode" value="accept"`; an empty `<trustedSigners>`.
- `uses: actions/checkout@v4` (tag); `permissions: write-all`; `on: pull_request_target`.
- `dotnet tool install -g CycloneDX` in CI — restore the pinned manifest instead.
- `.gitleaksignore` lines without a justification; `# gitleaks:allow` on a real credential.
- `trivy … --exit-code 0` on the final image; a `.trivyignore` entry without an expiry date.

## Sources

- Safe storage of app secrets — https://learn.microsoft.com/en-us/aspnet/core/security/app-secrets
- Key Vault provider — https://learn.microsoft.com/en-us/aspnet/core/security/key-vault-configuration
- Auditing package dependencies — https://learn.microsoft.com/en-us/nuget/concepts/auditing-packages
- NuGet security best practices — https://learn.microsoft.com/en-us/nuget/concepts/security-best-practices
- Lock files — https://learn.microsoft.com/en-us/nuget/consume-packages/package-references-in-project-files
- Signed packages — https://learn.microsoft.com/en-us/nuget/consume-packages/installing-signed-packages
- nuget.config reference — https://learn.microsoft.com/en-us/nuget/reference/nuget-config-file
- CycloneDX for .NET — https://github.com/CycloneDX/cyclonedx-dotnet
- gitleaks — https://github.com/gitleaks/gitleaks
- actions/attest-build-provenance — https://github.com/actions/attest-build-provenance
- SLSA v1.0 build levels — https://slsa.dev/spec/v1.0/levels
- cosign: signing containers — https://docs.sigstore.dev/cosign/signing/signing_with_containers/
- Trivy .NET coverage — https://trivy.dev/latest/docs/coverage/language/dotnet/
- Push protection —
  https://docs.github.com/en/code-security/secret-scanning/introduction/about-push-protection
- GitHub Actions hardening —
  https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions
- Dependabot options —
  https://docs.github.com/en/code-security/dependabot/working-with-dependabot/dependabot-options-reference
- Renovate nuget manager — https://docs.renovatebot.com/modules/manager/nuget/

See also: [standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[build/dependencies-nuget.md](build/dependencies-nuget.md) · [build/ci-pipeline.md](build/ci-pipeline.md) ·
[build/release-and-versioning.md](build/release-and-versioning.md) ·
[build/containers-and-deployment.md](build/containers-and-deployment.md) ·
[build/repo-layout-and-build-props.md](build/repo-layout-and-build-props.md)

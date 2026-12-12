# Supply chain and SBOM

What every release of {{PROJECT_NAME}} proves about its contents and origin: the SBOM, dependency
vulnerability monitoring, signatures and provenance, pipeline integrity, secret hygiene and reproducibility
as a release gate. NOT here: dependency choice and pinning ([build/dependencies.md](build/dependencies.md)),
CI stages and job names ([quality/ci-pipeline.md](quality/ci-pipeline.md)), reproducibility knobs
([build/cmake.md](build/cmake.md)).

## 1. Release evidence

| Item | Format | File |
|---|---|---|
| SBOM (§2–§3) | CycloneDX 1.7 JSON (2025-10-21, ECMA-424), 1.6 while a generator tops out there; SPDX 3.0.1 (2024-12-17) only when a customer or regulator mandates SPDX | `sbom.cdx.json` |
| VEX (§4) | OpenVEX v0.2.0 | `docs/security/vex/<CVE-ID>.openvex.json` |
| Provenance (§5) | in-toto Statement v1 with a SLSA Provenance v1 predicate | one attestation per artifact |
| Signature (§5) | Sigstore bundle — cosign 3.1.3 in public repositories, the attestation bundle in private ones | `<artifact>.sigstore.json` |
| Checksums | SHA-256 | `SHA256SUMS` |

- The release job derives all five from the build that produced the artifacts; none is hand-edited or taken
  from another build. Tool versions in this doc were verified 2026-09-28.
- Retention: all five stay archived for the product's support period.
<!-- IF:lowlevel.profile=embedded -->
- Support period: ≥ 5 years under the CRA unless a shorter expected use is documented
  ([security/security-standards.md](security/security-standards.md)).
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- Trading: at least the record retention of [standards/regulatory-map.md](standards/regulatory-map.md).
<!-- /IF -->

## 2. SBOM content

Element set: CISA "2026 Minimum Elements for an SBOM" (2026-07-29), which replaces the NTIA 2021 minimum.

| Level | Required elements |
|---|---|
| Document | author, author signature, data format name + version, generation context, timestamp, tool name + version, SBOM version |
| Component | producer, name, version, purl (CPE when no purl exists), hash value + algorithm, licence, dependency relationship |

- Coverage: every component linked into a shipped binary — first-party, package-managed, FetchContent,
  vendored under `external/`, statically linked runtimes, bootloader and vendor blobs — not just the
  top-level dependencies that the EU CRA sets as its minimum.
- Unknown data is declared, never omitted: `NOASSERTION` for an unknown licence, known unknowns listed.
- The SBOM metadata records the toolchain image digest, compiler ID + version and `SOURCE_DATE_EPOCH`.
- A correction to a published SBOM is a new SBOM version of the same release; release notes carry the SBOM
  diff against the previous release (added, removed and changed components).

HARD RULE: every release tag publishes `sbom.cdx.json` generated from its own build, covering every component
linked into each shipped binary, with a purl or CPE, a SHA-256 hash and a licence value per component.

## 3. Generation per dependency source

| Source | Producer | Scanners | Gap to close |
|---|---|---|---|
<!-- IF:lowlevel.package_manager=conan -->
| Conan 2, `conan.lock` | `conan.tools.sbom.cyclonedx_1_6` in a `post_generate` hook (dependencies) and a `post_package` hook (own package) — experimental | OSV-Scanner on `conan.lock`, Grype on the SBOM; Trivy 0.74.0 allowed | licences need the Conan cache |
<!-- /IF -->
<!-- IF:lowlevel.package_manager=vcpkg -->
| vcpkg, `vcpkg.json` | per-port `share/<port>/vcpkg.spdx.json` (SPDX 2.3) merged per triplet, then `cyclonedx convert --input-format spdxjson` (cyclonedx-cli 0.33) | Grype 0.119.0 on the SBOM — Trivy has no vcpkg support | no lockfile; purl only in vcpkg-tool builds with PR #2049 |
<!-- /IF -->
| FetchContent, `external/` | Syft 1.52.0 directory scan + `external/MANIFEST.yaml` ([build/dependencies.md](build/dependencies.md) §4): name, version, upstream URL, commit or sha256, licence, purl | OSV-Scanner 2.6.0 commit-level scan (`-r .`) | version heuristics — keep the upstream commit |
<!-- IF:lowlevel.target=embedded-linux -->
| Yocto or Buildroot image | `create-spdx` or `legal-info` (SPDX 2.3 / 3.0) | Grype, OSV-Scanner | kernel and bootloader blobs arrive as `FilesAnalyzed: false` |
<!-- /IF -->
| CI toolchain and container images | Syft image scan | Grype | none once `FROM` is digest-pinned |

- Not used: `cyclonedx-conan` (retired 2023-09-27), the `conan sbom:cyclonedx` extension (CycloneDX ≤ 1.4).
<!-- IF:lowlevel.profile=embedded -->
- Firmware SBOM enrichment — `west spdx` output, MCUboot, vendor HAL blobs — and the CRA and PSTI reporting
  clocks: [security/vulnerability-response.md](security/vulnerability-response.md).
<!-- /IF -->

## 4. Vulnerability monitoring

| Rule | Value |
|---|---|
| Scanners | OSV-Scanner 2.6.0 on lockfiles and vendored commits; Grype 0.119.0 on `sbom.cdx.json` with the VEX set (`--vex`) |
| Cadence | every pull request (`deps-scan`), and nightly over the SBOMs of `main` and of every release inside its support period |
| Gate | a High or Critical finding (CVSS ≥ 7.0) fails the PR, the nightly run and the release unless an accepted VEX statement covers it |
| Accepted VEX | `not_affected` with one of the five OpenVEX justifications, or `affected` with an `action_statement` and a ticket id; `under_investigation` never unblocks |
| VEX files | one per CVE under `docs/security/vex/`, reviewed like code; fixes follow [build/dependencies.md](build/dependencies.md) |

HARD RULE: no release is published while a High or Critical finding against its SBOM lacks an accepted VEX
statement.

## 5. Provenance and signing

| SLSA v1.2 Build level | Guarantees | Mechanism | Required for |
|---|---|---|---|
| L1 | provenance exists | `actions/attest-build-provenance@v4` or slsa-github-generator 2.1 | every tagged build |
| L2 | the hosted platform signs the provenance | GitHub Actions + Sigstore bundle | every shipped binary, package and image |
| L3 | isolated build; signing material unreachable from build steps | vetted reusable workflow, ephemeral runners, egress policy | the product's release artifacts (kit default) |

```sh
# release job — permissions: contents: write, id-token: write, attestations: write
cosign sign-blob "$ARTIFACT" --bundle "$ARTIFACT.sigstore.json" --yes         # public repositories
# every consumer — deploy script, installer, update server — before use
cosign verify-blob "$ARTIFACT" --bundle "$ARTIFACT.sigstore.json" \
  --certificate-identity "https://github.com/<owner>/<repo>/.github/workflows/release.yml@refs/tags/<tag>" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
gh attestation verify "$ARTIFACT" --repo <owner>/<repo>                       # every repository
```

- Keyless cosign records the signing identity in the public Rekor log; a private repository signs through
  GitHub artifact attestations only — GitHub's Sigstore instance, without the public transparency log.
<!-- IF:lowlevel.secure_boot -->
- The boot-chain signature of a firmware image is a separate signature with HSM-held keys:
  [security/secure-boot-and-root-of-trust.md](security/secure-boot-and-root-of-trust.md).
<!-- /IF -->

HARD RULE: every shipped artifact carries a Sigstore bundle and a SLSA provenance attestation from the release
workflow, and every consumer verifies both against the exact identity and issuer before use.

HARD RULE: no long-lived signing private key is stored in the repository or in CI secrets — release signing is
keyless.

## 6. Pipeline integrity

| Rule | Value |
|---|---|
| Actions | every third-party `uses:` pinned to a 40-char commit SHA with a `# vX.Y.Z` comment; an organisation policy can enforce SHA pinning (GitHub, since 2025-08-15) |
| Images | every `FROM` and every CI toolchain image pinned by `@sha256:` digest |
| Token | workflow-level `permissions: contents: read`; write scopes only on the job that needs them |
| Triggers | `pull_request_target` is forbidden; untrusted event text (titles, branch names) reaches scripts only through `env:` |
| Updates | a dependency-update bot proposes SHA and digest bumps as PRs (Scorecard `Dependency-Update-Tool`) |
| Scorecard | OpenSSF Scorecard 5.5.0 in `release`; gates `Pinned-Dependencies` ≥ 8/10 and `Token-Permissions` = 10/10 |

HARD RULE: every third-party action is pinned by commit SHA, every image by digest, and the default workflow
token is read-only.

## 7. Secrets

| Rule | Value |
|---|---|
| Repository | no secret value in source, presets, CI YAML, fixtures or images — env var NAMES only; `.env` files are git-ignored |
| Scanning | gitleaks 8.30 as pre-commit hook and CI job (`gitleaks git`); TruffleHog weekly over the full history |
| Leak response | the secret is revoked and rotated first; rewriting history does not remediate |
| CI | a secret reaches only the job that uses it; no job of a fork's pull request receives one |
| Memory | secret buffers are wiped per [standards/buffers-and-strings.md](standards/buffers-and-strings.md) |
<!-- IF:lowlevel.profile=trading -->
| Venue credentials | FIX logon passwords, API keys and HMAC or Ed25519 logon keys load at boot from env var names or a mounted secret file, are validated with the configuration ([operations/trading-operations.md](operations/trading-operations.md)) and never logged |
<!-- /IF -->
<!-- IF:lowlevel.profile=embedded -->
| Device credentials | unique per device, provisioned at manufacture, held in a secure element or protected storage ([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md)) |
<!-- /IF -->

HARD RULE: no secret value — password, API key, private key, token — is committed; gitleaks runs as pre-commit
hook and as CI job, and a finding blocks the merge.

## 8. Reproducibility gate

- The `repro` job builds the release twice from clean trees on two runners and compares the SHA-256 of every
  artifact; a mismatch attaches a `diffoscope` report and stops the release.
- Build knobs (`SOURCE_DATE_EPOCH`, `-ffile-prefix-map`, no `__DATE__`): [build/cmake.md](build/cmake.md).

HARD RULE: signing and SBOM publication run only after `repro` reports identical SHA-256 for every artifact.

## Anti-patterns

- `uses: actions/checkout@v4`, `uses: …@main` — 40-char SHA plus `# vX.Y.Z` comment.
- `FROM …:latest`, a `FROM` without `@sha256:` — digest pin.
- `permissions: write-all`, a workflow without `permissions:` — `contents: read` plus per-job scopes.
- `pull_request_target:` — `pull_request`.
- `cyclonedx-conan`, `conan sbom:cyclonedx --format 1.4_json` — the `conan.tools.sbom` hook.
- `trivy` over a vcpkg project — Grype on the SBOM.
- `cosign verify-blob` without `--certificate-identity`, or with `--certificate-identity-regexp '.*'` —
  the exact identity and issuer.
- `cosign.key`, `COSIGN_PRIVATE_KEY`, `BEGIN .*PRIVATE KEY` in tracked files — keyless signing; revoke it.
- `password=`, `api_key=`, `secret=` with a literal value in a config file or preset — an env var name.
- An SBOM edited by hand or generated from another build than the artifacts — regenerate in the release job.
- `"status": "under_investigation"` cited to unblock a release — `not_affected` with a justification, or
  `affected` with an action.

## Sources

- CISA, 2026 Minimum Elements for an SBOM — https://www.cisa.gov/resources-tools/resources/2026-minimum-elements-software-bill-materials-sbom
- CycloneDX specification overview — https://cyclonedx.org/specification/overview/ · SPDX spec releases — https://github.com/spdx/spdx-spec/releases
- Conan 2, SBOMs — https://docs.conan.io/2/security/sboms.html · vcpkg SBOM — https://learn.microsoft.com/en-us/vcpkg/reference/software-bill-of-materials
- OSV-Scanner lockfiles — https://google.github.io/osv-scanner/supported-languages-and-lockfiles/ · Grype — https://github.com/anchore/grype · Trivy C/C++ — https://trivy.dev/latest/docs/coverage/language/c/
- OpenVEX v0.2.0 — https://github.com/openvex/spec/blob/main/OPENVEX-SPEC.md · in-toto attestation — https://github.com/in-toto/attestation/blob/main/spec/README.md
- SLSA v1.2 — https://slsa.dev/spec/v1.2/ · GitHub artifact attestations — https://docs.github.com/en/actions/concepts/security/artifact-attestations
- cosign sign-blob — https://docs.sigstore.dev/cosign/signing/signing_with_blobs/ · verify — https://docs.sigstore.dev/cosign/verifying/verify/
- GitHub Actions secure use — https://docs.github.com/en/actions/reference/security/secure-use · OpenSSF Scorecard checks — https://github.com/ossf/scorecard/blob/main/docs/checks.md
- GitHub SHA-pinning policy (2025-08-15) — https://github.blog/changelog/2025-08-15-github-actions-policy-now-supports-blocking-and-sha-pinning-actions/
- gitleaks — https://github.com/gitleaks/gitleaks · TruffleHog — https://github.com/trufflesecurity/trufflehog
- reproducible-builds.org, SOURCE_DATE_EPOCH — https://reproducible-builds.org/docs/source-date-epoch/

See also: [build/dependencies.md](build/dependencies.md) · [build/cmake.md](build/cmake.md) ·
[quality/ci-pipeline.md](quality/ci-pipeline.md) ·
[security/memory-safety-roadmap.md](security/memory-safety-roadmap.md) ·
[standards/buffers-and-strings.md](standards/buffers-and-strings.md)

# CI pipeline

The CI contract of {{PROJECT_NAME}}: stages, the jobs each stage runs, the build matrix, runners, artifacts
and the required checks that gate a merge or a release. NOT here: what a job enforces — flag tiers
([build/warnings-and-hardening.md](build/warnings-and-hardening.md)), lint rules
([quality/static-analysis.md](quality/static-analysis.md)), sanitizer and fuzz lanes
([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)), coverage gates
([quality/testing.md](quality/testing.md)) — nor SBOM, signing and workflow pinning
([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)).

## 1. Job contract

| Rule | Value |
|---|---|
| Build entry | `cmake --workflow --preset <name>`, or `cmake --preset` → `cmake --build --preset` → `ctest --preset`; presets: [build/cmake.md](build/cmake.md) |
| Local parity | the job's preset command, run in the CI toolchain image, reproduces the job on a workstation |
| Toolchain image | one OCI image per toolchain; the first step checks the `--version` of CMake, every compiler and clang-tidy against the pins |
| Reference pins (verified 2026-09-28) | CMake 4.4.3 · GCC 16.2 · LLVM 23.1.2 (clang-format, clang-tidy) · ccache 4.14.1 · gcovr 8.6; shipped compiler {{TOOLCHAIN}}; the repository's own pins live in [PROJECT_MAP.md](PROJECT_MAP.md) |
| Compiler cache | ccache or sccache through the CI presets ([build/cmake.md](build/cmake.md)); hit rate printed per job; `release` jobs build with the cache off |
| Timeouts | every job sets `timeout-minutes`; `pr` jobs ≤ 15 |
| Matrices | `fail-fast: false`, so every lane reports |
| Reference workflow | [examples/ci-github-actions-matrix.md](examples/ci-github-actions-matrix.md); another CI system keeps the job names and stages of this doc |

HARD RULE: no CI step passes compile flags or tool configuration on its command line — no
`-DCMAKE_<LANG>_FLAGS=`, `CFLAGS=`, `CXXFLAGS=`, clang-tidy `-checks=` or `--warnings-as-errors=`; a flag a
job needs lives in its preset, and the committed `.clang-tidy` is the only lint configuration.

HARD RULE: every tool a job runs has an exact version — from the digest-pinned image
([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)) or an explicit version pin; `latest`,
`stable` and unversioned installs (`apt-get install clang-tidy`, `pip install clang-format`) are forbidden.

## 2. Stages

| Stage | Trigger | Budget | Blocks |
|---|---|---|---|
| `pre-commit` | local hooks of `.pre-commit-config.yaml` ([examples/tooling-configs.md](examples/tooling-configs.md)) | — | nothing: CI re-runs every hook's check |
| `pr` | every push to a pull request | ≤ 15 min wall-clock, jobs in parallel | merge |
| `merge` | merge queue (`merge_group`); a repository without a queue runs these jobs in `pr` | — | merge |
| `nightly` | cron every 24 h on `main` | the budgets of the owner docs | release; a red run opens an issue |
| `release` | tag `v<MAJOR>.<MINOR>.<PATCH>` | — | publication |

## 3. Jobs

Job names are stable identifiers: required checks bind to them (§7).

| Job | Stage | Runs | Gate owner |
|---|---|---|---|
| `format` | pr | `clang-format --dry-run -Werror` on changed C/C++ files | [standards/coding-style.md](standards/coding-style.md) |
| `tidy` | pr | clang-tidy on the changed TUs of `compile_commands.json`, diffed against the baseline; SARIF upload | [quality/static-analysis.md](quality/static-analysis.md) |
| `std-pin` | pr | every `compile_commands.json` entry carries `-std=`, none `-std=gnu` | [standards/language-editions.md](standards/language-editions.md) |
| `build-test` | pr | primary lane (§4): `cmake --workflow --preset ci` — warnings fatal; its test preset writes `report.xml` (JUnit) | [quality/testing.md](quality/testing.md) |
| `asan-ubsan` · `tsan` | pr | sanitizer presets + `ctest` | [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) |
| `msan` | pr, optional lane | Clang MSan; C++ code needs an MSan-instrumented libc++; required nightly as `msan-nightly` | [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) |
| `coverage` | pr | `coverage` preset; gcovr or llvm-cov gates; Cobertura XML | [quality/testing.md](quality/testing.md) |
| `fuzz-pr` | pr | every fuzz target on its seed corpus | [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) |
<!-- IF:lowlevel.language=cpp -->
| `unsafe-buffers` | pr | Clang build with `-Wunsafe-buffer-usage`; fence count ≤ the count on `main` | [standards/buffers-and-strings.md](standards/buffers-and-strings.md) |
<!-- /IF -->
| `secrets` · `deps-scan` | pr, nightly | gitleaks; OSV-Scanner on lockfiles and vendored code | [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) |
| `docs` | pr | Doxygen with `WARN_AS_ERROR = YES` | [development/documentation.md](development/documentation.md) |
| `matrix` | merge | every lane of §4: configure, build, `ctest` | this doc |
| `analyzers` | merge | Clang Static Analyzer (CodeChecker), Cppcheck and GCC `-fanalyzer` lanes; MISRA repos add the certified analyzer; SARIF upload | [quality/static-analysis.md](quality/static-analysis.md) |
| `bench` | merge | benchmark suite on the `bench` runner, compared with the last green `main` result | [quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) |
| `fuzz-nightly` · `msan-nightly` · `flaky` | nightly | long fuzz campaigns; the `msan` lane; `ctest --repeat until-fail:3` | [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) · [quality/testing.md](quality/testing.md) |
| `repro` | nightly, release | two clean builds on two runners; SHA-256 of every artifact compared | [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) |
| `fuzz-rc` | release | release-candidate campaign | [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) |
| `abi` | release, shared libraries | `abidiff` last tag ↔ HEAD; exported symbols vs `docs/abi/exports.txt` | [standards/api-and-abi.md](standards/api-and-abi.md) |
| `package` · `sbom` · `sign` | release | `cpack --preset`, `SHA256SUMS`, SBOM, Sigstore bundles, provenance | [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) |
<!-- IF:lowlevel.profile=embedded -->
| `cross-<target>` | pr, release | the `cross-<target>` preset of every target in PROJECT_MAP.md; compiler `--version` = {{TOOLCHAIN}}; `-Wl,--print-memory-usage` report | budgets: [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) |
| `emulation` | pr | host-runnable firmware tests on `native_sim`, QEMU or Renode (Twister on Zephyr) | [quality/testing-and-hil.md](quality/testing-and-hil.md) |
<!-- /IF -->
<!-- IF:lowlevel.hil -->
| `hil` | nightly, release | test suites on the rig of the `hil` runner | [quality/testing-and-hil.md](quality/testing-and-hil.md) |
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
| `image` | nightly, release | Yocto or Buildroot image build | [architecture/edge-linux.md](architecture/edge-linux.md) |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| `replay` | merge | the same recorded journal replayed twice; snapshots byte-identical | [standards/simulation-and-replay.md](standards/simulation-and-replay.md) |
| `latency` | merge | tick-to-trade percentiles on the `bench` runner vs p99 ≤ {{LATENCY_BUDGET_US}} µs | [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md) |
<!-- /IF -->

## 4. Build matrix

| Axis | Values |
|---|---|
| Primary lane | the compiler of the shipped binary ({{TOOLCHAIN}}), `Release`, in `pr`; when it is a cross compiler, host tests use GCC 16.2 and the image comes from `cross-<target>` |
| Compilers | GCC 16.2 and the GCC floor, Clang 23.1.2 and the Clang floor of [standards/language-editions.md](standards/language-editions.md) §4; MSVC only when [PROJECT_MAP.md](PROJECT_MAP.md) lists a Windows host |
| Build types | `Debug` and `Release` on every compiler |
| Editions | each language's repository pin — no lane overrides it |
| Consumer lane (libraries) | `tests/integration/install_consumer/`: a separate CMake project that calls `find_package` on the install tree, compiles every public `.h` as C and as C++, and every public header under each consumer edition PROJECT_MAP.md lists |

- A compiler, target or consumer edition joins or leaves the matrix in the PR that changes PROJECT_MAP.md.
- The floor lanes turn the floors of language-editions.md into tested claims.
<!-- IF:lowlevel.profile=trading -->
- Release presets compile for the production `-march` tier of
  [build/optimization-flags.md](build/optimization-flags.md); tests and benchmarks of that build run only on
  runners whose CPU implements the tier, and `-march=native` is in no CI preset — a runner is not the
  production SKU.
<!-- /IF -->

## 5. Runners

| Runner | Jobs | Rule |
|---|---|---|
| hosted, ephemeral | every job not listed below | fresh VM or container per job |
| `bench`, self-hosted | `bench` (trading: also `latency`) | one dedicated machine, no other workload; a result is compared only with results from the same machine |
<!-- IF:lowlevel.hil -->
| `hil`, self-hosted | `hil` | board attached; rig contract: [quality/testing-and-hil.md](quality/testing-and-hil.md) |
<!-- /IF -->

- A benchmark or latency threshold is checked only on `bench` — shared hosted runners are too noisy.
<!-- IF:lowlevel.profile=trading -->
- The `bench` machine carries the isolation of
  [operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md), so `latency` measures the production
  thread and core layout.
<!-- /IF -->

HARD RULE: self-hosted runners execute jobs only for branches of this repository — a pull request from a fork
never reaches `bench` or `hil`.

## 6. Artifacts

| Artifact | From | Kept |
|---|---|---|
| JUnit XML, Cobertura XML, SARIF | test jobs, `coverage`, `tidy`, `analyzers` | CI retention; SARIF also in code scanning |
| sanitizer log, fuzz crash input | the failing lane | attached to the failing run |
| `bench.json` | `bench` | the last green `main` result is the next baseline |
| `<pkg>-<version>-<target triple>.<ext>`, `SHA256SUMS`, `sbom.cdx.json`, Sigstore bundles, provenance | `package`, `sbom`, `sign` | release assets for the support period |
| unstripped ELF of every shipped binary | `package` | with the release |
<!-- IF:lowlevel.safety_standard=misra-c or lowlevel.safety_standard=misra-cpp -->
| Guideline Compliance Summary of the certified analyzer | `analyzers` on the release commit | `docs/compliance/` per release ([standards/safety-standards-map.md](standards/safety-standards-map.md)) |
<!-- /IF -->
<!-- IF:lowlevel.profile=embedded -->
| `.elf`, `.map`, `.bin` / `.hex`, memory report, log dictionary | `cross-<target>` | every run; the release copy with the release |
<!-- /IF -->

HARD RULE: every release keeps, beside each stripped binary it ships, the unstripped ELF from the same build —
without it a coredump or field crash cannot be symbolised.
<!-- IF:lowlevel.profile=embedded -->
- Embedded releases also keep each image's `.map` and log dictionary (deferred-log decoding:
  [standards/logging-and-tracing.md](standards/logging-and-tracing.md)).
<!-- /IF -->

## 7. Required checks and release gate

- `docs/ci/required-checks.md` names every required job exactly: all `pr` jobs except optional lanes, plus all
  `merge` jobs when a merge queue exists; the protection rule of `main` mirrors that list.
- Renaming or removing a required job edits `docs/ci/required-checks.md` and the protection rule in one PR.
- A workflow that holds a required job has no `paths:` or `paths-ignore:` filter — a filtered-out run never
  reports, and the pull request stays blocked.
- `continue-on-error: true` never appears on a required job.
<!-- IF:lowlevel.profile=embedded -->
- An embedded release also waits for the soak run of [quality/testing-and-hil.md](quality/testing-and-hil.md).
<!-- /IF -->

HARD RULE: `main` changes only through a pull request with ≥ 1 approving review and every check of
`docs/ci/required-checks.md` green — no direct push, no force push.

HARD RULE: a release tag is created only on a commit with green `merge` and `nightly` runs; publication waits
for `repro`, `fuzz-rc`, `package`, `sbom` and `sign`, plus `abi` for shared libraries.

## Anti-patterns

- `image: …:latest`, `uses: …@main`, `apt-get install clang-tidy` without a version — pinned image and SHA
  ([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)).
- `-DCMAKE_CXX_FLAGS=`, `CXXFLAGS=`, `-DCMAKE_BUILD_TYPE=` in a workflow step — the preset carries it.
- `run-clang-tidy … -warnings-as-errors=` or `-checks=` in a CI step — the committed `.clang-tidy`.
- `ctest` without `--preset` — the test preset carries output, timeouts and JUnit ([build/cmake.md](build/cmake.md)).
- A `strategy.matrix` without `fail-fast: false`; `continue-on-error: true` on a required job.
- `paths:` or `paths-ignore:` on a workflow that holds a required job.
- `runs-on: [self-hosted, …]` in a job a fork's `pull_request` can start — restrict it to repository branches.
- A benchmark or latency threshold checked on a shared hosted runner — the `bench` runner.
- `-march=native` in a CI preset — the fleet tier, [build/optimization-flags.md](build/optimization-flags.md).
- A step that its preset command cannot reproduce — move the logic into the preset or a script under `tools/`.

## Sources

- cmake-presets(7) — https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html · ctest(1) — https://cmake.org/cmake/help/latest/manual/ctest.1.html
- Sanitizer workflows: google/benchmark — https://github.com/google/benchmark/blob/main/.github/workflows/sanitizer.yml · libuv — https://github.com/libuv/libuv/blob/v1.x/.github/workflows/sanitizer.yml
- Clang-Tidy — https://clang.llvm.org/extra/clang-tidy/ · cpp-linter-hooks (pinned clang tools) — https://github.com/cpp-linter/cpp-linter-hooks
- gcovr manpage — https://gcovr.com/en/stable/manpage.html · Bencher, What is Continuous Benchmarking? — https://bencher.dev/docs/explanation/continuous-benchmarking/
- GitHub Actions secure use — https://docs.github.com/en/actions/reference/security/secure-use · OpenSSF Scorecard checks — https://github.com/ossf/scorecard/blob/main/docs/checks.md
- Zephyr Twister — https://docs.zephyrproject.org/latest/develop/twister/index.html · Better Devices, self-hosted CI runners for embedded testing — https://betterdevices.io/blog/self-hosted-ci-runners-embedded-e2e-testing/
- Memfault, OTA update checklist (archived `.elf`/`.map`) — https://memfault.com/blog/ota-update-checklist-for-embedded-devices/ · GCC x86 options (`-march` tiers) — https://gcc.gnu.org/onlinedocs/gcc/x86-Options.html

See also: [quality/testing.md](quality/testing.md) · [build/cmake.md](build/cmake.md) ·
[quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) ·
[quality/static-analysis.md](quality/static-analysis.md) ·
[security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) ·
[examples/ci-github-actions-matrix.md](examples/ci-github-actions-matrix.md)

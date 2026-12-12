# Example: GitHub Actions CI workflow

The reference `.github/workflows/ci.yml` for the `pr`, `merge` and `nightly` stages of
[quality/ci-pipeline.md](quality/ci-pipeline.md), which owns job names, stages, the build matrix, runners and
required checks; this file only wires them. Flags live in presets ([build/cmake.md](build/cmake.md)); gates
and budgets stay with the owner docs named per job; the `release` stage is `release.yml`
([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)).

## 1. Matrix

| Check name | Stage | Image | Command | Gate owner |
|---|---|---|---|---|
| `format` · `tidy` · `std-pin` | pr | `ci-clang:23.1.2` | `clang-format --dry-run -Werror` on changed files · `tools/ci/tidy_gate.sh` · `jq` over every host preset's `compile_commands.json` | [standards/coding-style.md](standards/coding-style.md) · [quality/static-analysis.md](quality/static-analysis.md) · [standards/language-editions.md](standards/language-editions.md) |
| `build-test` | pr | the shipped compiler ({{TOOLCHAIN}}); `ci-gcc:16.2` when that is a cross compiler | `cmake --workflow --preset ci` | [quality/testing.md](quality/testing.md) |
| `asan-ubsan` · `tsan` · `msan` (optional) · `coverage` | pr | `ci-clang:23.1.2`; `coverage`: `ci-gcc:16.2` | the lane's configure, build and test presets; `coverage` then runs `gcovr` | [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) · [quality/testing.md](quality/testing.md) |
| `fuzz-pr` · `fuzz-nightly` | pr · nightly | `ci-clang:23.1.2` | `asan-ubsan` build, `tools/ci/fuzz.sh 600` · `14400` | [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) |
| `matrix (<compiler>, <preset>)` | merge | 4 images below × `dev` (Debug), `ci` (Release) | configure, build, test | [quality/ci-pipeline.md](quality/ci-pipeline.md) |
| `bench` | merge | shipped compiler, self-hosted `bench` runner | `tools/ci/bench_gate.sh` | [quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) |
| `flaky` | nightly | `ci-gcc:16.2` | `ctest --preset dev --repeat until-fail:3` | [quality/testing.md](quality/testing.md) |

Editions are never a matrix axis — each language keeps its one pin; the floor images make the floors of
[standards/language-editions.md](standards/language-editions.md) §4 tested claims:

| Pinned editions | Floor images | Reference images |
|---|---|---|
| C17 and C++17 or C++20 | `ci-gcc:12`, `ci-clang:16` | `ci-gcc:16.2`, `ci-clang:23.1.2` |
| C23 or C++23 in either pin | `ci-gcc:14`, `ci-clang:18` | same |

## 2. Workflow

- `@<sha>  # vX.Y.Z` is the 40-character commit SHA of that release; `<owner>` and `<digest>` are the registry
  namespace and each image's `sha256`; a dependency-update bot bumps both
  ([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)).
- Each image exports `CC`/`CXX`; sanitizer presets name `clang`; ccache settings come from the `base` preset,
  the workflow only restores the cache. Merge-stage jobs report `skipped` (a pass) on pull requests.
- A job copied from this file keeps its trigger condition, digest-pinned image, first-step version check,
  `timeout-minutes` and `fail-fast: false`; a new job starts from the nearest skeleton here.

```yaml
# .github/workflows/ci.yml
name: ci
on:
  pull_request:
  merge_group:
  schedule:
    - cron: "0 2 * * *"  # nightly, on the default branch
permissions: { contents: read }
concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
defaults: { run: { shell: bash } }  # bash -e -o pipefail
env:
  BASE_SHA: ${{ github.event.pull_request.base.sha || github.event.merge_group.base_sha }}
  LC_ALL: C

jobs:
  format:
    if: github.event_name != 'schedule'
    runs-on: ubuntu-24.04
    container: ghcr.io/<owner>/ci-clang:23.1.2@sha256:<digest>
    timeout-minutes: 5
    steps:
      - uses: actions/checkout@<sha>  # vX.Y.Z
        with: { fetch-depth: 0 }
      - run: tools/ci/check_versions.sh
      - run: |
          git diff -z --name-only --diff-filter=ACMR "$BASE_SHA" HEAD -- '*.c' '*.h' '*.cpp' '*.hpp' \
            ':!:external/' | xargs -0 -r clang-format --dry-run -Werror

  tidy:
    if: github.event_name != 'schedule'
    runs-on: ubuntu-24.04
    container: ghcr.io/<owner>/ci-clang:23.1.2@sha256:<digest>
    timeout-minutes: 15
    permissions: { contents: read, security-events: write }  # SARIF upload
    steps:
      - uses: actions/checkout@<sha>  # vX.Y.Z
        with: { fetch-depth: 0 }
      - run: tools/ci/check_versions.sh
      - run: cmake --preset ci  # compile_commands.json; generated headers: build their target too
      - run: tools/ci/tidy_gate.sh "$BASE_SHA" build/ci tidy.sarif
      - uses: github/codeql-action/upload-sarif@<sha>  # vX.Y.Z
        if: always() && hashFiles('tidy.sarif') != ''
        with: { sarif_file: tidy.sarif }

  std-pin:
    if: github.event_name != 'schedule'
    runs-on: ubuntu-24.04
    container: ghcr.io/<owner>/ci-clang:23.1.2@sha256:<digest>
    timeout-minutes: 10
    steps:
      - uses: actions/checkout@<sha>  # vX.Y.Z
      - run: tools/ci/check_versions.sh
      - run: |
          for preset in dev ci release asan-ubsan tsan coverage; do
            cmake --preset "$preset" > /dev/null
            jq -e 'all(.[].command; test("-std=(c|c\\+\\+)[0-9]") and (test("-std=gnu") | not))' \
              "build/$preset/compile_commands.json" > /dev/null
          done

  build-test:
    if: github.event_name != 'schedule'
    runs-on: ubuntu-24.04
    container: ghcr.io/<owner>/ci-gcc:16.2@sha256:<digest>  # the shipped compiler's image
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@<sha>  # vX.Y.Z
      - uses: actions/cache@<sha>  # vX.Y.Z
        with: { path: ~/.cache/ccache, key: "ccache-ci-${{ github.sha }}", restore-keys: ccache-ci- }
      - run: tools/ci/check_versions.sh
      - run: cmake --workflow --preset ci && ccache --show-stats
      - uses: actions/upload-artifact@<sha>  # vX.Y.Z
        if: always()
        with: { name: junit-build-test, path: build/ci/report.xml, if-no-files-found: ignore }

  lanes:
    name: ${{ matrix.preset }}
    if: github.event_name != 'schedule'
    runs-on: ubuntu-24.04
    container: ${{ matrix.image }}
    timeout-minutes: 15
    continue-on-error: ${{ matrix.preset == 'msan' }}  # optional lane: not in docs/ci/required-checks.md
    strategy:
      fail-fast: false
      matrix:
        include:
          - { preset: asan-ubsan, image: "ghcr.io/<owner>/ci-clang:23.1.2@sha256:<digest>" }
          - { preset: tsan, image: "ghcr.io/<owner>/ci-clang:23.1.2@sha256:<digest>" }
          - { preset: msan, image: "ghcr.io/<owner>/ci-clang:23.1.2@sha256:<digest>" }
          - { preset: coverage, image: "ghcr.io/<owner>/ci-gcc:16.2@sha256:<digest>" }
    env: { PRESET: "${{ matrix.preset }}" }
    steps:
      - uses: actions/checkout@<sha>  # vX.Y.Z
      - uses: actions/cache@<sha>  # vX.Y.Z
        with: { path: ~/.cache/ccache, key: "ccache-${{ matrix.preset }}-${{ github.sha }}",
                restore-keys: "ccache-${{ matrix.preset }}-" }
      - run: tools/ci/check_versions.sh
      - run: cmake --preset "$PRESET" && cmake --build --preset "$PRESET" && ctest --preset "$PRESET"
      - if: matrix.preset == 'coverage'  # gates of quality/testing.md
        run: gcovr --root . --filter libs/ --exclude 'libs/.*/tests/' --fail-under-line 80
          --fail-under-branch 70 --cobertura cov.xml build/coverage
      - uses: actions/upload-artifact@<sha>  # vX.Y.Z
        if: always() && matrix.preset == 'coverage'
        with: { name: coverage, path: cov.xml, if-no-files-found: ignore }

  fuzz-pr:
    if: github.event_name != 'schedule'
    runs-on: ubuntu-24.04
    container: ghcr.io/<owner>/ci-clang:23.1.2@sha256:<digest>
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@<sha>  # vX.Y.Z
      - uses: actions/cache/restore@<sha>  # vX.Y.Z — reuse the asan-ubsan objects
        with: { path: ~/.cache/ccache, key: "ccache-asan-ubsan-${{ github.sha }}",
                restore-keys: ccache-asan-ubsan- }
      - run: tools/ci/check_versions.sh
      - run: cmake --preset asan-ubsan && cmake --build --preset asan-ubsan
      - run: tools/ci/fuzz.sh 600
      - uses: actions/upload-artifact@<sha>  # vX.Y.Z
        if: failure()
        with: { name: fuzz-crashes, path: "crash-*\ntimeout-*\noom-*", if-no-files-found: ignore }

  matrix:
    name: matrix (${{ matrix.compiler }}, ${{ matrix.preset }})
    if: github.event_name == 'merge_group'  # no merge queue: `github.event_name != 'schedule'`
    runs-on: ubuntu-24.04
    container: ${{ matrix.image }}
    timeout-minutes: 30
    strategy:
      fail-fast: false
      matrix:
        preset: [dev, ci]
        compiler: [gcc-16.2, gcc-floor, clang-23.1.2, clang-floor]
        include:
          - { compiler: gcc-16.2, image: "ghcr.io/<owner>/ci-gcc:16.2@sha256:<digest>" }
          - { compiler: gcc-floor, image: "ghcr.io/<owner>/ci-gcc:12@sha256:<digest>" }
          - { compiler: clang-23.1.2, image: "ghcr.io/<owner>/ci-clang:23.1.2@sha256:<digest>" }
          - { compiler: clang-floor, image: "ghcr.io/<owner>/ci-clang:16@sha256:<digest>" }
    env: { PRESET: "${{ matrix.preset }}" }
    steps:
      - uses: actions/checkout@<sha>  # vX.Y.Z
      - run: tools/ci/check_versions.sh
      - run: cmake --preset "$PRESET" && cmake --build --preset "$PRESET" && ctest --preset "$PRESET"

  bench:
    if: github.event_name == 'merge_group'  # never a fork: a merge group holds this repository's commits
    runs-on: [self-hosted, linux, bench]
    container: ghcr.io/<owner>/ci-gcc:16.2@sha256:<digest>  # the shipped compiler's image
    timeout-minutes: 60
    steps:
      - uses: actions/checkout@<sha>  # vX.Y.Z
        with: { fetch-depth: 0 }
      - run: tools/ci/check_versions.sh
      - run: tools/ci/bench_gate.sh "$BASE_SHA"
      - uses: actions/upload-artifact@<sha>  # vX.Y.Z
        if: always()
        with: { name: bench-json, path: "build/bench/head-*.json", if-no-files-found: ignore }
```

Nightly jobs reuse these skeletons with `if: github.event_name == 'schedule'`:

- `fuzz-nightly` = `fuzz-pr` with `timeout-minutes: 300` (4 h per target in parallel, plus build and merge),
  an `actions/cache` step for `grown` (key `fuzz-corpus-${{ github.run_id }}`, restore key `fuzz-corpus-`)
  and `tools/ci/fuzz.sh 14400 grown`.
- `flaky` = `build-test` in `ci-gcc:16.2` with `timeout-minutes: 60`, running
  `cmake --preset dev && cmake --build --preset dev && ctest --preset dev --repeat until-fail:3`.
- `msan-nightly` = `lanes` with the `msan` entry only and no `continue-on-error`: the required nightly lane of
  [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md).
- A last job with `needs: [fuzz-nightly, msan-nightly, flaky]`, `if: failure()` and
  `permissions: { issues: write }` runs `gh issue create`, the run URL passed through `env:`.

## 3. Scripts under `tools/ci/`

| Script | Contract |
|---|---|
| `check_versions.sh` | compares the `--version` of CMake, the image's compilers and clang-tidy with the pins in [PROJECT_MAP.md](PROJECT_MAP.md); exit 1 on a mismatch |
| `tidy_gate.sh <base> <build-dir> <sarif>` | CodeChecker 6.29.1 `analyze --analyzers clang-tidy` on the TUs changed since `<base>`; `CodeChecker cmd diff --new` against the stored `main` baseline; SARIF out; exit 1 on a new report |
| `fuzz.sh <seconds> [grown-dir]` | below |
| `bench_gate.sh <base>` | builds `release` at the merge base (a `git worktree`) and at HEAD; runs every `*_bench` under `taskset -c "$BENCH_CORE"` with the flags of the benchmarking doc; `compare.py --alpha 0.05`; exit 1 on a benchmark > 5 % slower at p < 0.05; writes `build/bench/head-*.json` |

```bash
#!/usr/bin/env bash
# tools/ci/fuzz.sh <seconds> [grown-dir] — replay, then fuzz every libFuzzer target in parallel
set -euo pipefail
shopt -s nullglob  # no fuzz target yet: nothing to run
seconds=$1 grown=${2:-} pids=()
for bin in build/asan-ubsan/tests/fuzz/*_fuzz; do
  p=$(basename "$bin" _fuzz)
  mkdir -p "tests/fuzz/regressions/$p" ${grown:+"$grown/$p"}
  "$bin" -runs=0 "tests/fuzz/corpus/$p" "tests/fuzz/regressions/$p"                   # seeds and reproducers
  "$bin" -max_total_time="$seconds" ${grown:+"$grown/$p"} "tests/fuzz/corpus/$p" & pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done  # a bare `wait` returns 0 even after a crash
for bin in ${grown:+build/asan-ubsan/tests/fuzz/*_fuzz}; do  # nightly: minimize the grown corpus (-merge=1)
  p=$(basename "$bin" _fuzz)
  mkdir -p "$grown/$p.min" && "$bin" -merge=1 "$grown/$p.min" "$grown/$p"
  rm -rf "$grown/$p" && mv "$grown/$p.min" "$grown/$p"
done
```

## 4. Profile additions

<!-- IF:lowlevel.profile=embedded -->
- `cross-<target>` per target in PROJECT_MAP.md, budgets in
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md); Zephyr and ESP-IDF keep the
  preset call ([standards/platform-sdks.md](standards/platform-sdks.md)); `emulation` follows
  [quality/testing-and-hil.md](quality/testing-and-hil.md).

```yaml
  cross:
    name: cross-${{ matrix.target }}
    if: github.event_name != 'schedule'
    runs-on: ubuntu-24.04
    container: ghcr.io/<owner>/ci-arm-gnu:15.2.rel1@sha256:<digest>  # {{TOOLCHAIN}}
    timeout-minutes: 15
    strategy:
      fail-fast: false
      matrix:
        target: [cortex-m7]  # {{TARGET_MCU}}; one entry per cmake/toolchain-<target>.cmake
    env: { PRESET: "cross-${{ matrix.target }}" }
    steps:
      - uses: actions/checkout@<sha>  # vX.Y.Z
      - run: tools/ci/check_versions.sh  # arm-none-eabi-gcc --version must name the pinned release
      - run: |  # the image target links with -Wl,--print-memory-usage
          cmake --preset "$PRESET" && cmake --build --preset "$PRESET" | tee "build/$PRESET/memory-usage.txt"
      - uses: actions/upload-artifact@<sha>  # vX.Y.Z
        with:
          name: firmware-${{ matrix.target }}
          path: |
            build/${{ env.PRESET }}/**/*.elf
            build/${{ env.PRESET }}/**/*.map
            build/${{ env.PRESET }}/**/*.bin
            build/${{ env.PRESET }}/**/*.hex
            build/${{ env.PRESET }}/memory-usage.txt
```
<!-- /IF -->
<!-- IF:lowlevel.hil -->
- `hil` runs nightly on the self-hosted `hil` runner (`if: github.event_name == 'schedule'`, never on a pull
  request) and flashes the `cross-<target>` artifact
  ([quality/testing-and-hil.md](quality/testing-and-hil.md)).
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- `coverage` adds a second `gcovr` call filtered to the OMS and risk components with `--fail-under-line 90
  --fail-under-branch 80` ([quality/testing.md](quality/testing.md)); `replay` and `latency` join the merge
  stage, `latency` on the `bench` runner
  ([standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md)).
<!-- /IF -->

## Anti-patterns

- `uses: actions/checkout@v4`, `image: …:latest`, a tag without `@sha256:` — commit SHA and digest pins.
- `-D…`, `CFLAGS=`, `CMAKE_*_COMPILER_LAUNCHER=` or `-checks=` in a step — the preset or `.clang-tidy`.
- A `strategy` without `fail-fast: false`; no `timeout-minutes`; `continue-on-error` on a required job.
- `runs-on: [self-hosted` in a job a fork's `pull_request` can start — `merge_group` or own branches only.
- `wait` with no PID after background fuzzers — it returns 0 even when a target crashed.
- `paths:` / `paths-ignore:` on this workflow — a required check that never reports blocks every merge.
- `${{ github.event.pull_request.title }}` or a branch name inline in `run:` — pass it through `env:`.

## Sources

- GitHub Actions secure use — https://docs.github.com/en/actions/reference/security/secure-use · security hardening — https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions
- GitHub SHA-pinning policy (2025-08-15) — https://github.blog/changelog/2025-08-15-github-actions-policy-now-supports-blocking-and-sha-pinning-actions/ · Dependabot for actions — https://docs.github.com/en/code-security/dependabot/working-with-dependabot/keeping-your-actions-up-to-date-with-dependabot
- OpenSSF Scorecard checks — https://github.com/ossf/scorecard/blob/main/docs/checks.md
- cmake-presets(7) — https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html · ctest(1) — https://cmake.org/cmake/help/latest/manual/ctest.1.html · ccache manual — https://ccache.dev/manual/latest.html
- gcovr manpage — https://gcovr.com/en/stable/manpage.html · google/benchmark tools (`compare.py`) — https://github.com/google/benchmark/blob/main/docs/tools.md · LLVM libFuzzer — https://llvm.org/docs/LibFuzzer.html
- Sanitizer workflows: google/benchmark — https://github.com/google/benchmark/blob/main/.github/workflows/sanitizer.yml · libuv — https://github.com/libuv/libuv/blob/v1.x/.github/workflows/sanitizer.yml · CodeChecker — https://github.com/Ericsson/codechecker

See also: [quality/ci-pipeline.md](quality/ci-pipeline.md) · [build/cmake.md](build/cmake.md) ·
[examples/cmake-presets-and-toolchain.md](examples/cmake-presets-and-toolchain.md) ·
[quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) ·
[security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)

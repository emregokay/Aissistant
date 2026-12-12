# Project Map ({{PROJECT_NAME}})

> Repo root: `{{REPO_ROOT}}` · package `<pkg>` · profile **{{LOWLEVEL_PROFILE}}** · `{{LOWLEVEL_LANGUAGE}}`:
> C{{C_STD}}<!-- IF:lowlevel.language=cpp --> · C++{{CPP_STD}}<!-- /IF --> · {{TOOLCHAIN}} · {{BUILD_SYSTEM}} ·
> {{PACKAGE_MANAGER}} · tests {{TEST_FRAMEWORK}}. This file records what EXISTS; placement rules:
> [architecture/project-structure.md](architecture/project-structure.md), link rules:
> [architecture/architecture.md](architecture/architecture.md). A new component, executable, preset, toolchain
> file or entry point updates this file in the same change ([development/ai-rules.md](development/ai-rules.md) §7).

## Repository tree

<!-- fill from discovery: real names only; delete absent rows, add project-specific ones; flag empty or legacy stubs -->

```text
{{REPO_ROOT}}/<!-- IF:lowlevel.rust -->                                  # + Cargo.toml, Cargo.lock, rust-toolchain.toml (Rust workspace)<!-- /IF -->
├── CMakeLists.txt · CMakePresets.json · .clang-format · .clang-tidy · .editorconfig · .pre-commit-config.yaml
├── cmake/                                    # toolchain-<target>.cmake, layers, compiler floor, flags, deps
├── libs/                                     # components, one CMake target each (table below)
│   ├── common/ · ports/ · <service>/ · <platform>/   # layers common, ports, services, platform
│   ├── <technology>_<capability>/            # adapters; fake_<capability> host twins
<!-- IF:lowlevel.profile=embedded -->
│   ├── board/                                # app layer: pin map, clock tree, linker script, startup
<!-- /IF -->
│   └── app/                                  # composition root; app_<name>/ per further executable
├── tests/                                    # integration/, bench/, fuzz/<!-- IF:lowlevel.profile=embedded -->, hil/<!-- /IF --><!-- IF:lowlevel.profile=trading -->, replay/<!-- /IF -->
├── tools/                                    # ci/ gate scripts, sanitizers/*.supp, iwyu.imp; host only
├── external/ · data/                         # vendored sources, unmodified · schemas, reference data, test vectors
├── docs/                                     # adr/, compliance/, ci/, abi/, security/, testing/<!-- IF:lowlevel.profile=embedded -->, hw/<!-- /IF --><!-- IF:lowlevel.profile=trading -->, runbooks/, ops/, changes/<!-- /IF -->
└── build/                                    # binary tree of every preset; git-ignored
```

## Repository record

<!-- fill from discovery: one value per row, read from the named file; `none` for an absent item -->

| Item | Value | Read from · rule owner |
|---|---|---|
| Package `<pkg>` | … (`lower_snake_case`; `app`, `app::` and `APP_` in the docs stand for it) | `project()` in `CMakeLists.txt` · [architecture/project-structure.md](architecture/project-structure.md) §2 |
| Extension set | `.hpp`/`.cpp` and `.h`/`.c`, or the set the repository already uses | source tree · [architecture/project-structure.md](architecture/project-structure.md) §4 |
| Coding-standard claim | … standard · edition · subset size · compliance owner | `docs/compliance/coding-standard.md` · [standards/safety-standards-map.md](standards/safety-standards-map.md) |
| Windows host · consumer editions | … or `none` (a Windows host adds the MSVC lane) · … or `none` (libraries only) | [quality/ci-pipeline.md](quality/ci-pipeline.md) §4 |
| Tool pins | CMake … · Ninja … · clang-format and clang-tidy … · ccache … · gcovr … · CodeChecker … | CI image, `.pre-commit-config.yaml`; `tools/ci/check_versions.sh` fails CI on a mismatch; reference pins: [quality/ci-pipeline.md](quality/ci-pipeline.md) §1 |
<!-- IF:lowlevel.profile=embedded -->
| MCU · memory | {{TARGET_MCU}} · {{FLASH_KB}} KiB flash · {{RAM_KB}} KiB RAM | linker script · [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) |
| RTOS, SDK, CMSIS, HAL, device pack | {{RTOS_NAME}} · … each with its vendor support end | `west list`, `idf.py --version`, `tskKERNEL_VERSION_NUMBER` · [standards/platform-sdks.md](standards/platform-sdks.md) |
| Functional safety · safety-relevant modules | standard and level, or `none` · … (the ≥ 90 % / 80 % coverage row) | [standards/safety-standards-map.md](standards/safety-standards-map.md) §7 · [quality/testing.md](quality/testing.md) §6 |
| Hot path (one line) | `IRQ → <vector>_IRQHandler → <drv>_isr() → ring → task → service → port → adapter`; {{CONTROL_LOOP_HZ}} Hz, ≤ {{TICK_BUDGET_MS}} ms per tick | [architecture/execution-model.md](architecture/execution-model.md) · [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) |
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
| Image layers · updater | … (kas file, repo manifest or `BR2_EXTERNAL` tree) · updater and version | [architecture/edge-linux.md](architecture/edge-linux.md) |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| Venue · protocols | {{EXCHANGE}} · {{FEED_PROTOCOL}} in · {{ORDER_PROTOCOL}} out | [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) |
| `lowlevel.latency_class` · p99 budget | … (`ultra`, `low` or `standard`) · {{LATENCY_BUDGET_US}} µs; changed only by ADR | [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md) §1 |
| RTS 25 rows in force · HFT-test evidence | … (message rates per venue) | [standards/numerics-and-time.md](standards/numerics-and-time.md) §5 |
| Logger per engine binary | … and its ADR | [standards/low-latency-logging.md](standards/low-latency-logging.md) |
| Hot path (one line) | `NIC → md_<feed> → seq → engine: book → strategy → OMS → risk::Chain → gw_<venue> → NIC` | [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) · [architecture/trading-architecture.md](architecture/trading-architecture.md) §1 |
<!-- /IF -->

## Targets and toolchains

<!-- fill from discovery: one row per target CI builds; values from presets, toolchain files and linker scripts -->

| Target | Presets | Toolchain file | Compiler | CPU / ISA flags | Flag tiers |
|---|---|---|---|---|---|
| host: tests, tools, benchmarks | `dev`, `ci`, `release`, sanitizer lanes, `coverage` | — | GCC … · Clang … (+ floor lanes) | `-march=` … ([build/optimization-flags.md](build/optimization-flags.md)) | T0, T1; T2 in sanitizer lanes ([build/warnings-and-hardening.md](build/warnings-and-hardening.md)) |
<!-- IF:lowlevel.profile=embedded -->
| `<target>` | `cross-<target>`, `trace-<target>` | `cmake/toolchain-<target>.cmake` | {{TOOLCHAIN}} | `-mcpu=` … | T1-MCU (`embedded-linux`: T1) · T3 per binary (`APP_UB_TRAP=ON`): … |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| engine hosts (`docs/ops/host-manifest.md`) | `release`, `pgo-train` | — | {{TOOLCHAIN}} | `-march=` … (production tier) | T1-hot for `cmake/hotpath.txt` executables · T3 per binary (`APP_UB_TRAP=ON`): … |
<!-- /IF -->

## Components

<!-- fill from discovery: one row per `libs/` directory; rows are illustrative — discovery replaces them -->

| Component | `ARCH_LAYER` | Kind | Links | Owns |
|---|---|---|---|---|
| `common` | `common` | static library | language-support libraries | … |
| `ports` | `ports` | interface library | `common` | … |
| `<component>` | … | … | … | … one row per component |
| `app` | `app` | executable | … | composition root |

## Entry points

<!-- fill from discovery: every executable and everything it starts -->

| Entry | Starts | Rule owner |
|---|---|---|
| `libs/app/src/main.c` or `main.cpp`<!-- IF:lowlevel.profile=embedded --> (entered from the board or SDK startup code)<!-- /IF --> | composition root: configuration → adapters → services → self-test → threads or tasks | [architecture/architecture.md](architecture/architecture.md) §4 |
| `libs/app_<name>/src/main.*` | … one row per further executable<!-- IF:lowlevel.profile=trading -->, e.g. a gateway process per venue session<!-- /IF --> | [architecture/project-structure.md](architecture/project-structure.md) §2 |
<!-- IF:lowlevel.profile=embedded -->
| `libs/app/src/task_catalog.c` (`.cpp`) | every task, ISR, active object and timer | [architecture/execution-model.md](architecture/execution-model.md) §4 |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| `libs/app/src/thread_layout.cpp` (`.c`) | every thread: pin, name, scheduling policy, first touch | [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) §1 |
<!-- /IF -->

## Presets and commands

<!-- fill from discovery: the repository's real presets and commands; preset contracts: build/cmake.md §3 -->

| Purpose | Command | CI job |
|---|---|---|
| Configure, build, unit tests (Debug) | `cmake --workflow --preset dev` · re-run: `ctest --preset dev` | — |
| Release + `-g`, warnings fatal | `cmake --workflow --preset ci` | `build-test` |
| Sanitizer lanes | `cmake --preset asan-ubsan && cmake --build --preset asan-ubsan && ctest --preset asan-ubsan` (`tsan`, `msan` alike) | `asan-ubsan` · `tsan` · `msan-nightly` |
| Coverage · include check | the `coverage` presets, then `gcovr` ([quality/testing.md](quality/testing.md) §6) · the `iwyu` presets | `coverage` · weekly |
| Format · lint | `clang-format --dry-run -Werror <changed files>` · `tools/ci/tidy_gate.sh <base-sha> build/ci tidy.sarif` | `format` · `tidy` |
| Benchmarks · fuzz | `tools/ci/bench_gate.sh <base-sha>` (builds `release`) · `tools/ci/fuzz.sh 600` | `bench` · `fuzz-pr` |
| Flaky hunt · tool versions | `ctest --preset dev --repeat until-fail:3` · `tools/ci/check_versions.sh` | `flaky` · every job |
| Cross build · package | `cmake --preset cross-<target> && cmake --build --preset cross-<target>` · `cpack --preset release` | `cross-<target>` · `package` |
<!-- IF:lowlevel.profile=embedded -->
| Tracing build · emulation | the `trace-<target>` presets · … ([quality/testing-and-hil.md](quality/testing-and-hil.md)) | — · `emulation` |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| PGO training · hot-path gate · replay · latency | the `pgo-train` presets · `tools/ci/hot_path_gate.sh` · … · … | — · every PR · `replay` · `latency` |
<!-- /IF -->

Gate order and required checks: [quality/ci-pipeline.md](quality/ci-pipeline.md).

## Counts

<!-- fill from discovery: COUNTED from source, never guessed; refresh in the change that moves a number -->

| Item | Count | Counted from |
|---|---|---|
| Components per layer (common · ports · services · platform · adapters · app) | … | `ARCH_LAYER` in `libs/*/CMakeLists.txt` |
| Executables · configure presets · toolchain files | … | `add_executable(` · `CMakePresets.json` · `cmake/toolchain-*.cmake` |
| Unit test files · integration scenarios | … | `libs/*/tests/` · `tests/integration/` |
| Benchmarks · fuzz targets | … | `tests/bench/**/*_bench.*` · `tests/fuzz/*_fuzz.*` |
| Status-code enums · error codes | … | the catalogs of [standards/error-handling.md](standards/error-handling.md) |
| ADRs · deviation records | … | `docs/adr/` · `docs/compliance/deviations/` |
| <!-- IF:lowlevel.profile=embedded -->Tasks · ISRs · active objects · boards<!-- /IF --><!-- IF:lowlevel.profile=trading -->Threads · rings · venue gateways<!-- /IF --> | … | <!-- IF:lowlevel.profile=embedded -->[architecture/execution-model.md](architecture/execution-model.md) §4 · `libs/board*/`<!-- /IF --><!-- IF:lowlevel.profile=trading -->[architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) §2 · `libs/*_gateway/`<!-- /IF --> |

## Known deviations

A rule the code knowingly violates keeps its text in the doc that owns it; the violation is a row of that
doc's `## Known deviations` table — rule · reality · evidence `file:line` · recommendation
([development/ai-rules.md](development/ai-rules.md) §7). Docs carrying one:
… <!-- fill from discovery: links to every doc with a Known deviations table, or "none" -->

See also: [architecture/project-structure.md](architecture/project-structure.md) ·
[architecture/architecture.md](architecture/architecture.md) · [build/cmake.md](build/cmake.md) ·
[quality/ci-pipeline.md](quality/ci-pipeline.md)

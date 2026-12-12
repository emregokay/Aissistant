# Project structure

Where every file of {{PROJECT_NAME}} lives: the Pitchfork-based tree, components under `libs/`, header and
source placement, translation-unit size, file naming, and the homes of tests, benchmarks, fuzz targets and
tools. NOT here: which component may link which
([architecture/architecture.md](architecture/architecture.md)), CMake content
([build/cmake.md](build/cmake.md)), third-party code policy ([build/dependencies.md](build/dependencies.md)).

## 1. Repository tree

```text
{{REPO_ROOT}}/
├── CMakeLists.txt · CMakePresets.json   # build entry; CMakeUserPresets.json is git-ignored
├── .clang-format · .clang-tidy · .editorconfig · .gitignore
├── cmake/        # toolchain-<target>.cmake, layers.cmake, compiler_floor.cmake, deps.cmake, hotpath.txt
├── libs/         # components: one CMake target each (§2)
├── tests/        # cross-component tests: integration/, bench/, fuzz/, hil/ (embedded), replay/ (trading)
├── tools/        # developer scripts and host utilities; never linked into a product
├── examples/     # consumer samples, only when the repository ships a library to other teams
├── external/     # vendored third-party sources, unmodified
├── data/         # non-code inputs: schemas, reference data, test vectors
├── docs/         # adr/ and the artifact folders other docs name
└── build/        # binary trees of every preset; git-ignored
```

- Directory names follow the Pitchfork Layout (PFL); `src/` and `include/` exist at the root only in a
  single-component library. `third_party/`, `vendor/`, `3rdparty/`, `scripts/`, `lib/`, `source/` and `test/`
  are not used.
- `external/` rules (unmodified sources, patches, pins): [build/dependencies.md](build/dependencies.md).

HARD RULE: `build/` is listed in `.gitignore` and nothing under it is committed; every configure is
out-of-source, so a `CMakeCache.txt` or `CMakeFiles/` outside `build/` is a defect.

HARD RULE: a repository with ≥ 2 components keeps them in `libs/` and has no root `src/` or `include/`; a
single-component library uses root `include/<pkg>/` + `src/` instead — never both forms in one repository.

## 2. Components

```text
libs/<component>/
├── CMakeLists.txt                 # one target named <component>, ARCH_LAYER set (architecture.md §2)
├── include/<pkg>/<component>/     # public headers — libraries only
├── src/                           # sources + private headers; paths mirror include/<pkg>/<component>/
│   └── hot/                       # translation units on a measured latency-critical path
└── tests/                         # unit tests mirroring src/; fakes/ for port doubles
```

| Rule | Value |
|---|---|
| Name | `lower_snake_case`; directory = CMake target = include segment = C++ namespace `app::<component>` |
| `<pkg>` | the project's `lower_snake_case` package name, recorded in [PROJECT_MAP.md](PROJECT_MAP.md) |
| Public headers | only under `include/<pkg>/<component>/`; code writes `#include <app/<component>/order_book.hpp>` — `app` is the literal stand-in for `<pkg>` |
| Private headers | beside their sources in `src/`; never installed, never reachable from another component |
| Executables | `libs/app/` (`libs/app_<name>/` for each further executable): `src/` only, no `include/` |
| Nesting | none — a component never contains another component |
| `src/hot/` | hot-path rules and per-TU flag exemptions select code by this path; a hot translation unit outside it is a defect |

HARD RULE: a component reaches another component only through `#include <app/<component>/…>` of a component
it links; `#include "../`, `-I` flags and `target_include_directories` into another component's `src/` are
forbidden.

## 3. Translation units and headers

| Rule | Value |
|---|---|
| Granularity | a source file implements the declarations of one header with the same base name; an aspect split keeps that base as prefix (`order_book.cpp`, `order_book_apply.cpp`); entry files `main.c`/`main.cpp` have no header |
| Size | header ≤ 400 physical lines, source ≤ 800 physical lines; generated files exempt |
| Self-contained headers | every public header compiles alone — a per-component include-alone CTest or an IWYU run proves it |
| Guards, include order, IWYU | [standards/coding-style.md](standards/coding-style.md) |
| Function size | [standards/coding-style.md](standards/coding-style.md) |
| Generated code | produced into `build/` from committed inputs (SBE/FIX schemas, devicetree, version stamps); never edited, never committed |

HARD RULE: a header above 400 or a source above 800 physical lines is split by responsibility in the PR that
crosses the limit — never by arbitrary halves.

## 4. File naming

| Item | Rule | Example |
|---|---|---|
| Files, directories | `lower_snake_case`, English ASCII, no spaces | `order_book.hpp` |
| C++ | `.hpp` / `.cpp`; base name = the primary type in snake_case | `order_book.hpp` → `OrderBook` |
| C | `.h` / `.c`; base name = the module prefix ([standards/modular-design-c.md](standards/modular-design-c.md)) | `ring.h` → `ring_push()` |
| Header shared by C and C++ | `.h` with the `extern "C"` guard ([standards/api-and-abi.md](standards/api-and-abi.md)) | `crc32.h` |
| Unit test | C++ `<name>_test.cpp`; C (Unity/Ceedling) `test_<name>.c` | `order_book_test.cpp`, `test_ring.c` |
| Benchmark | `tests/bench/<component>/<name>_bench.cpp` | `spsc_ring_bench.cpp` |
| Fuzz target | `tests/fuzz/<parser>_fuzz.c` or `.cpp`; seeds in `tests/fuzz/corpus/<parser>/` | `sbe_decoder_fuzz.cpp` |
| Toolchain file | `cmake/toolchain-<target>.cmake` | `toolchain-cortex-m7.cmake` |

- One extension set per repository: `.hpp`/`.cpp` by default; a repository already on `.cc`/`.h` keeps its
  set and records it in [PROJECT_MAP.md](PROJECT_MAP.md).

## 5. Tests, benchmarks, fuzz targets and tools

| Kind | Location | Rule |
|---|---|---|
| Unit tests | `libs/<component>/tests/`, mirroring `src/` | link the component under test and fakes only ([quality/testing.md](quality/testing.md)) |
| Port fakes | `libs/<component>/tests/fakes/`; a `fake_<capability>` adapter component once ≥ 2 components use it | never linked into a product |
| Integration tests | `tests/integration/<scenario>/` | ≥ 2 components wired with host adapters; `install_consumer/` compiles the public headers from the install tree |
| Benchmarks | `tests/bench/<component>/` | release flags ([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)) |
| Fuzz targets | `tests/fuzz/` | lanes and budgets: [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) |
<!-- IF:lowlevel.profile=embedded -->
| HIL tests | `tests/hil/<board>/` with `rig.yaml` | rig contract: [quality/testing-and-hil.md](quality/testing-and-hil.md) |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| Replay tests | `tests/replay/` | journal-driven: [standards/simulation-and-replay.md](standards/simulation-and-replay.md) |
<!-- /IF -->
| Tools | `tools/` | host-only: `tools/iwyu.imp`, sanitizer suppressions `tools/sanitizers/*.supp` |

HARD RULE: test, fake, benchmark and fuzz sources never sit under a component's `src/`, and no product target
links a test, benchmark, fuzz or tool target.
<!-- IF:lowlevel.rust -->
- Rust crates keep Cargo's layout — `#[cfg(test)]` unit-test modules beside the code in `src/`, benchmarks
  in the crate's `benches/` ([rust/rust-components.md](rust/rust-components.md)).
<!-- /IF -->

## 6. Documentation artifacts

| Path | Holds | Owner |
|---|---|---|
| `docs/adr/`, `docs/Doxyfile` | decision records; API reference config (output in `build/docs/`) | [development/documentation.md](development/documentation.md) |
| `docs/compliance/` | coding-standard claim, GEP, GRP, GCS, `permits/`, `deviations/` | [standards/safety-standards-map.md](standards/safety-standards-map.md) |
| `docs/ci/required-checks.md` | the required-check list | [quality/ci-pipeline.md](quality/ci-pipeline.md) |
| `docs/abi/<component>.exports.txt` | exported symbols of each shared library | [standards/api-and-abi.md](standards/api-and-abi.md) |
| `docs/security/` | `memory-safety-roadmap.md`, `vex/` | [security/memory-safety-roadmap.md](security/memory-safety-roadmap.md) · [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) |
| `docs/testing/` | `equivalent-mutants.md` | [quality/testing.md](quality/testing.md) |
<!-- IF:lowlevel.profile=embedded -->
| `docs/hw/<board>.md`, `docs/security/advisories/`, `docs/testing/target-only.md` | board notes; published advisories; target-only tests | [development/documentation.md](development/documentation.md) · [security/vulnerability-response.md](security/vulnerability-response.md) · [quality/testing-and-hil.md](quality/testing-and-hil.md) |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| `docs/runbooks/`, `docs/ops/`, `docs/changes/` | runbooks; host manifest; change records | [operations/trading-operations.md](operations/trading-operations.md) |
<!-- /IF -->

## 7. Profile and SDK specifics

<!-- IF:lowlevel.profile=embedded -->
- Board support — pin map, clock tree, linker script, startup code — is one `app`-layer component per
  board: `libs/board/`, or `libs/board_<name>/` with ≥ 2 boards
  ([architecture/firmware-architecture.md](architecture/firmware-architecture.md)).
- Vendor SDK builds (Zephyr, ESP-IDF) keep the files and the entry `CMakeLists.txt` the SDK requires where it
  requires them; components still follow §2 ([standards/platform-sdks.md](standards/platform-sdks.md)).
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- One adapter component per venue, `libs/<venue>_gateway/`, and the paper twin `libs/paper_gateway/` behind
  the same port ([architecture/trading-architecture.md](architecture/trading-architecture.md)); decode and
  encode translation units sit in the component's `src/hot/`
  ([standards/hot-path-discipline.md](standards/hot-path-discipline.md)).
<!-- /IF -->

## Anti-patterns

- `git ls-files build` prints a path; `CMakeCache.txt` at the root — configure out-of-source into `build/`.
- Root `src/` or `include/` beside `libs/` — move the code into components.
- `#include "../../`, `target_include_directories(x PRIVATE ../other/src)` — include a linked public header.
- `third_party/`, `vendor/`, `scripts/`, `lib/`, root `fuzz/` directories — `external/`, `tools/`, `libs/`,
  `tests/fuzz/`.
- Components named `utils`, `helpers`, `misc` — name the responsibility; shared primitives go to `common`.
- A 1 200-line `engine.cpp` or a 500-line header — split by responsibility.
- `order_book_test.cpp` under `src/`; a product `add_executable` listing a `tests/` file — move it to tests.
- Generated codec sources committed under `libs/` — generate them into `build/` from the schema.

## Sources

- Pitchfork Layout (PFL) specification — https://github.com/vector-of-bool/pitchfork
- CMake, Importing and Exporting Guide — https://cmake.org/cmake/help/latest/guide/importing-exporting/index.html
- cmake-presets(7) — https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html
- include-what-you-use — https://github.com/include-what-you-use/include-what-you-use
- Ceedling (Unity + CMock test runner) — https://github.com/ThrowTheSwitch/Ceedling
- C++ Core Guidelines, SF: Source files — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines
- OSS-Fuzz documentation — https://google.github.io/oss-fuzz/

See also: [architecture/architecture.md](architecture/architecture.md) · [build/cmake.md](build/cmake.md) ·
[build/dependencies.md](build/dependencies.md) · [standards/coding-style.md](standards/coding-style.md) ·
[quality/testing.md](quality/testing.md) · [PROJECT_MAP.md](PROJECT_MAP.md)

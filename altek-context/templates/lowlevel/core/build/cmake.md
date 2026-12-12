# CMake Build Contract

How {{PROJECT_NAME}} is configured, built, tested, packaged and cached: version floor, target rules, presets,
toolchain files, the CMake side of dependencies, install/export, CTest/CPack, compiler cache, reproducibility.
NOT here: flag contents ([build/warnings-and-hardening.md](build/warnings-and-hardening.md),
[build/optimization-flags.md](build/optimization-flags.md)), the dialect pin
([standards/language-editions.md](standards/language-editions.md)), package-manager choice and pins
([build/dependencies.md](build/dependencies.md)), CI jobs ([quality/ci-pipeline.md](quality/ci-pipeline.md)).

Build record: {{BUILD_SYSTEM}} · {{TOOLCHAIN}} · {{PACKAGE_MANAGER}} · tests: {{TEST_FRAMEWORK}}.

## 1. Version, generator, build tree

| Item | Contract |
|---|---|
| Floor | `cmake_minimum_required(VERSION 3.28...4.4)`, once, in the top-level `CMakeLists.txt` (CMake 4.x rejects floors below 3.5) |
| CI version | CMake 4.4.3 (2026-08-25) and Ninja 1.13.2 (unverified), pinned in the CI image |
| Generator | `Ninja` or `Ninja Multi-Config` in every preset — compiler launchers (§7) work with Ninja and Makefile generators only |
| Build tree | `binaryDir` = `${sourceDir}/build/${presetName}`; configure fails with `FATAL_ERROR` when `CMAKE_SOURCE_DIR` equals `CMAKE_BINARY_DIR` |
| Tool database | `CMAKE_EXPORT_COMPILE_COMMANDS=ON` in every preset — clang-tidy, IWYU and clangd read `compile_commands.json` |
| C++20 modules | only as [standards/modular-design-cpp.md](standards/modular-design-cpp.md) allows |

## 2. Targets and usage requirements

| Rule | Contract |
|---|---|
| Unit | every library and executable is a target; sources listed explicitly with `target_sources()` |
| Scope keyword | every `target_*` call names `PRIVATE`, `PUBLIC` or `INTERFACE`; `PUBLIC` only for what the target's public headers expose |
| Public headers | a `FILE_SET HEADERS` with `BASE_DIRS include` — installs them and feeds `VERIFY_INTERFACE_HEADER_SETS` |
| Names | each library has `add_library(app::<name> ALIAS <name>)`; consumers link `app::` names only (a `::` name that is not a target fails at generate time) |
| Flag sets | INTERFACE targets `app::warnings`, `app::hardening`, `app::reproducible`, linked `PRIVATE $<BUILD_INTERFACE:…>` by every project target — in-tree vendor sources (HAL, SDK) form a `platform` target without `app::warnings`; contents owned by the flag docs |
| Conditions | generator expressions (`$<$<CXX_COMPILER_ID:GNU,Clang>:…>`, `$<$<CONFIG:Debug>:…>`), never `if(CMAKE_BUILD_TYPE …)` |
| Dialect | set once as [standards/language-editions.md](standards/language-editions.md) prescribes; no target adds `-std=` |
| Options | every `option()` and project cache variable is prefixed `APP_` (`APP_BUILD_BENCH`) — `app` is the package stand-in of [PROJECT_MAP.md](PROJECT_MAP.md) |
| Layer check | `ARCH_LAYER` property and `check_layers()` — [architecture/architecture.md](architecture/architecture.md) |

HARD RULE: `CMakeLists.txt` files never use directory-scope or global requirements — `include_directories(`,
`link_libraries(`, `link_directories(`, `add_definitions(`, `add_compile_options(`, `set(CMAKE_<LANG>_FLAGS`,
`set(CMAKE_BUILD_TYPE` — every requirement is a target property with a scope keyword.

HARD RULE: sources are listed by name; `file(GLOB` and `file(GLOB_RECURSE` never collect sources — CMake does
not re-run a glob when files are added or removed.

```cmake
# libs/codec/CMakeLists.txt — target contract
add_library(codec STATIC)
add_library(app::codec ALIAS codec)
target_sources(codec
  PRIVATE src/decode.cpp src/encode.cpp
  PUBLIC FILE_SET HEADERS BASE_DIRS include FILES include/app/codec/codec.hpp)
target_link_libraries(codec
  PUBLIC app::common
  PRIVATE $<BUILD_INTERFACE:app::warnings> $<BUILD_INTERFACE:app::hardening>
          $<BUILD_INTERFACE:app::reproducible>)
set_target_properties(codec PROPERTIES ARCH_LAYER platform)
```

## 3. Presets

`CMakePresets.json` is committed with `version` ≥ 6 (workflow presets, CMake 3.25) and no higher than the
schema the 3.28 floor reads; personal presets live in git-ignored `CMakeUserPresets.json`.

| Preset | Kinds | Contract |
|---|---|---|
| `base` | hidden configure | generator, `binaryDir`, `CMAKE_EXPORT_COMPILE_COMMANDS`, compiler launchers |
| `dev` | configure · build · test · workflow | `Debug`, `CMAKE_COMPILE_WARNING_AS_ERROR=ON` (policy: [build/warnings-and-hardening.md](build/warnings-and-hardening.md)) |
| `ci` | configure · build · test · workflow | `Release` through the hidden `rel` mixin shared with `release` (Release flags + `-g`), warnings fatal, the `ci` switch column of [build/warnings-and-hardening.md](build/warnings-and-hardening.md); `CMAKE_VERIFY_INTERFACE_HEADER_SETS=ON`, its build preset also building `all_verify_interface_header_sets`; test `output.outputJUnitFile` |
| `release` | configure · build · test · package | `Release` (the `rel` mixin), warnings not fatal, cache off (§7), reproducibility knobs of §8 |
| `asan-ubsan`, `tsan`, `msan` | configure · build · test | sanitizer lanes (`msan` nightly) — flags and options: [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) |
| `coverage` | configure · build · test | instrumented build; gates: [quality/testing.md](quality/testing.md) |
| `cross-<target>` | configure · build | `toolchainFile` = `${sourceDir}/cmake/toolchain-<target>.cmake` (§4) |
| `iwyu` | configure · build | weekly include-what-you-use run ([standards/coding-style.md](standards/coding-style.md)) |
<!-- IF:lowlevel.profile=embedded -->
| `trace-<target>` | configure · build | inherits `cross-<target>`: the tracing build of [standards/logging-and-tracing.md](standards/logging-and-tracing.md) |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| `pgo-train` | configure · build | inherits `release`: PGO step 1 of [build/optimization-flags.md](build/optimization-flags.md) |
<!-- /IF -->

- Every configure preset inherits `base`; `cacheVariables` hold every `-D` value a build needs.
- Test presets set `output.outputOnFailure: true` and `execution.noTestsAction: "error"`.
- Local: `cmake --workflow --preset dev`; CI: `cmake --workflow --preset ci` (configure → build → test).

HARD RULE: each build CI or a developer runs is a committed preset — scripts call `cmake --workflow`,
`cmake --build`, `ctest` and `cpack` with `--preset <name>` only, never with `-D` options.

## 4. Toolchain files

| Rule | Contract |
|---|---|
| Location | `cmake/toolchain-<target>.cmake`, referenced only by a preset's `toolchainFile` |
| Sets | `CMAKE_SYSTEM_NAME` (`Generic` for bare metal and RTOS, `Linux` for edge devices), `CMAKE_SYSTEM_PROCESSOR`, `CMAKE_C_COMPILER`, `CMAKE_CXX_COMPILER`, `CMAKE_ASM_COMPILER`, `CMAKE_SYSROOT` (Linux) |
| Target flags | `-mcpu`, `-mthumb`, `-mfpu`, `-mfloat-abi` (or the `-march` tier), plus the C library selection (`--specs=picolibc.specs`), in `CMAKE_<LANG>_FLAGS_INIT` |
| Bare metal | `CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY` — a try-compile cannot link without startup code and a linker script |
| Find scope | `CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER`; `…_LIBRARY`, `…_INCLUDE`, `…_PACKAGE` `ONLY` |
| Paths | relative to `CMAKE_CURRENT_LIST_DIR` — the file is re-read inside try-compile projects |

HARD RULE: a toolchain file sets only the system, compilers, sysroot, find modes, target CPU/ISA/ABI flags and
the C library selection — never warning, hardening or optimisation flags, and never `CMAKE_SOURCE_DIR` or
`CMAKE_BINARY_DIR`.

<!-- IF:lowlevel.profile=embedded -->
- A firmware executable adds its linker script with `target_link_options(<fw> PRIVATE -T<script>.ld)` and
  the `LINK_DEPENDS` property, writes `-Wl,-Map=<fw>.map` and derives `.bin`/`.hex` in
  `add_custom_command(TARGET <fw> POST_BUILD …)`; memory budgets:
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).
- SDK-driven builds (Zephyr `find_package(Zephyr)`, ESP-IDF `idf.py`) keep the SDK's toolchain and board
  selection; §2–§3 apply to application targets ([standards/platform-sdks.md](standards/platform-sdks.md)).
- The `--specs=` C library is the one the memory record of
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) names (picolibc by default).
<!-- /IF -->

## 5. Dependencies inside CMake

- Consumption is `find_package(<Pkg> <version> REQUIRED)` (config mode wherever the package ships a config
  file) and imported targets `<Pkg>::<target>`; no hard-coded include or library paths.
- A package manager enters only via the preset: its toolchain file or a `CMAKE_PROJECT_TOP_LEVEL_INCLUDES`
  dependency provider (CMake ≥ 3.24); `CMakeLists.txt` never calls `conan` or `vcpkg`.
- `FetchContent_Declare` calls live in one file, `cmake/deps.cmake`, each with `FIND_PACKAGE_ARGS` (an
  installed package wins), `SYSTEM` and `EXCLUDE_FROM_ALL`; unpatched vendored code enters through
  `add_subdirectory(external/<lib> EXCLUDE_FROM_ALL SYSTEM)`, patched code through the build-tree copy of
  [build/dependencies.md](build/dependencies.md) §3.
- Channel choice, pin forms and lockfiles: [build/dependencies.md](build/dependencies.md).

## 6. Install, export, tests, packaging

| Area | Contract |
|---|---|
| Install | `install(TARGETS … EXPORT <pkg>Targets FILE_SET HEADERS)`; destinations from `GNUInstallDirs`, never absolute |
| Export | `install(EXPORT <pkg>Targets NAMESPACE app:: DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/<pkg>)`, `configure_package_config_file()`, `write_basic_package_version_file(COMPATIBILITY SameMajorVersion)` |
| Version | `project(<pkg> VERSION x.y.z)` is the single version source; `VERSION`/`SOVERSION` rules: [standards/api-and-abi.md](standards/api-and-abi.md) |
| Tests | built only when `PROJECT_IS_TOP_LEVEL` and `BUILD_TESTING`; registered with `gtest_discover_tests()`, `catch_discover_tests()` or `add_test()` |
| Test metadata | every test has `LABELS` of the kinds in [quality/testing.md](quality/testing.md) §2 (`unit`, `property`, `integration`, `stress`; `flaky` leaves the required set) and `TIMEOUT` — 60 s `unit`/`property`, 600 s `integration`/`stress` |
| Packages | hosted deliverables: `cpack --preset release` → `TGZ` (+ `DEB`/`RPM` where a Linux package feed consumes them, `ZIP` for Windows), file name `<pkg>-<version>-<target triple>`, `CPACK_PACKAGE_CHECKSUM SHA256`; MCU deliverables are the §4 images |

Test frameworks, layout and coverage gates: [quality/testing.md](quality/testing.md).

## 7. Compiler cache

- The `base` preset sets `CMAKE_C_COMPILER_LAUNCHER` and `CMAKE_CXX_COMPILER_LAUNCHER`: ccache 4.14.1 on
  Linux and macOS; sccache 0.18.0 for MSVC or shared remote storage (S3, GCS, Redis, GitHub Actions cache).
- ccache settings: `base_dir` = repo root, `hash_dir = false`, `compiler_check = content`,
  `sloppiness = pch_defines,time_macros`; with `-ffile-prefix-map` (§8) hits survive other checkout paths.
- A launcher is never set in `CMakeLists.txt`: a consumer's build must not require the cache.
- `release` exports `CCACHE_DISABLE=1`: release jobs build with the cache off
  ([quality/ci-pipeline.md](quality/ci-pipeline.md)).

## 8. Reproducible builds

| Source of difference | Fix |
|---|---|
| `__DATE__`, `__TIME__`, `__TIMESTAMP__`; timestamps in docs and archives | the macros are forbidden; release builds export `SOURCE_DATE_EPOCH=$(git log -1 --pretty=%ct)` (honoured by GCC ≥ 7, Clang ≥ 16, CMake, Doxygen) |
| absolute paths in debug info, `__FILE__`, assertion text | `app::reproducible`: `-ffile-prefix-map=${CMAKE_SOURCE_DIR}=.` and `-ffile-prefix-map=${CMAKE_BINARY_DIR}=build` |
| RPATH naming the build directory | `CMAKE_BUILD_RPATH_USE_ORIGIN ON` |
| source order, locale | explicit source lists (§2); `LC_ALL=C` in CI |
| LTO symbol names still differing | `-frandom-seed=<object path>` (recommendation — add when the double build differs) |

HARD RULE: two `release` builds of one commit in different directories produce byte-identical artifacts
(`sha256sum` or `diffoscope`); the reproducibility lane of [quality/ci-pipeline.md](quality/ci-pipeline.md)
fails on any difference.

## Anti-patterns

- `cmake_minimum_required(VERSION` below 3.28 (`3.5`, `3.20`, `2.8.12`) — `3.28...4.4`.
- `include_directories(`, `link_libraries(`, `link_directories(`, `add_definitions(`, `add_compile_options(`,
  `set(CMAKE_CXX_FLAGS`, `set(CMAKE_BUILD_TYPE` in a `CMakeLists.txt` — target properties with scope keywords.
- `target_link_libraries(app foo)` without `PUBLIC|PRIVATE|INTERFACE` — the keyword signature.
- `file(GLOB` / `file(GLOB_RECURSE` for sources — list them.
- `if(CMAKE_BUILD_TYPE STREQUAL` — `$<CONFIG:…>`.
- `CMAKE_SOURCE_DIR` or `-O2`/`-Wall` inside `toolchain-*.cmake` — `CMAKE_CURRENT_LIST_DIR`; flag targets.
- `cmake -DCMAKE_TOOLCHAIN_FILE=` or any `-D` in a CI script — a committed preset.
- `CMAKE_CXX_COMPILER_LAUNCHER` in `CMakeLists.txt`; a committed `CMakeUserPresets.json`.
- `execute_process(COMMAND conan`, `vcpkg install` in CMake code — the preset hook (§5).
- `/usr/local/include`, `C:/libs/` or other absolute paths in `target_include_directories` — `find_package`.
- `install(… DESTINATION /opt/…)` — a `GNUInstallDirs` relative destination.
- `__DATE__`, `__TIME__`, `__TIMESTAMP__` in sources — `SOURCE_DATE_EPOCH`-stamped version data.

## Sources

- cmake-presets(7) — https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html
- cmake-toolchains(7) — https://cmake.org/cmake/help/latest/manual/cmake-toolchains.7.html
- CMake Using Dependencies Guide — https://cmake.org/cmake/help/latest/guide/using-dependencies/index.html
- CMake Importing and Exporting Guide — https://cmake.org/cmake/help/latest/guide/importing-exporting/index.html
- CMake FetchContent — https://cmake.org/cmake/help/latest/module/FetchContent.html · ctest(1) —
  https://cmake.org/cmake/help/latest/manual/ctest.1.html
- CMake 4.0 release notes — https://cmake.org/cmake/help/latest/release/4.0.html · release index —
  https://cmake.org/cmake/help/latest/release/index.html
- reproducible-builds.org, SOURCE_DATE_EPOCH — https://reproducible-builds.org/docs/source-date-epoch/ ·
  deterministic build systems — https://reproducible-builds.org/docs/deterministic-build-systems/
- GCC Overall Options (`-ffile-prefix-map`) — https://gcc.gnu.org/onlinedocs/gcc/Overall-Options.html
- ccache manual — https://ccache.dev/manual/latest.html · sccache — https://github.com/mozilla/sccache
- Ninja releases — https://github.com/ninja-build/ninja/releases

See also: [build/dependencies.md](build/dependencies.md) ·
[examples/cmake-presets-and-toolchain.md](examples/cmake-presets-and-toolchain.md) ·
[build/warnings-and-hardening.md](build/warnings-and-hardening.md) ·
[build/optimization-flags.md](build/optimization-flags.md) ·
[quality/ci-pipeline.md](quality/ci-pipeline.md) ·
[architecture/architecture.md](architecture/architecture.md)

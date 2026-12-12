# Example: CMake presets, toolchain file and top-level CMakeLists

Reference build entry files of {{PROJECT_NAME}}, each block copied to the path in its heading; `app` stands
for the package name in [PROJECT_MAP.md](PROJECT_MAP.md). Values belong to the docs named in §1 (contract:
[build/cmake.md](build/cmake.md)); the rules here only fix how these files fit together.

## 1. File map

| Path (from `{{REPO_ROOT}}`) | § | Values owned by |
|---|---|---|
| `CMakePresets.json` | 2 | preset set, cache, reproducibility: [build/cmake.md](build/cmake.md) · `APP_*` switches, `-Werror`: [build/warnings-and-hardening.md](build/warnings-and-hardening.md) · levels, LTO: [build/optimization-flags.md](build/optimization-flags.md) · lanes, runtime options: [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) · labels, coverage: [quality/testing.md](quality/testing.md) · stdlib rows: [standards/buffers-and-strings.md](standards/buffers-and-strings.md) · `report.xml`, cache per job: [quality/ci-pipeline.md](quality/ci-pipeline.md) |
| `cmake/toolchain-<target>.cmake` | 3 | [build/cmake.md](build/cmake.md) §4 · ISA tier: [build/optimization-flags.md](build/optimization-flags.md) |
| `CMakeLists.txt` (top level) | 4 | [build/cmake.md](build/cmake.md) · pins: [standards/language-editions.md](standards/language-editions.md) §3 · `check_layers()`: [architecture/architecture.md](architecture/architecture.md) §2 · tree: [architecture/project-structure.md](architecture/project-structure.md) |
<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
| `libs/app/CMakeLists.txt` (image target) | 5 | [build/cmake.md](build/cmake.md) §4 · budgets: [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) |
<!-- /IF -->
| `CMakeUserPresets.json`, `build/` | — | git-ignored ([architecture/project-structure.md](architecture/project-structure.md)); a personal preset `inherits` one of §2 |

Preset names are those of [build/cmake.md](build/cmake.md) §3; CI jobs, README commands and
[examples/ci-github-actions-matrix.md](examples/ci-github-actions-matrix.md) call them by name.
A preset with a `toolchainFile` leaves `CMAKE_C_FLAGS`/`CMAKE_CXX_FLAGS` unset — a cache value would replace
the toolchain's `CMAKE_<LANG>_FLAGS_INIT` and drop its CPU and ABI flags — so its extra flags go to
`CMAKE_<LANG>_FLAGS_<CONFIG>`.

## 2. `CMakePresets.json`

```json
{
  "version": 6,
  "configurePresets": [
    { "name": "base", "hidden": true, "generator": "Ninja", "binaryDir": "${sourceDir}/build/${presetName}",
<!-- IF:lowlevel.package_manager=vcpkg -->
      "toolchainFile": "$env{VCPKG_ROOT}/scripts/buildsystems/vcpkg.cmake",
<!-- /IF -->
      "cacheVariables": {
<!-- IF:lowlevel.package_manager=conan -->
        "CMAKE_PROJECT_TOP_LEVEL_INCLUDES": "${sourceDir}/cmake/conan_provider.cmake",
<!-- /IF -->
        "CMAKE_EXPORT_COMPILE_COMMANDS": "ON", "CMAKE_COMPILE_WARNING_AS_ERROR": "ON",
        "CMAKE_C_COMPILER_LAUNCHER": "ccache", "CMAKE_CXX_COMPILER_LAUNCHER": "ccache",
        "APP_HARDENING": "ON", "APP_AUTO_VAR_INIT": "pattern", "APP_UB_TRAP": "OFF", "APP_CFI": "OFF",
        "APP_STDLIB_HARDENING": "_GLIBCXX_ASSERTIONS" },
      "environment": { "CCACHE_BASEDIR": "${sourceDir}", "CCACHE_NOHASHDIR": "true",
        "CCACHE_SLOPPINESS": "pch_defines,time_macros", "CCACHE_COMPILERCHECK": "content" } },
    { "name": "rel", "hidden": true,
<!-- IF:lowlevel.profile=trading -->
      "toolchainFile": "${sourceDir}/cmake/toolchain-x86-64-v3.cmake",
      "cacheVariables": { "CMAKE_BUILD_TYPE": "Release", "CMAKE_INTERPROCEDURAL_OPTIMIZATION": "ON",
        "CMAKE_C_FLAGS_RELEASE":
          "-O2 -g -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer -DNDEBUG -fno-plt -fno-semantic-interposition",
        "CMAKE_CXX_FLAGS_RELEASE":
          "-O2 -g -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer -DNDEBUG -fno-plt -fno-semantic-interposition" } },
<!-- /IF -->
<!-- IF:lowlevel.profile=embedded -->
      "cacheVariables": { "CMAKE_BUILD_TYPE": "Release", "CMAKE_INTERPROCEDURAL_OPTIMIZATION": "ON",
        "CMAKE_C_FLAGS_RELEASE": "-O2 -g -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer",
        "CMAKE_CXX_FLAGS_RELEASE": "-O2 -g -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer" } },
<!-- /IF -->
    { "name": "dev", "inherits": "base", "cacheVariables": { "CMAKE_BUILD_TYPE": "Debug" } },
    { "name": "ci", "inherits": ["base", "rel"],
      "cacheVariables": { "CMAKE_VERIFY_INTERFACE_HEADER_SETS": "ON" } },
    { "name": "release", "inherits": ["base", "rel"],
      "cacheVariables": { "CMAKE_COMPILE_WARNING_AS_ERROR": "OFF", "APP_AUTO_VAR_INIT": "zero" },
      "environment": { "CCACHE_DISABLE": "1" } },
<!-- IF:lowlevel.profile=trading -->
    { "name": "pgo-train", "inherits": "release", "cacheVariables": { "CMAKE_CXX_FLAGS_RELEASE":
        "-O2 -g -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer -DNDEBUG -fno-plt -fno-semantic-interposition -fprofile-generate=${sourceDir}/build/pgo-train/profile" } },
<!-- /IF -->
<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
    { "name": "cross-cortex-m7", "inherits": "base",
      "toolchainFile": "${sourceDir}/cmake/toolchain-cortex-m7.cmake",
      "cacheVariables": { "CMAKE_BUILD_TYPE": "Release", "BUILD_TESTING": "OFF",
        "APP_AUTO_VAR_INIT": "zero", "APP_STDLIB_HARDENING": "",
        "CMAKE_CXX_FLAGS_RELEASE":
          "-Os -g -fno-threadsafe-statics -fno-use-cxa-atexit -fno-unwind-tables -fno-asynchronous-unwind-tables",
        "CMAKE_C_FLAGS_RELEASE": "-Os -g" } },
<!-- /IF -->
    { "name": "sanitize", "hidden": true, "inherits": "base",
      "cacheVariables": { "CMAKE_BUILD_TYPE": "Debug", "APP_HARDENING": "OFF", "CMAKE_C_COMPILER": "clang",
        "CMAKE_CXX_COMPILER": "clang++", "CMAKE_C_FLAGS_DEBUG": "-O1 -g -fno-omit-frame-pointer",
        "CMAKE_CXX_FLAGS_DEBUG": "-O1 -g -fno-omit-frame-pointer" } },
    { "name": "asan-ubsan", "inherits": "sanitize", "cacheVariables": {
        "CMAKE_C_FLAGS": "-fsanitize=address,undefined,integer,nullability -fno-sanitize-recover=all",
        "CMAKE_CXX_FLAGS": "-fsanitize=address,undefined,integer,nullability -fno-sanitize-recover=all" } },
    { "name": "tsan", "inherits": "sanitize",
      "cacheVariables": { "CMAKE_C_FLAGS": "-fsanitize=thread", "CMAKE_CXX_FLAGS": "-fsanitize=thread" } },
    { "name": "msan", "inherits": "sanitize", "cacheVariables": { "APP_AUTO_VAR_INIT": "",
        "CMAKE_C_FLAGS": "-fsanitize=memory", "CMAKE_CXX_FLAGS": "-fsanitize=memory -stdlib=libc++" } },
    { "name": "coverage", "inherits": "base", "cacheVariables": {
        "CMAKE_BUILD_TYPE": "Debug", "CMAKE_C_FLAGS": "--coverage", "CMAKE_CXX_FLAGS": "--coverage" } },
    { "name": "iwyu", "inherits": "base", "cacheVariables": { "CMAKE_BUILD_TYPE": "Debug",
        "CMAKE_C_INCLUDE_WHAT_YOU_USE":
          "include-what-you-use;-Xiwyu;--mapping_file=${sourceDir}/tools/iwyu.imp",
        "CMAKE_CXX_INCLUDE_WHAT_YOU_USE":
          "include-what-you-use;-Xiwyu;--mapping_file=${sourceDir}/tools/iwyu.imp" } }
  ],
  "buildPresets": [
    { "name": "dev", "configurePreset": "dev" }, { "name": "release", "configurePreset": "release" },
<!-- IF:lowlevel.profile=trading -->
    { "name": "pgo-train", "configurePreset": "pgo-train" },
<!-- /IF -->
    { "name": "ci", "configurePreset": "ci", "targets": ["all", "all_verify_interface_header_sets"] },
<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
    { "name": "cross-cortex-m7", "configurePreset": "cross-cortex-m7" },
<!-- /IF -->
    { "name": "asan-ubsan", "configurePreset": "asan-ubsan" }, { "name": "tsan", "configurePreset": "tsan" },
    { "name": "msan", "configurePreset": "msan" }, { "name": "coverage", "configurePreset": "coverage" }, { "name": "iwyu", "configurePreset": "iwyu" }
  ],
  "testPresets": [
    { "name": "base", "hidden": true, "output": { "outputOnFailure": true },
      "execution": { "noTestsAction": "error", "timeout": 600 },
      "filter": { "include": { "label": "^(unit|property|integration)$" },
                  "exclude": { "label": "^flaky$" } } },
    { "name": "dev", "inherits": "base", "configurePreset": "dev" },
    { "name": "release", "inherits": "base", "configurePreset": "release" },
    { "name": "coverage", "inherits": "base", "configurePreset": "coverage" },
    { "name": "ci", "inherits": "base", "configurePreset": "ci",
      "output": { "outputOnFailure": true, "outputJUnitFile": "report.xml" } },
    { "name": "asan-ubsan", "inherits": "base", "configurePreset": "asan-ubsan", "environment": {
        "ASAN_OPTIONS": "detect_leaks=1:detect_stack_use_after_return=1:check_initialization_order=1:strict_string_checks=1:halt_on_error=1",
        "UBSAN_OPTIONS": "print_stacktrace=1:halt_on_error=1",
        "LSAN_OPTIONS": "suppressions=${sourceDir}/tools/sanitizers/lsan.supp" } },
    { "name": "msan", "inherits": "base", "configurePreset": "msan" },
    { "name": "tsan", "inherits": "base", "configurePreset": "tsan",
      "filter": { "include": { "label": "^(unit|property|integration|stress)$" },
                  "exclude": { "label": "^flaky$" } },
      "environment": { "TSAN_OPTIONS":
        "halt_on_error=1:second_deadlock_stack=1:suppressions=${sourceDir}/tools/sanitizers/tsan.supp" } }
  ],
  "packagePresets": [
    { "name": "release", "configurePreset": "release", "generators": ["TGZ"] }
  ],
  "workflowPresets": [
    { "name": "dev", "steps": [ { "type": "configure", "name": "dev" },
        { "type": "build", "name": "dev" }, { "type": "test", "name": "dev" } ] },
    { "name": "ci", "steps": [ { "type": "configure", "name": "ci" },
        { "type": "build", "name": "ci" }, { "type": "test", "name": "ci" } ] }
  ]
}
```

- `base` holds every `APP_*` switch at its `dev`/`ci` value; other presets override only their own column.
  `ci` and `release` share the hidden `rel` mixin; `release` builds without the cache (`CCACHE_DISABLE`).
  `APP_STDLIB_HARDENING` shows libstdc++ values; libc++ takes the `_LIBCPP_HARDENING_MODE` of the same row.
- Lanes set `APP_HARDENING=OFF` (no `_FORTIFY_SOURCE` beside `-fsanitize=`, which `CMAKE_<LANG>_FLAGS`
  carry to the link step and `FetchContent` dependencies); `msan` empties `APP_AUTO_VAR_INIT` and needs the
  image's MSan-built libc++. Suppression paths are absolute: CTest runs tests inside the build tree.
<!-- IF:lowlevel.package_manager=vcpkg -->
- vcpkg: a preset with its own toolchain file passes that file as `VCPKG_CHAINLOAD_TOOLCHAIN_FILE`.
<!-- /IF -->
- `cmake --workflow --preset dev` locally, `--preset ci` in CI; lanes and the release job run the configure,
  build and test presets, then `cpack --preset release`, with `SOURCE_DATE_EPOCH` exported.
<!-- IF:lowlevel.profile=trading -->
- `pgo-train` is step 1 of the PGO table of [build/optimization-flags.md](build/optimization-flags.md); the
  engine's `release` flags gain that table's `-fprofile-use` once `pgo/` holds a trained profile.
<!-- /IF -->

## 3. Toolchain file

<!-- IF:lowlevel.profile=embedded -->
<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
```cmake
# cmake/toolchain-cortex-m7.cmake — {{TOOLCHAIN}} for {{TARGET_MCU}}; shown: Arm GNU Toolchain 15.2.rel1
# (xPack 15.2.1-1.1, 2026-03-03) on a Cortex-M7 with double-precision FPv5
set(CMAKE_SYSTEM_NAME Generic)                    # bare metal: no OS, no shared libraries
set(CMAKE_SYSTEM_PROCESSOR arm)
set(CMAKE_C_COMPILER arm-none-eabi-gcc)           # from the PATH of the digest-pinned toolchain image
set(CMAKE_CXX_COMPILER arm-none-eabi-g++)
set(CMAKE_ASM_COMPILER arm-none-eabi-gcc)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY) # probes cannot link without startup code
set(cpu_flags "-mcpu=cortex-m7 -mthumb -mfpu=fpv5-d16 -mfloat-abi=hard")
set(CMAKE_C_FLAGS_INIT "${cpu_flags} --specs=picolibc.specs")   # picolibc 1.8.12 built for this compiler
set(CMAKE_CXX_FLAGS_INIT "${cpu_flags} --specs=picolibc.specs")
set(CMAKE_ASM_FLAGS_INIT "${cpu_flags} -x assembler-with-cpp")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)      # build tools come from the host
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)       # libraries, headers, packages from the target root only
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
```

- CPU flags and `--specs=` (the target C library) reach compile and link alike; an SDK that mandates
  newlib-nano swaps in `--specs=nano.specs` ([standards/platform-sdks.md](standards/platform-sdks.md)); Arm
  Toolchain for Embedded 23.1.0 (LLVM, picolibc default) sets `clang` + `CMAKE_<LANG>_COMPILER_TARGET`.
<!-- IF:lowlevel.rtos=zephyr -->
- Zephyr replaces this file: the `cross-*` preset sets `BOARD` and `ZEPHYR_TOOLCHAIN_VARIANT=zephyr`
  (Zephyr SDK 1.0.1), and `find_package(Zephyr)` precedes `project()`
  ([standards/platform-sdks.md](standards/platform-sdks.md)).
<!-- /IF -->
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
- `embedded-linux` has no hand-written file: its `cross-<target>` preset takes the `release` switch column,
  `-O2 -g -fno-omit-frame-pointer` with LTO, and the SDK's toolchain file — Yocto
  `$env{OE_CMAKE_TOOLCHAIN_FILE}` after the SDK environment script, or Buildroot
  `host/share/buildroot/toolchainfile.cmake` ([architecture/edge-linux.md](architecture/edge-linux.md)).
<!-- /IF -->
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
```cmake
# cmake/toolchain-x86-64-v3.cmake — the production fleet's ISA tier; {{TOOLCHAIN}} comes from the image
set(CMAKE_C_FLAGS_INIT "-march=x86-64-v3")        # AVX2, BMI2, FMA
set(CMAKE_CXX_FLAGS_INIT "-march=x86-64-v3")
```

- Not a cross file (`CMAKE_SYSTEM_NAME` unset) and no compiler pin: `CC`/`CXX` of the digest-pinned image
  pick the matrix compiler; `release` and `ci` tests run on runners whose CPU implements the tier
  ([quality/ci-pipeline.md](quality/ci-pipeline.md) §4).
<!-- /IF -->

## 4. `CMakeLists.txt` (top level)

```cmake
# CMakeLists.txt — pins → modules → components → tests → packaging → layer check
cmake_minimum_required(VERSION 3.28...4.4)
project(app VERSION 1.0.0 LANGUAGES C CXX)        # C-only repository: LANGUAGES C
set(CMAKE_C_STANDARD {{C_STD}})                   # pins: standards/language-editions.md §3
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)
<!-- IF:lowlevel.language=cpp -->
set(CMAKE_CXX_STANDARD {{CPP_STD}})
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
<!-- /IF -->
include(cmake/compiler_floor.cmake)
if(CMAKE_INTERPROCEDURAL_OPTIMIZATION)            # set by Release presets
  include(CheckIPOSupported)
  check_ipo_supported()                           # FATAL_ERROR when the toolchain cannot do LTO
endif()
set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)              # build-tree RPATHs independent of the build path
if(PROJECT_IS_TOP_LEVEL)
  include(CTest)                                  # BUILD_TESTING; OFF only in firmware image presets
endif()
include(cmake/flags.cmake)    # app::warnings, app::hardening (APP_* switches), app::reproducible
include(cmake/deps.cmake)     # find_package() and pinned FetchContent (build/dependencies.md)
include(cmake/layers.cmake)   # defines check_layers()

add_subdirectory(libs/common)                     # one line per component, in layer order
add_subdirectory(libs/ports)
add_subdirectory(libs/<service>)
add_subdirectory(libs/<platform>)
add_subdirectory(libs/<adapter>)
<!-- IF:lowlevel.profile=embedded -->
if(CMAKE_CROSSCOMPILING)                          # board support and the image exist for the target only
  enable_language(ASM)                            # startup code
  add_subdirectory(libs/board)
  add_subdirectory(libs/app)
endif()
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
add_subdirectory(libs/app)                        # engine main: the composition root
<!-- /IF -->
if(BUILD_TESTING)
  add_subdirectory(tests)                         # integration/, bench/; unit tests: libs/<component>/tests/
  if(CMAKE_C_COMPILER_ID MATCHES "Clang")
    add_subdirectory(tests/fuzz)                  # libFuzzer and FuzzTest targets build with Clang only
  endif()
endif()

set(CPACK_PACKAGE_FILE_NAME
    "${PROJECT_NAME}-${PROJECT_VERSION}-${CMAKE_SYSTEM_PROCESSOR}-${CMAKE_SYSTEM_NAME}")
set(CPACK_PACKAGE_CHECKSUM SHA256)
include(CPack)
check_layers()                                    # last: every link edge of the tree exists now
```

- `cmake/flags.cmake` turns the `APP_*` switches into the INTERFACE targets `app::warnings`,
  `app::hardening` and `app::reproducible`; every project target links them `PRIVATE $<BUILD_INTERFACE:…>`
  ([build/cmake.md](build/cmake.md) §2). The Clang `asan-ubsan` lane builds the fuzz targets.
<!-- IF:lowlevel.profile=embedded -->
- Host presets build every component outside `libs/board` and `libs/app`, with its tests and port fakes.
<!-- /IF -->

<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
## 5. `libs/app/CMakeLists.txt` — the image target

```cmake
# libs/app/CMakeLists.txt — the firmware image; linker script and startup code come from libs/board
add_executable(firmware src/main.c)
set_target_properties(firmware PROPERTIES ARCH_LAYER app SUFFIX .elf)
target_link_libraries(firmware PRIVATE app::board app::<service> app::<adapter>
  $<BUILD_INTERFACE:app::warnings> $<BUILD_INTERFACE:app::hardening> $<BUILD_INTERFACE:app::reproducible>)
set(ld_script ${PROJECT_SOURCE_DIR}/libs/board/src/{{TARGET_MCU}}.ld)
target_link_options(firmware PRIVATE -T${ld_script}
  -Wl,-Map=$<TARGET_FILE_DIR:firmware>/firmware.map -Wl,--cref -Wl,--print-memory-usage)
set_property(TARGET firmware APPEND PROPERTY LINK_DEPENDS ${ld_script})
add_custom_command(TARGET firmware POST_BUILD
  COMMAND ${CMAKE_OBJCOPY} -O binary $<TARGET_FILE:firmware> $<TARGET_FILE_DIR:firmware>/firmware.bin
  VERBATIM)
```

- The `.elf`, `.bin` and `.map` are the image deliverables and CI artifacts; `--print-memory-usage` feeds
  the budget check of [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).
<!-- /IF -->

## Anti-patterns

- `CMAKE_CXX_FLAGS` in `cross-*` or any preset with a `toolchainFile` — the CPU and ABI flags vanish (§1).
- `"inherits": "release"` in `ci` — their switch columns differ; both inherit the hidden `rel` mixin.
- A configure preset that does not resolve every `APP_*` switch
  ([build/warnings-and-hardening.md](build/warnings-and-hardening.md)).
- `suppressions=tools/…` (relative) in a test preset — CTest runs tests in the build tree; `${sourceDir}/…`.
- `-march=native` or `-O3` in a preset, `-Werror` in a flag list —
  [build/optimization-flags.md](build/optimization-flags.md).
- `add_compile_options(`, `set(CMAKE_CXX_FLAGS`, a `foreach` over `file(GLOB … libs/*)` in `CMakeLists.txt` —
  the flag targets and one `add_subdirectory` line per component.
<!-- IF:lowlevel.profile=embedded -->
- `add_subdirectory(libs/app)` outside `if(CMAKE_CROSSCOMPILING)`; `-T` in a toolchain file.
<!-- /IF -->

## Sources

- cmake-presets(7) — https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html · cmake-toolchains(7) — https://cmake.org/cmake/help/latest/manual/cmake-toolchains.7.html · ctest(1) — https://cmake.org/cmake/help/latest/manual/ctest.1.html
- cmake-conan dependency provider — https://github.com/conan-io/cmake-conan · ccache manual 4.14.1 — https://ccache.dev/manual/latest.html
- picolibc README — https://github.com/picolibc/picolibc/blob/main/README.md · Arm GNU Toolchain releases — https://gitlab.arm.com/tooling/gnu-toolchains-for-arm

See also: [build/cmake.md](build/cmake.md) · [build/warnings-and-hardening.md](build/warnings-and-hardening.md) ·
[build/optimization-flags.md](build/optimization-flags.md) · [quality/ci-pipeline.md](quality/ci-pipeline.md) ·
[examples/ci-github-actions-matrix.md](examples/ci-github-actions-matrix.md) ·
[examples/tooling-configs.md](examples/tooling-configs.md)

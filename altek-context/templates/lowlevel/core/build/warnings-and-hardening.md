# Warnings and Hardening Flags

The one flag catalog of {{PROJECT_NAME}}: warning set, `-Werror` policy, hardening tiers per target and the
preset switches that select them. NOT here: `-O`, `-march`, LTO and PGO
([build/optimization-flags.md](build/optimization-flags.md)), sanitizer lanes
([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)), the standard-library hardening
mode per build ([standards/buffers-and-strings.md](standards/buffers-and-strings.md)), target wiring
([build/cmake.md](build/cmake.md)).

## Tier catalog

| Tier | Applies to | Contents | Measured cost |
|---|---|---|---|
| T0 warnings | every project target in every preset; never third-party or vendor sources | warning set below; fatal where the preset switch says so | 0 |
| T1 hosted | every GNU/Linux build except sanitizer lanes: edge Linux, trading, host tools and tests | OpenSSF set + standard-library hardening macro | `_FORTIFY_SOURCE=3` ≈ 0.1 %; `-fstack-protector-strong` 0.09 % / 0.42 % and shadow stack 0.99 % / 0.40 % (SPEC CPU2017 rate / speed); `_GLIBCXX_ASSERTIONS` ≤ 6 %; libc++ `FAST` 0.30 % fleet average; PIE ≈ 0 on 64-bit; RELRO/now at start-up only |
<!-- IF:lowlevel.profile=trading -->
| T1-hot | trading engine executables in `cmake/hotpath.txt` | T1 without the stdlib macro; any other drop needs a measured record | measured per executable |
<!-- /IF -->
<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
| T1-MCU | every `mcu-*` image preset, release included | stack protector, stack budgets, section GC; no FORTIFY, PIE or RELRO | flash and stack delta in the map budget |
<!-- /IF -->
| T2 test | `asan-ubsan`, `tsan`, `msan` presets | T0 + the lane's sanitizer flags; `_FORTIFY_SOURCE` undefined | tests only |
| T3 UB trap | shipped binaries that opt in | `-fsanitize=undefined` in trap or minimal-runtime mode | measured per binary |

HARD RULE: warning and hardening flags come only from the INTERFACE targets `app::warnings` (T0) and
`app::hardening` (T1, T1-MCU, T3) in `cmake/flags.cmake`, which every project target links
([build/cmake.md](build/cmake.md)); a target's own options may only subtract a flag, through a recorded
exception.

## Preset switches

| Switch | `release` | `cross-<target>` | `dev`, `ci`, `coverage` | `asan-ubsan`, `tsan` | `msan` |
|---|---|---|---|---|---|
| `CMAKE_COMPILE_WARNING_AS_ERROR` | `OFF` | `ON` | `ON` | `ON` | `ON` |
| `APP_HARDENING` | `ON` | `ON` | `ON` | `OFF` | `OFF` |
| `APP_AUTO_VAR_INIT` | `zero` | `zero` | `pattern` | `pattern` | empty — MSan must see uninitialized reads |
| `APP_STDLIB_HARDENING` (C++) | Release row of the buffers doc | Linux: Release row; MCU: empty, ETL checks stay on | `dev`: local-debug row; `ci`, `coverage`: test row | test row | test row |
| `APP_UB_TRAP`, `APP_CFI` | opt-in per binary | `APP_UB_TRAP` opt-in | `OFF` | `OFF` | `OFF` |

- A preset that inherits another (`pgo-train` from `release`, `trace-<target>` from `cross-<target>`) takes its
  parent's column.

HARD RULE: every configure preset sets these cache variables explicitly (`cmake/flags.cmake` turns them
into flags), and `APP_HARDENING=OFF` appears only in sanitizer presets.

## T0 — warnings and `-Werror`

| Scope | Flags |
|---|---|
| C and C++, GCC and Clang | `-Wall -Wextra -Wpedantic -Wshadow -Wconversion -Wsign-conversion -Wformat=2 -Wcast-qual -Wimplicit-fallthrough -Wnull-dereference -Wdouble-promotion -Wundef -Wvla -Werror=format-security` |
| C only | `-Werror=implicit -Werror=incompatible-pointer-types` |
| C++ only | `-Wnon-virtual-dtor -Wold-style-cast -Woverloaded-virtual` |
| GCC only | `-Wduplicated-cond -Wduplicated-branches -Wlogical-op -Wtrampolines -Wbidi-chars=any`; C++ adds `-Wuseless-cast` |
<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
| MCU images | `-Werror=vla -Wstack-usage=2048` (task stack budget); Clang C++ adds `-Werror=global-constructors -Werror=exit-time-destructors` |
<!-- /IF -->

- Fatal warnings come from `CMAKE_COMPILE_WARNING_AS_ERROR`, never from a hand-written `-Werror`; the
  `-Werror=<flag>` entries above are fatal in every build.
- `main` compiles with zero warnings on every compiler of the CI matrix (Power of 10 rule 10).
- Third-party code never sees T0: imported and vendor include directories are `SYSTEM`; vendor sources
  built in-tree (HAL, SDK) form a `platform` target without `app::warnings` — the only T0 exemption.
- A project warning is disabled for one target and one flag only — `-Wno-<name>` with a `# why:` comment
  naming the reason and the issue — or in source by `#pragma GCC diagnostic push`, `ignored`, `pop` around
  one declaration with a `// why:` comment.

HARD RULE: `-w`, `-Wno-error`, `-fpermissive`, `-Wno-all` and `-Wno-extra` never appear in a build file,
preset or toolchain file.

HARD RULE: fatal warnings never reach a build a consumer compiles — the `release` preset, package recipes,
installed CMake packages, source archives: a newer compiler adds warnings and must not break those builds.

## T1 — hosted hardening (GNU/Linux)

```cmake
# cmake/flags.cmake — app::hardening; app::warnings (T0) has the same shape
add_library(app_hardening INTERFACE)
add_library(app::hardening ALIAS app_hardening)
target_compile_options(app_hardening INTERFACE           # switches: preset table above
  "$<$<BOOL:${APP_AUTO_VAR_INIT}>:-ftrivial-auto-var-init=${APP_AUTO_VAR_INIT}>")
target_compile_definitions(app_hardening INTERFACE
  "$<$<COMPILE_LANGUAGE:CXX>:${APP_STDLIB_HARDENING}>")
if(APP_HARDENING AND CMAKE_SYSTEM_NAME STREQUAL "Linux")   # "Generic" gets the T1-MCU list instead
  set_target_properties(app_hardening PROPERTIES INTERFACE_POSITION_INDEPENDENT_CODE ON)
  target_compile_options(app_hardening INTERFACE
    "$<$<NOT:$<CONFIG:Debug>>:-U_FORTIFY_SOURCE;-D_FORTIFY_SOURCE=3>"   # needs -O1 or higher
    -fstack-protector-strong -fstack-clash-protection -fstrict-flex-arrays=3
    -fno-delete-null-pointer-checks -fno-strict-overflow -fno-strict-aliasing
    "$<$<STREQUAL:${CMAKE_SYSTEM_PROCESSOR},x86_64>:-fcf-protection=full>"
    "$<$<STREQUAL:${CMAKE_SYSTEM_PROCESSOR},aarch64>:-mbranch-protection=standard>")
  target_link_options(app_hardening INTERFACE "LINKER:-z,relro,-z,now,-z,noexecstack,--as-needed"
    "$<$<STREQUAL:$<TARGET_PROPERTY:TYPE>,EXECUTABLE>:-pie>")
elseif(NOT APP_HARDENING)                                   # sanitizer presets (T2)
  target_compile_options(app_hardening INTERFACE -U_FORTIFY_SOURCE)
endif()
```

- `_FORTIFY_SOURCE=3` needs `-O1` or higher, glibc and GCC ≥ 12 or Clang ≥ 9; level 3 costs no more than
  level 2 on SPEC, so levels 1 and 2 are never set.
- `-fhardened` (GCC ≥ 14, GNU/Linux only) never replaces the explicit list: it leaves explicit options alone
  and reports what it could not enable only through `-Whardened`.
- Executables that never `dlopen()` a plugin add `LINKER:-z,nodlopen`.
- `APP_CFI=ON` (Clang C++ executables with virtual dispatch) adds `-fsanitize=cfi -fvisibility=hidden` on
  LTO builds: < 1 % CPU, ≤ 15 % size; `-fsanitize=kcfi` needs no LTO and covers indirect calls only.
- Release CI checks every shipped ELF: `readelf -h` type `DYN`, `readelf -lW` lists `GNU_RELRO` and a
  `GNU_STACK` without `E`, `readelf -d` lists `BIND_NOW`.

HARD RULE: every shipped GNU/Linux binary is built with `APP_HARDENING=ON`; `-fno-stack-protector`,
`-fcf-protection=none` and `-no-pie` exist only as recorded hot-path exemptions.

## T2 and T3

- Sanitizer flags, options and lanes: [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md).
  Their presets run with `APP_HARDENING=OFF`, which passes `-U_FORTIFY_SOURCE` because a distribution
  compiler may predefine it.
- T3 is `APP_UB_TRAP=ON`, recorded per binary in [PROJECT_MAP.md](PROJECT_MAP.md). MCU images trap without
  a runtime — Clang `-fsanitize-trap=undefined`, GCC `-fsanitize-undefined-trap-on-error`, both with
  `-fsanitize=undefined` — and the trap enters the fault handler. Hosted Clang binaries use
  `-fsanitize=undefined -fsanitize-minimal-runtime -fno-sanitize-recover=undefined`.

HARD RULE: `_FORTIFY_SOURCE` never shares a build with a runtime sanitizer (`address`, `thread`, `memory`,
`hwaddress`, `leak`); T3's trap or minimal-runtime UBSan is the only `-fsanitize=` allowed beside T1.

<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
## T1-MCU — firmware images (`CMAKE_SYSTEM_NAME` `Generic`)

| Flag | Rule |
|---|---|
| `-fstack-protector-strong` | on when the C library exports `__stack_chk_guard` and `__stack_chk_fail`; the project's `__stack_chk_fail` enters the fault path of [standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) |
| `-ftrivial-auto-var-init=zero`, `-fno-common` | on in every image |
| `-fno-strict-aliasing -fno-delete-null-pointer-checks` | on — address 0 is readable memory on most MCUs, so null checks must survive |
| `-fstack-usage` + the T0 `-Wstack-usage=2048` | every TU; budgets and `.su` review: [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) |
| `-ffunction-sections -fdata-sections -Wl,--gc-sections` | every image; the linker script wraps the vector table in `KEEP(*(.isr_vector))` |
| `-fhardened`, `_FORTIFY_SOURCE`, `-fPIE`/`-pie`, `-z relro`/`-z now` | forbidden: GNU/Linux-only, glibc-only (picolibc support unverified) or dynamic-loader features |

- Enabling T1-MCU and every toolchain bump record the flash and stack delta in the map budget of
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).

HARD RULE: no MCU preset and no `arm-none-eabi` or `riscv-none-elf` toolchain file contains `-fhardened`,
`_FORTIFY_SOURCE`, `-pie` or `-z,relro`, and no MCU image preset sets `APP_HARDENING=OFF`.
<!-- /IF -->

<!-- IF:lowlevel.profile=trading -->
## T1-hot — trading engine executables

`cmake/hotpath.txt` lists the hot executables (`exe <target>` lines only); the hot translation units are the
files under `libs/<component>/src/hot/` ([standards/hot-path-discipline.md](standards/hot-path-discipline.md));
their performance flags live in [build/optimization-flags.md](build/optimization-flags.md).

| T1 element | Default in a hot executable | Dropped only when |
|---|---|---|
| stdlib hardening macro | off for the whole executable (≤ 6 %); never per TU — mixed settings make inline library code ODR-inconsistent | — ; test presets keep it on for the same sources |
| `-fcf-protection=full` | on | a record shows > 1 % p99 tick-to-trade regression; whole executable only |
| `-fno-strict-aliasing -fno-strict-overflow -fno-delete-null-pointer-checks`, `-ftrivial-auto-var-init=zero` | on | per TU under `src/hot/` that stays UBSan- and MSan-clean in CI (nightly `msan`), with a record > 1 % p99 |
| every other T1 flag | on | a record > 1 % p99 |

- A record is one `docs/perf/flag-costs.md` row — flag, scope, p99 before/after, run id, date, reviewer —
  measured per [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md).
- A compiler or glibc upgrade re-measures every row; a row whose regression fell to 1 % or less is deleted
  and its flag returns.

HARD RULE: a hot executable drops a T1 flag only through a committed `docs/perf/flag-costs.md` row showing a
regression above 1 % p99 tick-to-trade caused by that flag; the stdlib macro is the only default exemption.
<!-- /IF -->

## Anti-patterns

- `set(CMAKE_CXX_FLAGS`, `add_compile_options(-W`, `-fstack-protector` in a `CMakeLists.txt` — link
  `app::warnings` / `app::hardening`.
- `-Werror` typed into a preset, `conanfile.py` or `portfile.cmake` — `CMAKE_COMPILE_WARNING_AS_ERROR`.
- `-w`, `-Wno-error`, `-fpermissive`, `-Wno-all`, `-Wno-extra` — fix it, or one `-Wno-<name>` + `# why:`.
- `#pragma GCC diagnostic ignored` without a matching `pop` — push, ignore and pop around one declaration.
- `-D_FORTIFY_SOURCE=2`, or `-D_FORTIFY_SOURCE` without `-U_FORTIFY_SOURCE` before it — level 3 after `-U`.
- `_FORTIFY_SOURCE` in a sanitizer preset; `-fhardened` or `_FORTIFY_SOURCE` in a `toolchain-*.cmake` for
  `arm-none-eabi` or `riscv-none-elf` — `APP_HARDENING=OFF` lanes; the T1-MCU list.
- `-fno-stack-protector`, `-fcf-protection=none`, `-no-pie` without a recorded exemption — restore T1.
- `char data[1];` or `data[0]` as a trailing member — breaks `-fstrict-flex-arrays=3`; use `T data[];`.

## Sources

- OpenSSF, Compiler Options Hardening Guide for C and C++ (2026-08-20) — https://best.openssf.org/Compiler-Hardening-Guides/Compiler-Options-Hardening-Guide-for-C-and-C++.html · Engelhardt, CMake implementation of the OpenSSF options — https://www.stevenengelhardt.com/2024/11/12/cmake-implementation-of-openssf-compiler-hardening-options/
- GCC, Instrumentation Options (`-fhardened`) — https://gcc.gnu.org/onlinedocs/gcc/Instrumentation-Options.html · Warning Options — https://gcc.gnu.org/onlinedocs/gcc/Warning-Options.html · Red Hat, `_FORTIFY_SOURCE=3` — https://developers.redhat.com/articles/2023/02/06/how-improve-application-security-using-fortifysource3
- libc++, Hardening Modes — https://libcxx.llvm.org/Hardening.html · Google Security Blog, Retrofitting spatial safety — https://security.googleblog.com/2024/11/retrofitting-spatial-safety-to-hundreds.html · SPEC CPU2017 overheads (arXiv 2412.16343) — https://arxiv.org/abs/2412.16343
- Clang, UndefinedBehaviorSanitizer — https://clang.llvm.org/docs/UndefinedBehaviorSanitizer.html · Control Flow Integrity — https://clang.llvm.org/docs/ControlFlowIntegrity.html
- cpp-best-practices, Use the Tools Available — https://github.com/cpp-best-practices/cppbestpractices/blob/master/02-Use_the_Tools_Available.md · Holzmann, The Power of Ten — https://spinroot.com/gerard/pdf/P10.pdf

See also: [build/optimization-flags.md](build/optimization-flags.md) ·
[quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) ·
[standards/buffers-and-strings.md](standards/buffers-and-strings.md) · [build/cmake.md](build/cmake.md) ·
[quality/static-analysis.md](quality/static-analysis.md) ·
[security/memory-safety-roadmap.md](security/memory-safety-roadmap.md)

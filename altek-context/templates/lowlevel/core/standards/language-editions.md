# Language editions

Pins the C and C++ dialects of {{PROJECT_NAME}}, the compiler floors behind each pin and the language features
each edition allows. NOT here: flags ([build/warnings-and-hardening.md](build/warnings-and-hardening.md),
[build/optimization-flags.md](build/optimization-flags.md)), the error model and its `expected` alias header
([standards/error-handling.md](standards/error-handling.md)), C++20 modules
([standards/modular-design-cpp.md](standards/modular-design-cpp.md)).

## 1. Project pin

| Item | Value |
|---|---|
| C | C{{C_STD}} — `CMAKE_C_STANDARD {{C_STD}}`, extensions off; binds every `.c` file the build compiles, vendor sources included — an SDK that injects another dialect is a recorded deviation |
| C floor | <!-- IF:lowlevel.c_std=23 -->GCC 14 · Clang 18<!-- /IF --><!-- IF:lowlevel.c_std=17 -->GCC 12 · Clang 16 · MSVC 19.33<!-- /IF --><!-- IF:lowlevel.c_std=11 -->GCC 12 · Clang 16 · MSVC 19.33 (legacy pin, §2)<!-- /IF --> |
<!-- IF:lowlevel.language=cpp -->
| C++ | C++{{CPP_STD}} — `CMAKE_CXX_STANDARD {{CPP_STD}}`, extensions off |
| C++ floor | <!-- IF:lowlevel.cpp_std=23 -->GCC 14 · Clang 18 · MSVC 19.36<!-- /IF --><!-- IF:lowlevel.cpp_std=20 -->GCC 12 · Clang 16 · MSVC 19.33<!-- /IF --><!-- IF:lowlevel.cpp_std=17 -->GCC 12 · Clang 16 · MSVC 19.33<!-- /IF --> |
<!-- /IF -->
| Toolchain | {{TOOLCHAIN}} — configure fails below the floor (§4) |
| Coding standard | <!-- IF:lowlevel.safety_standard=misra-c -->MISRA C:2025 — covers C90 to C18, so the C pin stays C17<!-- /IF --><!-- IF:lowlevel.safety_standard=misra-cpp -->MISRA C++:2023 — targets C++17, so the C++ pin stays C++17<!-- /IF --><!-- IF:lowlevel.safety_standard=cert -->SEI CERT C/C++ — no edition constraint<!-- /IF --><!-- IF:lowlevel.safety_standard=core-guidelines -->C++ Core Guidelines + GSL — no edition constraint<!-- /IF --><!-- IF:lowlevel.safety_standard=none -->none claimed — no edition constraint<!-- /IF --> ([standards/safety-standards-map.md](standards/safety-standards-map.md)) |

## 2. Pin per profile and target

| Profile · target · claim | C | C++ | Opt-in | Why |
|---|---|---|---|---|
| embedded · `mcu-*` · `misra-c` | C17 | — | none | MISRA C:2025 covers C90 to C18, not C23 |
| embedded · `mcu-*` · `misra-cpp` | C17 | C++17 | none | MISRA C++:2023 targets ISO C++17 |
| embedded · `mcu-*` · any other claim | C17 | C++20 | C23, C++23 | Arm GNU 15.2.rel1 and ATfE 23.1.0 exceed both floors |
| embedded · `embedded-linux` | C17 | C++20 | C23, C++23 | Yocto 6.0 wrynose ships GCC 15.x |
| trading · `linux-server` | C17 | C++20 | C++23 — preferred: native `std::expected` | GCC 16.2, LLVM 23.1.2 |
| tests, fuzz targets, benchmarks, tools | repo pin | repo pin | — | they compile product sources unchanged |
| legacy (discovered) · C11 | C11 | — | — | kept only while an SDK in use requires it (Zephyr's coding guidelines use a C11 baseline; Zephyr 4.4 builds C17); dated C17 ADR |
| legacy (discovered) · C++17 without a MISRA claim | — | C++17 | — | known deviation; dated C++20 migration task |

- The default is C17 + C++20. An opt-in raises the pin for the whole repository, by ADR, only when every
  compiler in the CI matrix meets the new floor (§4).
- Editions below C11 or C++17 are outside the kit: record a known deviation and a dated upgrade ADR.

HARD RULE: a MISRA claim fixes the pin — `misra-c` → C17, `misra-cpp` → C++17 — and closes both opt-ins.

## 3. Setting the pin

Top-level `CMakeLists.txt`, after `project()` and before the first target:

<!-- IF:lowlevel.language=cpp -->
```cmake
set(CMAKE_CXX_STANDARD {{CPP_STD}})
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
```
<!-- /IF -->
```cmake
set(CMAKE_C_STANDARD {{C_STD}})          # every repository that compiles a .c file
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)
include(cmake/compiler_floor.cmake)      # FATAL_ERROR below the §4 floor of each pinned edition
```

- The pin is a normal variable in the top-level `CMakeLists.txt`: it shadows a `-DCMAKE_CXX_STANDARD=` cache
  entry, so `CMakePresets.json`, toolchain files and command lines cannot move it.
- `cmake/compiler_floor.cmake` holds one `if(CMAKE_<LANG>_COMPILER_ID STREQUAL … AND
  CMAKE_<LANG>_COMPILER_VERSION VERSION_LESS <§4 floor>)` → `message(FATAL_ERROR …)` per family and language.
- CI gate on GCC/Clang lanes: every entry of every preset's `compile_commands.json` carries a `-std=` flag and
  none carries `-std=gnu`.
- GNU dialect extensions in project code — statement expressions `({ … })`, `?:` without a middle operand,
  zero-length arrays, nested functions, `case` ranges — are forbidden; `-Wpedantic` flags each of them.

HARD RULE: every language enabled in `project()` has exactly one pin, set as above with
`_STANDARD_REQUIRED ON` and `_EXTENSIONS OFF`; a compiler default is never relied on — GCC 15 moved C to
`gnu23`, GCC 16 moved C++ to `gnu++20`.

HARD RULE: `-std=`, `/std:` and `CMAKE_<LANG>_EXTENSIONS ON` appear in no CMake file, preset or toolchain file
of this repository outside `external/`; `target_compile_features(… cxx_std_<N>)` / `c_std_<N>` stays at
N ≤ the pin, so one link never mixes editions.

HARD RULE: configure fails when any compiler in the build is below the §4 floor of its pinned edition.

## 4. Compiler floors

| Compiler (distributions) | C17 · C++17 · C++20 | C23 | C++23 | Reference release, verified 2026-09-28 |
|---|---|---|---|---|
| GCC + libstdc++ (host, Yocto, Arm GNU Toolchain, xPack RISC-V) | 12 | 14 | 14 | GCC 16.2 (2026-08-07) · Arm GNU 15.2.rel1 = xPack 15.2.1-1.1 (2026-03-03); 15.3.rel1 date (unverified) · xPack `riscv-none-elf-gcc` 15.2.0-1 |
| Clang + libc++ (host, Arm Toolchain for Embedded) | 16 | 18 | 18 | LLVM 23.1.2 (2026-09-22) · ATfE 23.1.0 (2026-09-10, picolibc default) |
| MSVC (host tools only) | 19.33 | — | 19.36 | — |

- Default pins share the `<expected>` generation as floor: libstdc++ 12, libc++ 16, MSVC 19.33.
- C23 needs `-std=c23` and `<stdckdint.h>`, both new in GCC 14 and Clang 18 (GCC 13 knows only `-std=c2x`).
- C++23 takes the highest of monadic `std::expected` (libstdc++ 13, libc++ 17, MSVC 19.36), `std::ranges::to`
  (GCC 14, Clang 17, MSVC 19.34) and deducing `this` (GCC 14, Clang 18).
- Clang on libstdc++ (the Linux default) also needs libstdc++ at the GCC floor.
- A pin change or compiler-major bump is its own PR with an ADR: the full CI matrix
  ([quality/ci-pipeline.md](quality/ci-pipeline.md)), a re-baselined analyzer run
  ([quality/static-analysis.md](quality/static-analysis.md)) and the benchmark lane
  ([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)) — codegen changes with it.

<!-- IF:lowlevel.language=c -->
## 5. C features by edition

| Feature | C17 pin | C23 pin |
|---|---|---|
| Null pointer constant | `NULL` | `nullptr`; `NULL` forbidden in new code |
| Named constants | `enum`, `static const` objects | `constexpr` objects; `#define` value constants forbidden (`#if` switches excepted) |
| Attributes | `APP_NODISCARD`, `APP_NORETURN`, … from `<app/common/compiler.h>` | `[[nodiscard]]`, `[[noreturn]]`, `[[fallthrough]]`, `[[maybe_unused]]`, `[[deprecated]]`; headers shared with C17 or C++ keep the macros |
| Checked arithmetic | `__builtin_add_overflow` family | `<stdckdint.h>` `ckd_add`/`ckd_sub`/`ckd_mul` — usage: [standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md) |
| Wiping secrets | `explicit_bzero` or the platform call | `memset_explicit` — usage: [standards/buffers-and-strings.md](standards/buffers-and-strings.md) |
| Zero initialization | `= {0}` | `= {}` |
| `typeof`, `auto` inference | `typeof` forbidden (GNU extension) | `typeof` only in `compiler.h` macros; `auto` type inference forbidden — stored types stay explicit |
| Resource blobs | generated arrays (`xxd -i`) | `#embed` with GCC ≥ 15 / Clang ≥ 19 |
| `_BitInt(N)` | — | forbidden: GCC 14 implements it only on IA-32, x86-64 and AArch64; use `uintN_t` + masks |
| Unreachable code | `__builtin_unreachable()` | `unreachable()`; either one only in the `default:` of a `switch` that lists every enumerator |
| Parameter lists | K&R definitions forbidden; no parameters = `(void)` | K&R definitions removed; `()` now means `(void)` |
<!-- /IF -->

<!-- IF:lowlevel.language=cpp -->
## 6. C++ features by edition

| Need | C++17 (MISRA C++:2023) | C++20 (default) | C++23 (opt-in) |
|---|---|---|---|
| Error values | `tl::expected` 1.3.1 via the alias header | same | `std::expected` via the alias header |
| Sequences | `gsl::span` (GSL 5.0.1) | `std::span` | same |
| Type punning | `std::memcpy` | `std::bit_cast` | same |
| Constraints | `static_assert` + `std::enable_if` | concepts, `requires` | same |
| Static polymorphism | CRTP | CRTP constrained by a concept | deducing `this` |
| Sequence algorithms | `<algorithm>` | `std::ranges` | + `std::ranges::to` |
| Compile-time work | `constexpr` | + `consteval`, `constinit` | + `if consteval` |
| Aggregates | positional initialization | designated initializers in declaration order | same |
| Optional values | `if (opt)` | `if (opt)` | `and_then`, `transform`, `or_else` |
| Branch hints | — | `[[likely]]`/`[[unlikely]]` with a before/after benchmark | same |

- Coroutines: forbidden in firmware images and under `src/hot/` — a frame is allocated through `operator new`
  unless the promise type supplies an allocator; hosted cold paths use them only by ADR.
- `std::format`: hosted cold paths only (returns a heap `std::string`). `[[assume(expr)]]`: forbidden — a
  false assumption is undefined behaviour. `memory_order_consume`: never used (deprecated in C++26).
- Exceptions and RTTI per profile: [standards/error-handling.md](standards/error-handling.md).

## 7. C++26 posture

| Item | State on 2026-09-28 | Rule |
|---|---|---|
| C++26 | technically complete 2026-03-28; DIS ballot; ISO publication expected late 2026 | not a pin |
| Contracts (P2900R14) | experimental in GCC 16 (`-fcontracts`); P4043R0 (2026-03-07) asks whether to ship them | forbidden; the assertion macros of [standards/error-handling.md](standards/error-handling.md) are the migration seam |
| Reflection (P2996) | GCC 16 implements P2996R13 under `-std=c++26` only | forbidden |
| `std::inplace_vector`, `std::function_ref` | `function_ref` in libstdc++ 16 only | only behind `#ifdef __cpp_lib_inplace_vector`-style guards whose fallback (ETL, `tl::`) is what CI builds |
| Hazard pointers, RCU | no shipped standard-library implementation | [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) |
| Hardened library (P3471), erroneous behaviour (P2795) | usable today as build flags | [build/warnings-and-hardening.md](build/warnings-and-hardening.md) |
| Safety profiles (P3081) | deferred to C++29 | never cited as available |

HARD RULE: no build file, preset or toolchain file selects C++26 (`-std=c++26`, `-std=c++2c`,
`CMAKE_CXX_STANDARD 26`) or passes `-fcontracts`; a C++26 row moves to allowed only by ADR once every compiler
in the matrix ships it without an experimental flag.
<!-- /IF -->

## Anti-patterns

- No `CMAKE_C_STANDARD`/`CMAKE_CXX_STANDARD` in the top-level `CMakeLists.txt` — the compiler default decides.
- `-std=gnu17`, `-std=gnu++20`, `CMAKE_CXX_EXTENSIONS ON` — extensions off.
- `"CMAKE_CXX_STANDARD": "23"` in `CMakePresets.json`; `-std=c++23` in `CMAKE_CXX_FLAGS` or
  `target_compile_options` — the pin lives only in the top-level `CMakeLists.txt`.
- `target_compile_features(x PUBLIC cxx_std_23)` under a C++20 pin — raise the pin by ADR or drop the feature.
- `#if __cplusplus >= 202302L` or `__STDC_VERSION__` forks in product code — one pin, one code path.
- `_BitInt(`, `auto` type inference in C, `NULL` under a C23 pin — §5.
- `co_await` in firmware or `src/hot/`; `-std=c++2c`, `-fcontracts`, `contract_assert` — §6, §7.

## Sources

- GCC 14 / 15 / 16 Release Series, Changes — https://gcc.gnu.org/gcc-14/changes.html · https://gcc.gnu.org/gcc-15/changes.html · https://gcc.gnu.org/gcc-16/changes.html
- Clang, C Programming Language Status — https://clang.llvm.org/c_status.html
- cppreference, C++23 and C++26 compiler support — https://en.cppreference.com/w/cpp/compiler_support/23 · https://en.cppreference.com/w/cpp/compiler_support/26
- ISO/IEC 9899:2024 (C23) — https://www.iso.org/standard/82075.html
- Herb Sutter, C++26 is done — https://herbsutter.com/2026/03/29/c26-is-done-trip-report-march-2026-iso-c-standards-meeting-london-croydon-uk/
- P4043R0, Are C++ Contracts Ready to Ship in C++26? — https://www.open-std.org/jtc1/sc22/wg21/docs/papers/2026/p4043r0.html
- LDRA, MISRA C:2025 — what is new — https://ldra.com/ldra-blog/misra-c-2025-the-whys-and-wherefores-of-whats-new/
- MISRA, MISRA C++:2023 released — https://misra.org.uk/misra-cpp2023-released-including-hardcopy/
- Arm Toolchain for Embedded releases — https://github.com/arm/arm-toolchain/releases

See also: [standards/error-handling.md](standards/error-handling.md) ·
[standards/safety-standards-map.md](standards/safety-standards-map.md) ·
[build/warnings-and-hardening.md](build/warnings-and-hardening.md) ·
[quality/ci-pipeline.md](quality/ci-pipeline.md) · [build/cmake.md](build/cmake.md) ·
[standards/modular-design-cpp.md](standards/modular-design-cpp.md)

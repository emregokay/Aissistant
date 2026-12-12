# Optimization Flags

Optimization level, ISA tier, LTO, PGO, frame pointers, compile-time configuration and MCU size flags of
{{PROJECT_NAME}}. NOT here: warning and hardening tiers
([build/warnings-and-hardening.md](build/warnings-and-hardening.md)), the evidence a speed-up needs
([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)), preset mechanics
([build/cmake.md](build/cmake.md)).

## Level per preset

| Preset | `CMAKE_<LANG>_FLAGS_<CONFIG>` | Companions |
|---|---|---|
| `dev` | CMake's Debug default (`-g`, unoptimized) | never shipped |
| `asan-ubsan`, `tsan`, `coverage` | set by [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) and [quality/testing.md](quality/testing.md) | never shipped |
| `release`, `ci` (hosted) | `-O2 -g -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer`; trading adds `-DNDEBUG -fno-plt -fno-semantic-interposition` | LTO when the preset builds shipped binaries; the trading engine adds PGO |
<!-- IF:lowlevel.target=embedded-linux -->
| `cross-<target>` (edge Linux) | `-O2 -g -fno-omit-frame-pointer` | LTO |
<!-- /IF -->
<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
| `cross-<target>` (MCU image) | `-Os -g` | size rules below |
<!-- /IF -->

- `-O2` is the shipped level. `-O3` adds loop interchange, unroll-and-jam, peeling, `ipa-cp-clone` and
  predictive commoning and is not faster everywhere: a target moves to `-O3` only through
  `target_compile_options(<target> PRIVATE -O3)` with a `# bench:` comment that points at the before/after
  evidence — never for a whole preset.
- `NDEBUG` follows the assertion policy of [standards/error-handling.md](standards/error-handling.md), never
  the optimization level.
- LTO: presets that build shipped hosted binaries set `CMAKE_INTERPROCEDURAL_OPTIMIZATION=ON`; the top-level
  `CMakeLists.txt` calls `check_ipo_supported()` and stops configure with `FATAL_ERROR` when LTO is on but
  unsupported. Turning LTO off needs an ADR with the build-time numbers.

HARD RULE: a preset that selects `Release` sets `CMAKE_C_FLAGS_RELEASE` and `CMAKE_CXX_FLAGS_RELEASE`
explicitly — CMake's GCC/Clang default `-O3 -DNDEBUG` would replace the level and the assertion policy.

HARD RULE: `-Ofast`, `-ffast-math`, `-funsafe-math-optimizations`, `-ffinite-math-only` and `-ftrapv` appear
in no build file: `-Ofast` enables `-ffast-math` and `-fallow-store-data-races`, fast-math drops IEEE
semantics, and `-ftrapv` cost more than 50 % on a measured application — overflow is caught by checked
arithmetic ([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md)).

## ISA tier

The tier is named once, in the toolchain file's `CMAKE_<LANG>_FLAGS_INIT` ([build/cmake.md](build/cmake.md)).

| Deployment | Flag | Rule |
|---|---|---|
| hosted x86-64 fleet (default) | `-march=x86-64-v3` (AVX2, BMI2, FMA) | generic tuning; runs on every v3 host |
| tools for older x86-64 hosts | `-march=x86-64-v2` | — |
| AVX-512 fleet | `-march=x86-64-v4` | every deploy host implements it and a benchmark shows the gain |
| one pinned CPU model | `-march=<cpu>` (e.g. `sapphirerapids`), recorded in [PROJECT_MAP.md](PROJECT_MAP.md) | the whole fleet is that model |
| MCU, edge Linux | `-mcpu`, `-mthumb`, `-mfpu`, `-mfloat-abi`, or the SDK toolchain's machine flags | the board or SoC decides |

HARD RULE: `-march=native` appears in no preset, toolchain file or build file — the build host is not the
production CPU, so the tier is always named.

## Frame pointers and symbols

- Every hosted build keeps `-fno-omit-frame-pointer` (x86-64 and AArch64 also
  `-mno-omit-leaf-frame-pointer`), release included, so `perf record -g` walks stacks on production binaries
  ([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)).
- Release builds keep `-g`; the debug info is split off the shipped file (`objcopy --only-keep-debug`) and
  archived with the release artifacts.
- Symbol visibility and export macros: [standards/api-and-abi.md](standards/api-and-abi.md).

HARD RULE: no hosted preset or target sets `-fomit-frame-pointer`.

## Compile-time configuration

- Values that differ per build variant — venue, board, variant capacity ceilings, loop rate — are preset cache variables
  that `configure_file()` writes once into the generated `build_config.h`: `inline constexpr` constants in a
  namespace for C++; enum constants, or macros in that header only, for C17.
- A value that selects code on a hot path is a compile-time input — `if constexpr` or a template parameter —
  never a runtime flag (binding times: [architecture/architecture.md](architecture/architecture.md)).
- One binary per venue or board variant is acceptable: one preset per variant.
- No `-D` in a target or preset carries per-variant product configuration (`-DVENUE_*`, `-DBOARD_*`); a
  component's fixed pool size (`<MOD>_MAX_INSTANCES`) is a `PUBLIC` compile definition in its own
  `CMakeLists.txt` beside its worst case ([standards/modular-design-c.md](standards/modular-design-c.md)).

<!-- IF:lowlevel.target=mcu-baremetal or lowlevel.target=mcu-rtos -->
## MCU image size

- `-Os` is the image level; a target moves to `-O2` with LTO only when
  [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) records a missed budget,
  and the flash delta lands in the map budget of
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).
- Section garbage collection and stack-usage flags belong to tier T1-MCU of
  [build/warnings-and-hardening.md](build/warnings-and-hardening.md).
- C++ firmware adds `-fno-threadsafe-statics`, `-fno-use-cxa-atexit`, `-fno-unwind-tables` and
  `-fno-asynchronous-unwind-tables` to the image preset's `CMAKE_CXX_FLAGS_RELEASE`; exceptions and RTTI
  follow [standards/error-handling.md](standards/error-handling.md).
- CPU and ABI flags stay in the toolchain file's `CMAKE_<LANG>_FLAGS_INIT`; a preset with a `toolchainFile`
  never sets `CMAKE_<LANG>_FLAGS`, whose cache value would discard them.
- `-fno-threadsafe-statics` requires every function-local static to be `constinit` or `constexpr`, or to be
  first used before the scheduler starts.
<!-- /IF -->

<!-- IF:lowlevel.profile=trading -->
## PGO — trading engine

| Step | GCC 16.2 | Clang 23 |
|---|---|---|
| 1 · instrument (`pgo-train` preset, inherits `release`) | `-fprofile-generate=<dir>` | `-fprofile-generate=<dir>` |
| 2 · train | replay a recorded production session through the paper adapter ([standards/simulation-and-replay.md](standards/simulation-and-replay.md)) | same |
| 3 · merge | — | `llvm-profdata merge -o pgo/engine.profdata <dir>` |
| 4 · use (`release`) | `-fprofile-use=pgo/<dir>` | `-fprofile-use=pgo/engine.profdata` |

- PGO pays only when the training run matches production paths: the input is a production capture, never a
  microbenchmark loop.
- GCC keys `.gcda` files by object path and the two presets build in different trees, so both steps add
  `-fprofile-prefix-path=<that preset's build dir>` (unverified); Clang profiles are keyed by function name.
- `pgo/TRAINED_AT` holds the commit the profile was trained at; a PR that touches a file under
  `libs/<component>/src/hot/` ([standards/hot-path-discipline.md](standards/hot-path-discipline.md)) retrains
  in the same PR, and so does a compiler bump.

HARD RULE: the release job fails when `pgo/TRAINED_AT` predates the last change under `src/hot/` or when the
engine builds without its profile — a non-PGO engine never ships silently.
<!-- /IF -->

## Anti-patterns

- `-Ofast`, `-ffast-math`, `-funsafe-math-optimizations`, `-ffinite-math-only`, `-ftrapv` — `-O2` plus
  checked arithmetic.
- `"CMAKE_BUILD_TYPE": "Release"` without `CMAKE_<LANG>_FLAGS_RELEASE` — CMake's `-O3 -DNDEBUG` leaks in.
- `-O3` in a preset's configuration flags — per target, with a `# bench:` comment.
- `CMAKE_C_FLAGS` or `CMAKE_CXX_FLAGS` in a preset with a `toolchainFile` — `CMAKE_<LANG>_FLAGS_<CONFIG>`.
- `-march=native` anywhere — the named tier.
- `-flto` in `target_compile_options` or configuration flags — `CMAKE_INTERPROCEDURAL_OPTIMIZATION`.
- `-fomit-frame-pointer` on a hosted target — keep frame pointers.
- `-DVENUE_`, `-DBOARD_` in `target_compile_definitions` or presets — the generated `build_config.h`.
- `-fno-threadsafe-statics` with a dynamically initialised function-local static shared by two tasks —
  `constinit`, or first use before the scheduler.

## Sources

- GCC, Options That Control Optimization — https://gcc.gnu.org/onlinedocs/gcc/Optimize-Options.html · x86 Options (`x86-64-v2/v3/v4`) — https://gcc.gnu.org/onlinedocs/gcc/x86-Options.html
- SUSE, Advanced optimization and new capabilities of GCC 14 (LTO, PGO) — https://documentation.suse.com/sbp/devel-tools/html/SBP-GCC-14/index.html · When C++ O3 is slower than O2 — https://barish.me/blog/cpp-o3-slower/
- Carl Cook, When a Microsecond Is an Eternity (CppCon 2017) — https://github.com/CppCon/CppCon2017/tree/master/Presentations/When%20a%20Microsecond%20Is%20an%20Eternity
- Brendan Gregg, Linux perf examples (frame pointers) — https://www.brendangregg.com/perf.html
- GCC, C++ Dialect Options (`-fno-threadsafe-statics`) — https://gcc.gnu.org/onlinedocs/gcc/C_002b_002b-Dialect-Options.html
- NIST TN 1860, Defensive code's impact on software performance (`-ftrapv`) — https://nvlpubs.nist.gov/nistpubs/technicalnotes/nist.tn.1860.pdf

See also: [build/warnings-and-hardening.md](build/warnings-and-hardening.md) ·
[build/cmake.md](build/cmake.md) · [standards/error-handling.md](standards/error-handling.md) ·
[quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) ·
[examples/cmake-presets-and-toolchain.md](examples/cmake-presets-and-toolchain.md)

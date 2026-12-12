# Low-level C/C++ template (kit documentation — never emitted)

Template tree the orchestrator uses to generate a project-specific `ai-context/` rulebook for a **C / C++**
repository: MCU, RTOS or edge-Linux device software (**embedded** profile) or a low-latency trading engine on
Linux (**trading** profile), optionally with Rust components. This README documents the kit; it is never
copied into a generated repo.

## Baseline stack (pins verified 2026-09-28)

- **Languages:** C17 and C++20 by default, C23 and C++23 as opt-ins (C++23 preferred for trading: native
  `std::expected`; C++20 uses `tl::expected` behind one alias header); a MISRA claim pins C17 or C++17. Floors
  GCC 12 · Clang 16 (C23 and C++23: GCC 14 · Clang 18); reference releases GCC 16.2 and LLVM 23.1.2.
- **Build:** CMake floor 3.28 (CI 4.4.3), committed `CMakePresets.json` (schema ≥ 6), Ninja, toolchain files,
  ccache 4.14.1; FetchContent by default, Conan 2.32.0 or vcpkg 2026.07.29 for compiled dependencies.
- **Quality:** clang-format and clang-tidy 23, CodeChecker 6.29.1 baseline gate, Cppcheck 2.22.0; ASan+UBSan and
  TSan on every PR; libFuzzer, FuzzTest, AFL++ 4.31c; GoogleTest 1.18.0 (Catch2 3.16.0, doctest 2.5.3), Unity
  and CMock 2.7.0 via Ceedling 1.1.9 or cmocka 2.0.1 for C; google/benchmark 1.9.5, HdrHistogram_c 0.11.10.
- **Supply chain:** OpenSSF hardening tiers, a CycloneDX 1.7 SBOM per release tag, Sigstore, SLSA provenance.
- **Embedded adds:** Zephyr 4.4 (new MCU default), FreeRTOS V11.3.1, ESP-IDF v6.1, nRF Connect SDK v3.4,
  ThreadX 6.5, CMSIS 6.3.0, ETL 20.49.0, MCUboot v2.4.0, Mbed TLS 4.2.0 + TF-PSA-Crypto 1.2.0, Yocto 6.0 LTS.
- **Trading adds:** `int64` fixed-point prices, Quill v13.0.0 async logging, QuickFIX C++ v1.16.0 off the hot
  path, latency classes ≤ 5 µs / ≤ 50 µs (default) / ≤ 1 ms p99, core isolation, optional kernel bypass.
- **Rust variant:** Rust 1.98.1 pinned in `rust-toolchain.toml`, edition 2024; Corrosion, bindgen, cbindgen.

## What the tree covers

- `core/` (every repo): architecture record, project structure; language pins, safety-standards map, errors,
  UB and integers, buffers, memory, lock-free concurrency, cache layout, clocks, modular C and C++, functional
  style, API/ABI, style; CMake, dependencies, flags; static analysis, sanitizers and fuzzing, tests, benchmarks,
  CI; supply chain, memory-safety roadmap, Rust components; agent rules, checklist, docs; six examples.
- `profiles/embedded/`: firmware stack, execution model, edge Linux; RTOS and ISRs, memory and stacks, timing,
  watchdog, power, storage, bootloader and OTA, fleet, protocols, logging and tracing, platform SDKs; IoT
  security (regulation, secure boot, identity and crypto, threat model, vulnerability response); HIL testing;
  embedded Rust; four examples.
- `profiles/trading/`: sequencer architecture, thread and core layout; order lifecycle, pre-trade risk, market
  data; protocols, numerics and time, hot path, latency budget, logging, simulation and replay, regulation;
  operations and Linux CPU, memory and NIC tuning; four examples.

## Mechanics

- **Assembly:** core + ONE profile (`lowlevel.profile`, interview L0), flattened: `core/<dir>/x.md` and
  `profiles/<profile>/<dir>/x.md` both become `ai-context/<dir>/x.md`; the profile file wins a collision.
  [MANIFEST.md](MANIFEST.md) is the single source of file mapping and conditions; [INDEX.md](INDEX.md) and
  [PROJECT_MAP.md](PROJECT_MAP.md) are the generated-INDEX and fill-in map templates.
- **Conditions:** file-level in MANIFEST (`lowlevel.target=embedded-linux`, `lowlevel.battery`, `lowlevel.ota`,
  `lowlevel.connectivity`, `lowlevel.connectivity.mqtt`, `lowlevel.secure_boot`, `lowlevel.rust`); block-level
  `<!-- IF:key --> … <!-- /IF -->` for profile, target, RTOS and SDK, safety standard, protocols, latency
  class, kernel bypass and package manager. Keys: [../../DISCOVERY.md](../../DISCOVERY.md); tokens:
  [../../PLACEHOLDERS.md](../../PLACEHOLDERS.md).
- **Language:** one doc serves C and C++; `IF:lowlevel.language=c` / `=cpp` blocks carry the language-specific
  snippets and `mixed` keeps both. No template-only files: every source is emitted under its MANIFEST row.

## Examples policy

Examples are copyable reference implementations, never a second home for rules: every value is owned by a
standards doc, agents copy a block and rename names only (`<pkg>`, components, `<PREFIX>_*` codes) instead of
re-designing it, a hot-path example keeps its benchmark, and `examples/feature-example.md` gives way to a doc
derived from real code once the repo has a mature feature ([core/examples/README.md](core/examples/README.md)).
The six core examples ship in every repo; `examples/feature-example.md` exists once per profile — sensor driver
to telemetry (embedded), venue adapter (trading); the other profile examples follow their MANIFEST conditions.

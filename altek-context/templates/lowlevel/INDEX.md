# {{PROJECT_NAME}} — Low-level C/C++ AI Context

{{ONE_LINE_DESCRIPTION}} · **{{LOWLEVEL_PROFILE}}** profile · `{{LOWLEVEL_LANGUAGE}}`: C{{C_STD}}<!-- IF:lowlevel.language=cpp -->, C++{{CPP_STD}}<!-- /IF -->
· {{TOOLCHAIN}} · {{BUILD_SYSTEM}} · {{PACKAGE_MANAGER}} · tests {{TEST_FRAMEWORK}}.
Read in order before coding.

> Template note (delete on generation): other-profile and false-condition entries are pruned, the list renumbered.

1. [PROJECT_MAP.md](PROJECT_MAP.md) — real tree, components, targets, entry points, presets, pins, counts
### Architecture
2. [architecture/architecture.md](architecture/architecture.md) — record, layers, ports and adapters, composition root
3. [architecture/project-structure.md](architecture/project-structure.md) — repo tree, components, file homes and sizes
4. [architecture/firmware-architecture.md](architecture/firmware-architecture.md) — firmware stack *(embedded profile)*
5. [architecture/execution-model.md](architecture/execution-model.md) — executor and task catalog *(embedded profile)*
6. [architecture/edge-linux.md](architecture/edge-linux.md) — Linux image, A/B updates *(embedded profile · conditional: lowlevel.target=embedded-linux)*
7. [architecture/trading-architecture.md](architecture/trading-architecture.md) — sequencer, journal *(trading profile)*
8. [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) — threads, rings *(trading profile)*
### Language & safety
9. [standards/language-editions.md](standards/language-editions.md) — dialect pin, compiler floors, features per edition
10. [standards/safety-standards-map.md](standards/safety-standards-map.md) — coding-standard claim, deviations, evidence
11. [standards/error-handling.md](standards/error-handling.md) — status codes, `app::expected`, code catalog, asserts
12. [standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md) — banned UB, integers
13. [standards/buffers-and-strings.md](standards/buffers-and-strings.md) — spans, bounded C APIs, parser length checks
### Memory, concurrency, layout, time
14. [standards/memory-and-ownership.md](standards/memory-and-ownership.md) — ownership, allocation tiers, pools, arenas
15. [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) — single writer, rings, memory orders
16. [standards/data-layout-and-cache.md](standards/data-layout-and-cache.md) — false sharing, record budgets, packing
17. [standards/time-and-clocks.md](standards/time-and-clocks.md) — clock domains, stamping at capture, time sync
### Modularity & style
18. [standards/modular-design-c.md](standards/modular-design-c.md) — C modules, opaque handles, ports, link seams
19. [standards/modular-design-cpp.md](standards/modular-design-cpp.md) — interfaces, concepts, variants, pImpl, modules
20. [standards/functional-style.md](standards/functional-style.md) — pure core, effects at the edge, `const` by default
21. [standards/api-and-abi.md](standards/api-and-abi.md) — public headers, visibility, `extern "C"`, SOVERSION
22. [standards/coding-style.md](standards/coding-style.md) — clang-format, naming, headers, includes, macros
### Embedded runtime
23. [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) — ISRs, priorities *(embedded profile)*
24. [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) — no heap, stacks *(embedded profile)*
25. [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) — deadlines *(embedded profile)*
26. [standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) — recovery *(embedded profile)*
27. [standards/power-management.md](standards/power-management.md) — power budget *(embedded profile · conditional: lowlevel.battery)*
28. [standards/storage-and-nvm.md](standards/storage-and-nvm.md) — stores, wear, CRC, power loss *(embedded profile)*
29. [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md) — device-side update *(embedded profile · conditional: lowlevel.ota)*
30. [standards/device-management-and-fleet.md](standards/device-management-and-fleet.md) — fleet jobs *(embedded profile · conditional: lowlevel.connectivity)*
31. [standards/connectivity-protocols.md](standards/connectivity-protocols.md) — wire contracts *(embedded profile · conditional: lowlevel.connectivity)*
32. [standards/logging-and-tracing.md](standards/logging-and-tracing.md) — deferred logs, tracing *(embedded profile)*
33. [standards/platform-sdks.md](standards/platform-sdks.md) — RTOS and SDK pins, SDK conventions *(embedded profile)*
### Trading domain and standards
34. [domain/order-lifecycle.md](domain/order-lifecycle.md) — OMS states, FIX mapping, ids, fills *(trading profile)*
35. [domain/pre-trade-risk.md](domain/pre-trade-risk.md) — risk chain, limit catalog, kill switch *(trading profile)*
36. [domain/market-data.md](domain/market-data.md) — books, snapshot + incrementals, gap handling *(trading profile)*
37. [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) — sessions, codecs *(trading profile)*
38. [standards/numerics-and-time.md](standards/numerics-and-time.md) — fixed-point, clock tiers *(trading profile)*
39. [standards/hot-path-discipline.md](standards/hot-path-discipline.md) — per-event bans, grep gate *(trading profile)*
40. [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md) — p99 *(trading profile)*
41. [standards/low-latency-logging.md](standards/low-latency-logging.md) — async logs, drop policy *(trading profile)*
42. [standards/simulation-and-replay.md](standards/simulation-and-replay.md) — paper, replay, parity *(trading profile)*
43. [standards/regulatory-map.md](standards/regulatory-map.md) — control → rule matrix, retention *(trading profile)*
### Security
44. [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) — SBOM, signing, secrets, reproducibility
45. [security/memory-safety-roadmap.md](security/memory-safety-roadmap.md) — roadmap artifact, ranking, Rust trigger
46. [security/security-standards.md](security/security-standards.md) — regulation map, artifacts *(embedded profile)*
47. [security/secure-boot-and-root-of-trust.md](security/secure-boot-and-root-of-trust.md) — boot chain *(embedded profile · conditional: lowlevel.secure_boot)*
48. [security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) — keys, TLS *(embedded profile)*
49. [security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md) — STRIDE, parsers *(embedded profile)*
50. [security/vulnerability-response.md](security/vulnerability-response.md) — VEX, CRA clocks, SLA *(embedded profile)*
### Build
51. [build/cmake.md](build/cmake.md) — targets, presets, toolchain files, install, reproducibility
52. [build/dependencies.md](build/dependencies.md) — package channel, pins, lockfiles, `external/`, licences
53. [build/warnings-and-hardening.md](build/warnings-and-hardening.md) — warning set, `-Werror` policy, hardening tiers
54. [build/optimization-flags.md](build/optimization-flags.md) — `-O` level, `-march` tiers, LTO, PGO, MCU size flags
### Quality
55. [quality/static-analysis.md](quality/static-analysis.md) — `.clang-tidy` contract, lanes, baseline gate
56. [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) — sanitizer lanes, fuzz targets, budgets
57. [quality/testing.md](quality/testing.md) — framework, test kinds, doubles, coverage gates
58. [quality/testing-and-hil.md](quality/testing-and-hil.md) — fakes, emulation, HIL rig, soak *(embedded profile)*
59. [quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) — evidence rule, percentiles, CI gate
60. [quality/ci-pipeline.md](quality/ci-pipeline.md) — stages, jobs, build matrix, required checks
### Operations
61. [operations/trading-operations.md](operations/trading-operations.md) — day cycle, change control *(trading profile)*
62. [operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md) — isolated cores, IRQs *(trading profile)*
63. [operations/linux-memory-and-power.md](operations/linux-memory-and-power.md) — huge pages, NUMA *(trading profile)*
64. [operations/network-and-nic.md](operations/network-and-nic.md) — NIC queues, kernel bypass *(trading profile)*
### Rust
65. [rust/rust-components.md](rust/rust-components.md) — when Rust, pin, gates, C ABI *(conditional: lowlevel.rust)*
66. [rust/rust-embedded.md](rust/rust-embedded.md) — `no_std` firmware *(embedded profile · conditional: lowlevel.rust)*
### Development
67. [development/ai-rules.md](development/ai-rules.md) — agent contract: placement, reuse, greps, measurement, sync
68. [development/feature-checklist.md](development/feature-checklist.md) — definition of done
69. [development/documentation.md](development/documentation.md) — Doxygen, ADRs, README, hardware notes or runbooks
### Examples
70. [examples/README.md](examples/README.md) — how examples are copied, renamed and kept true
71. [examples/cmake-presets-and-toolchain.md](examples/cmake-presets-and-toolchain.md) — presets, toolchain, CMakeLists
72. [examples/tooling-configs.md](examples/tooling-configs.md) — `.clang-format`, `.clang-tidy`, `.editorconfig`, hooks
73. [examples/c-module-opaque-handle.md](examples/c-module-opaque-handle.md) — C module, static pool, link-seam test
74. [examples/cpp-static-polymorphism-and-expected.md](examples/cpp-static-polymorphism-and-expected.md) — C++ component
75. [examples/spsc-ring-buffer.md](examples/spsc-ring-buffer.md) — SPSC ring in C++20 and C11, tests, benchmark
76. [examples/ci-github-actions-matrix.md](examples/ci-github-actions-matrix.md) — reference GitHub Actions workflow
77. [examples/feature-example.md](examples/feature-example.md) — one feature end to end in the chosen profile
78. [examples/isr-to-task-pipeline.md](examples/isr-to-task-pipeline.md) — zero-copy ISR → task *(embedded profile)*
79. [examples/mqtt-topic-contract.md](examples/mqtt-topic-contract.md) — topic tree *(embedded profile · conditional: lowlevel.connectivity.mqtt)*
80. [examples/ota-state-machine.md](examples/ota-state-machine.md) — FOTA states *(embedded profile · conditional: lowlevel.ota)*
81. [examples/order-state-machine.md](examples/order-state-machine.md) — `OrderState` table, tests *(trading profile)*
82. [examples/risk-chain.md](examples/risk-chain.md) — risk chain, `RISK_*` codes, benchmark *(trading profile)*
83. [examples/market-data-book.md](examples/market-data-book.md) — array-ladder book, snapshot apply *(trading profile)*

## Rules (summary)
- **Pin:** one dialect per language via `CMAKE_<LANG>_STANDARD` in the top-level `CMakeLists.txt`, extensions
  off; no `-std=` or `/std:` in any build file ([standards/language-editions.md](standards/language-editions.md)).
- **Layers:** a component links only what its `ARCH_LAYER` row allows; services reach hardware, files and
  clocks through ports the composition root binds ([architecture/architecture.md](architecture/architecture.md)).
- **Errors:** expected failures return `<mod>_status_t` or `app::expected<T, ErrorCode>` with one catalog's
  `<PREFIX>_<CAUSE>` codes; no `assert(` ([standards/error-handling.md](standards/error-handling.md)).
- **Integers and buffers:** untrusted size, count and offset math goes through `ckd_*`
  ([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md)); data moves
  as span or pointer + length, never `strcpy(` ([standards/buffers-and-strings.md](standards/buffers-and-strings.md)).
- **Shared state:** one writer per datum; hand-offs use power-of-two rings with explicit memory orders, and a
  no-lock context never locks ([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)).
- **Memory:** firmware allocates nothing after init; stacks are measured constants with ≥ 25 % headroom
  ([standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md)) *(embedded profile)*
- **Hot path:** per event, code under `src/hot/` never allocates, throws, locks, sleeps or calls virtually
  ([standards/hot-path-discipline.md](standards/hot-path-discipline.md)) *(trading profile)*
- **Evidence:** a performance change merges only with before/after numbers from one benchmark, host and
  preset ([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)).
- **Gates:** PRs pass `asan-ubsan` and `tsan` ([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md))
  and add no clang-tidy finding to the baseline ([quality/static-analysis.md](quality/static-analysis.md)).
- **Release:** `APP_HARDENING=ON` on Linux ([build/warnings-and-hardening.md](build/warnings-and-hardening.md))
  and an SBOM per tag ([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)).

## Task routing (read-what-when)
| Task | Read first (in order) |
|---|---|
| First task in this repo | [PROJECT_MAP.md](PROJECT_MAP.md) → [architecture/architecture.md](architecture/architecture.md) → [development/ai-rules.md](development/ai-rules.md) → [examples/feature-example.md](examples/feature-example.md) |
| New feature | [development/ai-rules.md](development/ai-rules.md) → [architecture/project-structure.md](architecture/project-structure.md) → [examples/feature-example.md](examples/feature-example.md) → [development/feature-checklist.md](development/feature-checklist.md) |
| New module, driver or adapter | [architecture/architecture.md](architecture/architecture.md) → C: [standards/modular-design-c.md](standards/modular-design-c.md) → [examples/c-module-opaque-handle.md](examples/c-module-opaque-handle.md) · C++: [standards/modular-design-cpp.md](standards/modular-design-cpp.md) → [examples/cpp-static-polymorphism-and-expected.md](examples/cpp-static-polymorphism-and-expected.md) · embedded: [architecture/firmware-architecture.md](architecture/firmware-architecture.md) · trading: [architecture/trading-architecture.md](architecture/trading-architecture.md) |
| Hot-path change | [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) → [standards/data-layout-and-cache.md](standards/data-layout-and-cache.md) → embedded: [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) → [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) · trading: [standards/hot-path-discipline.md](standards/hot-path-discipline.md) → [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) → [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md) |
| New protocol or venue | [standards/buffers-and-strings.md](standards/buffers-and-strings.md) → [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) → embedded: [security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md) → [standards/connectivity-protocols.md](standards/connectivity-protocols.md) *(conditional: lowlevel.connectivity)* · trading: [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) → [domain/order-lifecycle.md](domain/order-lifecycle.md) → [standards/simulation-and-replay.md](standards/simulation-and-replay.md) → [examples/feature-example.md](examples/feature-example.md) |
| Build or toolchain change | [build/cmake.md](build/cmake.md) → [standards/language-editions.md](standards/language-editions.md) → [build/warnings-and-hardening.md](build/warnings-and-hardening.md) → [build/dependencies.md](build/dependencies.md) → [examples/cmake-presets-and-toolchain.md](examples/cmake-presets-and-toolchain.md) |
| Security or compliance change | [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) → [standards/safety-standards-map.md](standards/safety-standards-map.md) → embedded: [security/security-standards.md](security/security-standards.md) → [security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md) → [security/vulnerability-response.md](security/vulnerability-response.md) · trading: [standards/regulatory-map.md](standards/regulatory-map.md) → [operations/trading-operations.md](operations/trading-operations.md) |
| Performance issue | [quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) → [build/optimization-flags.md](build/optimization-flags.md) → [standards/data-layout-and-cache.md](standards/data-layout-and-cache.md) → embedded: [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) · trading: [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md) → [operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md) |
| Test gap | [quality/testing.md](quality/testing.md) → [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) → [development/feature-checklist.md](development/feature-checklist.md) · embedded: [quality/testing-and-hil.md](quality/testing-and-hil.md) · trading: [standards/simulation-and-replay.md](standards/simulation-and-replay.md) |

Generated with altek-context v{{KIT_VERSION}} on {{GENERATED_DATE}}

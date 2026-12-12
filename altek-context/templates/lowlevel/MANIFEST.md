# MANIFEST — lowlevel template

Single source of file mapping and conditionality (format: META_RULES §9). Assembly =
**core + ONE profile** (`embedded` | `trading`, key `lowlevel.profile`) → flat `ai-context/`
([../../ORCHESTRATOR.md](../../ORCHESTRATOR.md) §Assembly): `core/<dir>/x.md` and
`profiles/<profile>/<dir>/x.md` both land at `<dir>/x.md`. Collision rule: the profile file
replaces the core file. Rows are in generated INDEX reading order; heading rows mark INDEX
groups. `Condition` uses [../../DISCOVERY.md](../../DISCOVERY.md) keys; `always` =
unconditional (for a profile row: always when that profile is chosen). Conditional docs
with a false condition are skipped entirely and never leave INDEX gaps.

| Generated path | Template source | Profile | Condition |
|---|---|---|---|
| **— Meta —** | | | |
| INDEX.md | INDEX.md | — | always |
| PROJECT_MAP.md | PROJECT_MAP.md | — | always |
| **— Architecture —** | | | |
| architecture/architecture.md | core/architecture/architecture.md | — | always |
| architecture/project-structure.md | core/architecture/project-structure.md | — | always |
| architecture/firmware-architecture.md | profiles/embedded/architecture/firmware-architecture.md | embedded | always |
| architecture/execution-model.md | profiles/embedded/architecture/execution-model.md | embedded | always |
| architecture/edge-linux.md | profiles/embedded/architecture/edge-linux.md | embedded | lowlevel.target=embedded-linux |
| architecture/trading-architecture.md | profiles/trading/architecture/trading-architecture.md | trading | always |
| architecture/thread-and-core-layout.md | profiles/trading/architecture/thread-and-core-layout.md | trading | always |
| **— Language & safety —** | | | |
| standards/language-editions.md | core/standards/language-editions.md | — | always |
| standards/safety-standards-map.md | core/standards/safety-standards-map.md | — | always |
| standards/error-handling.md | core/standards/error-handling.md | — | always |
| standards/undefined-behaviour-and-integers.md | core/standards/undefined-behaviour-and-integers.md | — | always |
| standards/buffers-and-strings.md | core/standards/buffers-and-strings.md | — | always |
| **— Memory, concurrency, layout, time —** | | | |
| standards/memory-and-ownership.md | core/standards/memory-and-ownership.md | — | always |
| standards/concurrency-and-lockfree.md | core/standards/concurrency-and-lockfree.md | — | always |
| standards/data-layout-and-cache.md | core/standards/data-layout-and-cache.md | — | always |
| standards/time-and-clocks.md | core/standards/time-and-clocks.md | — | always |
| **— Modularity & style —** | | | |
| standards/modular-design-c.md | core/standards/modular-design-c.md | — | always |
| standards/modular-design-cpp.md | core/standards/modular-design-cpp.md | — | always |
| standards/functional-style.md | core/standards/functional-style.md | — | always |
| standards/api-and-abi.md | core/standards/api-and-abi.md | — | always |
| standards/coding-style.md | core/standards/coding-style.md | — | always |
| **— Embedded runtime —** | | | |
| standards/rtos-and-isr-discipline.md | profiles/embedded/standards/rtos-and-isr-discipline.md | embedded | always |
| standards/memory-and-stack-policy.md | profiles/embedded/standards/memory-and-stack-policy.md | embedded | always |
| standards/timing-and-latency-budgets.md | profiles/embedded/standards/timing-and-latency-budgets.md | embedded | always |
| standards/watchdog-and-fault-handling.md | profiles/embedded/standards/watchdog-and-fault-handling.md | embedded | always |
| standards/power-management.md | profiles/embedded/standards/power-management.md | embedded | lowlevel.battery |
| standards/storage-and-nvm.md | profiles/embedded/standards/storage-and-nvm.md | embedded | always |
| standards/bootloader-and-ota.md | profiles/embedded/standards/bootloader-and-ota.md | embedded | lowlevel.ota |
| standards/device-management-and-fleet.md | profiles/embedded/standards/device-management-and-fleet.md | embedded | lowlevel.connectivity or lowlevel.connectivity.mqtt |
| standards/connectivity-protocols.md | profiles/embedded/standards/connectivity-protocols.md | embedded | lowlevel.connectivity or lowlevel.connectivity.mqtt |
| standards/logging-and-tracing.md | profiles/embedded/standards/logging-and-tracing.md | embedded | always |
| standards/platform-sdks.md | profiles/embedded/standards/platform-sdks.md | embedded | always |
| **— Trading domain and standards —** | | | |
| domain/order-lifecycle.md | profiles/trading/domain/order-lifecycle.md | trading | always |
| domain/pre-trade-risk.md | profiles/trading/domain/pre-trade-risk.md | trading | always |
| domain/market-data.md | profiles/trading/domain/market-data.md | trading | always |
| standards/protocols-and-sessions.md | profiles/trading/standards/protocols-and-sessions.md | trading | always |
| standards/numerics-and-time.md | profiles/trading/standards/numerics-and-time.md | trading | always |
| standards/hot-path-discipline.md | profiles/trading/standards/hot-path-discipline.md | trading | always |
| standards/latency-budget-and-measurement.md | profiles/trading/standards/latency-budget-and-measurement.md | trading | always |
| standards/low-latency-logging.md | profiles/trading/standards/low-latency-logging.md | trading | always |
| standards/simulation-and-replay.md | profiles/trading/standards/simulation-and-replay.md | trading | always |
| standards/regulatory-map.md | profiles/trading/standards/regulatory-map.md | trading | always |
| **— Security —** | | | |
| security/supply-chain-and-sbom.md | core/security/supply-chain-and-sbom.md | — | always |
| security/memory-safety-roadmap.md | core/security/memory-safety-roadmap.md | — | always |
| security/security-standards.md | profiles/embedded/security/security-standards.md | embedded | always |
| security/secure-boot-and-root-of-trust.md | profiles/embedded/security/secure-boot-and-root-of-trust.md | embedded | lowlevel.secure_boot |
| security/device-identity-and-crypto.md | profiles/embedded/security/device-identity-and-crypto.md | embedded | always |
| security/threat-model-and-parser-hardening.md | profiles/embedded/security/threat-model-and-parser-hardening.md | embedded | always |
| security/vulnerability-response.md | profiles/embedded/security/vulnerability-response.md | embedded | always |
| **— Build —** | | | |
| build/cmake.md | core/build/cmake.md | — | always |
| build/dependencies.md | core/build/dependencies.md | — | always |
| build/warnings-and-hardening.md | core/build/warnings-and-hardening.md | — | always |
| build/optimization-flags.md | core/build/optimization-flags.md | — | always |
| **— Quality —** | | | |
| quality/static-analysis.md | core/quality/static-analysis.md | — | always |
| quality/sanitizers-and-fuzzing.md | core/quality/sanitizers-and-fuzzing.md | — | always |
| quality/testing.md | core/quality/testing.md | — | always |
| quality/testing-and-hil.md | profiles/embedded/quality/testing-and-hil.md | embedded | always |
| quality/benchmarking-and-profiling.md | core/quality/benchmarking-and-profiling.md | — | always |
| quality/ci-pipeline.md | core/quality/ci-pipeline.md | — | always |
| **— Operations —** | | | |
| operations/trading-operations.md | profiles/trading/operations/trading-operations.md | trading | always |
| operations/linux-cpu-isolation.md | profiles/trading/operations/linux-cpu-isolation.md | trading | always |
| operations/linux-memory-and-power.md | profiles/trading/operations/linux-memory-and-power.md | trading | always |
| operations/network-and-nic.md | profiles/trading/operations/network-and-nic.md | trading | always |
| **— Rust —** | | | |
| rust/rust-components.md | core/rust/rust-components.md | — | lowlevel.rust |
| rust/rust-embedded.md | profiles/embedded/rust/rust-embedded.md | embedded | lowlevel.rust |
| **— Development —** | | | |
| development/ai-rules.md | core/development/ai-rules.md | — | always |
| development/feature-checklist.md | core/development/feature-checklist.md | — | always |
| development/documentation.md | core/development/documentation.md | — | always |
| **— Examples —** | | | |
| examples/README.md | core/examples/README.md | — | always |
| examples/cmake-presets-and-toolchain.md | core/examples/cmake-presets-and-toolchain.md | — | always |
| examples/tooling-configs.md | core/examples/tooling-configs.md | — | always |
| examples/c-module-opaque-handle.md | core/examples/c-module-opaque-handle.md | — | always |
| examples/cpp-static-polymorphism-and-expected.md | core/examples/cpp-static-polymorphism-and-expected.md | — | always |
| examples/spsc-ring-buffer.md | core/examples/spsc-ring-buffer.md | — | always |
| examples/ci-github-actions-matrix.md | core/examples/ci-github-actions-matrix.md | — | always |
| examples/feature-example.md | profiles/embedded/examples/feature-example.md | embedded | always |
| examples/feature-example.md | profiles/trading/examples/feature-example.md | trading | always |
| examples/isr-to-task-pipeline.md | profiles/embedded/examples/isr-to-task-pipeline.md | embedded | always |
| examples/mqtt-topic-contract.md | profiles/embedded/examples/mqtt-topic-contract.md | embedded | lowlevel.connectivity.mqtt |
| examples/ota-state-machine.md | profiles/embedded/examples/ota-state-machine.md | embedded | lowlevel.ota |
| examples/order-state-machine.md | profiles/trading/examples/order-state-machine.md | trading | always |
| examples/risk-chain.md | profiles/trading/examples/risk-chain.md | trading | always |
| examples/market-data-book.md | profiles/trading/examples/market-data-book.md | trading | always |

Notes:

- Template-only files: none — this template has no style catalog. `templates/lowlevel/README.md` is kit
  documentation and is never emitted; there are no language rows.
- Assembly: copy `core/*`, then `profiles/<lowlevel.profile>/*` into the same flat tree; the other profile's
  rows are skipped whatever their condition. No core file is overridden today; the one shared generated
  path is `examples/feature-example.md` — each profile ships its own source, exactly one is emitted, and it
  appears once in INDEX.
- `rust/rust-embedded.md` lives at `profiles/embedded/rust/`: it is emitted only when both hold — the
  `embedded` profile (Profile column) and `lowlevel.rust` (Condition column).
- `lowlevel.connectivity` is the DISCOVERY key that is true when any `lowlevel.connectivity.<proto>` key is
  true (the plan's `any lowlevel.connectivity.*`). The disjunct `or lowlevel.connectivity.mqtt` on the
  protocol and fleet rows is implied by it; it is spelled out because `examples/mqtt-topic-contract.md`
  (condition `lowlevel.connectivity.mqtt`) links both docs without an IF block.
- Profile-implied keys: `lowlevel.target=mcu-*|embedded-linux`, `lowlevel.rtos`, `lowlevel.sdk`,
  `lowlevel.ota`, `lowlevel.secure_boot`, `lowlevel.battery`, `lowlevel.hil` and `lowlevel.connectivity*`
  are read only for `embedded`; `lowlevel.kernel_bypass`, `lowlevel.latency_class` and
  `lowlevel.market_data_protocols.*` only for `trading`.
- Language: C and C++ contracts share one doc; language-specific snippets and rules sit in
  `IF:lowlevel.language=c` / `IF:lowlevel.language=cpp` blocks — `c` keeps the first, `cpp` the second,
  `mixed` both (ORCHESTRATOR §Assembly step 2).
- IF-block keys, resolved in place inside emitted docs (a key that also gates a row above keeps doing so):
  `lowlevel.profile`, `lowlevel.c_std`, `lowlevel.cpp_std`, `lowlevel.target`, `lowlevel.rtos`, `lowlevel.sdk`,
  `lowlevel.safety_standard`, `lowlevel.heap_after_init`, `lowlevel.connectivity`,
  `lowlevel.connectivity.<proto>`, `lowlevel.ota`, `lowlevel.secure_boot`,
  `lowlevel.battery`, `lowlevel.hil`, `lowlevel.kernel_bypass`, `lowlevel.latency_class`,
  `lowlevel.market_data_protocols.<p>`, `lowlevel.package_manager`, `lowlevel.rust`.
- A link to a row whose condition can be false sits inside a matching IF block in every doc emitted under a
  weaker condition, so pruning never leaves a dead link.

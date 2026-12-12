# Examples

How the reference files under `examples/` are used when code is generated for {{PROJECT_NAME}}. An example
is the full, copyable form of a contract that its owner docs only sketch; every rule and number stays with
those owners, and [INDEX.md](INDEX.md) lists them.

## 1. Catalog

| File | Shows | Owner docs |
|---|---|---|
| [examples/cmake-presets-and-toolchain.md](examples/cmake-presets-and-toolchain.md) | `CMakePresets.json` (configure, build, test, workflow), cross toolchain file, top-level `CMakeLists.txt` | [build/cmake.md](build/cmake.md) |
| [examples/tooling-configs.md](examples/tooling-configs.md) | `.clang-format`, `.clang-tidy`, `.editorconfig`, `.pre-commit-config.yaml` | [standards/coding-style.md](standards/coding-style.md), [quality/static-analysis.md](quality/static-analysis.md) |
| [examples/c-module-opaque-handle.md](examples/c-module-opaque-handle.md) | `.h`/`.c` module: opaque handle, static pool, function-table dependency, link-seam test | [standards/modular-design-c.md](standards/modular-design-c.md) |
| [examples/cpp-static-polymorphism-and-expected.md](examples/cpp-static-polymorphism-and-expected.md) | concept-constrained policy, `expected` errors with a code enum, `[[nodiscard]]`, unit test | [standards/modular-design-cpp.md](standards/modular-design-cpp.md), [standards/error-handling.md](standards/error-handling.md) |
| [examples/spsc-ring-buffer.md](examples/spsc-ring-buffer.md) | SPSC ring in C++20 and C11: padded indices, memory orders, test and benchmark | [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) |
| [examples/ci-github-actions-matrix.md](examples/ci-github-actions-matrix.md) | compilers × standards × sanitizers × coverage × benchmark jobs, cross-compile job | [quality/ci-pipeline.md](quality/ci-pipeline.md) |
<!-- IF:lowlevel.profile=embedded -->
| [examples/feature-example.md](examples/feature-example.md) | new sensor driver → service → telemetry, with host and HIL tests | [architecture/firmware-architecture.md](architecture/firmware-architecture.md) |
| [examples/isr-to-task-pipeline.md](examples/isr-to-task-pipeline.md) | ISR → queue → task with a zero-copy buffer pool and timing marks | [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) |
<!-- /IF -->
<!-- IF:lowlevel.connectivity.mqtt -->
| [examples/mqtt-topic-contract.md](examples/mqtt-topic-contract.md) | topic tree, QoS/retain/LWT matrix, client config struct | [standards/connectivity-protocols.md](standards/connectivity-protocols.md) |
<!-- /IF -->
<!-- IF:lowlevel.ota -->
| [examples/ota-state-machine.md](examples/ota-state-machine.md) | LwM2M/SUIT-shaped firmware-update state machine, result codes, rollout config | [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md) |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| [examples/feature-example.md](examples/feature-example.md) | a new venue adapter: session, codec, order mapping, paper twin, replay test | [architecture/trading-architecture.md](architecture/trading-architecture.md) |
| [examples/order-state-machine.md](examples/order-state-machine.md) | `enum class OrderState`, transition table, tests | [domain/order-lifecycle.md](domain/order-lifecycle.md) |
| [examples/risk-chain.md](examples/risk-chain.md) | risk pipeline returning `RiskResult` with `RISK_*` codes, benchmark | [domain/pre-trade-risk.md](domain/pre-trade-risk.md) |
| [examples/market-data-book.md](examples/market-data-book.md) | array-ladder book with bitmap and intrusive lists, snapshot and incremental apply, tests | [domain/market-data.md](domain/market-data.md) |
<!-- /IF -->

- The six core rows exist in every repository; the other rows follow `lowlevel.profile` and its keys, and
  `examples/feature-example.md` is the end-to-end walkthrough of the active profile.
- An example that serves C and C++ keeps only the `lowlevel.language` variant; `mixed` keeps both.
<!-- IF:lowlevel.rust -->
- No Rust example ships: a Rust crate copies the boundary snippet of
  [rust/rust-components.md](rust/rust-components.md).
<!-- /IF -->

## 2. How an agent uses an example

| Step | Rule |
|---|---|
| 1. Read the owners | the example's scope line names its owner docs; capacities, flags, codes and budgets come from them |
| 2. Pick the variant | a `.c`/`.h` target takes the C block, a `.cpp`/`.hpp` target the C++ block; one file never mixes them |
| 3. Copy to the named path | each code block is headed by its target path under `libs/<component>/`, `cmake/`, `tests/` or the root ([architecture/project-structure.md](architecture/project-structure.md)) |
| 4. Rename names only | `<pkg>`, component names, `<PREFIX>_*` codes, venue and sensor names change; memory orders, capacities, attributes and flag order do not |
| 5. Bring the tests | the unit test — and for a hot-path example its benchmark or timing marks — lands in the same PR |
| 6. Change together | a value changed in an owner doc changes the example in the same PR |

HARD RULE: an example is copied, never re-designed; a necessary deviation stays in the code and is recorded in
the owning doc's `## Known deviations` table (rule · reality · evidence `file:line` · recommendation).

HARD RULE: an example introduces no rule of its own; a value with no owner doc is a defect, fixed in the owner
doc first and then in the example.

HARD RULE: code copied from an example builds at the pinned editions of
[standards/language-editions.md](standards/language-editions.md) with zero warnings under
[build/warnings-and-hardening.md](build/warnings-and-hardening.md) and zero new clang-tidy findings.

HARD RULE: a copied hot-path example (SPSC ring, ISR pipeline, risk chain, market-data book) keeps its
benchmark or timing marks, and the PR reports the measured numbers against the budget
([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)).

## 3. Keeping examples true

- Once the repository has a mature feature, `examples/feature-example.md` is replaced by a doc derived from
  that code — real paths, prefixes, codes and budgets.
- A new example is added when the same pattern is hand-written for the third time; it names its owner docs,
  heads every code block with its target path, includes its tests and stays ≤ 250 lines (hard cap 320).
- Every example is registered in [INDEX.md](INDEX.md) with a one-line gloss; an unregistered example is not
  read.

## Anti-patterns

- A "simplified copy" written from memory — copy the block, then rename.
- Placeholder names (`<pkg>`, `<component>`, `<PREFIX>`) left in copied code — grep for them before commit.
- A second SPSC ring, `expected` alias header or `error_blocks.h` beside the copied one — reuse it.
- `std::`, templates or `namespace` in a `.c` file copied from a mixed example — take the C block.
- A capacity or budget changed in the copy but not in its owner doc — change the owner doc first.
- A hot-path example copied without its benchmark — copy the harness with it.

## Sources

- cmake-presets(7) — https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html
- Clang-Tidy documentation — https://clang.llvm.org/extra/clang-tidy/
- Memfault Interrupt, Opaque Pointers and Objects in C — https://interrupt.memfault.com/blog/opaque-pointers
- rigtorp/SPSCQueue — https://github.com/rigtorp/SPSCQueue
- C++ Core Guidelines — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines
- Pitchfork Layout (PFL) — https://github.com/vector-of-bool/pitchfork

See also: [development/ai-rules.md](development/ai-rules.md) ·
[development/feature-checklist.md](development/feature-checklist.md) ·
[architecture/project-structure.md](architecture/project-structure.md) · [INDEX.md](INDEX.md)

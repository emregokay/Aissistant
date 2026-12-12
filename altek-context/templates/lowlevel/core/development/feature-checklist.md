# Feature checklist (definition of done)

The boxes that make one change to {{PROJECT_NAME}} done — feature, fix, refactor, driver or adapter — and
the final verification. How to run them (reading order, layer decision, pin check, greps, measurement note,
context sync) is [development/ai-rules.md](development/ai-rules.md); each box links the doc that owns its
rule. A box marked *(if applicable)* is skipped only when it does not apply, and the PR names the skip.

## 1. Code

- [ ] **Placement** — each new file sits in one component of one layer and configure passes `check_layers()`
  ([architecture/architecture.md](architecture/architecture.md) §2); paths and names follow
  [architecture/project-structure.md](architecture/project-structure.md) §2–§4.
- [ ] **Dialect** — only features the pin admits; the pin is unchanged
  ([standards/language-editions.md](standards/language-editions.md) §5–§6).
- [ ] **Errors** — every fallible function returns a status or `app::expected`, carries `APP_NODISCARD` or
  `[[nodiscard]]`, and every caller handles it; a new code lands with enum entry, string, boundary mapping
  and test ([standards/error-handling.md](standards/error-handling.md)).
- [ ] **Integers and buffers** — fixed-width types for stored and wire values; checked arithmetic on
  untrusted sizes; every wire, file or flash length validated before use
  ([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md),
  [standards/buffers-and-strings.md](standards/buffers-and-strings.md)).
<!-- IF:lowlevel.language=c -->
- [ ] **C module** — opaque handle, `static` internals, dependencies passed as a `const` ops table at init,
  no mutable globals ([standards/modular-design-c.md](standards/modular-design-c.md)).
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
- [ ] **C++ module** — ports as abstract classes where bound at boot, concept-constrained templates where
  bound at compile time; `const` and value semantics by default
  ([standards/modular-design-cpp.md](standards/modular-design-cpp.md),
  [standards/functional-style.md](standards/functional-style.md)).
<!-- /IF -->
- [ ] **Public API** *(if a public header changes)* — [standards/api-and-abi.md](standards/api-and-abi.md)
  applied; the SemVer class of the change (MAJOR, MINOR, PATCH) is stated in the PR.

## 2. Memory and concurrency

- [ ] **Tier** — the module header names its allocation tier; hot contexts take memory from `static`, `pool`
  or `arena` only; every `_create` has its `_destroy`
  ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)).
- [ ] **Shared state** — one writer per datum; a type reached by more than one context carries the
  `// shared:` comment; hand-offs use the existing bounded rings; every atomic names its memory order
  ([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)).
<!-- IF:lowlevel.profile=embedded -->

## 3. Firmware

- [ ] **Firmware memory** — no allocation after init; new stacks sized from measured high-water marks; the
  target memory report stays inside the flash and RAM budget
  ([standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md)).
- [ ] **ISR and tasks** *(if applicable)* — an ISR records, clears and notifies only; a new task has its
  catalog row ([standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md),
  [architecture/execution-model.md](architecture/execution-model.md)); the watchdog is fed by the
  supervisor only ([standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md)).
- [ ] **Timing** *(if an ISR or tick path changes)* — the worst case measured on {{TARGET_MCU}} stays inside
  its budget row ({{TICK_BUDGET_MS}} ms at {{CONTROL_LOOP_HZ}} Hz,
  [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md)).
<!-- IF:lowlevel.ota -->
- [ ] **Update path** *(if the image, bootloader or slot layout changes)* — confirm, revert and the image
  health gate are tested ([standards/bootloader-and-ota.md](standards/bootloader-and-ota.md)).
<!-- /IF -->
<!-- IF:lowlevel.battery -->
- [ ] **Power** *(if a driver, wake source or task period changes)* — the power budget table still holds
  ([standards/power-management.md](standards/power-management.md)).
<!-- /IF -->
<!-- IF:lowlevel.connectivity -->
- [ ] **Connectivity** *(if a topic, payload or protocol client changes)* — the contract of
  [standards/connectivity-protocols.md](standards/connectivity-protocols.md) holds; telemetry batching
  and backoff follow [standards/device-management-and-fleet.md](standards/device-management-and-fleet.md).
<!-- /IF -->
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->

## 3. Trading core

- [ ] **Order path** *(if orders, risk or venues change)* — every order passes the risk chain; only the OMS
  writes order state; the client order id stays idempotent; each new `RISK_*`, `OMS_*`, `VENUE_*` or
  `SESSION_*` code is in its catalog; each new limit has an accept test and a reject test asserting the
  exact code ([domain/pre-trade-risk.md](domain/pre-trade-risk.md),
  [domain/order-lifecycle.md](domain/order-lifecycle.md)).
- [ ] **Hot path** *(if `src/hot/` changes)* — the grep gate of
  [standards/hot-path-discipline.md](standards/hot-path-discipline.md) is clean; the per-order latency
  record keeps its fields
  ([standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md)); no per-tick
  log line ([standards/low-latency-logging.md](standards/low-latency-logging.md)).
- [ ] **Money and time** — prices and quantities stay `int64` fixed-point (scale {{PRICE_SCALE}}); latency
  deltas use the monotonic clock ([standards/numerics-and-time.md](standards/numerics-and-time.md)).
- [ ] **Threads and rings** *(if applicable)* — the table of
  [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) is updated; market-data
  rings drop the oldest entry, order-event rings never drop ([domain/market-data.md](domain/market-data.md)).
- [ ] **Venue** *(if a gateway changes)* — the paper twin implements the same port change
  ([standards/simulation-and-replay.md](standards/simulation-and-replay.md)); session recovery follows
  [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md).
<!-- /IF -->

## 4. Tests

- [ ] **Unit** — every new public function has ≥ 1 test; a fix adds a regression test named per §2 of
  [quality/testing.md](quality/testing.md); doubles are fakes; no sleep, no network, time through the clock port.
- [ ] **Parsers and codecs** *(if applicable)* — the fuzz target covers the change and ran its per-PR
  budget ([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)).
<!-- IF:lowlevel.profile=embedded -->
- [ ] **Host and target** — host tests run against HAL fakes; a driver change also runs in emulation or on
  the HIL rig ([quality/testing-and-hil.md](quality/testing-and-hil.md)).
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- [ ] **Replay** *(if the engine, OMS, risk or a gateway changes)* — replaying a recorded journal yields the
  same outputs ([standards/simulation-and-replay.md](standards/simulation-and-replay.md)).
<!-- /IF -->

## 5. Analysis and build

- [ ] **Format and lint** — `clang-format --dry-run -Werror` is clean; clang-tidy reports zero new findings
  against the baseline; each suppression names its check and reason
  ([standards/coding-style.md](standards/coding-style.md),
  [quality/static-analysis.md](quality/static-analysis.md)).
<!-- IF:lowlevel.safety_standard=misra-c or lowlevel.safety_standard=misra-cpp -->
- [ ] **Deviations** — each suppressed guideline has an approved `DEV-<nnn>` record before merge
  ([standards/safety-standards-map.md](standards/safety-standards-map.md) §4).
<!-- /IF -->
- [ ] **Warnings and sanitizers** — the T0 warning set builds with errors on; `asan-ubsan` is green, and
  `tsan` when shared state changed ([build/warnings-and-hardening.md](build/warnings-and-hardening.md),
  [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)).
- [ ] **Dependencies and secrets** *(if applicable)* — a new package is pinned with lockfile, licence and
  SBOM input ([build/dependencies.md](build/dependencies.md),
  [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)); configuration adds env var or
  key NAMES only, never a secret value.

## 6. Docs and context

- [ ] **Docs** — a Doxygen `@brief` on every new public declaration and a green docs lane; an ADR per
  decision; one `CHANGELOG.md` `[Unreleased]` line per user-visible change
  ([development/documentation.md](development/documentation.md)).
- [ ] **Context sync** — the table of [development/ai-rules.md](development/ai-rules.md) §7 applied: INDEX,
  PROJECT_MAP, catalogs, ADR, Known deviations.

HARD RULE: a change is not done without its tests — a diff that touches `libs/*/src/` and no test file
carries a "no behaviour change" justification in the PR description; a new code path, code, limit, driver,
adapter or parser without a test is rejected.

HARD RULE: the local gates — format, clang-tidy, the `dev` build and tests, the `asan-ubsan` lane — pass
before the PR is opened; CI is the second gate, never the first.

HARD RULE: a skipped *(if applicable)* box is named in the PR description with its reason; an unexplained
skip fails review.

## Final verification

| Check | Pass condition |
|---|---|
| Ban-list grep ([ai-rules](development/ai-rules.md) §4) | 0 hits in touched files; older hits listed in the PR |
| `ctest --preset dev` | exit 0; no test disabled, skipped or deleted by the change |
| Sanitizer lanes | 0 reports; no new suppression entry |
| Coverage ([testing](quality/testing.md)) | repo ≥ 80 % line and ≥ 70 % branch; ≥ 90 % and ≥ 80 % for <!-- IF:lowlevel.profile=embedded -->safety-relevant modules<!-- /IF --><!-- IF:lowlevel.profile=trading -->the order path (OMS, risk)<!-- /IF --> |
| clang-tidy | zero new findings against the baseline |
| Fuzz *(if applicable)* | ≥ 10 min or ≥ 1000 cases per touched target, whichever is longer; no new crash ([sanitizers-and-fuzzing](quality/sanitizers-and-fuzzing.md)) |
| Deviations | every HARD RULE read for the task holds, or a Known deviations row and an ADR explain it |
| PR description | layers touched, new codes, config keys, SemVer class, skipped boxes |
<!-- IF:lowlevel.profile=embedded -->
| Target build | the `cross-<target>` preset builds; the memory report is inside the [memory-and-stack-policy](standards/memory-and-stack-policy.md) budget |
| Timing *(if applicable)* | the Measurement note ([ai-rules](development/ai-rules.md) §6) shows the worst case inside its budget row |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| Latency *(if applicable)* | the Measurement note ([ai-rules](development/ai-rules.md) §6) is in the PR; no tracked benchmark fails the gate of [benchmarking-and-profiling](quality/benchmarking-and-profiling.md) |
<!-- /IF -->

## Anti-patterns

- "Tests in a follow-up PR", `// TODO: add tests`, `DISABLED_` or `TEST_IGNORE()` on a new test.
- CI as the first compile of the change — the local gates never ran.
- A lowered `--fail-under-line`, a new `tsan.supp` line or a bare `NOLINT` to turn the PR green.
- A skipped box without a sentence in the PR description.
- `FetchContent_Declare(… GIT_TAG main)` — a 40-character commit SHA ([build/dependencies.md](build/dependencies.md)).
- A Known deviations row added for a rule the change itself broke — the row records existing reality only.
<!-- IF:lowlevel.profile=embedded -->
- Timing claimed from a host benchmark instead of the target cycle counter.
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- A new limit tested only on accept; a reject asserted by its message text instead of its code.
<!-- /IF -->

## Sources

- gcovr manpage (`--fail-under-line`, `--fail-under-branch`) — https://gcovr.com/en/stable/manpage.html
- ctest(1) — https://cmake.org/cmake/help/latest/manual/ctest.1.html
- google/benchmark sanitizer workflow — https://github.com/google/benchmark/blob/main/.github/workflows/sanitizer.yml
- Clang-Tidy — https://clang.llvm.org/extra/clang-tidy/
- Google FuzzTest — https://github.com/google/fuzztest
- MISRA C:2023 Dir 4.12, dynamic memory (MathWorks reference) — https://www.mathworks.com/help/bugfinder/ref/misrac2023dir4.12.html
- Commission Delegated Regulation (EU) 2017/589 (RTS 6) — https://eur-lex.europa.eu/eli/reg_del/2017/589/oj/eng

See also: [development/ai-rules.md](development/ai-rules.md) ·
[development/documentation.md](development/documentation.md) · [quality/testing.md](quality/testing.md) ·
[examples/feature-example.md](examples/feature-example.md) · [INDEX.md](INDEX.md)

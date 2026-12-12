# AI rules — agent contract

The per-task contract an agent follows in {{PROJECT_NAME}} ("add X", "fix Y", "make Z faster"): reading
order, layer decision, pin check, ban-list grep, test and sanitizer run, measurement note and context sync.
The definition of done is [development/feature-checklist.md](development/feature-checklist.md); every rule
named here lives in the doc it links.

## 0. Pre-flight reading (in order)

| Read | When |
|---|---|
| [INDEX.md](INDEX.md) → [PROJECT_MAP.md](PROJECT_MAP.md) → [feature-checklist](development/feature-checklist.md) | always: the routing row, where things live, the boxes to tick |
| [architecture](architecture/architecture.md) §2–§4 · [project-structure](architecture/project-structure.md) §2–§5 | always: layers, ports, composition root; where each new file goes |
| [language-editions](standards/language-editions.md) §1 · [error-handling](standards/error-handling.md) · [undefined-behaviour-and-integers](standards/undefined-behaviour-and-integers.md) · [buffers-and-strings](standards/buffers-and-strings.md) | always: the pin, the error model and code catalog, integer and buffer rules |
| [memory-and-ownership](standards/memory-and-ownership.md) · [concurrency-and-lockfree](standards/concurrency-and-lockfree.md) · [time-and-clocks](standards/time-and-clocks.md) | new state, allocation, thread, task, ISR, shared datum or timestamp |
| [modular-design-c](standards/modular-design-c.md) · [modular-design-cpp](standards/modular-design-cpp.md) · [api-and-abi](standards/api-and-abi.md) | a new module, port, adapter or public header |
<!-- IF:lowlevel.profile=embedded -->
| [firmware-architecture](architecture/firmware-architecture.md) · [execution-model](architecture/execution-model.md) · [rtos-and-isr-discipline](standards/rtos-and-isr-discipline.md) · [watchdog-and-fault-handling](standards/watchdog-and-fault-handling.md) · [memory-and-stack-policy](standards/memory-and-stack-policy.md) · [timing-and-latency-budgets](standards/timing-and-latency-budgets.md) · [logging-and-tracing](standards/logging-and-tracing.md) · [threat-model-and-parser-hardening](security/threat-model-and-parser-hardening.md) | a driver, ISR, task, priority, stack, tick path, fault path or log line; a parser for radio, network or update input |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| [trading-architecture](architecture/trading-architecture.md) · [thread-and-core-layout](architecture/thread-and-core-layout.md) · [hot-path-discipline](standards/hot-path-discipline.md) · [numerics-and-time](standards/numerics-and-time.md) · [low-latency-logging](standards/low-latency-logging.md) · [order-lifecycle](domain/order-lifecycle.md) · [pre-trade-risk](domain/pre-trade-risk.md) · [market-data](domain/market-data.md) · [protocols-and-sessions](standards/protocols-and-sessions.md) · [simulation-and-replay](standards/simulation-and-replay.md) | anything under `src/hot/`; a thread, ring, price, timestamp or log line; orders, risk, the book, a venue or session, the paper twin, a replay |
<!-- /IF -->

## 1. Place the change

| Role | Layer ([architecture](architecture/architecture.md) §2) | Home |
|---|---|---|
<!-- IF:lowlevel.profile=embedded -->
| driver — a peripheral or device behind a HAL port | `adapters` over `platform` | [firmware-architecture](architecture/firmware-architecture.md) |
| service — sensing, control loop, telemetry, storage policy | `services` | a task of [execution-model](architecture/execution-model.md) |
| app — pin map, clock tree, driver instances, task start | `app` | `libs/board/` and `libs/app/` |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| gateway — venue session, codec use, order mapping; its paper twin | `adapters` | `libs/<venue>_gateway/`, `libs/paper_gateway/` |
| engine — sequencer core, strategy, book, OMS state machine | `services` | [trading-architecture](architecture/trading-architecture.md) |
| risk — pre-trade chain, limits, kill switch | `services`, the only path to a gateway | [pre-trade-risk](domain/pre-trade-risk.md) |
<!-- /IF -->

- Work order: `common`/`ports` → `services` → `adapters` with their host twin → `app` wiring → tests →
  benchmark → docs; one commit per component, in dependency order; never start in `main()` or the board.

HARD RULE: a task that does not fit the allowed edges adds or extends a port, or stops (§8); it never adds
the edge, edits `cmake/layers.cmake` or moves code into a layer that can see the dependency.

## 2. Reuse before creating

| Need | Use | Never |
|---|---|---|
| an expected failure | the module status enum or `app::expected<T, ErrorCode>` with a catalog code | `return -1;`, a `bool` plus `errno`, a second error enum |
| now, a timeout, a timestamp | the clock port ([time-and-clocks](standards/time-and-clocks.md)) | `clock_gettime(`, `std::chrono::*_clock::now(` outside a clock adapter |
| a hand-off between contexts | the existing ring type ([concurrency-and-lockfree](standards/concurrency-and-lockfree.md)) | a new queue, `std::queue` plus a mutex, a polled global flag |
| memory for a new object | the tier named in the module header ([memory-and-ownership](standards/memory-and-ownership.md)) | `malloc(` or `new` in a hot context |
| a configuration value | the typed config struct validated at boot ([architecture](architecture/architecture.md) §4) | `getenv(` or a literal inside a service |
| a log line | the profile's log front end (§0) | `printf(` or `std::cout` on an ISR, tick or hot path |
| a test double | `libs/<component>/tests/fakes/` or a `fake_<capability>` adapter ([project-structure](architecture/project-structure.md) §5) | a double that touches hardware or the network |

HARD RULE: the repository has one code catalog, one `expected` alias header, one clock port, one ring family
and one log front end; the agent greps for the role (`grep -rnE "_status_t|enum class ErrorCode" libs/`)
before adding a type and never adds a parallel version.

## 3. Pin check

- Before the first edit, `grep -nE 'CMAKE_(C|CXX)_STANDARD ' CMakeLists.txt` prints the pin of
  [standards/language-editions.md](standards/language-editions.md) §1 and the last grep of §4 is empty.
- Only what the pin admits is written: a C++20 pin has no `std::print`, a C17 pin has no `nullptr` and no
  `<stdckdint.h>`. Builds go through the committed presets ({{BUILD_SYSTEM}}, {{TOOLCHAIN}}); a pin change,
  an opt-in edition or a compiler-major bump is its own PR with an ADR.

HARD RULE: an agent task never edits the dialect pin, `cmake/compiler_floor.cmake`, a warning or hardening
flag, a sanitizer option, the `.clang-tidy` check list or a gate threshold to make its own change pass.

## 4. Ban-list grep and every-change checks

Run from the repository root before the build; expected: 0 hits in the files the task touched. Rules no grep
can see are boxes of the feature checklist.

```bash
grep -rnE '\b(gets|strcpy|strcat|v?sprintf|strtok|ato[fil]|tmpnam|rand|system|alloca)\(' libs/
grep -rnE '\b(str(n?cpy|n?cat|tok)|v?sn?printf|mem(cpy|move|set)|gets|fopen|getenv)_s\(' libs/
grep -rnE '\bassert\(|<cassert>|<assert\.h>|catch \(\.\.\.\) *\{ *\}' libs/
grep -rnE 'reinterpret_cast<|const_cast<' libs/ | grep -v '// why:'
grep -rnE '\b(setjmp|longjmp)\(|__DATE__|__TIME__|__TIMESTAMP__' libs/
grep -rnE 'NOLINT(NEXTLINE|BEGIN|END)?($|[^(])' libs/ tests/
grep -rnE --include=CMakeLists.txt --include='*.cmake' --include=CMakePresets.json \
  --exclude-dir=build --exclude-dir=external -- '-std=|/std:|_EXTENSIONS[": ]+ON|-Ofast|-ffast-math' .
```

- Owners by line: buffers-and-strings 1–2, error-handling 3, undefined-behaviour-and-integers 4–5,
  [build/cmake.md](build/cmake.md) 5, [quality/static-analysis.md](quality/static-analysis.md) 6,
  language-editions and [build/optimization-flags.md](build/optimization-flags.md) 7.
<!-- IF:lowlevel.profile=embedded -->
- `grep -rnE --exclude-dir=tests '\b(malloc|calloc|realloc|free)\(' libs/` hits only init and `*_create`
  bodies ([standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md));
  `grep -rnE 'IWDG_Refresh\(|wdt_feed\(|esp_task_wdt_reset\(' libs/` hits only the task supervisor
  ([standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md)).
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- `grep -rniE '\b(double|float) +\w*(price|px|qty|notional|amount)' libs/` is empty
  ([standards/numerics-and-time.md](standards/numerics-and-time.md)); files under `src/hot/` also pass the
  grep gate of [standards/hot-path-discipline.md](standards/hot-path-discipline.md).
<!-- /IF -->

HARD RULE: the greps return zero hits in the files a task touched before the PR is opened; a pre-existing hit
elsewhere is listed in the PR description, never fixed silently and never copied.

## 5. Build, tests and sanitizers

```bash
cmake --workflow --preset dev                    # configure, build, unit tests ({{TEST_FRAMEWORK}})
cmake --preset asan-ubsan && cmake --build --preset asan-ubsan && ctest --preset asan-ubsan
cmake --preset tsan && cmake --build --preset tsan && ctest --preset tsan
```

- `dev` and `asan-ubsan` run for every change under `libs/` (embedded: host build, HAL fakes); `tsan` also
  runs when a thread, task, atomic, ring, lock or `// shared:` type changes. Lane options and the per-PR
  fuzz run of a changed parser: [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md).

HARD RULE: a sanitizer report is fixed in the task that caused it; a new suppression-file entry or a disabled
lane is a stop-and-ask case (§8).

## 6. Measurement note (hot paths)

<!-- IF:lowlevel.profile=trading -->
Required for a change under `src/hot/`, to a ring, to a thread's core or to a hot target's flags; "make X
faster" commits the benchmark and its baseline first. Budgets: {{LATENCY_BUDGET_US}} µs p99 tick-to-trade and
the stages of [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md).
<!-- /IF -->
<!-- IF:lowlevel.profile=embedded -->
Required for a change to an ISR, a tick path, a driver transfer path or a task priority, measured on
{{TARGET_MCU}} with the cycle counter against the {{TICK_BUDGET_MS}} ms rows of
[standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md).
<!-- /IF -->
```text
## Measurement            (PR description; method: quality/benchmarking-and-profiling.md)
what    : <benchmark or timing mark> · preset release · <CPU model or board> · <core or clock>
before  : p50 212 ns · p99 540 ns · p99.9 1 210 ns      (embedded: max 18 400 cycles)
after   : p50 198 ns · p99 515 ns · p99.9 1 190 ns      (embedded: max 17 900 cycles)
verdict : <significance test result> · budget row <name> met
```

HARD RULE: a hot-path PR without the Measurement block, or with before and after taken on different machines,
presets or cores, is rejected.

## 7. Context sync (same change)

| Change | Update |
|---|---|
| new doc under `ai-context/` | [INDEX.md](INDEX.md): numbering and a routing row |
| new component, executable, preset, toolchain file or entry point | [PROJECT_MAP.md](PROJECT_MAP.md) |
| pin, library, tool, layer, edge or port decision | ADR `docs/adr/NNNN-<kebab-title>.md` ([documentation](development/documentation.md) §3) |
| rule knowingly left violated | `## Known deviations` row in the owning doc: rule · reality · evidence `file:line` · recommendation |
| rule added or changed | owner doc → §4 of this file → [feature-checklist](development/feature-checklist.md) → INDEX Rules summary and the `CLAUDE.md`/`AGENTS.md` digest (top-10 rules only) |
<!-- IF:lowlevel.profile=embedded -->
| new task, ISR or priority | task catalog in [execution-model](architecture/execution-model.md); budget row in [timing-and-latency-budgets](standards/timing-and-latency-budgets.md) |
| new board, pin or peripheral allocation | `docs/hw/<board>.md` ([documentation](development/documentation.md) §5) |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| new limit, order state, reject code, venue, thread or ring | the catalog in [pre-trade-risk](domain/pre-trade-risk.md), [order-lifecycle](domain/order-lifecycle.md), [protocols-and-sessions](standards/protocols-and-sessions.md) or [thread-and-core-layout](architecture/thread-and-core-layout.md) |
| new operational procedure or alert | a runbook in `docs/runbooks/` ([documentation](development/documentation.md) §5) |
<!-- /IF -->

HARD RULE: a task that changes a contract described in `ai-context/` updates that doc in the same change;
"docs later" is a defect.

## 8. Stop and ask

| Situation | Action |
|---|---|
| the task needs a forbidden edge or breaks a `HARD RULE` | stop; propose the port, the ADR or a Known deviations row |
| the pin, a floor, a flag, a suppression entry or a gate threshold would change | stop; a separate PR with an ADR |
| a key, certificate, token or password value is needed | stop; name the env var or secure-storage slot; never paste a value |
| a new third-party dependency | stop unless pin, lockfile, licence and SBOM input land in the same PR ([dependencies](build/dependencies.md)) |
| a code's number or meaning would change; the docs contradict the code | stop; telemetry and other repositories parse codes; report a contradiction with `file:line` — the code is reality until the doc is fixed |
<!-- IF:lowlevel.profile=embedded -->
| bootloader, flash layout, slot map, signing key or anti-rollback counter | stop; a wrong change bricks fielded devices |
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
| a risk-limit default, the kill-switch path, an OMS transition or a path to a gateway that skips risk | stop; the risk owner approves |
<!-- /IF -->

## Anti-patterns

- Starting in `main()` or the board file before the port and the service exist.
- `#include "stm32h7xx_hal.h"` in a service "to read one pin" — add a port.
- `typedef enum { ERR_TIMEOUT = -2 } err_t;` or `enum class Error` beside the catalog — one catalog.
- `set(CMAKE_CXX_STANDARD 23)`, `-Wno-error`, a bare `// NOLINT` or a `DISABLED_` test to turn CI green.
- A banned call copied "for consistency"; "faster" with no numbers; a rule edited to fit the code.

## Sources

- GCC 15 release notes (C default moved to `gnu23`) — https://gcc.gnu.org/gcc-15/changes.html
- Clang-Tidy (`NOLINT(check)` syntax) — https://clang.llvm.org/extra/clang-tidy/
- libuv sanitizer workflow (separate ASan, UBSan, TSan lanes) — https://github.com/libuv/libuv/blob/v1.x/.github/workflows/sanitizer.yml
- Google Benchmark tools (`compare.py`) — https://github.com/google/benchmark/blob/main/docs/tools.md
- C++ Core Guidelines — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines

See also: [development/feature-checklist.md](development/feature-checklist.md) ·
[development/documentation.md](development/documentation.md) ·
[quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) · [INDEX.md](INDEX.md)

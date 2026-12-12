# Low-Latency Logging

How the trading engine of {{PROJECT_NAME}} writes logs: the asynchronous pipeline, logger choice, drop
policy, levels, correlation fields and the per-order latency line. NOT here: the order record of truth —
the journal ([architecture/trading-architecture.md](architecture/trading-architecture.md)); retention
([standards/regulatory-map.md](standards/regulatory-map.md)); latency stages and their measurement
([standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md)); metrics,
health and log shipping ([operations/trading-operations.md](operations/trading-operations.md)).

## 1. Logger choice

| Library | Version | Hot-path cost per call | Output | Use |
|---|---|---|---|---|
| Quill | v13.0.0 (2026-08-30), C++17 | 6 ns p50 · 8 ns p99 · 9–10 ns p99.9 (1 thread); 8 · 11–17 · 17–18 ns (4 threads) | text or JSON, formatted on the backend; JSON and Prometheus sinks | **default** |
| fmtlog | (unverified) | 6–8 ns | text; one queue per thread | only where already adopted |
| NanoLog (PlatformLab) | (unverified) | ≈ 7 ns median; 80 M lines/s | binary + offline decompressor; Linux, C++17 | binary files at extreme line rates |
| binlog (Morgan Stanley) | (unverified) | 8–34 ns integers, 38 ns strings | binary structured; `bread` decoder, `brecovery` reads lines out of a core dump; C++14 | binary files + crash recovery |
| spdlog async | 1.17.0 (2026-01-04) | 143–296 ns p50/p90 (1 thread); 614 ns p90 (4 threads) | mutex/condvar thread pool; no JSON sink | `tools/` only — never linked into the engine |

- One logger per engine binary, chosen in an ADR (`docs/adr/`) and recorded in PROJECT_MAP. "Binary" is the
  frontend contract — raw argument bytes enter the queue, formatting runs off the hot core; binary FILES
  are optional, and their decoder is archived with every release at the same version.
<!-- IF:lowlevel.language=c -->
- No catalog library is C: C engines log through `<app/common/log.h>` (§5) on the C11 SPSC ring of
  [examples/spsc-ring-buffer.md](examples/spsc-ring-buffer.md); mixed repos forward it to the C++ logger.
<!-- /IF -->

## 2. Pipeline

HARD RULE: an engine thread logs only through the asynchronous frontend — the call copies its arguments into
the thread's own SPSC queue and returns; formatting, file IO, rotation and flushing run on the backend thread.
`printf(`, `fprintf(`, `puts(`, `std::cout`, `std::cerr`, `syslog(` and `spdlog::` never appear under `libs/`.

| Rule | Value |
|---|---|
| Queues | one SPSC queue per producer thread, allocated by `attach_thread()` before the thread's run loop — a first log call never allocates |
| Backend | one thread per process, pinned to a housekeeping core of the thread table in [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md); never on an isolated core |
| Frontend budget | ≤ 20 ns p99 per call on the production host, measured by `tests/bench/common/log_frontend_bench.cpp` in the CI `bench` job |
| Queue capacity | `next_pow2(peak bytes/s × longest backend stall × 2)` ([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)), the calculation beside the constant |
| Sinks and files | local files only, one per process and trading date, first record `LOG_OPEN` (§4) — JSON lines in production or the chosen binary format; console in dev presets; the backend never opens a socket |
| Backend health | the backend exports its last drain time; 1 s without a drain raises an alert (kit default) |
| Shutdown | `stop()` drains every queue before `main` returns; the fatal path calls `panic_flush()` (§5) |

## 3. Drop policy

| Producer | Queue | When full |
|---|---|---|
| hot thread — market data, strategy, OMS, risk, gateway | bounded, dropping (Quill `BoundedDropping`) | the line is dropped and counted; the call stays in budget |
| cold thread — boot, config, control commands, housekeeping | bounded, blocking | the caller waits for the backend |

HARD RULE: a log call on a hot thread never blocks and never allocates — hot threads use bounded dropping
queues; blocking and unbounded queue types are for cold threads only.

HARD RULE: the logger may drop, the journal may not. Order requests, risk decisions, venue messages, fills,
limit changes and kills are journaled events
([architecture/trading-architecture.md](architecture/trading-architecture.md)); a log line is never their
only copy, and no decision, reconciliation or report reads the log.

- Drops are counted per thread (`<svc>_log_dropped_total{thread}`); while they occur the backend writes one
  WRN `LOG_DROPPED` line per thread per second. Target 0 per session — a non-zero total is a regression.
- Rejected option: an unbounded queue "with alerting on growth" — growth allocates on the hot thread.

## 4. What is logged

HARD RULE: no log call runs per market-data message, book update or strategy evaluation — market data
reaches the log only as `MARKET_STATS`, one line per feed every 10 s.

| Event | Level | Fields after the correlation fields (§5) | Emitted by |
|---|---|---|---|
| `LOG_OPEN` | INF | `build_id`, `version`, `config_hash`, `mode` (`live`/`paper`/`sim`/`replay`), `trading_date`, `logger`, `decoder` | backend, first line of each file |
| `ORDER_STATE` | INF; WRN when `to=Rejected`; ERR for an illegal transition | `from`, `to`, `code` | OMS, every transition ([domain/order-lifecycle.md](domain/order-lifecycle.md)) |
| `RISK_CHECK` | INF pass; WRN reject | `result`, `code` | risk chain, once per request |
| `ORDER_SENT` | INF | `session_id`, `seq` | gateway, after encode |
| `ORDER_FILL` | INF | `exec_id`, `last_px`, `last_qty`, `cum_qty`, `leaves_qty` | OMS |
| `ORDER_LATENCY` | INF | §6 | OMS, once per order |
| `KILL_SWITCH` · `LIMIT_CHANGED` | ERR · WRN | `scope`, `trigger`, `open_orders` · `limit`, `old`, `new`, `by` | risk |
| `SESSION_STATE` | INF; ERR when lost with open orders | `session_id`, `state`, `seq_in`, `seq_out` | gateway |
| `MARKET_STATS` | INF, every 10 s | `feed`, `msgs`, `gaps`, `book_invalid`, `ring_overflows` | market-data thread |
| `SLOW_OP` | WRN | `stage`, `ns` — thresholds per stage in [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md) | any engine thread |
| `LOG_DROPPED` | WRN | `thread`, `count` | backend |

| Level | Logs | Release build |
|---|---|---|
| ERR | action needed: journal write failed, illegal OMS transition, session lost with open orders, `EXPECT` failure | on |
| WRN | degraded or self-recovered: risk reject, reconnect attempt, `SLOW_OP`, dropped lines, clock offset beyond its tier | on |
| INF | lifecycle facts: the events above, strategy state changes, logon and logout, configuration applied | on |
| DBG | developer detail: rule evaluation, sampled book state | compiled out |

- A call site repeating a WRN or ERR condition writes ≤ 1 line/s and adds `suppressed=<n>` to its next line.
- ERR/WRN lines carry the error code as `code=` ([standards/error-handling.md](standards/error-handling.md)).

## 5. Record contract

A record is `ts` (UTC ns, stamped by the frontend), `level`, `thread`, `category` (`ORDER`, `RISK`,
`MARKET`, `SESSION`, `STRATEGY`, `SYSTEM`), `event` and `key=value` fields; the JSON sink writes the same
keys as members. Every event and its fields are listed in `docs/observability/log-events.md`; no event name
equals an error-code name (a unit test walks both catalogs).

HARD RULE: every record written while handling an order carries `order_id`, `cl_ord_id` and `algo_id`;
session and venue records carry `session_id` and `seq`. Order-path code logs through the order-scoped
entry point — `APP_LOG_ORD_*` (C++) or a record with `order_id` set (C).

- Arguments are copied by value: integers, enums, fixed-point mantissas (the backend applies the
  instrument exponent) and instrument codes ≤ 32 bytes — never a pointer or reference into engine state
  (the backend formats later), never a string built for the call.
- Timestamps order lines; the difference of two log timestamps is never a latency figure
  ([standards/time-and-clocks.md](standards/time-and-clocks.md)).

HARD RULE: no record carries a credential — password, API key, session token, FIX `Password(554)` or a
logon signature in `RawData(96)`; log the key id. Session message dumps mask those fields in the codec.

<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/common/include/app/common/log.hpp — the only logging entry point of product code
#pragma once
#include <cstdint>
namespace app::log {
struct Config;                     // sinks, directory, backend CPU, per-thread queue bytes
// order_id: internal id · cl_ord_id: id sent to the venue · algo_id: strategy — copied into each record
struct OrderCtx { std::uint64_t order_id; std::uint64_t cl_ord_id; std::uint32_t algo_id; };
void init(const Config& cfg);      // cold: sinks + backend thread on its housekeeping core
void attach_thread();              // cold: allocates the calling thread's bounded queue
void stop();                       // cold: drains every queue, joins the backend
void panic_flush() noexcept;       // fatal path only: EXPECT failure, terminate handler
std::uint64_t dropped() noexcept;  // lines dropped since start, all threads
}  // namespace app::log
// APP_LOG_{ERR,WRN,INF,DBG}(category, "EVENT", "k1={} k2={}", v1, v2)
// APP_LOG_ORD_{ERR,WRN,INF,DBG}(order_ctx, "EVENT", "k1={}", v1)  -> prepends order_id cl_ord_id algo_id
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* libs/common/include/app/common/log.h — fixed-size binary records, formatted by the backend */
#include <stdbool.h>
#include <stdint.h>
typedef struct {
    int64_t  ts_ns;       /* UTC ns, stamped by app_log_push() */
    uint64_t order_id;    /* 0 = not order-scoped */
    uint64_t cl_ord_id;
    uint32_t algo_id;
    uint16_t event;       /* app_log_event_t — name and field names in docs/observability/log-events.md */
    uint8_t  level;       /* APP_LOG_LEVEL_ERR (1) … APP_LOG_LEVEL_DBG (4) */
    uint8_t  nargs;       /* <= 4 */
    int64_t  args[4];     /* integers and fixed-point mantissas only */
} app_log_rec_t;
_Static_assert(sizeof(app_log_rec_t) == 64, "one record per cache line");
bool app_log_push(app_log_rec_t* rec);  /* never blocks; false = dropped and counted */
uint64_t app_log_dropped(void);
void app_log_panic(void);               /* fatal path only: drains every ring synchronously */
```
<!-- /IF -->

## 6. Per-order latency line

HARD RULE: `ORDER_LATENCY` is a versioned contract — exactly one line per recorded order, written at the
first venue response, a gateway `kLocalReject` or a risk denial; its key set changes only with a `schema`
bump, and every parser reads `schema` first.

- Keys: the correlation fields, `venue`, then the stage durations of the per-order latency record in
  integer ns (`-1` = stage never reached); what each stage measures:
  [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md). Example, one
  physical line in the file, wrapped here:

```text
2026-09-28T13:30:00.000051307Z INF ORDER ORDER_LATENCY schema=1 order_id=7340032 cl_ord_id=90412
    algo_id=12 venue={{EXCHANGE}} risk_ns=412 gateway_ns=1830 venue_rtt_ns=48211 total_ns=51307
```

## Anti-patterns

- `printf(` / `fprintf(stderr` / `std::cout` / `spdlog::` under `libs/` — `APP_LOG_*` through the facade.
- `#include <quill/` (or the chosen logger) outside `libs/common/src/log/` — one facade, one swap point.
- A log call in `on_tick`, `on_book`, a feed decoder or a book-update loop — `MARKET_STATS` every 10 s.
- `APP_LOG_INF(…, std::format(` / `std::to_string(` / `fmt::format(` — pass raw values; the backend formats.
- `px.to_double()` or any `double` conversion of a price for a log line — log the mantissa.
- `flush` or `panic_flush()` called under `src/hot/` — the backend drains; `panic_flush()` is fatal-path only.
- `UnboundedBlocking` / `UnboundedDropping` / `BoundedBlocking` queues on an engine thread — bounded dropping.
- Latency from two log timestamps, or an `ORDER_LATENCY` key changed without a `schema` bump — §6.
- `password=`, `api_key=`, an unmasked `RawData(96)` in a log line or session dump — the key id.
- A reconciliation, report or alert that parses the log instead of reading the journal.

## Sources

- Quill (v13.0.0 README and benchmarks) — https://github.com/odygrd/quill
- O. Georgoudis, Quill vs spdlog for low-latency applications — https://dev.to/odygrd/quill-vs-spdlog-which-c-logger-is-better-for-low-latency-applications-408
- PlatformLab NanoLog — https://github.com/PlatformLab/NanoLog · Morgan Stanley binlog — https://github.com/morganstanley/binlog
- spdlog (1.17.0, async thread pool) — https://github.com/gabime/spdlog
- C/C++ logger benchmark, fmtlog included (secondary) — https://github.com/MuggleWei/cc_log_benchmark

See also: [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) ·
[standards/hot-path-discipline.md](standards/hot-path-discipline.md) ·
[standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[operations/trading-operations.md](operations/trading-operations.md)

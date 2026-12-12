# Latency Budget and Measurement

The tick-to-trade budget of a trading repo: latency classes, measurement points and their clocks, the stage
split, the per-order latency record, and the gates and alarms that hold the budget. NOT benchmark mechanics
or HdrHistogram set-up ([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)),
clock sources ([standards/time-and-clocks.md](standards/time-and-clocks.md)) or host tuning
([operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md)).

## 1. Latency class

| `lowlevel.latency_class` | Wire-to-wire tick-to-trade p50 / p99 / p99.9 | Budget (µs, p99) | Stack | Slow-op threshold, any stage |
|---|---|---|---|---|
| `ultra` | ≤ 2 µs / ≤ 5 µs / ≤ 20 µs | 5 | kernel bypass, isolated cores, PTP with hardware timestamps — all mandatory | 50 µs |
| `low` (default) | ≤ 10 µs / ≤ 50 µs / ≤ 200 µs | 50 | kernel sockets with busy poll, or bypass; pinned cores, isolation recommended | 500 µs |
| `standard` | ≤ 100 µs / ≤ 1 ms / ≤ 5 ms | 1000 | plain sockets | 50 ms |

This repo: {{LATENCY_BUDGET_US}} µs p99 tick-to-trade.

- The p99 column is binding; the p50 and p99.9 targets and the slow-op thresholds are kit defaults.
- Reference points: the software wire-to-wire floor is ≈ 2–2.5 µs, FPGA paths reach sub-µs to tens of ns
  (2024), and the kernel network stack tops out near 1 M packets/s — the bypass decision:
  [operations/network-and-nic.md](operations/network-and-nic.md). The class sets the budget, not the
  regulation: the clock tier follows the HFT test of [standards/numerics-and-time.md](standards/numerics-and-time.md).

HARD RULE: PROJECT_MAP.md declares `lowlevel.latency_class` and the p99 budget (5, 50 or 1000 µs); changing
either is an ADR ([development/documentation.md](development/documentation.md)) that carries the `latency`
job result before and after.

## 2. Measurement points

| Point | Event | Clock | Stamped by |
|---|---|---|---|
| T0 | last byte of the triggering packet on the wire (EOF in) | capture clock: tap or NIC hardware | capture device or NIC |
| T1 | the receive call returned — the capture stamp | monotonic | `md_<feed>` |
| T2 | message decoded and applied to the book | monotonic | `engine` |
| T3 | strategy emitted the order request | monotonic | `engine` |
| T4 | risk chain accepted | monotonic | `engine` |
| T5 | send call returned (encode and send done) | monotonic | `gw_<venue>` |
| T6 | last byte of the order packet on the wire (EOF out) | the capture clock of T0 | capture device or NIC |
| T7 | first venue response captured | monotonic | `gw_<venue>` |

| Metric | Points | Use |
|---|---|---|
| tick-to-trade | T6 − T0 | the class budget; the `latency` job |
| software tick-to-trade | T5 − T1 | production monitoring, stage regressions |
| tick-to-decision | T3 − T1 | strategy cost, budgeted separately because published tick-to-trade figures often exclude it |
| `risk_ns` · `gateway_ns` · `venue_rtt_ns` · `total_ns` | T4 − T3 · T5 − T4 · T7 − T5 · T7 − T1 | the per-order record (§4) and its `ORDER_LATENCY` line |

- Each point is stamped once, by the thread in the table, through the clock adapter bound as a template
  argument; stage deltas under 100 ns (`ultra`) read the gated TSC source of
  [standards/time-and-clocks.md](standards/time-and-clocks.md) (≈ 10 ns per `rdtscp`), other classes the
  vDSO `CLOCK_MONOTONIC` (≈ 25 ns). Stamps travel in ring slots and never enter the journal.
- T0 and T6 come from one capture clock: a tap into a hardware-timestamping capture card or switch on both
  links, or the PHC of the one NIC that carries both.
<!-- IF:lowlevel.latency_class=ultra -->
- Production keeps NIC RX and TX hardware timestamps on (`SO_TIMESTAMPING` or the bypass API,
  [operations/network-and-nic.md](operations/network-and-nic.md)) and reports T6 − T0 per order.
<!-- /IF -->
<!-- IF:lowlevel.latency_class in (low, standard) -->
- Production reports software tick-to-trade (T5 − T1); T6 − T0 comes from the `latency` job's replay (§5).
<!-- /IF -->

HARD RULE: a class is judged by T6 − T0 from one capture clock; software stamps (T1–T5) never stand in for
it, and stamps of two NIC clocks are never subtracted.

## 3. Stage budget

| Stage | Interval | Share of the p99 budget | `ultra` reference |
|---|---|---|---|
| decode and book update | T1 → T2 | 20 % | 200 ns + 200 ns |
| strategy | T2 → T3 | 25 % | 500 ns |
| risk chain | T3 → T4 | 15 % | 300 ns |
| encode and send | T4 → T5 | 15 % | 300 ns |
| NIC, kernel and wire | T0 → T1 and T5 → T6 | 25 % reserve | — |

- The shares are the kit default derived from the `ultra` reference split (1.5 µs of stages inside a 2 µs
  p50); a project moves share between stages only by editing this table in an ADR, keeping the sum at 100 %.
- The `latency` job reports each stage's p99 against its share; a stage over its share needs a line of
  explanation in the PR even when the total passes.
- A stage whose duration exceeds the class's slow-op threshold (§1) produces one `SLOW_OP` line (`stage`,
  `ns`) from the thread that closes the stage, through an `APP_COLD` call
  ([standards/hot-path-discipline.md](standards/hot-path-discipline.md) §4).

HARD RULE: every stage of the path has a row in this table; a stage added to the path — a new check, a new
hop — lands with its row in the same PR.

## 4. Per-order latency record

<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/common/include/app/common/order_latency.hpp — one per order, completed by the OMS on `engine`
#include <cstdint>
#include <type_traits>
#include <app/common/cacheline.hpp>  // app::kCacheLine
#include <app/common/time.hpp>       // app::MonoTime
namespace app {
struct OrderLatency {
    std::uint64_t order_id;     // internal id (domain/order-lifecycle.md)
    std::uint64_t trigger_seq;  // sequence number of the event that triggered the order
    MonoTime t1_capture;        // T1 of the trigger
    MonoTime t3_decision;
    MonoTime t4_risk;
    MonoTime t5_sent;
    MonoTime t7_response;       // 0 while no venue response
    std::uint32_t venue_id;
    std::uint32_t closed_by;    // kVenueAck, kVenueReject, kLocalReject (gateway), kRiskDenied
};
static_assert(sizeof(OrderLatency) <= kCacheLine);
static_assert(std::is_trivially_copyable_v<OrderLatency>);
}  // namespace app
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* libs/common/include/app/common/order_latency.h — one per order, completed by the OMS on `engine` */
#include <stdint.h>
#include <app/common/cacheline.h>  /* APP_CACHE_LINE */
#include <app/common/time.h>       /* app_mono_time_t */
typedef struct {
    uint64_t order_id;
    uint64_t trigger_seq;
    app_mono_time_t t1_capture;
    app_mono_time_t t3_decision;
    app_mono_time_t t4_risk;
    app_mono_time_t t5_sent;
    app_mono_time_t t7_response;  /* 0 while no venue response */
    uint32_t venue_id;
    uint32_t closed_by;           /* ORDER_LATENCY_VENUE_ACK, _VENUE_REJECT, _LOCAL_REJECT, _RISK_DENIED */
} app_order_latency_t;
_Static_assert(sizeof(app_order_latency_t) <= APP_CACHE_LINE, "one cache line");
```
<!-- /IF -->

- The request carries T1 and T3, risk adds T4; `gw_<venue>` stamps T5 and T7 and returns them with the
  venue event; the OMS keeps the record in the order's slot.
- At the `ORDER_LATENCY` trigger — the first venue response, a gateway `kLocalReject` or a risk denial
  ([standards/low-latency-logging.md](standards/low-latency-logging.md) §6) — the OMS logs the line and
  pushes it into `out` ([architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) §3);
  a stage never reached keeps a 0 stamp and appears as `-1` on the line.
- The `out` thread derives the durations, records each into its HdrHistogram
  ([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) §3) and writes interval
  histograms every 1 s in the HdrHistogram log format; only durations leave the process — never raw
  monotonic stamps.
- Per-tick stages (T1 → T2, and T2 → T3 for ticks that send nothing) go into `engine`'s own histograms,
  swapped once per second for a preallocated spare and handed over through the `out` ring; no thread reads
  a histogram another thread is writing.

HARD RULE: every order the OMS records produces exactly one `OrderLatency` record of integer-ns monotonic
stamps; millisecond or floating-point latency fields are forbidden.

## 5. Gates and alarms

| Gate | Where | Rule |
|---|---|---|
| component benchmarks | `bench` job, merge | fails at > 5 % slower with p < 0.05 ([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) §5) |
| `latency` job | merge, `bench` runner ([quality/ci-pipeline.md](quality/ci-pipeline.md)) | fails when T6 − T0 p99 > {{LATENCY_BUDGET_US}} µs, p99.9 > 2 × {{LATENCY_BUDGET_US}} µs, or p99 is > 5 % above the last green `main` result |
| hot-flag cost record | `docs/perf/flag-costs.md` ([build/warnings-and-hardening.md](build/warnings-and-hardening.md)) | the median p99 of ≥ 5 `latency` runs per side, with and without the flag |
| slow operation | production, any stage | one `SLOW_OP` line (§3) |
| page | production | software tick-to-trade p99.9 > 2 × {{LATENCY_BUDGET_US}} µs for 60 s pages the operator ([operations/trading-operations.md](operations/trading-operations.md)) |

- The `latency` job replays `tests/latency/<venue>.pcap`, a recorded production session, at its recorded
  inter-arrival times through the release build; the replay host also plays the venue and acks every order.
  The replay is open-loop, so values are recorded raw (coordinated omission:
  [quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) §3).
- A run holds ≥ 100 000 tick-to-trade samples (kit heuristic: ≥ 100 beyond the p99.9) and reports the class,
  p50/p90/p99/p99.9/max, the sample count, the host and the capture id; its artifacts are `latency.json`
  and the interval log, and the last green `main` result is the baseline. The same run executes the §3
  proofs of [standards/hot-path-discipline.md](standards/hot-path-discipline.md).

HARD RULE: a trading repo merges only on a green `latency` job; a budget miss is fixed, or the budget changes
by ADR (§1) — it is never waived in a PR.

## Anti-patterns

- `double latency_ms`, `RiskMs`-style millisecond fields — integer-ns `MonoTime` stamps.
- A mean or average in a latency report or dashboard — p50 to max with the sample count.
- T6 − T0 from two NICs' clocks; T1 taken after decode or on the consumer thread.
- A monotonic stamp written to the journal, the output journal or a log line — durations only.
- A tick-to-trade figure without its class, capture id and host.
- A laptop or shared-runner replay compared with the `bench` baseline.
- The budget raised in PROJECT_MAP.md without an ADR; a stage silently eating the reserve — edit §3.

## Sources

- Databento, Tick-to-trade latency — https://databento.com/microstructure/tick-to-trade · What is kernel bypass — https://databento.com/microstructure/kernel-bypass
- HdrHistogram — https://github.com/HdrHistogram/HdrHistogram · HdrHistogram_c — https://github.com/HdrHistogram/HdrHistogram_c
- LMAX, Disruptor technical paper — https://lmax-exchange.github.io/disruptor/disruptor.html
- C. Cook, When a Microsecond Is an Eternity (CppCon 2017) — https://github.com/CppCon/CppCon2017/blob/master/Presentations/When%20a%20Microsecond%20Is%20an%20Eternity/When%20a%20Microsecond%20Is%20an%20Eternity%20-%20Carl%20Cook%20-%20CppCon%202017.pdf
- D. Gross, When Nanoseconds Matter (CppCon 2024) — https://cppcon.org/2024-keynote-david-gross/ · Exegy, ultra-low latency infrastructure — https://www.exegy.com/ultra-low-latency-infrastructure/
- linuxptp, ptp4l — https://linuxptp.nwtime.org/documentation/ptp4l/ · socket(7), `SO_TIMESTAMPING` — https://man7.org/linux/man-pages/man7/socket.7.html
- AWS, trading-latency-benchmark OS tuning reference — https://github.com/aws-samples/trading-latency-benchmark/blob/main/assets/blog/tick_to_trade_latency_part_2_os_tuning_reference.md

See also: [quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) ·
[standards/time-and-clocks.md](standards/time-and-clocks.md) ·
[standards/hot-path-discipline.md](standards/hot-path-discipline.md) ·
[standards/low-latency-logging.md](standards/low-latency-logging.md) ·
[architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md)

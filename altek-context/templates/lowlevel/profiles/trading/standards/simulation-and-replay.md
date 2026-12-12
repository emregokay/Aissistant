# Simulation and Replay

How {{PROJECT_NAME}} trades without a live venue: the paper gateway (the exchange simulator), its latency
and queue models, replay from the journal, parity and look-ahead rules, conformance and stress runs. NOT
here: the journal, sequencing and determinism rules of the core
([architecture/trading-architecture.md](architecture/trading-architecture.md)); adapter binding
([architecture/architecture.md](architecture/architecture.md)); test doubles
([quality/testing.md](quality/testing.md)).

## 1. Modes

| Mode | Market data in | `gateway` binding | `clock` binding | Used for |
|---|---|---|---|---|
| `live` | venue feed ({{FEED_PROTOCOL}}) | `<venue>_gateway` ({{ORDER_PROTOCOL}}) | `mono_clock` | production |
| `paper` | venue feed, live | `paper_gateway` | `mono_clock` | forward test on live data before any live order |
| `sim` | recorded MBO/MBP data or the market events of a journal | `paper_gateway` | `replay_clock` | backtest, parity, stress, PGO training runs |
| `replay` | a recorded journal, every inbound event | `replay_gateway` — compares outbound requests with the journaled ones, sends nothing | `replay_clock` | determinism check, incident analysis |

- One binary for every mode: the composition root binds the adapters once at boot; strategy, risk and OMS
  code is identical in all four. Clock adapters: [standards/time-and-clocks.md](standards/time-and-clocks.md).

HARD RULE: `paper_gateway` and `replay_gateway` implement the `gateway` port and return the same `VENUE_*`
codes as the live adapters; strategies, risk and the OMS never branch on the mode — `venue.kind()` exists
for reports only.

HARD RULE: a non-live mode never reaches a production venue — boot validation fails when `mode != live`
and the configuration names a production order-entry endpoint or order-entry credential.

- Paper and sim orders pass the same risk chain, throttles and self-trade-prevention settings as live
  orders ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)).
- Paper and sim sessions use their own session ids and client-order-id prefix; every output (`LOG_OPEN`,
  run header, reports) carries `mode`, and no non-live record enters the live record store.
- Every `sim` and `replay` run writes a run header: build id, config hash, dataset id and SHA-256, model
  versions, PRNG seed, tie rule. Stochastic models draw only from a PRNG seeded by the run config, so a
  run repeats exactly.

## 2. Paper gateway

- Venue rules come from the live adapter's `ports::VenueCaps` — TIF mask, STP modes, message limits
  ([standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) §2); tick and lot sizes and
  price bands come from the instrument reference data, as in live (§5); a violation returns the code the
  live path would return.
- Responses are asynchronous: acks, fills and cancels arrive as inbound events on a later poll, after the
  modelled latency (§3) — never from inside `send()`.
- In `sim`, one driver merges recorded market events and the gateway's scheduled responses into one stream
  ordered by (event time, sequence); equal times deliver exchange events first (kit default).
- Fees and rebates follow the venue schedule, rounded per
  [standards/numerics-and-time.md](standards/numerics-and-time.md).
- The virtual account (starting cash, positions) comes from config; the gateway holds venue-side state
  only (resting orders, virtual balance) — engine positions come from fills, as in live.

| Order | Fills (kit default: conservative) |
|---|---|
| marketable | against the opposite side of the current book, level by level, up to the displayed quantity; the rest follows its TIF (IOC cancels, day and GTC rest) |
| passive, L3 (MBO) data | once the quantity ahead of it at its price has traded or cancelled — exact queue position |
| passive, L2 (MBP) data | by the probability queue model (§3) |
| passive, L1 data only | only on a trade strictly through its price; an L1 run never gates a passive strategy (§5) |

HARD RULE: the fill model never fills more than the displayed quantity, never fills a passive order before
the quantity ahead of it is gone, and never fills at a price the market data did not quote or trade.

## 3. Latency and queue models

| Model | Adds | Default | Calibrated from |
|---|---|---|---|
| Feed latency | exchange stamp → local receipt | measured `ts_recv − ts_exchange` per feed | recorded data carrying both stamps |
| Order-entry latency | local send → exchange | measured per venue session and time of day | per-order latency records of the last 20 trading days (kit default); the ack's exchange timestamp splits the round trip |
| Response latency | exchange → local ack or fill | as order entry | as order entry |
| Queue position | our place in the level's FIFO | L3: exact; L2: probability model; none: advance only on trades at our price | backtest fills against live fills of the same strategy and period |

- The three latencies are applied separately — never one round-trip constant — and their defaults are
  measured, never guessed; order latency is an interpolated time series (HftBacktest `IntpOrderLatency`).
- Too few live orders to calibrate: send unexecutable probe orders at a fixed cadence — inside the price
  collar, never marketable, cancelled on ack. Probes are real orders: they pass risk and count toward
  message limits and the order-to-trade ratio ([standards/regulatory-map.md](standards/regulatory-map.md)).
- The latency samples and model versions are stored with every run; a run without them is not evidence.

<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/paper_gateway/include/app/paper_gateway/models.hpp — plug-in points of the exchange simulator
#pragma once
#include <concepts>
#include <cstdint>

namespace app::paper_gateway {
struct QueueEvent {                // one book change at a price level holding our order
    std::int64_t px;               // price mantissa
    std::int64_t traded_qty;       // traded at px in this event; 0 = add or cancel only
    std::int64_t level_qty_after;  // displayed quantity at px after the event
};
template <typename M>
concept LatencyModel = requires(M& m, std::int64_t ts_ns) {
    { m.feed_ns(ts_ns) } noexcept -> std::same_as<std::int64_t>;      // exchange stamp -> receipt
    { m.entry_ns(ts_ns) } noexcept -> std::same_as<std::int64_t>;     // local send -> exchange
    { m.response_ns(ts_ns) } noexcept -> std::same_as<std::int64_t>;  // exchange -> local
};
template <typename Q>
concept QueueModel = requires(Q& q, std::int64_t qty_ahead, const QueueEvent& ev) {
    { q.on_join(qty_ahead) } noexcept;                          // our order joins the level's tail
    { q.on_event(ev) } noexcept -> std::same_as<std::int64_t>;  // our quantity filled by ev
};
}  // namespace app::paper_gateway
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* libs/paper_gateway/include/app/paper_gateway/models.h — plug-in points of the exchange simulator */
#include <stdint.h>

typedef struct {
    int64_t px;               /* price mantissa */
    int64_t traded_qty;       /* traded at px in this event; 0 = add or cancel only */
    int64_t level_qty_after;  /* displayed quantity at px after the event */
} paper_gateway_queue_event_t;

typedef struct paper_gateway_latency_ops {
    int64_t (*feed_ns)(void* ctx, int64_t ts_ns);      /* exchange stamp -> receipt */
    int64_t (*entry_ns)(void* ctx, int64_t ts_ns);     /* local send -> exchange */
    int64_t (*response_ns)(void* ctx, int64_t ts_ns);  /* exchange -> local */
} paper_gateway_latency_ops_t;
typedef struct paper_gateway_queue_ops {
    void (*on_join)(void* ctx, int64_t qty_ahead);
    int64_t (*on_event)(void* ctx, const paper_gateway_queue_event_t* ev);  /* our filled quantity */
} paper_gateway_queue_ops_t;
```
<!-- /IF -->

## 4. Replay from the journal

HARD RULE: replaying a production journal with the build and configuration recorded in its header
reproduces the journaled outbound requests bit-for-bit; the first divergent sequence number fails the run.

- CI `replay` job ([quality/ci-pipeline.md](quality/ci-pipeline.md)): each golden journal in `tests/replay/`
  is replayed twice; both runs yield the stored snapshot hash and the journaled outbound stream.
- Golden journals come from paper or production sessions, credentials removed, stored with their expected
  hashes and recording build id; a journal-format change migrates or re-records them in the same PR.
- A replay with a newer build is a what-if run: reported with both build ids, never determinism evidence.
- Speeds: unpaced for CI; paced at 1× event time for soak runs.
- Replay binds `replay_clock`; what makes the core replayable (no clock reads, randomness or IO; timers as
  journaled events) is owned by [architecture/trading-architecture.md](architecture/trading-architecture.md).

## 5. Backtest ↔ live parity and look-ahead

HARD RULE: strategy code sees an event only at its receive time — in `sim`, `ts_exchange` plus the modelled
feed latency — and reads data only through point-in-time (as-of) access; indexing ahead (`close[t + 1]`) or
statistics over data later than the event time are look-ahead defects.

- Parity is structural: the same strategy code, event order and event-loop time in every mode; a strategy
  that needs a sim-only code path is rejected.
- A bar is visible at its close time plus feed latency, never at its open.
- Reference data — tick and lot sizes, constituents, listings, corporate actions — is versioned by
  effective date and read as of event time; backtest universes include delisted instruments.
- Precomputed features carry `as_of` and `window_end`; a row with `window_end > as_of` fails the data check.
- Look-ahead test in CI (temporal non-interference): run `sim` on a dataset and on the same dataset cut
  at time T; every decision stamped ≤ T must be identical in both runs.
- Parity report per strategy and session (sim vs paper vs live): passive fill ratio, time-to-fill
  distribution, slippage against arrival mid, latency percentiles. Tolerances live in the strategy config
  (kit defaults: fill ratio within ±10 % relative, median slippage within 1 tick).
- Promotion to live: `replay` green, `sim` over the last 20 trading days and `paper` for ≥ 5 trading days
  with the parity report inside tolerance (kit defaults); the change record links this evidence
  ([standards/regulatory-map.md](standards/regulatory-map.md) §5).

## 6. Conformance and stress runs

- Conformance: in each venue's test environment before the first connection, after every venue system
  change and before every material algorithm change; the record (date, venue, build id, scenarios,
  result) is kept as change evidence.
- Stress: at ≥ 2 × the highest message and trade volume of the last 6 months, outside production, at least
  every 12 months — the peak session's journal replayed in `sim` compressed to ≥ 2 × its rate. Pass: no
  order event dropped; risk and kill timings within [domain/pre-trade-risk.md](domain/pre-trade-risk.md).

## Anti-patterns

- `if (mode == Mode::Paper)` / `#ifdef SIM` in strategy, risk or OMS code — bind adapters at the root.
- A paper gateway that fills at mid, at the last trade for any size, or synchronously inside `send()`.
- One round-trip constant (`latency_ns = 100000`) — three measured, calibrated latency series.
- `close[t + 1]`, `shift(-1)`, whole-day normalisation of features — as-of reads.
- Reference data without effective dates; a 2019 backtest over today's listings (survivorship bias).
- A golden hash regenerated beside an engine change without a stated reason; a "pass" from a newer build.
- Probe orders that bypass the risk chain or are left out of message counts.
- A paper or sim config that contains a production order-entry endpoint or credential.

## Sources

- HftBacktest documentation (queue models) — https://hftbacktest.readthedocs.io/ · latency models — https://hftbacktest.readthedocs.io/en/v1.8.4/latency_models.html
- NautilusTrader README (backtest/live parity) — https://github.com/nautechsystems/nautilus_trader · Strategies — https://nautilustrader.io/docs/latest/concepts/strategies/
- X. Fonseca, Look-Ahead-Freedom as Temporal Non-Interference (2026) — https://arxiv.org/abs/2607.04958
- Aeron Cluster, replicated state machines — https://aeron.io/docs/cluster-quickstart/replicated-state-machines/ · replication in practice — https://aeron.io/other/state-machine-replication-trading-systems/
- Commission Delegated Regulation (EU) 2017/589 (RTS 6) — https://eur-lex.europa.eu/eli/reg_del/2017/589/oj/eng
- ESMA Supervisory Briefing on Algorithmic Trading (2026-02-26) — https://www.esma.europa.eu/sites/default/files/2026-02/ESMA74-1505669079-10311_Supervisory_Briefing_on_Algorithmic_Trading_in_the_EU.pdf

See also: [architecture/trading-architecture.md](architecture/trading-architecture.md) ·
[standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) ·
[standards/regulatory-map.md](standards/regulatory-map.md) · [quality/testing.md](quality/testing.md) ·
[examples/feature-example.md](examples/feature-example.md)

# Trading Architecture

How the trading engine of {{PROJECT_NAME}} is cut into parts and why it replays: sequencer, journal,
determinism, boundaries, the single order path, paper and replay, journal replication and the send lease.
NOT here: layers and the composition root ([architecture/architecture.md](architecture/architecture.md)),
threads and rings ([architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md)), order
states ([domain/order-lifecycle.md](domain/order-lifecycle.md)).

## 1. Parts and the order path

| Part | Component (`ARCH_LAYER`) | Owns | Never |
|---|---|---|---|
| feed | `libs/<technology>_feed/` (`adapters`), e.g. `itch_feed` | receive and decode, feed sequence and gap state, A/B arbitration, capture stamps | books, strategy calls |
| gateway | `libs/<venue>_gateway/`, `libs/paper_gateway/`, `libs/replay_gateway/` (`adapters`) | the venue session: sequence numbers, message store, codec, venue-id formatting | order, risk or strategy state |
| sequencer | `libs/engine/` (`services`) over the `journal` and `clock` ports | global sequence numbers, event time, journal order | business decisions |
| engine | `libs/engine/` and strategy components (`services`) | books, strategy state, positions | I/O, clock reads, threads |
| OMS | `libs/oms/` (`services`) | order table, ids, order states — [domain/order-lifecycle.md](domain/order-lifecycle.md) | venue I/O |
| risk | `libs/risk/` (`services`) | limits, counters, kill state, the only binding to the egress — [domain/pre-trade-risk.md](domain/pre-trade-risk.md) | order state |

```text
inbound  md_<feed> · gw_<venue> · ctl ──SPSC──► seq   sequence number, event time, journal append
core     seq ──SPSC──► engine: book → strategy → OMS → risk::Chain (approve or reject)
egress   risk::Chain ──orders.<venue>──► gw_<venue>  kill mask, encode, send: the only way out
outputs  engine ──out──► out thread                  output journal; DB, UI, reconciliation tail it
```

HARD RULE: every new, cancel and replace request enters through the OMS (`submit`, `cancel`, `replace`),
which alone calls `risk::Chain`; the chain alone holds the producer end of `orders.<venue>`
([domain/pre-trade-risk.md](domain/pre-trade-risk.md) §1) — strategies, `ctl` handlers and tools never
reach a gateway.

- Operator orders are `ctl` records, sequenced and journaled, then submitted by the engine like strategy
  orders; acks, fills and rejects return as `VenueEvent`s through `venue.<venue>` and `seq`.
- A gateway runs as its own process by default (its venue session survives an engine restart) or as a
  thread of the engine process; either way the ring is the boundary (§4).

## 2. Sequencer and journal

HARD RULE: every input that can change engine state — tick, order request, venue message, operator
command, timer — passes `seq` and is in the journal before the engine consumes it; the engine consumes
nothing else, and the engine thread never touches storage or a network.

- `seq` polls its inbound rings round-robin, one record per ring per turn, assigns a strictly increasing
  64-bit sequence number (first = 1) and the event time, appends the record and only then publishes it —
  LMAX's journaler-before-business-logic dependency.
- After 100 µs without input `seq` appends a `TimeAdvance` record, so engine timers fire from event time
  only (kit default). Order requests, risk decisions, venue messages, limit changes and kills are journal
  records (input or output journal), never only log lines.

| Journal element | Rule |
|---|---|
| Record header, 24 bytes | `u64 seq`, `i64 ts_ns` (event time), `u16 type`, `u16 len`, `u32 crc32c`; records 8-byte aligned; one registry header holds the type ids |
| Segment | fixed 128 MiB file, mapped `MAP_SHARED \| MAP_POPULATE`; `hk` pre-touches the next segment once the current one passes 75 % |
| Append | `memcpy` into the mapped segment, ≤ 200 ns p99 (kit heuristic); no `write(` and no sync on the append path |
| Torn tail | recovery truncates to the last record whose CRC verifies and logs its sequence number |
| Snapshot | every 1,000,000 records or 60 s, SBE or flat binary written field by field, pending timers and their ids included; taken by a journal-replaying replica — the follower (§6) or a snapshotter process at `standard` — never by the live engine |
| Recovery | last snapshot + the journal from the snapshot's sequence number |
| Consumers | the DB writer, publishers, reconciliation and the archiver tail the files; the DB writer commits ≤ 500 records or 5 ms per batch; the archiver copies finished segments with `O_DIRECT` + io_uring and keeps them for the periods of [standards/regulatory-map.md](standards/regulatory-map.md) |

| Tier ([standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md)) | Local journal (synced by `hk`) | Replication | A record is durable when |
|---|---|---|---|
| `ultra` | page cache (Aeron sync level 0) | `repl` streams it to a hot-warm follower that applies it | the follower has appended it |
| `low` | page cache + `fdatasync` at segment roll | `repl` ships it to a warm standby as it is written | the standby has appended it |
| `standard` | `fdatasync` per batch (≤ 500 records or 5 ms) on power-loss-protected NVMe, ≤ 15 µs per sync | none required | its batch is synced |

- No tier puts a sync or a remote acknowledgement on the order path — a network round trip alone exceeds
  the `ultra` budget; orders and fills not yet durable at a failover come back through venue
  reconciliation (§6), and tailers that publish outside the engine read only up to the durable position.
- Power-loss-protected NVMe syncs in 0.7–9.8 µs; consumer NVMe, at 447–2,783 µs per `fdatasync`, is a
  deployment error.

## 3. Determinism

HARD RULE: the engine — book, strategy, risk and OMS — is a pure function of the journal: replaying one
journal twice yields byte-identical snapshots and the same sequence of `orders.<venue>` records.

| Source of divergence | Banned in `libs/engine/`, `libs/risk/`, `libs/oms/` and strategy code | Instead |
|---|---|---|
| clock | any clock read ([standards/time-and-clocks.md](standards/time-and-clocks.md)) | `event.ts`; timers from `TimeAdvance` |
| randomness | `rand(`, `srand(`, `std::random_device`, a default-seeded engine | a PRNG seeded from a journaled record |
| I/O | file, socket, database, `getenv(`, a configuration re-read | ports whose results arrive as journaled records |
| iteration order | deciding while iterating a hash table (`std::unordered_map`, address-keyed maps) | ordered or index-addressed containers, ordered by id |
| threads | a second thread touching engine state | one engine thread fed through `seq` |
| memory layout | a snapshot as a raw struct dump (padding bytes are indeterminate) | field-by-field SBE or flat encoding |
| configuration | parameters changed in place | a `ctl` record applied at its sequence number |

- Replay mode and its CI job: [standards/simulation-and-replay.md](standards/simulation-and-replay.md).

## 4. Gateway boundary

On the engine side `EgressRing` — the producer end of `orders.<venue>` — models `GatewayPort` and is bound
to `risk::Chain` alone; it carries `ApprovedOrder` values, which only the chain constructs. On the gateway
thread each adapter — `<venue>_gateway`, `paper_gateway`, `replay_gateway` — models `VenueAdapter` and is
bound at compile time ([architecture/architecture.md](architecture/architecture.md) §3).

<!-- IF:lowlevel.language=cpp -->
```cpp
// <app/ports/gateway.hpp> — namespace app::ports; ApprovedOrder: domain/pre-trade-risk.md
template <class G>
concept GatewayPort = requires(G& g, const G& cg, const ApprovedOrder& order) {
  { g.send(order) } noexcept -> std::same_as<app::expected<void, app::ErrorCode>>;  // VENUE_*, SESSION_*; egress ring: OMS_EGRESS_FULL
  { cg.caps() } noexcept -> std::same_as<const VenueCaps&>;  // standards/protocols-and-sessions.md §2
};
template <class A>
concept VenueAdapter = GatewayPort<A> && requires(A& a, VenueSink& sink) {
  { a.poll(sink) } noexcept -> std::same_as<std::uint32_t>;  // wire → VenueEvent values; count
};
static_assert(VenueAdapter<app::paper_gateway::PaperGateway>);  // one line beside every adapter
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
C: `struct gateway_ops { venue_status_t (*send)(void* ctx, const approved_order_t* order); const
venue_caps_t* (*caps)(const void* ctx); uint32_t (*poll)(void* ctx, venue_sink_t* sink); }` in
`<app/ports/gateway.h>`, bound as `gateway_port_t` (`ops` + `ctx`); the egress ring leaves `poll` NULL.
<!-- /IF -->

| Boundary rule | Value |
|---|---|
| Same host | SPSC rings in a `memfd_create(MFD_CLOEXEC \| MFD_ALLOW_SEALING [\| MFD_HUGETLB])` region sealed `F_SEAL_SHRINK \| F_SEAL_GROW`, fd passed with `SCM_RIGHTS`; ring rules of [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) unchanged |
| Ring header | `u32 magic`, `u32 layout_version`, `u64 slot_size`, `u64 capacity`, `u64 producer_pid`, `u64 consumer_pid`, 2 × `u64` heartbeat; any mismatch at attach is fatal |
| Liveness | each side bumps its heartbeat at least every 1 ms from its poll loop; the peer is dead after 3 missed periods, confirmed with `pidfd_open` + `poll` |
| Gateway dies | the engine marks the session `DOWN`; its open orders go `kUnknown` ([domain/order-lifecycle.md](domain/order-lifecycle.md)) |
| Engine dies | the gateway cancels within 1 s: venue cancel-on-disconnect, else a mass cancel |
| Cross host | Aeron/UDP plus journal replication, never a message broker |
| Locks | robust process-shared mutexes (`PTHREAD_MUTEX_ROBUST`) only for cold control data (attach table, config epoch); none on a ring |

HARD RULE: on one host, orders and venue events between gateway and engine travel only through
shared-memory SPSC rings — no socket, pipe, gRPC call or message broker on that path.

<!-- IF:lowlevel.latency_class=standard -->
- gRPC ingress: own threads, callback API, 2 threads per completion queue, one long-lived channel per
  peer; a handler copies the request into the `ctl` ring and returns — no engine state on gRPC threads.
- Journal tailers: one `redisAsyncContext` per publisher thread, commands pipelined per batch; libpq
  pipeline mode, non-blocking, one `PQpipelineSync` per batch, an aborted batch re-read from the journal.
<!-- /IF -->

## 5. Paper, sim and replay

- Modes `live | paper | sim | replay` bind `<venue>_gateway`, `paper_gateway` (paper and sim) or
  `replay_gateway` (compares outbound requests with the journaled ones, sends nothing) at the composition
  root; each returns the same `VenueEvent`s and `VENUE_*` codes, so engine logic is identical in every mode.
- Risk chain, throttles and self-trade checks run unchanged; every mode writes the same journal format.
  Fill, latency and queue models: [standards/simulation-and-replay.md](standards/simulation-and-replay.md).

## 6. Replication, failover and the send lease

RPO, RTO and posture per tier: [operations/trading-operations.md](operations/trading-operations.md) §6.

HARD RULE: exactly one engine instance holds the send lease of a venue session; a standby builds state from
the journal but never sends.

- The lease holder is the leader of the current replication term, and the term number is the fencing token:
  every `orders.<venue>` record carries it, and a gateway sends only for the highest term it has seen — a
  lower term is rejected and alerted (kit rule).
- A promoted follower takes the lease only after the old leader's lease expired (TTL ≤ the tier's
  failure-detection time), then takes over the venue session per protocol — FIX store replay, iLink 3 same
  UUID, reset-on-logon venues ([standards/protocols-and-sessions.md](standards/protocols-and-sessions.md))
  — open orders stay `kUnknown` until reconciled ([domain/order-lifecycle.md](domain/order-lifecycle.md)).
- The follower applies the identical journal and compares snapshot hashes with the leader at every snapshot
  boundary; a mismatch blocks promotion and raises a real-time alert
  ([standards/regulatory-map.md](standards/regulatory-map.md)).

## 7. Porting map: C#/.NET engines → this profile

| C#/.NET engine idiom | Counterpart here | Owner |
|---|---|---|
| bounded `Channel<T>` (`DropOldest` ticks, `Wait` order events), `BackgroundService` loops | SPSC rings with the same policies; catalog threads started once during init | [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) |
| `ConcurrentDictionary` order table with a per-order `lock` | single-writer order table on the engine thread | [domain/order-lifecycle.md](domain/order-lifecycle.md) |
| `decimal` money | `int64` mantissa + per-instrument exponent | [standards/numerics-and-time.md](standards/numerics-and-time.md) |
| `Result<T>` with `RISK_*` / `OMS_*` / `BROKER_*` strings | `app::expected<T, ErrorCode>`; `VENUE_*` and `SESSION_*` replace `BROKER_*` | [standards/error-handling.md](standards/error-handling.md) |
| `TimeProvider` / `FakeTimeProvider` | `clock` port with `replay_clock` / `fake_clock` | [standards/time-and-clocks.md](standards/time-and-clocks.md) |

## Anti-patterns

- `fsync(`, `fdatasync(`, `msync(`, `O_DSYNC` in `seq`, the engine or the append path — `hk` syncs per tier.
- `write(` per journal record; `ftruncate(`, `fallocate(`, `munmap(`, `MADV_DONTNEED` from a hot thread.
- `rand(`, `std::random_device`, `system_clock::now(` in `libs/engine/`, `libs/risk/`, `libs/oms/`.
- `for (auto& [id, o] : unordered_` deciding in the engine — iterate an ordered, id-indexed container.
- `memcpy(&snap, &state, sizeof state)` as a snapshot; a snapshot taken on the engine thread.
- `socket(AF_UNIX`, `pipe(`, `grpc::`, `redisCommand(`, `PQexec(` or a broker between gateway and engine.
- `shm_open(` + `pthread_mutex_lock(` around a ring — a sealed memfd and a lock-free SPSC ring.
- A strategy, `ctl` handler or tool holding a gateway or an `orders.<venue>` producer — `oms.submit`.
- `max(primary_seq, standby_seq)` on takeover; a lease without a fencing term; two senders on one session.

## Sources

- LMAX Disruptor technical paper — https://lmax-exchange.github.io/disruptor/disruptor.html · M. Fowler, The LMAX Architecture — https://martinfowler.com/articles/lmax.html · Aeron, Replicated state machines — https://aeron.io/docs/cluster-quickstart/replicated-state-machines/ · State machine replication in practice — https://aeron.io/other/state-machine-replication-trading-systems/
- Aeron Archive — https://github.com/aeron-io/aeron/wiki/Aeron-Archive · Cluster tutorial (elections, terms) — https://github.com/aeron-io/aeron/wiki/Cluster-Tutorial · ConsensusModule defaults — https://github.com/aeron-io/aeron/blob/master/aeron-cluster/src/main/java/io/aeron/cluster/ConsensusModule.java
- Chronicle Queue FAQ — https://github.com/OpenHFT/Chronicle-Queue/blob/ea/docs/FAQ.adoc · Small Datum, SSDs, power loss protection and fsync — http://smalldatum.blogspot.com/2026/01/ssds-power-loss-protection-and-fsync.html · memfd_create(2) — https://man7.org/linux/man-pages/man2/memfd_create.2.html · pthread_mutexattr_setrobust(3) — https://man7.org/linux/man-pages/man3/pthread_mutexattr_setrobust.3.html
- OnixS, Inside the FIX session layer — https://www.onixs.biz/insights/inside-the-fix-session-layer · NautilusTrader — https://github.com/nautechsystems/nautilus_trader · gRPC performance best practices — https://grpc.io/docs/guides/performance/ · libpq pipeline mode — https://www.postgresql.org/docs/current/libpq-pipeline-mode.html · hiredis — https://github.com/redis/hiredis

See also: [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) ·
[domain/order-lifecycle.md](domain/order-lifecycle.md) ·
[domain/pre-trade-risk.md](domain/pre-trade-risk.md) ·
[examples/feature-example.md](examples/feature-example.md)

# Engine pipeline

Governs the engine's shape: how events enter, which stage owns which state, how stages hand events on, why
the core stays deterministic and how the event log makes any session replayable. NOT here: per-event code
([architecture/hot-path.md](architecture/hot-path.md)), channel capacities, flags and threads
([standards/concurrency-and-channels.md](standards/concurrency-and-channels.md)), layers and port naming
([architecture/architecture.md](architecture/architecture.md)).

## 1. Ingress → stages → egress

```text
ingress adapters ──► journal ──► sequencer ──► validation chain ──► state owner ──► egress adapters
(feed, commands,     Seq + Ts    one thread    Result rejects       transitions      (publisher, persistence
 venue events)                                                       + events          writer, venue submit)
```

| Zone | Contains | May | May not |
|---|---|---|---|
| Ingress | feed, venue-event and command adapters | IO, reconnect, parse, stamp `Ts`/`Seq`, write one channel | decide, touch engine state |
| Stages | sequencer, validation chain, state owners, derived views | read and mutate own state, emit events | IO, clock, random, block |
| Egress | publishers, persistence writer, venue submit | IO with retry, acknowledge fast | set state, call another stage |

| Stage | Owns | Reads | Emits |
|---|---|---|---|
| Sequencer / journaler | `Seq`, the event log | every ingress channel | one ordered event stream |
| Validation chain | limits; halt flag (read-only) | commands | accepted command or `Result` reject |
| State owner | entity table and status (state machine) | accepted commands, outcome events | domain events |
| Derived views | last-value cache, positions, aggregates | events, feed | immutable snapshots |
| Egress writers | nothing | events | IO |

<!-- IF:dotnet.trading -->
Trading: feed = market data; validation chain = [domain/pre-trade-risk.md](domain/pre-trade-risk.md);
state owner = OMS ([domain/order-lifecycle.md](domain/order-lifecycle.md)); venue adapter and paper twin =
[domain/execution-adapters.md](domain/execution-adapters.md). A strategy evaluator is a derived-view stage
whose output is an order command into the OMS entry point, never an adapter call ([domain/strategy-evaluator.md](domain/strategy-evaluator.md)).
<!-- /IF -->

- A command of one kind enters the stages through exactly ONE Application entry point whatever its source
  (RPC, timer, internal signal); the validation chain sits inside that entry point, so no caller skips it.
- Each stage reads exactly one inbound channel on its own thread; fan-out is one channel per consumer: each
  consumer registers its `ChannelWriter<T>` in Host (`ChannelWriter<FeedEvent>` for the feed) and the producing
  stage writes to every registered writer, collected into an array at boot.

HARD RULE: the external submit port is called from the state-owner stage only; a call from an evaluator,
an RPC handler or a timer is a review-blocking defect.

## 2. One owner per mutable state

| State | Writer | Everyone else |
|---|---|---|
| Entity table and status | its state-owner stage; adapters only emit events ([standards/state-machines-and-results.md](standards/state-machines-and-results.md)) | reads an immutable snapshot record |
| Last-value cache (price, level, gauge) | feed stage | reads a `ConcurrentDictionary` the feed stage alone writes; a decision records what it read (§4) |
| Limits and configuration | config stage (applies `ConfigChanged` events) | reads the current immutable options record |
| Halt / kill flag | halt owner (`Volatile.Write`) | `Volatile.Read` before every decision |
| Journal cursor per consumer | that consumer | — |

- A cross-stage request is a command on the owner's channel, never a method call into another stage's state.
- Snapshots are `record`/`readonly record struct` values replaced by reference, never mutated once published.
- The halt flag is a flag, not a message: a full command queue must never delay a halt.

HARD RULE: every mutable engine state has exactly one writer stage; a second writer is a defect regardless
of the locking used.

## 3. Channels between stages

| Stream kind | Examples | `FullMode` | Loss | Why |
|---|---|---|---|---|
| Data feed | ticks, book deltas, gauges | `DropOldest` | allowed, counted in `itemDropped` | the newest value wins |
| Command | submit/cancel, admin, timers | `Wait` | never | the producer takes the backpressure |
| Event | transitions, fills, audit, persistence | `Wait` | never | audit trail and replay depend on it |
| Telemetry sample | metric samples, sampled debug | `DropWrite` | allowed, counted | cheapest drop, never blocks |

- Loss is measured: the `itemDropped` callback increments `engine.channel.dropped{stream}`; a feed channel
  dropping > 1 % of its items over 60 s is a capacity or consumer defect (kit heuristic).
- A `Wait` channel above 80 % occupancy for > 1 s logs one `Warning` per minute (kit heuristic); the fix is
  a faster consumer or a smaller producer burst, never a mode change.
- Ordering per key (symbol, account) is a sequencer or partitioned-channel property.

HARD RULE: every inter-stage channel is bounded and states its `FullMode` per this table at the creation
site; `Channel.CreateUnbounded<` between stages and `DropOldest`/`DropWrite` on a command, transition, audit
or persistence stream are defects.

## 4. Deterministic core

| Inside a stage | Instead |
|---|---|
| `timeProvider.GetUtcNow()`, `DateTimeOffset.UtcNow` | `event.Ts`, stamped by the ingress adapter |
| `Random.Shared`, `new Random()` | a stage-owned `Random(seed)` whose seed arrived as an event |
| `IOptionsMonitor<T>.CurrentValue` mid-event | a `ConfigChanged` event on the command channel |
| another stage's live view (last price, reference data) read by a decision | the values read, recorded on the decision event and taken from the journal on replay |
| timer callback touching state | a `TimerFired` event journaled like any input |
| file / DB / socket / HTTP call | an event to an egress writer |
| `foreach` over `Dictionary`/`HashSet` shaping output | ordered structure (`List<T>` + index, `SortedDictionary`) |
| `Task.Run`, `Parallel.*` inside a stage | the stage's own thread; parallelism = more stages |

- Every derived value is rebuilt from events; a stage caches nothing it cannot recompute by replay.
- Replay mode is the same binary started with `--replay <journal-dir> [--until <seq>]`: ingress adapters
  are replaced by `ReplayAdapter`s, egress writers by recording sinks.
- The replay gate (≥ 3 journals on every merge, action hash without latency marks, one journal per
  production incident) runs in [quality/testing-integration.md](quality/testing-integration.md) §2.

HARD RULE: the stages are a pure function of the journal — no clock, random source, IO, configuration read,
unrecorded read of another stage's view or enumeration-order dependency inside them.

## 5. Replayable event log

| Event class | Journaled | Flush tier | In snapshot |
|---|---|---|---|
| Data feed | yes, batched | Async: every 200 ms or 1 MiB | no — rebuilt from the source |
| Command (submit, cancel, admin, timer); halt / limit change | yes | Sync: before the dependent outbound action leaves | yes |
| Outcome event (ack, fill, reject) | yes | Group: every ≤ 1 ms or 64 records | yes |

| Item | Rule |
|---|---|
| Record | 32-byte header `Seq:8 Len:4 Kind:2 Ver:2 Ts:8 Salt:4 Crc:4` + payload; CRC-32C over both; a reader stops at the first bad salt or CRC and truncates the tail — never skips |
| Segment | pre-allocated 1 GiB files written in 32 MiB page batches (template default); the header carries the per-process-start salt |
| Writer | a dedicated journaler thread drains a `Wait` channel and owns the `SafeFileHandle` |
| Durability | `RandomAccess.Write` + `RandomAccess.FlushToDisk` (or `FileStream.Flush(flushToDisk: true)`); plain `Flush()`, `File.AppendAllBytes`, `StreamWriter` are not durability |
| fsync defect | runtimes without dotnet/runtime PR #124725 (no 8.0/10.0 backport known as of 2026-09) report success when `fsync` fails on Linux/macOS: P/Invoke `fsync(2)`/`fcntl(F_FULLFSYNC)` until the pinned runtime has the fix; a CI durability test injects `EIO` and must observe the failure |
| Flush error | non-transient: the journaler rethrows and the host stops ([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §3) |
| Snapshot | owner state + pending timers + idempotency table + `LastAppliedSeq`; `.tmp`, flush, rename; every 10 min or 1,000,000 events (template default); restore + replay ≤ 60 s |
| Truncation | each downstream consumer persists `CompletedUntilSeq`; truncate only below `min(all cursors, LastSnapshotSeq)`; local retention ≥ 7 days, longer archival per the regulatory profile |
| Gap | `Seq != last + 1` on a sequenced consumer stops it with `ENGINE_JOURNAL_GAP`; it re-reads by position, never skips forward |

HARD RULE: every ingress event is appended with a monotonically increasing 64-bit `Seq` before any stage
consumes it; the journal is the source of truth and every database is a projection of it.

HARD RULE: stage threads never perform file IO; the journaler thread is the only writer of the log.

## 6. Startup and recovery

| State | Exit condition | Timeout → action |
|---|---|---|
| `Cold` | options validated, journal opened | 10 s → stop the host |
| `Restore` | latest valid snapshot loaded, `LastAppliedSeq` set | 30 s → try the previous snapshot |
| `Replay` | journal tail reached (CRC/salt stop) | 60 s → alert, continue |
| `Reconcile` | external state matched (open orders, sessions) | 30 s → `Armed(reject-all)` + alert |
| `Armed` | adapters `Live`; warm-up done: a recorded journal slice replayed through the real stage code on scratch state (egress to recording sinks) until the tiering criterion of [standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md) §5 holds | operator or automatic arm |
| `Live` | accepting commands | halt or shutdown |

- Only `Live` accepts commands (every other state rejects with `ENGINE_NOT_LIVE`) and reports ready; shutdown
  drains ingress → stages → writers, command and event channels drained, never dropped (probes §5, budgets
  §4: [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md)).

## 7. Adapters at the edges

| Adapter | Rule |
|---|---|
| Ingress | stamps `Ts` (`timeProvider.GetUtcNow()`) and the first latency mark at the socket; normalizes identifiers into value objects; publishes its session state `Disconnected → Connecting → Syncing → Live → Degraded` as events |
| Reconnect | the jittered back-off of [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §3; failure thresholds and the `Degraded` entry belong to the adapter's port doc |
| Egress | submit enqueues and returns at once with a request acknowledgement (queued for the wire, never the counterparty's answer) and never sets state; the answer and every outcome stream back through ingress as events and the owning stage decides what they mean; the paper twin and `ReplayAdapter` implement the same port, selected in Host ([architecture/architecture.md](architecture/architecture.md) §5) |
| Session gate | the state owner submits only while the session is `Live`; otherwise it rejects with a `*_UNAVAILABLE` code ([standards/error-handling.md](standards/error-handling.md) §3) |

## Anti-patterns

- `SubmitAsync(` / venue port call outside the state-owner stage — route the command to the owner.
- `Status =` assigned outside the owning stage — emit an event; the owner transitions.
- `Channel.CreateUnbounded<` between stages; `DropOldest` on a command/event channel — bounded per §3.
- `DateTimeOffset.UtcNow`, `GetUtcNow(`, `Random.Shared` inside a stage — `event.Ts`, seeded generator.
- `foreach (var kv in _dictionary)` producing an output — ordered structure.
- `FileStream.Flush()`, `File.AppendAllBytes(`, `StreamWriter` for the journal — journaler + `FlushToDisk`.
- `lock (` shared by two stages, a `static` mutable table, two writers of one `ConcurrentDictionary`.
- Halt implemented as a queued command — `Volatile` flag read before every decision.
- In-memory-only idempotency or entity table without a journal — snapshot + journal.
- `catch (Exception) { }` in a stage — loop policy: [architecture/hot-path.md](architecture/hot-path.md) §3.

## Sources

- Fowler, The LMAX Architecture — https://martinfowler.com/articles/lmax.html
- Aeron Cluster tutorial (deterministic core rules) — https://github.com/aeron-io/aeron/wiki/Cluster-Tutorial
- Aeron Archive (replay by position) — https://github.com/aeron-io/aeron/wiki/Aeron-Archive
- FoundationDB simulation testing — https://apple.github.io/foundationdb/testing.html
- Toub, An Introduction to System.Threading.Channels — https://devblogs.microsoft.com/dotnet/an-introduction-to-system-threading-channels/
- Channel.CreateBounded (`itemDropped`) — https://learn.microsoft.com/en-us/dotnet/api/system.threading.channels.channel.createbounded
- RandomAccess.FlushToDisk — https://learn.microsoft.com/en-us/dotnet/api/system.io.randomaccess.flushtodisk
- dotnet/runtime PR #124725 (fsync error precedence fix) — https://github.com/dotnet/runtime/pull/124725
- PostgreSQL WAL reliability — https://www.postgresql.org/docs/current/wal-reliability.html
- SQLite file format §WAL (salt + checksum) — https://sqlite.org/fileformat2.html
- Kubernetes probes — https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/

See also: [architecture/hot-path.md](architecture/hot-path.md) ·
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) ·
[standards/state-machines-and-results.md](standards/state-machines-and-results.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md)

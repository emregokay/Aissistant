# Concurrency and channels

Governs how engine threads hand data to each other and share state: channel sizes and reader/writer flags,
the thread model and wait strategies, priority and affinity, `Lock`/`Interlocked`/`Volatile` under the .NET
memory model, and per-key ordering. Full modes per stream kind and drop metrics are owned by
[architecture/engine-pipeline.md](architecture/engine-pipeline.md) §3, lock bodies and general async rules
by [standards/async-discipline.md](standards/async-discipline.md) §6, cache-line padding by
[standards/memory-and-allocation.md](standards/memory-and-allocation.md) §5.

## 1. Channel catalog

| Stream kind (engine-pipeline §3) | Capacity | Writers → `SingleWriter` | Readers → `SingleReader` | Producer call |
|---|---|---|---|---|
| Data feed, one channel per consumer | 8,192 | the feed stage → `true` | one consumer → `true` | `TryWrite` |
| Command | 4,096 | RPC handlers, timers, evaluators → `false` | the owner stage → `true` | `WriteAsync(cmd, ct)`; stages per §2 |
| Event, one channel per egress writer | 131,072 | one owner stage → `true`; several → `false` | the writer → `true` | `TryWrite` per §2 |
| Telemetry sample | 4,096 | any thread → `false` | the exporter → `true` | `TryWrite` |

- Capacities are template defaults and powers of two (kit heuristic): a `Wait` channel holds peak rate × the
  longest consumer stall it must absorb × 2 (1,000 events/s × 60 s store outage × 2 → 131,072); a
  `DropOldest` channel holds consumer throughput × tolerated staleness (1 M items/s × 8 ms → 8,192) — a
  larger one only delivers older data after a stall. Real values live in `EngineChannels`.
- `AllowSynchronousContinuations` stays `false` (with `true` the producer runs the consumer's continuation
  inline); enabling it needs a hand-off benchmark and an ADR. The `itemDropped` callback
  (`Channel.CreateBounded(options, itemDropped)`, .NET 6+) runs synchronously on the writer thread and
  never fires in `Wait` mode: it increments the drop counter and nothing else.
- `Channel.CreateUnbounded` and `CreateUnboundedPrioritized` (.NET 9) are not used anywhere in engine
  projects, adapters and gRPC streams included. An urgent stop is the halt flag (engine-pipeline §2).

```csharp
public sealed record ChannelSpec(string Name, int Capacity, BoundedChannelFullMode FullMode,
    bool SingleWriter, bool SingleReader);

public static class EngineChannels                     // the only caller of Channel.CreateBounded
{
    public static readonly ChannelSpec Commands =
        new("commands", 4_096, BoundedChannelFullMode.Wait, SingleWriter: false, SingleReader: true);
    public static Channel<T> Create<T>(ChannelSpec s, Action<T>? itemDropped = null) => Channel.CreateBounded(
        new BoundedChannelOptions(s.Capacity) { FullMode = s.FullMode, SingleWriter = s.SingleWriter,
            SingleReader = s.SingleReader }, itemDropped);
}
```

HARD RULE: `SingleReader`/`SingleWriter` is `true` only when one loop reads (writes) the channel for its whole
lifetime, so no two reads (writes) ever overlap; the PR adding a second consumer or producer flips the flag.

## 2. Writing, reading and backpressure

| Situation | Rule |
|---|---|
| Hot producer, `DropOldest`/`DropWrite` channel | `TryWrite`; `false` only after `Complete()` — stop producing |
| Hot producer, `Wait` channel, `TryWrite` returns `false` | `engine.channel.full{stream}` +1, then the slow path; the item is never discarded |
| Slow path | dedicated thread: `SpinWait.SpinOnce()` + `TryWrite` retry until written or cancelled; async loop or cold producer: `await writer.WriteAsync(item, ct)` |
| One consumer iteration | `TryRead` up to 1,024 items (kit heuristic), drain emits, touch the heartbeat |
| Idle consumer | wait per §3; the loop ends when `reader.Completion` completes after `writer.Complete()` |

- A dedicated thread never blocks on a channel's async API (`WriteAsync(...).AsTask().Wait()`): that is
  sync-over-async ([standards/async-hot-path.md](standards/async-hot-path.md) §2).
- The 1,024-item cap bounds how long a busy loop runs without checking cancellation and its heartbeat.
- Occupancy warnings and drop-rate limits: engine-pipeline §3; the shutdown drain:
  [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §4.

## 3. Thread model and wait strategy

| Work | Runs on | Idle wait |
|---|---|---|
| Stage with a p99 hand-off budget < 1 µs | dedicated thread on an isolated, pinned core | busy spin on `TryRead` |
| Stage with a budget of 1–100 µs (sequencer, state owner, journaler) | dedicated thread | `SpinWait.SpinOnce(sleep1Threshold: -1)` |
| Stage with a budget ≥ 100 µs; adapters, publishers, persistence writers, gRPC streams | one async loop in a `BackgroundService` | `await reader.WaitToReadAsync(ct)` |
| Cold work: admin RPCs, reports, reconnects | thread pool | — |

- The {{LATENCY_BUDGET_US}} µs end-to-end budget is split across stage hand-offs; each stage takes its row.
- `SpinOnce()` spins with doubling for 10 calls, then yields (`Sleep(0)` every 5th yield) and sleeps 1 ms
  from the 20th call; `sleep1Threshold: -1` removes that sleep, which alone exceeds a µs budget.
- Busy spin burns its core: only on a core isolated by host provisioning, never under `SCHED_FIFO` (the
  kernel throttles real-time threads to 950 ms per 1 s). Hot dedicated threads ≤ physical cores − 2
  (template default), leaving cores to Server GC and the OS.
- A ring buffer (Disruptor-net 6.0.1, power-of-two size, 4,096 default) replaces a channel only on the
  evidence required by [quality/benchmarking.md](quality/benchmarking.md) §1.

```csharp
public sealed class StageThread(string name, Action<CancellationToken> loop)   // owned by a BackgroundService
{
    private readonly TaskCompletionSource _done = new(TaskCreationOptions.RunContinuationsAsynchronously);
    private Thread? _thread;
    public Task Completion => _done.Task;                         // what the owner's ExecuteAsync returns
    public bool Join(TimeSpan timeout) => _thread is null || _thread.Join(timeout);
    public void Start(CancellationToken stoppingToken) => (_thread = new Thread(() =>
    {
        try { loop(stoppingToken); _done.TrySetResult(); }
        catch (Exception ex) { _done.TrySetException(ex); }       // nothing escapes the thread
    }, maxStackSize: 1024 * 1024) { Name = name, IsBackground = false }).Start();
}
```

- The owner's `ExecuteAsync` calls `Start(stoppingToken)` and returns `Completion`, so a fault stops the
  host (`BackgroundServiceExceptionBehavior.StopHost`) instead of killing the process as an unhandled thread
  exception would; `StopAsync` joins inside the drain budget. Per-event faults stay in the loop (hot-path §3).
- `Name` is `engine-<stage>` (dumps, traces); `maxStackSize` is explicit (1 MiB) instead of the inherited
  8 MB on Linux and 1.5 MB on Windows and macOS.

HARD RULE: a stage whose hand-off budget is below 100 µs runs on a dedicated named `Thread` owned by a
`BackgroundService`; hot loops never run on the thread pool (`Task.Run`, `Parallel.*`, `QueueUserWorkItem`).

HARD RULE: no exception escapes a dedicated thread; the thread body hands every fault to `Completion`.

## 4. Priority and affinity

- `Thread.Priority` is a no-op on Linux (`SCHED_OTHER`; dotnet/runtime #91165 is open). Real-time scheduling
  is an optional `IThreadScheduler` port, off by default: P/Invoke `sched_setscheduler(SCHED_FIFO, 1–80)`,
  only where `CAP_SYS_NICE` or `RLIMIT_RTPRIO` allows it.
- Core pinning is an optional `IThreadPinner` port, off by default: Linux `sched_setaffinity` via P/Invoke
  (no managed API exists), Windows `ProcessThread.ProcessorAffinity`/`IdealProcessor`. Pinned cores leave the
  GC heap affinity ([standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md) §4) and are
  reserved by the unit's `CPUAffinity=`
  ([build/containers-and-deployment.md](build/containers-and-deployment.md) §5).

HARD RULE: `Thread.Priority` is never a latency measure; scheduling class and pinning go through the ports.

## 5. Synchronization primitives and the memory model

| Need | Primitive | Rule |
|---|---|---|
| Publish a flag or an immutable snapshot | `Volatile.Write` / `Volatile.Read` | release / acquire; read once per decision into a local |
| Counter, sequence cursor, compare-and-swap | `Interlocked` | full fence; 8- and 16-bit `CompareExchange` since .NET 9 |
| Short critical section without `await` or IO | `System.Threading.Lock` | hold ≤ 1 µs on the hot path (hot-path §2) |
| Critical section across an `await` | a command to the owning stage | `SemaphoreSlim` on cold paths only (async-discipline §6) |
| Value wider than 8 B (`decimal`, `Guid`, `Int128`, multi-field struct) | immutable record by reference, or a `Lock` | never `Volatile`/`Interlocked` |

- Aligned reads and writes up to pointer size (8 B on x64 and arm64) are atomic; a 16-byte `decimal` can
  tear, so a reader may see halves of two different writes.
- A field written by another thread is read with `Volatile.Read` inside a loop — a plain read may be hoisted
  out of the loop by the JIT. A snapshot is fully built before `Volatile.Write` publishes it, then frozen.
- The gate is `private readonly Lock _gate = new();` — static type exactly `Lock`, so `lock (_gate)` lowers
  to `EnterScope()`. Converted to `object` (field, cast, generic `T`) it silently falls back to `Monitor`;
  the compiler warns and `TreatWarningsAsErrors` makes that an error.
- `lock` on `this`, a `Type`, a `string` or any object reachable from outside the class is forbidden.
<!-- IF:dotnet.tfm=net8.0 -->
- Known deviation: `Lock` needs .NET 9; until the `net10.0` migration the gate is a `private readonly object`
  used only by `lock`, and the migration PR retypes it.
<!-- /IF -->

HARD RULE: `Volatile` and `Interlocked` are never applied to a value wider than 8 B; a shared `decimal` or
multi-field struct is published as an immutable reference or guarded by a `Lock`.

HARD RULE: a lock field is `private readonly` (type `Lock` from .NET 9), used only in `lock` statements, never
exposed or cast to `object`, and never held across IO or an `await`.

## 6. Ordering and partitioning

| Consumers | Partitioning | Key → partition |
|---|---|---|
| Async loops on the pool | one channel per key, created on first sight | the key itself |
| N dedicated threads | N shards fixed at boot, one channel and one thread each | interned integer id % N |

- Every item of one key (instrument, account) travels through one channel and one consumer; ordering across
  keys is never assumed. The single routing stage creates per-key channels with `GetOrAdd`; its `static`
  factory only creates the channel (a factory may run twice under contention), the router starts the loop.
- Replay must route identically: `string.GetHashCode()` and `System.HashCode` are randomized per process;
  N changes only at startup.

HARD RULE: all events of one key pass through one channel and one consumer, chosen by a function that is
stable across processes; a per-process randomized hash never chooses a partition.

## Anti-patterns

- `Channel.CreateBounded<` outside `EngineChannels`, a capacity literal at a creation site — `ChannelSpec`.
- `SingleReader = true` on a channel read by two loops; `AllowSynchronousContinuations = true` without ADR.
- A logger call or allocation inside an `itemDropped` callback — increment the counter only.
- `.AsTask().Wait()` or `.GetAwaiter().GetResult()` on a stage thread — the §2 slow path.
- `Task.Run(() => { while (` hosting a stage; `new Thread(` without `Name` or `maxStackSize`.
- `Priority = ThreadPriority.Highest` — the scheduler port, or nothing.
- `private readonly object _lock` on `net10.0`; `lock (this)`, `lock (typeof(`, `lock ("`.
- `BlockingCollection<`, or a `ConcurrentQueue<` polled with `Task.Delay(` — a bounded channel.
- `key.GetHashCode() % shards`, `HashCode.Combine(` as a shard function — interned id % N.
- `while (!reader.TryRead(` busy spin on a core that is not isolated — `SpinWait` per §3.

## Sources

- Toub, An Introduction to System.Threading.Channels — https://devblogs.microsoft.com/dotnet/an-introduction-to-system-threading-channels/
- Channel.CreateBounded — https://learn.microsoft.com/en-us/dotnet/api/system.threading.channels.channel.createbounded · itemDropped API proposal — https://github.com/dotnet/runtime/issues/36522
- System.Threading.Lock — https://learn.microsoft.com/en-us/dotnet/api/system.threading.lock · .NET memory model — https://github.com/dotnet/runtime/blob/main/docs/design/specs/Memory-model.md
- SpinWait — https://learn.microsoft.com/en-us/dotnet/api/system.threading.spinwait · SpinWait.cs — https://github.com/dotnet/runtime/blob/main/src/libraries/System.Private.CoreLib/src/System/Threading/SpinWait.cs
- Thread.Priority — https://learn.microsoft.com/en-us/dotnet/api/system.threading.thread.priority · dotnet/runtime #91165 — https://github.com/dotnet/runtime/issues/91165 · sched(7) — https://man7.org/linux/man-pages/man7/sched.7.html
- ProcessThread.ProcessorAffinity — https://learn.microsoft.com/en-us/dotnet/api/system.diagnostics.processthread.processoraffinity · Managed thread pool — https://learn.microsoft.com/en-us/dotnet/standard/threading/the-managed-thread-pool
- AppDomain.UnhandledException — https://learn.microsoft.com/en-us/dotnet/api/system.appdomain.unhandledexception · What's new in .NET 9 libraries — https://learn.microsoft.com/en-us/dotnet/core/whats-new/dotnet-9/libraries
- LMAX Disruptor performance — https://github.com/LMAX-Exchange/disruptor/wiki/Performance-Results · Disruptor-net — https://github.com/disruptor-net/Disruptor-net

See also: [architecture/engine-pipeline.md](architecture/engine-pipeline.md) ·
[architecture/hot-path.md](architecture/hot-path.md) ·
[standards/async-hot-path.md](standards/async-hot-path.md) ·
[standards/memory-and-allocation.md](standards/memory-and-allocation.md) ·
[standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md)

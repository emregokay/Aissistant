# Hot path

The contract for per-event code: everything that runs from the moment an input event is dequeued at a
registered entry point until the action it produces reaches an egress channel or adapter. It is NOT the
pipeline shape ([architecture/engine-pipeline.md](architecture/engine-pipeline.md)), NOT the allocation
rulebook ([standards/memory-and-allocation.md](standards/memory-and-allocation.md)) and NOT the measurement
toolbox ([standards/latency-measurement.md](standards/latency-measurement.md)).

## 1. What is on the hot path

| Entry point (registered handler) | Terminal | Stages in between |
|---|---|---|
| feed handler `Handle(in FeedEvent)` | `ChannelWriter<T>.TryWrite` | derived views, evaluators, signal → command |
| command handler `Handle(in Command)` | adapter submit or `TryWrite` | validation chain, owner transition, events |
| outcome handler `Handle(in OutcomeEvent)` | `TryWrite` (events, persistence) | owner transition |
| timer handler `Handle(in TimerFired)` | as command | validation chain, owner transition |

- The hot path is the full call graph from an entry point to its terminal, including every interface
  implementation reached on the way (rules, evaluators, encoders, serializers).
- Hot-path code lives in namespaces ending in `.HotPath` (`{{ROOT_NAMESPACE}}.Application.Orders.HotPath`)
  and its entry points carry `[HotPath]`; the csproj holding such a namespace sets
  `<IsHotPathProject>true</IsHotPathProject>`, which registers `BannedSymbols.HotPath.txt` for the whole
  project (wiring: [examples/directory-build-props.md](examples/directory-build-props.md) §2; entries:
  [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) §5).
- Everything else — startup, config reload, reconnect, admin RPCs, reporting, cold serialization — is warm
  or cold code: the general standards apply and "measure before optimizing" governs.
- An ArchUnitNET test asserts that every `[HotPath]` member lives in a `.HotPath` namespace and that no
  `.HotPath` type depends on `System.Linq`, `System.IO`, `System.Net`, `System.Reflection` or a data-access
  namespace ([quality/testing-integration.md](quality/testing-integration.md)).

```csharp
namespace {{ROOT_NAMESPACE}}.Domain.Diagnostics;

[AttributeUsage(AttributeTargets.Method | AttributeTargets.Class, Inherited = false)]
public sealed class HotPathAttribute : Attribute;
```

HARD RULE: a method reachable from a `[HotPath]` entry point obeys this document in full; "it runs rarely"
is not an exemption — a rare branch that needs IO becomes an event handed to a channel.

## 2. The contract

| Concern | On the hot path | Instead / owner |
|---|---|---|
| IO | no file, socket, DB or HTTP call; no `await` on IO; no `JsonSerializer.Serialize(` | `TryWrite` to an egress channel; the writer serializes ([standards/serialization.md](standards/serialization.md)) |
| Blocking | no `.Result`, `.Wait()`, `Thread.Sleep`, `SemaphoreSlim`, `lock` around IO | single-writer state; `Lock` ≤ 1 µs |
| Logging | no `_logger.LogInformation(` or other `Information`+ line per event; `Debug` only behind `IsEnabled` | aggregate or sample ([standards/logging.md](standards/logging.md) §6) |
| Allocation | 0 B steady-state allocation per event: no `new byte[`, `new List<`, `new Dictionary<` | pooled or pre-sized ([standards/memory-and-allocation.md](standards/memory-and-allocation.md)) |
| LINQ / iterators | no `System.Linq` (`.Select(`, `.Where(`, `.Any(`, `.First(`, `.ToList(`, `.ToArray(`), no `yield` iterator | `for` over arrays and spans; pre-sized buffers |
| Closures | no capturing lambda, local function or `delegate {` | `static (x, state) => ...` with a state parameter |
| Boxing | no `params object[]`, `(object)` cast of a struct, struct through a non-generic interface | `where T : struct, IRule`; `ISpanFormattable` |
| Strings | no `$"`, `string.Format(`, `Concat`, `+ "`, `ToString()` per event | `TryFormat` into a stack buffer; `[LoggerMessage]` |
| Exceptions | no `throw` for an expected outcome; no `try/catch` per event | `Result` ([standards/error-handling.md](standards/error-handling.md)), §3 |
| Time / randomness | no clock read (`DateTimeOffset.UtcNow`, `GetUtcNow(`), no `Random.Shared` | `event.Ts`; seeded generator (engine-pipeline §4) |
| Threading | no `Task.Run(`, `Parallel.*`, `ThreadPool.QueueUserWorkItem` | the stage's own thread |
| Reflection / dynamic | no reflection, `GetType()`/`typeof(` checks, `dynamic`, `Expression.Compile`, `Activator` | source generators; shape decided at boot |
| Dispatch | `IRule[]` and `sealed` concrete types | never `IEnumerable<IRule>`/`List<IRule>` walked per event |
| Cancellation | `stoppingToken.IsCancellationRequested` once per loop iteration | not per event; exit at the loop boundary |

- Allocation scope: creating a new entity — a new order in `OrderBook.Submit` — may allocate the entity and
  its index entries; per-tick, per-fill and per-message paths stay 0 B. An entity free list is the documented
  optimization once a benchmark shows order creation on the critical path.

HARD RULE: no synchronous or awaited IO between an entry point and its terminal; persistence, publishing
and external calls are events written to a `Wait`-mode channel and performed by an egress writer.

HARD RULE: no LINQ, capturing lambdas, `params object[]`, string interpolation or boxing per event; the
JIT's escape analysis (stack-allocated small arrays and delegates) is a bonus, never a design input — it
does not stack-allocate closure objects.

## 3. Pure handlers return values

```csharp
namespace {{ROOT_NAMESPACE}}.Application.Orders.HotPath;

public interface ICommandHandler<TState> where TState : class
{
    // Reads the event and the state its stage owns; returns the outcome; queues its actions in `emit`.
    [HotPath]
    Result Handle(in Command command, TState state, ref EmitBuffer emit);   // Success() is cached: 0 B
}
```

| Rule | Value |
|---|---|
| Inputs | the event by `in`, the owned state by reference, an immutable snapshot of anything else — values a decision reads from it are recorded on the emitted event ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §4) |
| Output | the non-generic `Result`: the cached `Success()` and cached per-code failures (`static readonly`, constant reason) cost 0 B; decisions travel as emitted commands or events; `Result<T>` (one object per call) only where an outcome leaves per-event code; `ValueTask` only per [standards/async-hot-path.md](standards/async-hot-path.md) |
| Side effects | queued into `EmitBuffer`, a struct over an `EngineEvent[]` sized at boot (64 slots) — full is a defect the loop surfaces, never a resize; the stage loop drains it to channels AFTER the handler returns |
| Submission | a handler never calls an adapter, publisher or repository; it emits a command or event |
| Determinism | same (state, event) → same output, every time; replay depends on it |
| Faults | the stage loop is the only `catch (Exception)`: `*_INTERNAL` code, `engine.stage.faults` +1, continue |
| Fault budget | 10 faults in 60 s (template default) is non-transient: rethrow so the host stops |

Loop-boundary catch, heartbeat and back-off shape:
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §3.

HARD RULE: a handler performs no side effect; it returns a value and queues emissions. Submitting,
publishing or persisting inside a handler is a defect even when the call is asynchronous.

## 4. Timing marks ride on events

```csharp
public readonly record struct StageMarks(long Ingress, long Validated, long Owned, long Egress)
{
    public static long Now() => Stopwatch.GetTimestamp();                 // never GetUtcNow()
    public TimeSpan Total => Stopwatch.GetElapsedTime(Ingress, Egress);   // computed at the terminal
}
```

| Rule | Value |
|---|---|
| Source | `Stopwatch.GetTimestamp()` at each stage boundary; the ingress adapter takes `Ingress` at the socket |
| Transport | a `StageMarks` field on the event/command record; never a side dictionary keyed by id |
| Computation | `Stopwatch.GetElapsedTime(start, end)` at the terminal only; no `DateTimeOffset` subtraction |
| Output | one latency record per unit of work into the histogram, slow-step warning and latency line of [standards/latency-measurement.md](standards/latency-measurement.md) |
| Budget | `Ingress → Egress` p99 ≤ {{LATENCY_BUDGET_US}} µs; a change moving p99 by > 10 % needs §5 evidence |
| Replay | marks are ignored by the replay comparison and never feed a decision |

HARD RULE: marks are never logged per event and never read by a rule; they exist for the terminal's
latency record only.

## 5. Enforcement and measurement

| Gate | Mechanism |
|---|---|
| Compile | `BannedSymbols.HotPath.txt` (`Enumerable`, `String.Format`, `String.Concat`, `Random`); CA18xx as errors |
| Architecture | the ArchUnitNET test of §1 |
| Benchmark | a PR touching `.HotPath` includes BenchmarkDotNet output: `[MemoryDiagnoser]` `Allocated = 0 B` (entity creation excepted, §2), mean ±10 %; layout and CI gate: [quality/benchmarking.md](quality/benchmarking.md) |
| Review grep | the command below prints nothing for every `HotPath` folder |

```bash
grep -rnE --include='*.cs' -e '\.(Select|Where|Any|First|ToList|ToArray|OrderBy)\(' \
  -e '\$"|string\.(Format|Concat)\(|Task\.Run\(|\.Result\b|await ' $(find src -type d -name HotPath)
```

## Anti-patterns

- A `.HotPath` method that awaits a repository, publisher or HTTP client — emit an event; a writer does IO.
- `_logger.LogInformation(` per tick or per order — sample/aggregate; `Debug` behind `IsEnabled`.
- `orders.Where(o => o.Symbol == s).ToList()` per event — indexed array per key, filled by the owner.
- `Task.Run(() => Evaluate(...))` to "parallelize" a rule chain — the chain runs on the stage thread.
- `catch (Exception)` inside a rule or evaluator — only the stage loop catches.
- Timing by `DateTimeOffset.UtcNow - evt.ReceivedAt` — `Stopwatch.GetElapsedTime(marks.Ingress)`.
- Marks kept in a `ConcurrentDictionary<OrderId, long>` — a `StageMarks` field on the event.
- A "temporary" `Console.WriteLine(` or `Debug.WriteLine(` per event — remove; banned symbols.
- `IEnumerable<IRule> rules` injected and enumerated per event — `IRule[]` materialized once at boot.
- `[HotPath]` on a method outside a `.HotPath` namespace — move it; the ArchUnitNET test fails otherwise.
- A csproj with a `HotPath/` folder and no `<IsHotPathProject>true` — the banned list silently skips it.

## Sources

- Fowler, The LMAX Architecture — https://martinfowler.com/articles/lmax.html
- Aeron Cluster tutorial — https://github.com/aeron-io/aeron/wiki/Cluster-Tutorial
- Toub, Performance Improvements in .NET 10 (escape analysis) — https://devblogs.microsoft.com/dotnet/performance-improvements-in-net-10/
- Stopwatch.GetTimestamp — https://learn.microsoft.com/en-us/dotnet/api/system.diagnostics.stopwatch.gettimestamp
- Stopwatch.GetElapsedTime — https://learn.microsoft.com/en-us/dotnet/api/system.diagnostics.stopwatch.getelapsedtime
- Toub, An Introduction to System.Threading.Channels — https://devblogs.microsoft.com/dotnet/an-introduction-to-system-threading-channels/
- LoggerMessage source generation — https://learn.microsoft.com/en-us/dotnet/core/extensions/logging/source-generation
- Performance rules CA18xx — https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/quality-rules/performance-warnings
- BannedApiAnalyzers (dotnet/roslyn-analyzers) — https://github.com/dotnet/roslyn-analyzers
- Fowler, AsyncGuidance — https://github.com/davidfowl/AspNetCoreDiagnosticScenarios/blob/master/AsyncGuidance.md
- BenchmarkDotNet diagnosers — https://benchmarkdotnet.org/articles/configs/diagnosers.html

See also: [architecture/engine-pipeline.md](architecture/engine-pipeline.md) ·
[standards/memory-and-allocation.md](standards/memory-and-allocation.md) ·
[standards/async-hot-path.md](standards/async-hot-path.md) ·
[standards/latency-measurement.md](standards/latency-measurement.md)

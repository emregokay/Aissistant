# Async on the hot path

The engine's additions to [standards/async-discipline.md](standards/async-discipline.md): whether per-event
code may be asynchronous at all, synchronous fast paths, reusable `IValueTaskSource` operations,
`PoolingAsyncValueTaskMethodBuilder`, cancellation cost in hot loops and the boundary between dedicated
threads and async code. Which code is hot is defined by [architecture/hot-path.md](architecture/hot-path.md);
threads and channels by [standards/concurrency-and-channels.md](standards/concurrency-and-channels.md).

## 1. Asynchronous at all?

| Member | Shape | Owner of the details |
|---|---|---|
| Handler, rule or evaluator over in-memory state | synchronous; returns `Result` or a value | hot-path §3 |
| Port a stage calls whose normal path completes synchronously (submit queued into the adapter's send channel, cache hit) | `ValueTask<T>` | §2 |
| Loop that suspends on its normal path (socket reader, stream writer) | `async` method in a `BackgroundService` | §4 for pooling |
| Request-reply from async code into a stage | `IValueTaskSource<T>` slot | §3 |
| Cold path (admin RPC, startup, reporting) | `Task` | async-discipline §5 |

- An interface is asynchronous only when one of its implementations suspends on its normal path; when every
  implementation is CPU-only over in-memory state it returns a plain value, even if a later implementation
  "might" need IO — that IO becomes an event (hot-path §2).
- An `async` method without `await` fails the build (CS1998 under `TreatWarningsAsErrors`); a ready value is
  returned as `ValueTask.FromResult(x)` or `new ValueTask<T>(x)` from a method without `async`.
- `ConfigureAwait`: the project-kind table of async-discipline §4 applies unchanged — engine Application,
  Infrastructure and Host projects do not use it.

HARD RULE: a `ValueTask` port called by a stage completes synchronously on its normal path; a port whose
normal path suspends is redesigned so that its IO runs behind a channel, never inside the stage.

## 2. Synchronous fast paths

```csharp
public sealed class QueuedSubmitPort(ChannelWriter<OutboundCommand> sends) : ISubmitPort
{
    public ValueTask<Result> SubmitAsync(in OutboundCommand command, CancellationToken cancellationToken) =>
        sends.TryWrite(command)
            ? new ValueTask<Result>(Result.Success())                 // normal path: completed, 0 B
            : SubmitSlowAsync(command, cancellationToken);            // send channel full: may suspend

    private async ValueTask<Result> SubmitSlowAsync(OutboundCommand command,
        CancellationToken cancellationToken)
    {
        await sends.WriteAsync(command, cancellationToken);
        return Result.Success();
    }
}

// on the stage thread: consume exactly once, never block
ValueTask<Result> submitted = submitPort.SubmitAsync(in command, stoppingToken);
if (submitted.IsCompletedSuccessfully)
{
    Apply(submitted.Result);
}
else
{
    pendingOutcomes.Watch(command.Id, submitted.AsTask());       // the outcome returns as an ingress event
}
```

| Side | Rule |
|---|---|
| Implementer | a method without `async` returns a completed `ValueTask` on the normal path; the slow path is a separate `async` method |
| Caller on a stage thread | `IsCompletedSuccessfully` → `.Result`, the one consumption; otherwise `.AsTask()` once and hand-off |
| Caller in an async loop | `await` directly — a completed `ValueTask` does not suspend |
| Faulted or cancelled | `IsCompletedSuccessfully` is `false`: the hand-off observes the exception; `.Result` is never read |

- The hand-off (`pendingOutcomes.Watch`) attaches one continuation that turns the outcome into an event on
  the ingress path, so the owning stage applies it in journal order like any other input
  ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §1).
- The slow path allocates (task, continuation); a steady-state `[MemoryDiagnoser]` benchmark of the port
  call shows `Allocated = 0 B`, proving the normal path never takes it
  ([quality/benchmarking.md](quality/benchmarking.md)).

HARD RULE: a dedicated stage thread never blocks on an awaitable — `.Wait()`, `.GetAwaiter().GetResult()`,
`.Result` on an incomplete `ValueTask`, `.AsTask().Wait()`; a pending result comes back as an event.

## 3. Reusable operations: `IValueTaskSource<T>`

```csharp
public sealed class ReplySlot<T> : IValueTaskSource<T>          // one outstanding request per slot
{
    private ManualResetValueTaskSourceCore<T> _core = new() { RunContinuationsAsynchronously = true };

    public ValueTask<T> Pending => new(this, _core.Version);    // awaited by the requester
    public void Complete(T value) => _core.SetResult(value);    // called by the stage thread
    public void Fail(Exception error) => _core.SetException(error);

    public T GetResult(short token)
    {
        bool done = token == _core.Version && _core.GetStatus(token) != ValueTaskSourceStatus.Pending;
        try { return _core.GetResult(token); }                  // stale token or early read throws
        finally { if (done) _core.Reset(); }                    // reusable only after a completed read
    }

    public ValueTaskSourceStatus GetStatus(short token) => _core.GetStatus(token);
    public void OnCompleted(Action<object?> continuation, object? state, short token,
        ValueTaskSourceOnCompletedFlags flags) => _core.OnCompleted(continuation, state, token, flags);
}
```

| Rule | Value |
|---|---|
| Core | `ManualResetValueTaskSourceCore<T>`; hand-written continuation or state logic is forbidden |
| Field | never `readonly` — the core is a mutable struct and a `readonly` field would copy it |
| Continuations | `RunContinuationsAsynchronously = true`; otherwise the requester's code runs on the stage thread |
| Reset | inside `GetResult`, after the result is taken — never in `Complete`; the slot returns to its owner then |
| Concurrency | one outstanding operation per instance; starting a second one while pending is a programming fault |
| Misuse | a second `await` of the same `ValueTask` throws `InvalidOperationException`; a unit test asserts it |
| Proof | a `[MemoryDiagnoser]` benchmark shows 0 B per request-reply at steady state |

HARD RULE: an `IValueTaskSource<T>` wraps `ManualResetValueTaskSourceCore<T>` with
`RunContinuationsAsynchronously = true`, resets only inside `GetResult` and serves one operation at a time.

## 4. `PoolingAsyncValueTaskMethodBuilder`

```csharp
[AsyncMethodBuilder(typeof(PoolingAsyncValueTaskMethodBuilder<>))]    // .NET 6+, opted in per method
private async ValueTask<int> ReceiveFrameAsync(Memory<byte> buffer, CancellationToken cancellationToken)
{
    int read = await _socket.ReceiveAsync(buffer, SocketFlags.None, cancellationToken);
    return _decoder.Consume(buffer.Span[..read]);
}
```

| Condition | Verdict |
|---|---|
| The method suspends on its normal path and runs per frame or event | candidate |
| A `[MemoryDiagnoser]` benchmark shows the state-machine box on every call | required before the attribute |
| The same benchmark with the attribute: `Allocated` falls and `Mean` does not rise | keep (benchmarking §1); otherwise revert |
| The method usually completes synchronously | never — a synchronous completion allocates nothing already |
| The TFM moves past `net10.0` (runtime-native async is the default from `net11.0`) | re-measure every use; remove it where the gain is gone |

- The builder recycles the object behind a consumed `ValueTask`, so the awaited-once rule (async-discipline
  §5, CA2012) is what keeps a late second consumer from reading a recycled object.

HARD RULE: `PoolingAsyncValueTaskMethodBuilder` appears only on methods whose benchmark in `benchmarks/`
shows the allocation it removes; an attribute without that benchmark is deleted.

## 5. Cancellation on hot loops

| Rule | Value |
|---|---|
| Where the token is checked | once per loop iteration as `IsCancellationRequested`, then a normal exit (hot-path §2) |
| Per event | no `new CancellationTokenSource`, `CreateLinkedTokenSource`, `Register` or `CancelAfter` |
| Timeouts inside a stage | `TimerFired` events (engine-pipeline §4), never a token source per item |
| Linked sources | created once per loop or session at start and disposed at stop |
| Waking an idle async consumer | `writer.Complete()`: once drained, `WaitToReadAsync` returns `false` — no exception |
| Pipelines | `PipeReader.CancelPendingRead()`: the pending read returns `IsCanceled`, no exception |
| `OperationCanceledException` | caught only at the loop boundary (async-discipline §3) |

- `ThrowIfCancellationRequested()` belongs in cold CPU loops; a hot loop tests the flag and `break`s.

HARD RULE: no per-event `CancellationTokenSource`, linked token, `Register` callback or `CancelAfter`;
deadlines of work inside the engine are timer events.

## Anti-patterns

- `async ValueTask<Result> EvaluateAsync(` whose body never awaits — synchronous `Result Evaluate(`.
- `await submitPort.SubmitAsync(` inside a `[HotPath]` handler — the handler emits; the stage calls the port.
- `.GetAwaiter().GetResult()` or `.AsTask().Wait()` on a stage thread — the §2 hand-off.
- `readonly ManualResetValueTaskSourceCore<` — remove `readonly`; `_core.Reset()` in `Complete(` — reset
  in `GetResult`.
- `new TaskCompletionSource` per event for a reply — a reused `ReplySlot<T>`.
- `[AsyncMethodBuilder(typeof(PoolingAsyncValueTaskMethodBuilder` without a benchmark — delete it.
- `CreateLinkedTokenSource(`, `new CancellationTokenSource(`, `.Register(` in a per-event method.
- `ThrowIfCancellationRequested()` per event — one flag test per loop iteration.
- `Task.FromResult(` returned per event from a `Task<T>` port — a `ValueTask<T>` port.
- `.ConfigureAwait(false)` in engine Application code — async-discipline §4.

## Sources

- Toub, Understanding the Whys, Whats, and Whens of ValueTask — https://devblogs.microsoft.com/dotnet/understanding-the-whys-whats-and-whens-of-valuetask/
- PoolingAsyncValueTaskMethodBuilder — https://learn.microsoft.com/en-us/dotnet/api/system.runtime.compilerservices.poolingasyncvaluetaskmethodbuilder
- Toub, ConfigureAwait FAQ — https://devblogs.microsoft.com/dotnet/configureawait-faq/ · Fowler, AsyncGuidance — https://github.com/davidfowl/AspNetCoreDiagnosticScenarios/blob/master/AsyncGuidance.md
- Toub, An Introduction to System.Threading.Channels — https://devblogs.microsoft.com/dotnet/an-introduction-to-system-threading-channels/
- System.IO.Pipelines — https://learn.microsoft.com/en-us/dotnet/standard/io/pipelines
- Toub, Performance Improvements in .NET 11 (runtime async) — https://devblogs.microsoft.com/dotnet/performance-improvements-in-net-11/ · What's new in .NET 11 — https://learn.microsoft.com/en-us/dotnet/core/whats-new/dotnet-11/overview
- BenchmarkDotNet diagnosers — https://benchmarkdotnet.org/articles/configs/diagnosers.html

See also: [standards/async-discipline.md](standards/async-discipline.md) ·
[architecture/hot-path.md](architecture/hot-path.md) ·
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) ·
[architecture/engine-pipeline.md](architecture/engine-pipeline.md) ·
[quality/benchmarking.md](quality/benchmarking.md)

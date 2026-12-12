# Async discipline

Governs how every project writes, awaits, cancels and hands off asynchronous work: signatures, blocking
bans, `CancellationToken` flow, `ConfigureAwait` policy, `Task` versus `ValueTask` basics, streams and
continuations. It is NOT the hosted-service lifecycle
([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md)) and NOT the analyzer severity
table ([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md)); rule ids here are
references, severities live there.

## 1. Signatures

| Rule | Value |
|---|---|
| Return type | `Task`/`Task<T>` default; `ValueTask` per §5; `IAsyncEnumerable<T>` for streams |
| Name | every member returning an awaitable ends in `Async` (VSTHRD200), interface members included |
| Token position | `CancellationToken cancellationToken` is the LAST parameter (CA1068) |
| Token presence | mandatory when the method awaits IO; `= default` only on packable-library public APIs |
| `out`/`ref` | not allowed on `async` methods (compiler); return a record or tuple |
| Null task | never return `null` from a `Task`-returning method (VSTHRD114); use `Task.CompletedTask` |

```csharp
public interface IAccountRepository
{
    Task<Account?> FindAsync(AccountId id, CancellationToken cancellationToken);    // Task: §5 default
    Task SaveAsync(Account account, CancellationToken cancellationToken);
    IAsyncEnumerable<Account> ListAsync(AccountQuery query, CancellationToken cancellationToken);
}
```

HARD RULE: `async void` is forbidden in every project, including event handlers and tests (VSTHRD100);
a callback that must return `void` calls a `Task`-returning method and observes the task.

## 2. Blocking and sync-over-async

| Forbidden | Use instead |
|---|---|
| `.Result`, `.Wait()`, `.GetAwaiter().GetResult()` | `await` |
| `Task.WaitAll(`, `Task.WaitAny(` | `await Task.WhenAll(` / `await Task.WhenAny(` |
| `Thread.Sleep(` | `await Task.Delay(delay, timeProvider, cancellationToken)` |
| sync call inside an `async` method when an async overload exists (CA1849) | the `*Async` overload |
| `Task.WhenAny(task, Task.Delay(timeout))` as a timeout | `task.WaitAsync(timeout, timeProvider, ct)` |
| `AsyncLocal<T>` holding an `IDisposable` or a non-thread-safe object | pass the object as a parameter |

HARD RULE: sync-over-async (`.Result`, `.Wait()`, `.GetAwaiter().GetResult()`, `Task.WaitAll`,
`Task.WaitAny`) is forbidden everywhere; the entry point is `static async Task Main` or top-level `await`
(VSTHRD002, MA0042, MA0045, `BannedSymbols.txt`).

## 3. Cancellation

| Rule | Value |
|---|---|
| Forward | the received token goes to EVERY awaited call that accepts one (CA2016, MA0040) |
| `None` | `CancellationToken.None` / `default` is forbidden while a token is in scope |
| Loops | `while (!ct.IsCancellationRequested)`; CPU loops call `ct.ThrowIfCancellationRequested()` |
| Timeouts | `new CancellationTokenSource(timeout, timeProvider)` or a linked source; always disposed |
| Registrations | every `CancellationTokenRegistration` from `Register(...)` is disposed |
| Catching | `OperationCanceledException` is caught only at a loop or request boundary |
| Meaning | cancellation is a clean exit: no `Error` log, no retry, no health degradation |

- A caught `OperationCanceledException` is cancellation only when the token's `IsCancellationRequested`
  is `true`; otherwise it is a fault and propagates
  ([standards/error-handling.md](standards/error-handling.md)).
- Shutdown relies on the chain `HostOptions.ShutdownTimeout` → `stoppingToken` → every awaited call.

HARD RULE: a method that performs or awaits IO takes a `CancellationToken` and forwards it; a token that
stops at any layer breaks graceful shutdown and request abort.

## 4. `ConfigureAwait` policy by project kind

| Project kind | `ConfigureAwait(false)` | CA2007 / MA0004 |
|---|---|---|
| Packable (`IsPackable=true`) | on every `await` | `warning`, `output_kind = DynamicallyLinkedLibrary` |
| App-internal library (Domain, Application, Infrastructure) | not used | `none` |
| Host / Worker executable | not used | `none` |
| Test and benchmark projects | not used | `none` |

- Generic Host and ASP.NET Core have no `SynchronizationContext`; `ConfigureAwait(false)` there changes
  nothing and hides the one project kind where it matters.
- The `.editorconfig` lines that scope CA2007 belong to
  [standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md).

## 5. `Task` versus `ValueTask` (basics)

| Need | Return |
|---|---|
| Public API awaited by unknown callers | `Task` / `Task<T>` |
| Interface on a per-event path where synchronous completion dominates | `ValueTask` / `ValueTask<T>` |
| Value already available | `Task.FromResult(x)`, `ValueTask.FromResult(x)`, `Task.CompletedTask` |
| Result stored, combined (`WhenAll`) or awaited more than once | `Task`, or `valueTask.AsTask()` once |

HARD RULE: a `ValueTask` is awaited exactly once and directly (CA2012); `Task.WhenAll` over `ValueTask`s,
`ValueTask` fields and `.Result` on an incomplete `ValueTask` are forbidden.

<!-- IF:dotnet.profile=engine -->
Pooling (`IValueTaskSource`, `PoolingAsyncValueTaskMethodBuilder`), synchronous fast paths and hot-loop
cancellation: [standards/async-hot-path.md](standards/async-hot-path.md).
<!-- /IF -->

## 6. Background work and continuations

| Situation | Rule |
|---|---|
| Long-running loop | a `BackgroundService` or a dedicated named `Thread`; never `Task.Run` around a loop |
| CPU-bound work from an async caller | `await Task.Run(() => Compute(input), ct)` — the caller awaits it |
| Fire-and-forget | forbidden (VSTHRD110, MA0134); every task is awaited or owned by a hosted service |
| Timer callbacks | `PeriodicTimer` awaited in a loop; never `System.Threading.Timer` with an async lambda |
| Async critical section | `SemaphoreSlim.WaitAsync(ct)` + `try/finally`; `lock` bodies: no `await`, no IO |
| Parallel fan-out | `Parallel.ForEachAsync` with `MaxDegreeOfParallelism` set and the token passed |

HARD RULE: `Task.Run` never hosts a long-running loop and is never fire-and-forget.

HARD RULE: every `TaskCompletionSource` is created with
`TaskCreationOptions.RunContinuationsAsynchronously`; without it the completer runs the awaiter's
continuation inline and can stall the completing thread.

Unobserved-exception handlers and the `BackgroundService` contract:
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md).
<!-- IF:dotnet.profile=engine -->
Dedicated threads and channel hand-off:
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md).
<!-- /IF -->

## 7. Streams (`IAsyncEnumerable<T>`)

- Producers are `async IAsyncEnumerable<T> ...Async(..., [EnumeratorCancellation] CancellationToken ct)`;
  without the attribute `WithCancellation` is silently ignored.
- Consumers write `await foreach (var item in source.WithCancellation(cancellationToken))`.
- A producer never materialises the whole sequence (`ToListAsync`) and never `yield`s inside a `lock`.
- Argument validation happens in a synchronous wrapper that returns the iterator, so a bad call fails at
  the call site, not at the first `MoveNextAsync`.

Enforcement ids used above: VSTHRD100/002/110/114/200 (Microsoft.VisualStudio.Threading.Analyzers),
MA0004/0040/0042/0045/0134 (Meziantou.Analyzer), CA1068/1849/2007/2012/2016 (NetAnalyzers), RS0030
(BannedApiAnalyzers, `BannedSymbols.txt`). Severities and the banned-symbol list:
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md).

## Anti-patterns

- `async void` — return `Task`; a `void` callback calls a `Task` method and observes it.
- `.Result` / `.Wait()` / `.GetAwaiter().GetResult()` / `Task.WaitAll(` — `await`.
- `CancellationToken.None` or `default` passed while a token parameter is in scope — forward it.
- `new TaskCompletionSource<` without `RunContinuationsAsynchronously` — add the option.
- `Task.Run(` around a `while` loop, or not awaited — `BackgroundService` / dedicated thread.
- `ConfigureAwait(false)` in a project without `IsPackable=true` — remove; policy in §4.
- `Task.WhenAll(` over `ValueTask`s, `await` on a `ValueTask` field — `.AsTask()` once or return `Task`.
- `Task.WhenAny(task, Task.Delay(` as a timeout — `task.WaitAsync(timeout, timeProvider, ct)`.
- `catch (OperationCanceledException)` that logs `Error` or retries — cancellation is a clean exit.
- `IAsyncEnumerable` producer without `[EnumeratorCancellation]` — add it.
- `Task.Delay(` in tests — `FakeTimeProvider.Advance` ([quality/testing.md](quality/testing.md)).

## Sources

- Fowler — https://github.com/davidfowl/AspNetCoreDiagnosticScenarios/blob/master/AsyncGuidance.md
- Toub, ConfigureAwait FAQ — https://devblogs.microsoft.com/dotnet/configureawait-faq/
- ValueTask — https://devblogs.microsoft.com/dotnet/understanding-the-whys-whats-and-whens-of-valuetask/
- CA2007 — https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/quality-rules/ca2007
- VSTHRD analyzers — https://microsoft.github.io/vs-threading/analyzers/index.html
- Meziantou.Analyzer — https://github.com/meziantou/Meziantou.Analyzer
- TimeProvider — https://learn.microsoft.com/en-us/dotnet/standard/datetime/timeprovider-overview
- Hosted services — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/host/hosted-services

See also: [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/coding-style.md](standards/coding-style.md) ·
[standards/resilience.md](standards/resilience.md) · [quality/testing.md](quality/testing.md)

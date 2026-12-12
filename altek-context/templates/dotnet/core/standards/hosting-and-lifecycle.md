# Hosting & Lifecycle

How a process starts, runs its workers and stops: the Generic Host contract, `BackgroundService` rules,
start/stop order, the shutdown budget and drain, health probes and the injected clock. Service lifetimes
belong to [standards/dependency-injection.md](standards/dependency-injection.md), general async rules to
[standards/async-discipline.md](standards/async-discipline.md), unit files and container settings to
[build/containers-and-deployment.md](build/containers-and-deployment.md).

## 1. Host options

| Setting | Rule |
|---|---|
| Lifetime | `ConsoleLifetime` (SIGINT/SIGTERM/SIGQUIT) by default; `Services.AddSystemd()` under systemd |
| Stop trigger | `IHostApplicationLifetime.StopApplication()`; `Environment.Exit` is forbidden |
| `ShutdownTimeout` | set explicitly: 20 s template default, ≤ orchestrator grace period − 10 s |
| `StartupTimeout` | set explicitly when start-up has a budget (replay, warm-up); default infinite |
| `ServicesStartConcurrently` / `ServicesStopConcurrently` | `false` (default); `true` needs an ADR |
| `BackgroundServiceExceptionBehavior` | `StopHost` (default); `Ignore` is forbidden |

Workers are registered in Host `AddHost()` with `AddHostedService<T>()`; an instance that must also be
injectable is registered `AddSingleton<T>()` + `AddHostedService(sp => sp.GetRequiredService<T>())`.

## 2. Worker hosting decision

| Work | Host it as | Never |
|---|---|---|
| Long-running loop (consumer, poller, reader) | `BackgroundService` | `Task.Run(async () => ...)` |
| One-shot start/stop work (warm-up, checks) | `IHostedLifecycleService` | `Program.cs` inline awaits |
| Periodic work | `PeriodicTimer(period, time)` inside a `BackgroundService` | `System.Timers.Timer` |
| Spinning/blocking loop needing identity or priority | `Thread` owned by a `BackgroundService` | `Task.Run` |
| Fan-out of short tasks | `Task.WhenAll` bounded by a channel or `SemaphoreSlim` | fire-and-forget |

HARD RULE: `Task.Run(` is not a hosting mechanism; every long-lived loop is a hosted service (or a thread it
owns) so the host observes its exceptions, cancellation and stop order.

## 3. `BackgroundService` contract

```csharp
public sealed class EventWriter(ChannelReader<DomainEvent> events, IEventStore store,
    TimeProvider time, WorkerHeartbeats beats, ILogger<EventWriter> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        await Task.Yield();                                               // 1 never block host start-up
        var backoff = new DecorrelatedJitter(TimeSpan.FromSeconds(1), TimeSpan.FromSeconds(30));
        while (await events.WaitToReadAsync(stoppingToken))               // 2 ends on cancellation
        {
            try
            {
                while (events.TryPeek(out var evt))                       // 6 a failure keeps it queued
                {
                    await store.AppendAsync(evt, stoppingToken);          // 3 token flows into IO
                    _ = events.TryRead(out _);                            // dequeued only after success
                }
                beats.Touch(nameof(EventWriter), time); backoff.Reset();  // 4 liveness heartbeat
            }
            catch (Exception ex) when (!stoppingToken.IsCancellationRequested)
            {
                logger.EventWriterFailed(ex);                              // 5 boundary catch, logged
                await Task.Delay(backoff.Next(), time, stoppingToken);    // 6 back off, retry the item
            }
        }
    }
}
```

| # | Rule |
|---|---|
| 1 | first `await` before any blocking work; start-up work goes to `StartAsync`/`StartingAsync` |
| 2 | every wait takes `stoppingToken`; cancellation is the normal exit, never an `Error` log |
| 3 | the token flows into every IO call; `CancellationToken.None` never appears in a worker |
| 4 | one heartbeat touch per iteration or timer tick; liveness (§5) reads it |
| 5 | `catch (Exception)` only at the loop boundary: log `Error`, mark `Degraded`, continue |
| 6 | retry delay = decorrelated jitter `min(cap, rand(base, prev × 3))`, base 1 s, cap 30 s; the failed item is retried, never skipped (peek-then-dequeue needs a `Wait`-mode, single-reader channel) |
| 7 | a must-deliver sink drains on stop: `StopAsync` awaits `events.Completion.WaitAsync(ct)`, then `base.StopAsync(ct)` in `finally` |

`WorkerHeartbeats` is a singleton `ConcurrentDictionary<string, long>` of `GetTimestamp()` values. Scoped
dependencies come from `IServiceScopeFactory.CreateAsyncScope()` per unit of work, never the constructor.
A non-transient fault (corrupt state, invariant breach) is rethrown so `StopHost` restarts the process
([standards/error-handling.md](standards/error-handling.md)). One worker owns one responsibility; workers
exchange data through channels, never through `IEnumerable<IHostedService>`.

## 4. Start, stop and drain

| Phase | Sequence | Order rule |
|---|---|---|
| Start | `StartingAsync` → `StartAsync` in registration order → `StartedAsync` | sinks first, ingress last |
| Stop | `ApplicationStopping` → `StoppingAsync` → `StopAsync` in reverse order | ingress first, sinks last |

Drain steps, all inside `ShutdownTimeout` (budgets are template defaults, sum ≤ 20 s):

| Step | Action | Budget |
|---|---|---|
| 1 | readiness → Unhealthy; ingress stops reading and calls `writer.Complete()` on its channels | 1 s |
| 2 | consumers drain to `reader.Completion`; must-deliver channels empty, feed channels may drop | 10 s |
| 3 | persistence/outbox/journal flushed; adapters send their close or cancel messages | 5 s |
| 4 | connections, gRPC channels and data sources disposed; telemetry flushed | 4 s |

- Kubernetes `terminationGracePeriodSeconds` (default 30 s) or systemd `TimeoutStopSec` ≥ timeout + 10 s.
- Work that cannot finish in budget is made resumable (journal, outbox, cursor); the budget is not raised.

<!-- IF:dotnet.profile=engine -->
Engine drain order is ingress → stages → writers; command and event channels are drained, never dropped;
full modes: [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §3; capacities:
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md).
<!-- /IF -->

HARD RULE: `HostOptions.ShutdownTimeout` is set explicitly and every worker finishes `StopAsync` inside it;
a worker that needs longer is redesigned, the timeout never exceeds the orchestrator grace period.

## 5. Health probes

| Endpoint | Tag | Checks | Unhealthy (503) means |
|---|---|---|---|
| `/alive` | `live` | worker heartbeat older than 3 × its period (cap 30 s); NO dependency checks | restart |
| `/health` | `ready` | store ping, venue session, cache, outbox lag; each `timeout` ≤ 1 s | out of rotation |
| `/health/startup` | `startup` | replay done, snapshot loaded, warm-up flag | keep waiting |

```csharp
builder.Services.AddHealthChecks()
    .AddCheck<WorkerHeartbeatCheck>("workers", tags: ["live"], timeout: TimeSpan.FromSeconds(1))
    .AddCheck<StoreCheck>("store", tags: ["ready"], timeout: TimeSpan.FromSeconds(1));
var live = new HealthCheckOptions { Predicate = r => r.Tags.Contains("live") };   // same shape for "ready"
app.UseHealthChecks("/alive", mgmt.Port, live);    // answers only when Connection.LocalPort == mgmt.Port
```

- Mapped in EVERY environment; `mgmt.Port` (`ManagementOptions`, env `Management__Port`) is a second
  Kestrel URL the ingress never exposes. The port is matched on `HttpContext.Connection.LocalPort` (the
  `UseHealthChecks(path, port, options)` overload), never with `RequireHost`: the Host header is
  client-controlled. With a single port: `MapHealthChecks(...).RequireAuthorization()`.
- Healthy and Degraded return 200; Degraded = serve and alert. A dependency outage marks readiness, never
  liveness. A check reads cached state (last heartbeat, last ping) and never makes the expensive call.
- Kubernetes probe defaults are `periodSeconds` 10, `timeoutSeconds` 1, `failureThreshold` 3; the startup
  budget `failureThreshold × periodSeconds` covers the measured start-up time.
- A worker host without Kestrel adds the management URL through `WebApplication.CreateBuilder`.
<!-- IF:dotnet.grpc -->
- gRPC hosts also serve the checks with `AddGrpcHealthChecks()` + `MapGrpcHealthChecksService()`
  ([standards/grpc.md](standards/grpc.md)).
<!-- /IF -->

HARD RULE: liveness never depends on an external system; readiness never reports Healthy before every worker
has finished its start-up work.

HARD RULE: health endpoints are mapped in all environments and are never open on the public ingress: a
management port matched on `Connection.LocalPort` (never `RequireHost`) or authorization guards them.

## 6. The clock

| Need | API | Forbidden |
|---|---|---|
| Registration | Host: `TryAddSingleton(TimeProvider.System)`; consumers inject it | `.System` elsewhere |
| Wall clock | `time.GetUtcNow()` (`DateTimeOffset`) | `DateTime.Now/UtcNow`, `DateTimeOffset.Now/UtcNow` |
| Durations | `time.GetTimestamp()` + `time.GetElapsedTime(start)` | subtracting two `GetUtcNow()` values |
| Delays, timeouts | `Task.Delay(ts, time, ct)`, `new CancellationTokenSource(ts, time)` | `Thread.Sleep` |
| Timers | `new PeriodicTimer(period, time)`, `time.CreateTimer(...)` | `System.Timers.Timer` |
| Tests | `FakeTimeProvider` (`Microsoft.Extensions.TimeProvider.Testing`) + `Advance()` | real waits |

Clock reads and `Thread.Sleep` fail the build through `build/BannedSymbols.txt`; the timer and delay rows
are review checks ([standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) §5).
<!-- IF:dotnet.profile=engine -->
Event timestamps, latency clocks and money precision:
[standards/time-and-money.md](standards/time-and-money.md).
<!-- /IF -->

HARD RULE: time flows from the injected `TimeProvider`; direct clock, delay and timer APIs are forbidden
outside `Program.cs`.

## Anti-patterns

- `Task.Run(` with a `while (` body; `_ = DoWorkAsync(` fire-and-forget — hosted service.
- `while (!stoppingToken.IsCancellationRequested)` + `Task.Delay(1000` polling — timer or channel waits.
- `catch (Exception) { }` / `catch { return; }` in a worker — boundary catch with log and backoff.
- `catch (OperationCanceledException)` logging `Error` on shutdown — filter on `stoppingToken`.
- `BackgroundServiceExceptionBehavior.Ignore`; `Environment.Exit(`; `Process.GetCurrentProcess().Kill(`.
- `MapHealthChecks(` inside `if (app.Environment.IsDevelopment())` — map in every environment.
- `.RequireHost($"*:{` on a health or management endpoint — spoofable Host header; match `LocalPort`.
- `new PeriodicTimer(TimeSpan.` without a `TimeProvider`; `DateTime.UtcNow` inside a worker.
- `ShutdownTimeout = TimeSpan.FromMinutes(` — a slow stop is a drain defect, not a timeout defect.

## Sources

- .NET Generic Host — https://learn.microsoft.com/en-us/dotnet/core/extensions/generic-host
- Hosted services — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/host/hosted-services
- Breaking change: `BackgroundService` exceptions stop the host —
  https://learn.microsoft.com/en-us/dotnet/core/compatibility/core-libraries/6.0/hosting-exception-handling
- Health checks in ASP.NET Core — https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/health-checks
- Kubernetes liveness, readiness and startup probes —
  https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/
- TimeProvider overview — https://learn.microsoft.com/en-us/dotnet/standard/datetime/timeprovider-overview
- `PeriodicTimer` ctor — https://learn.microsoft.com/en-us/dotnet/api/system.threading.periodictimer.-ctor
- AWS, backoff and jitter — https://aws.amazon.com/blogs/architecture/exponential-backoff-and-jitter/

See also: [standards/dependency-injection.md](standards/dependency-injection.md) ·
[standards/async-discipline.md](standards/async-discipline.md) ·
[standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[standards/logging.md](standards/logging.md) · [standards/observability.md](standards/observability.md) ·
[build/containers-and-deployment.md](build/containers-and-deployment.md)

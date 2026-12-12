# Example: add a pipeline stage

One engine feature walked from Domain type to context sync in the order of
[development/ai-rules.md](development/ai-rules.md) §1: a deadband stage that forwards a feed value to external
subscribers only when it moved at least `Updates:DeadbandBps` from the last value forwarded for its key. This
file is code — rules and numbers belong to the docs each step links; blocks omit usings and namespaces.

## 0. Map

| Step | Files (under `src/`, `tests/`, `benchmarks/`) | Rules from |
|---|---|---|
| 1 Domain | `{{ROOT_NAMESPACE}}.Domain/Updates/ValueUpdate.cs` · `Codes.cs` | [standards/error-handling.md](standards/error-handling.md) §3 |
| 2 Application | `.Application/Updates/`: `UpdateOptions.cs` · `UpdateChannels.cs` · `HotPath/DeadbandFilter.cs`; `Ports/IValueUpdatePublisher.cs`; `Engine/EngineChannels.cs` | [architecture/hot-path.md](architecture/hot-path.md) · [standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) |
| 3 Adapter | `.Infrastructure/Redis/RedisValueUpdatePublisher.cs` · `UpdateWire.cs` | [architecture/architecture.md](architecture/architecture.md) §5 · [standards/resilience.md](standards/resilience.md) §6 |
| 4 Host | `.Host/DependencyInjection.cs` (`AddHost()`, called from `Program.cs`) · `Workers/UpdateStage.cs` · `Workers/ValueUpdateWriter.cs` | [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §3 |
| 5 Tests, benchmark | `.Application.Tests/Updates/` · `.Host.Tests/` · `.Infrastructure.Tests/Redis/` · `.IntegrationTests/` · `.Benchmarks/Updates/` | [quality/testing.md](quality/testing.md) §6 |
| 6 Context | the §6 table | [development/ai-rules.md](development/ai-rules.md) §6 |

Assumed shapes (illustrative; the repository's own types replace them): `FeedEvent` = `Key` (`KeyId`, dense id
interned at ingress), `Value` (`decimal`), `Ts` (ingress stamp), `Marks`; `EngineMetrics` is the class of
[standards/latency-measurement.md](standards/latency-measurement.md) §3 with its channel and fault counters;
`UpdateMetrics` owns the `{{ROOT_NAMESPACE}}.Updates` meter (counter `updates.events`, tags `result`, `code`).
Rename `Updates`, `UPDATE_` and the files; keep the shapes.

## 1. Domain

- `Domain/Updates/ValueUpdate.cs`: `public readonly record struct ValueUpdate(KeyId Key, decimal Value,
  DateTimeOffset Ts);` — `Ts` is copied from the feed event, never re-read from a clock.
- `Domain/Updates/Codes.cs` ([examples/result-and-options.md](examples/result-and-options.md) §3 shape):
  `UpdateKeyLimitExceeded = "UPDATE_KEY_LIMIT_EXCEEDED"` (key id ≥ `MaxKeys`: counted, not forwarded),
  `UpdatePublishUnavailable = "UPDATE_PUBLISH_UNAVAILABLE"` (the transport failed a batch).

## 2. Application

`UpdateOptions` (`SectionName = "Updates"`) is the four-part set of
[examples/result-and-options.md](examples/result-and-options.md) §4 with two `required` members:
`[Range(1, 10_000)] int DeadbandBps` (10 = 0.10 % of the last value) and `[Range(1, 1_048_576)] int MaxKeys`.

```csharp
// src/{{ROOT_NAMESPACE}}.Application/Engine/EngineChannels.cs — two specs added (feed row, event row)
public static readonly ChannelSpec UpdatesFeed =
    new("updates.feed", 8_192, BoundedChannelFullMode.DropOldest, SingleWriter: true, SingleReader: true);
public static readonly ChannelSpec UpdatesPublish =
    new("updates.publish", 131_072, BoundedChannelFullMode.Wait, SingleWriter: true, SingleReader: true);
```

```csharp
// src/{{ROOT_NAMESPACE}}.Application/Updates/HotPath/DeadbandFilter.cs
public sealed class DeadbandFilter                                     // one writer: the UpdateStage loop
{
    private static readonly Result s_keyLimit =                       // cached: a reject allocates nothing
        Result.Failure(Codes.UpdateKeyLimitExceeded, "key id at or above Updates:MaxKeys");

    private readonly decimal _band;
    private readonly Last[] _last;                                     // index = KeyId.Value

    public DeadbandFilter(IOptions<UpdateOptions> options)
    {
        _band = options.Value.DeadbandBps / 10_000m;
        _last = new Last[options.Value.MaxKeys];                       // allocated once, at boot
    }

    [HotPath]
    public Result Handle(in FeedEvent evt, out bool forward)
    {
        forward = false;
        uint key = (uint)evt.Key.Value;
        if (key >= (uint)_last.Length)
        {
            return s_keyLimit;
        }
        ref Last last = ref _last[key];
        if (!last.Seen || Math.Abs(evt.Value - last.Value) >= Math.Abs(last.Value) * _band)
        {
            last = new Last(evt.Value, Seen: true);
            forward = true;
        }
        return Result.Success();
    }

    private readonly record struct Last(decimal Value, bool Seen);
}
```

- `Updates/UpdateChannels.cs`, a singleton: `Feed = EngineChannels.Create<FeedEvent>(UpdatesFeed, _ =>
  metrics.ChannelDropped(UpdatesFeed.Name))`, `Publish = EngineChannels.Create<ValueUpdate>(UpdatesPublish)`.
- Port `Ports/IValueUpdatePublisher.cs`: `Task<Result> PublishAsync(ReadOnlyMemory<ValueUpdate> batch,
  CancellationToken cancellationToken)` — egress writer only; a transport fault is a code, never a throw.
- `AddApplication()` gains `AddSingleton<DeadbandFilter>()`, `AddSingleton<UpdateChannels>()` and
  `AddSingleton<UpdateMetrics>()` ([standards/dependency-injection.md](standards/dependency-injection.md) §1).
- `updates.feed` may drop — the newest raw value wins; `updates.publish` never drops: the filter treats a
  forwarded value as delivered ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §3).
- Off every command's `Ingress → Egress` path, the stage takes no share of the `{{LATENCY_BUDGET_US}}` µs
  budget and runs as an async loop; a budgeted stage runs its body on a `StageThread`
  ([standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) §3).

## 3. Adapter

```csharp
// src/{{ROOT_NAMESPACE}}.Infrastructure/Redis/RedisValueUpdatePublisher.cs — internal sealed; PublishAsync
public async Task<Result> PublishAsync(
    ReadOnlyMemory<ValueUpdate> batch, CancellationToken cancellationToken)
{
    var state = (Bus: _bus, Payload: UpdateWire.Serialize(batch.Span));
    var context = ResilienceContextPool.Shared.Get(cancellationToken);
    try
    {
        await _pipeline.ExecuteAsync(static async (_, s) => await s.Bus.PublishAsync(s_channel, s.Payload),
            context, state);
        return Result.Success();
    }
    catch (Exception ex) when (ex is RedisException or RedisTimeoutException or TimeoutRejectedException)
    {
        return Result.Failure(Codes.UpdatePublishUnavailable, ex.GetType().Name);   // never ex.Message
    }
    finally
    {
        ResilienceContextPool.Shared.Return(context);
    }
}
```

- The constructor sets `_bus = redis.GetSubscriber()` and `_pipeline` from
  `pipelines.GetPipeline(Pipelines.Updates)` once; `s_channel` is `RedisChannel.Literal("updates")`.
- `UpdateWire.Serialize` writes `{ key, value, ts }` through a `JsonSerializerContext`: the key id, the value
  as an invariant string ([standards/serialization.md](standards/serialization.md) §2).
- `AddInfrastructure()` adds `AddSingleton<IValueUpdatePublisher, RedisValueUpdatePublisher>()` and
  `AddResiliencePipeline(Pipelines.Updates, b => b.AddTimeout(TimeSpan.FromMilliseconds(500)))`; one
  attempt per call makes 500 ms both the attempt and the total timeout
  ([standards/resilience.md](standards/resilience.md) §4).

## 4. Host

```csharp
// src/{{ROOT_NAMESPACE}}.Host/DependencyInjection.cs — lines added to AddHost(), the only binding site
builder.Services
    .AddOptionsWithValidateOnStart<UpdateOptions, UpdateOptionsValidator>()
    .BindConfiguration(UpdateOptions.SectionName, o => o.ErrorOnUnknownConfiguration = true);
builder.Services.AddSingleton(sp => sp.GetRequiredService<UpdateChannels>().Feed.Writer);   // fan-out
builder.Services.AddHostedService<ValueUpdateWriter>();                 // sink registered first, stops last
builder.Services.AddHostedService<UpdateStage>();
```

```csharp
// src/{{ROOT_NAMESPACE}}.Host/Workers/UpdateStage.cs — the one reader of updates.feed
public sealed class UpdateStage(UpdateChannels channels, DeadbandFilter filter, UpdateMetrics metrics,
    EngineMetrics engine, WorkerHeartbeats beats, TimeProvider time, ILogger<UpdateStage> logger)
    : BackgroundService
{
    private long _faultWindowStart;
    private int _faults;

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        await Task.Yield();
        var (input, output) = (channels.Feed.Reader, channels.Publish.Writer);
        try
        {
            while (await input.WaitToReadAsync(stoppingToken))
            {
                try
                {
                    for (int n = 0; n < 1_024 && input.TryRead(out var evt); n++)   // per-iteration cap
                    {
                        var result = filter.Handle(in evt, out bool forward);
                        if (result.IsFailure)
                        {
                            metrics.Rejected(result.Code);                    // counted, not logged
                        }
                        else if (forward && !output.TryWrite(new(evt.Key, evt.Value, evt.Ts)))
                        {
                            engine.ChannelFull(EngineChannels.UpdatesPublish.Name);   // then the slow path
                            await output.WriteAsync(new(evt.Key, evt.Value, evt.Ts), stoppingToken);
                        }
                    }
                }
                catch (Exception ex) when (!stoppingToken.IsCancellationRequested)
                {
                    logger.UpdateStageFaulted(ex);                            // the loop is the only catch
                    engine.StageFault(nameof(UpdateStage));
                    if (time.GetElapsedTime(_faultWindowStart) > TimeSpan.FromSeconds(60))
                    {
                        (_faultWindowStart, _faults) = (time.GetTimestamp(), 0);
                    }
                    if (++_faults >= 10)
                    {
                        throw;                                                // 10 faults in 60 s: host stops
                    }
                }
                beats.Touch(nameof(UpdateStage), time);
            }
        }
        finally
        {
            output.TryComplete();                                             // the writer drains, then ends
        }
    }
}
```

- `ValueUpdateWriter` is the `EventWriter` of hosting-and-lifecycle §3 applied to batches (a failure keeps it):
  `publisher.PublishAsync(batch)` with ≤ 1,024 values in one reused array; a failure `Result` logs one
  `Error`, marks `Degraded`, waits the §3 back-off (1 s → 30 s) and resends the same batch, never drops it;
  `SLOW_OP` wraps the call ([standards/latency-measurement.md](standards/latency-measurement.md) §6).
- The `ChannelWriter<FeedEvent>` registration adds one consumer to the feed stage's fan-out list — one
  channel per consumer ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §1).
- `UpdateStageFaulted` is an `Error` `[LoggerMessage]` in the Host `Log` class; `appsettings.json` gains
  `"Updates": { "DeadbandBps": 10, "MaxKeys": 4096 }` — no secret, no env var.

## 5. Tests and benchmark

```csharp
// tests/{{ROOT_NAMESPACE}}.Application.Tests/Updates/DeadbandFilterTests.cs
public sealed class DeadbandFilterTests
{
    private readonly DeadbandFilter _sut =
        new(Options.Create(new UpdateOptions { DeadbandBps = 10, MaxKeys = 4 }));

    public static TheoryData<int, decimal, string?, bool> Cases => new()
    {
        { 1, 100.09m, null, false },                                    // 9 bps: absorbed
        { 1, 100.10m, null, true },                                     // 10 bps: forwarded
        { 1, 99.90m, null, true },                                      // a fall counts the same
        { 4, 100.10m, Codes.UpdateKeyLimitExceeded, false },            // key id = MaxKeys
    };

    [Theory, MemberData(nameof(Cases))]
    public void Handle_SecondValue_ForwardsOnlyOutsideBand(int key, decimal next, string? code, bool expected)
    {
        _sut.Handle(Feed.Of(key, 100.00m), out _);

        var result = _sut.Handle(Feed.Of(key, next), out bool forwarded);

        result.Code.Should().Be(code);
        forwarded.Should().Be(expected);
    }
}
```

| Test class · method | Proves |
|---|---|
| `UpdateOptionsTests` (`Host.Tests`) · `Validate_ValidSample_Succeeds`, `Host_MissingMaxKeys_FailsAtStart` | the options set ([examples/result-and-options.md](examples/result-and-options.md) §6) |
| `UpdateChannelsTests` · `Feed_WriteBeyondCapacity_DropsOldestAndCounts`, `Publish_Full_WaitsAndLosesNothing` | both declared full modes |
| `RedisValueUpdatePublisherTests` · `PublishAsync_SubscriberThrows_ReturnsPublishUnavailable` | fault → code, with an NSubstitute `ISubscriber` |
| `UpdatesFlowTests` · `FeedEvent_OutsideBand_ReachesSubscriber` | the real host, feed channel to a Testcontainers Redis |
| `DeadbandFilterBenchmarks` (`benchmarks/`) | `[MemoryDiagnoser]`, 1,024 seeded events over 64 keys: `Allocated = 0 B` |

`Feed.Of` is the builder in `Support/` ([quality/testing-integration.md](quality/testing-integration.md) §7);
no test waits on a clock — completion is `reader.Completion` or `WaitToReadAsync`.

## 6. Context sync (same PR)

| Changed | Update |
|---|---|
| two channels, one stage, one writer | stage and channel rows of [architecture/engine-pipeline.md](architecture/engine-pipeline.md); numbers in [standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) §1 |
| the `UPDATE_` prefix | registry row in [standards/state-machines-and-results.md](standards/state-machines-and-results.md) §7 |
| the `Updates` section | configuration catalog row ([standards/configuration-and-options.md](standards/configuration-and-options.md) §5) |
| workers, port, adapter | [PROJECT_MAP.md](PROJECT_MAP.md): entry points and hosted-service count |

<!-- IF:dotnet.trading -->
## 7. Trading variant: a new pre-trade rule

The smallest extension — no channel, worker or adapter: `OpenOrdersRule` rejects an order when the account
already has `MaxOpenOrders` working orders on the symbol; it is the first aggregate limit of the chain,
before `PositionRule` ([domain/pre-trade-risk.md](domain/pre-trade-risk.md) §2).

```csharp
// src/{{ROOT_NAMESPACE}}.Application/Risk/HotPath/OpenOrdersRule.cs
public sealed class OpenOrdersRule : IRiskRule
{
    private static readonly Result s_reject =
        Result.Failure(Codes.RiskOpenOrdersLimitExceeded, "working orders on the symbol at the limit");
    public string Code => Codes.RiskOpenOrdersLimitExceeded;

    [HotPath]
    public Result Evaluate(in OrderRequest order, RiskContext context) =>
        context.Exposure.For(order).OpenOrders + 1 <= context.Limits.For(order).MaxOpenOrders
            ? Result.Success()
            : s_reject;
}
```

| Step | Change |
|---|---|
| 1–2 Domain, Application | `RiskOpenOrdersLimitExceeded = "RISK_OPEN_ORDERS_LIMIT_EXCEEDED"` in `Domain/Risk/Codes.cs`; the rule; `OpenOrders` in the (mode, account, symbol) exposure, counted by the OMS on every transition |
| 4 Host | `MaxOpenOrders` (`[Range(1, 100_000)]`, `required`) in `Risk:Paper` and `Risk:Live`; one line in the chain declaration |
| 5 Tests | accept at the limit, reject one above with the code, missing limit rejects, CsCheck property (1,000 runs); two orders that exceed together → the second rejects; Paper leaves Live exposure unchanged |
| 6 Context | catalog row and renumbering in pre-trade-risk §2, limit row §4, exposure row §3 |

`Exposure.For`/`Limits.For` are the (mode, account, symbol) lookups of
[domain/pre-trade-risk.md](domain/pre-trade-risk.md) §3.
<!-- /IF -->

## Anti-patterns

- Registering the stage in `AddHost()` before `ValueUpdate` and the filter exist — tasks never start in Host.
- `await publisher.PublishAsync(` inside `DeadbandFilter` — the filter returns a value; the writer does IO.
- `time.GetUtcNow()` for `ValueUpdate.Ts` — `evt.Ts`, stamped once at ingress.
- `Result.Failure(Codes.UpdateKeyLimitExceeded, $"key {key}")` per event — the cached failure.
- `Channel.CreateBounded<FeedEvent>(` in Host — a `ChannelSpec` in `EngineChannels`.
- `DropOldest` on `updates.publish`, or a writer dropping a failed batch — subscribers drift from the filter.
- `_logger.LogWarning(` per rejected event; `Dictionary<KeyId, decimal>` grown per new key — a counter;
  the boot-sized array.

## Sources

- Toub, An Introduction to System.Threading.Channels — https://devblogs.microsoft.com/dotnet/an-introduction-to-system-threading-channels/
- Channel.CreateBounded (`itemDropped`) — https://learn.microsoft.com/en-us/dotnet/api/system.threading.channels.channel.createbounded
- Hosted services — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/host/hosted-services
- StackExchange.Redis release notes (3.x) — https://stackexchange.github.io/StackExchange.Redis/ReleaseNotes.html
- BenchmarkDotNet diagnosers — https://benchmarkdotnet.org/articles/configs/diagnosers.html
- Fowler, The LMAX Architecture — https://martinfowler.com/articles/lmax.html

See also: [development/feature-checklist.md](development/feature-checklist.md) ·
[architecture/engine-pipeline.md](architecture/engine-pipeline.md) ·
[architecture/hot-path.md](architecture/hot-path.md) ·
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) ·
[examples/result-and-options.md](examples/result-and-options.md)

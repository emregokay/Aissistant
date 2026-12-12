# Latency measurement

What the engine measures, with which tool, where each number goes and which budget judges it: in-process
histograms, HdrHistogram percentiles, the per-unit latency line, `SLOW_OP` and the diagnostics playbook.
NOT here: timing marks and their transport ([architecture/hot-path.md](architecture/hot-path.md) §4),
benchmark rules and the CI gate ([quality/benchmarking.md](quality/benchmarking.md)), instrument naming and
export ([standards/observability.md](standards/observability.md)).

## 1. Tool by question

| Question | Tool | Runs | Rules |
|---|---|---|---|
| Is this method faster or allocation-free? | BenchmarkDotNet 0.15.8 (2025-11-30) | `benchmarks/`, Release, dedicated runner | [quality/benchmarking.md](quality/benchmarking.md) |
| What is each stage's p99 in production? | `Histogram<double>` from `IMeterFactory` | every engine process, OTLP export | §3 |
| What are p99.9 and max without coordinated omission? | HdrHistogram 2.5.0 (2017-09-29) | replay and soak harnesses; optional in-process | §4 |
| Why was this unit slow? | the `*_LATENCY` line | latency reporter worker | §5 |
| Which IO step or unit overran its threshold? | `SLOW_OP` warning | adapters, egress writers, latency reporter | §6 |
| What is the runtime doing? | dotnet-counters, dotnet-trace, dotnet-gcdump | on demand | §7 |
| Does it hold for hours under load? | k6 / NBomber soak | nightly | [quality/benchmarking.md](quality/benchmarking.md) §6 |

HARD RULE: a p99, p99.9 or max claim cites histogram, replay or soak data; a BenchmarkDotNet `Mean` is
evidence for throughput and allocation only, never for tail latency.

## 2. Budget

B = `{{LATENCY_BUDGET_US}}` µs: the `Ingress → Egress` p99 of
[architecture/hot-path.md](architecture/hot-path.md) §4.

| Segment | From → to | p99 budget | `stage` tag |
|---|---|---|---|
| Validate | `Ingress → Validated` | 0.4 × B (template default share) | `validate` |
| Own | `Validated → Owned` | 0.3 × B (template default share) | `own` |
| Egress hand-off | `Owned → Egress` | 0.3 × B (template default share) | `egress` |
| Engine total | `Ingress → Egress` | B; p99.9 ≤ 4 × B (template default) | `total` |
| Venue round trip | adapter send → first outcome received | outside B; its p99 is recorded here after 7 days of production | `venue` |
| Unit total | command `Ingress` → closing event `Ingress` | outside B; the `*_LATENCY` line's `TotalMs` | — |
<!-- IF:dotnet.trading -->
| Tick-to-trade | triggering tick `Ingress` → order `Egress` | ≤ 2 × B (template default) | `tick_to_trade` |
<!-- /IF -->

- Options section `Latency` (`LatencyOptions`, validated on start per
  [standards/configuration-and-options.md](standards/configuration-and-options.md)): `BudgetMicros`
  required (`{{LATENCY_BUDGET_US}}` in appsettings), `SlowOpMs` 50 (1–60,000), `MaxLinesPerSecond` 100.
- Measured shares replace the template defaults in this table; a budget change is an ADR
  ([development/documentation.md](development/documentation.md)).
- A stage benchmark's `Mean` stays below its segment's p99 budget — the "within the budget" gate of
  [quality/benchmarking.md](quality/benchmarking.md) §1.
- Recording starts when the engine is `Live`; warm-up and replay events are not recorded, and nothing after
  `Live` is filtered — GC pauses and reconnect stalls are latency. Alerting:
  [standards/observability.md](standards/observability.md) §6.

## 3. In-process histograms

```csharp
public sealed class EngineMetrics(IMeterFactory meters, IOptions<LatencyOptions> options)
{                                           // singleton owning the Engine meter; latency members shown
    private readonly Histogram<double> _stage = meters.Create("{{ROOT_NAMESPACE}}.Engine")
        .CreateHistogram<double>("engine.stage.duration", unit: "s", description: "Engine stage latency",
            tags: null, advice: new() { HistogramBucketBoundaries = Boundaries(options.Value.BudgetMicros) });

    public void Record(in StageMarks marks, UnitKind kind);        // stage loop, after the handler returns
    public void RecordVenue(TimeSpan roundTrip, UnitKind kind);    // latency reporter
    private static double[] Boundaries(int budgetMicros);          // B × {1/8 … 1000} in seconds (table)
}
```

| Rule | Value |
|---|---|
| Instruments | `engine.stage.duration` (s; tags `stage`, `kind`), counters `engine.slow_ops` (tag `step`) and `engine.latency.lines_suppressed`; the class also carries `engine.channel.dropped`, `engine.channel.full` and `engine.stage.faults` (engine-pipeline §3, concurrency-and-channels §2, hot-path §3) |
| Boundaries | B × {1/8, 1/4, 1/2, 1, 2, 4, 10, 100, 1000}: B is a boundary, so the share of units within budget is exact |
| Recording | the stage loop records once per unit at its terminal: `total` plus the segments its kind traverses |
| Tag values | a `static readonly string` per enum member, indexed by the enum — `kind.ToString()` allocates |
| Cost | ≤ 4 `Record` calls per unit, ≤ 2 tags each, no allocation |
| Dashboards | p50, p99, p99.9 and max per stage, computed from merged buckets |

HARD RULE: every engine duration histogram uses the boundaries above; OTel default buckets and percentiles
averaged across hosts or intervals are forbidden — merge the buckets, then compute.

## 4. HdrHistogram percentiles

| Rule | Value |
|---|---|
| Package | `HdrHistogram` 2.5.0 (2017-09-29, CC0, frozen); ADR-gated ([build/dependencies-nuget.md](build/dependencies-nuget.md)) |
| Shape | one `LongHistogram` per stage: highest value 1 h, 3 significant digits, values in µs — ≈ 185 KB, allocated at boot |
| Recording | 3–6 ns per value; concurrent producers use one `Recorder` per thread, never a shared `LongHistogram` |
| Interval | every 10 s the reporter takes `GetIntervalHistogram()` and logs one `LATENCY_SUMMARY` line per stage: p50, p99, p99.9, max, count |
| Harness | load generators record with `RecordValueWithExpectedInterval(value, expectedInterval)`, correcting coordinated omission |
| In-engine | `Ingress` is taken at the socket before any queue, so waiting inside the engine is already measured |
| Production | never the only export path: the §3 histograms stay; Hdr summaries complement them |

## 5. The per-unit latency line

```csharp
public readonly record struct LatencyRecord(string CorrelationId, UnitOutcome Outcome, string? Code,
    StageMarks Marks, TimeSpan Venue, long ClosedAt);   // Venue zero: never left; ClosedAt: closing Ingress

internal static partial class LatencyLog              // event ids 9001–9009 (standards/logging.md §3)
{
    [LoggerMessage(EventId = 9001, Level = LogLevel.Information, Message =
        "{{RESOURCE_UPPER}}_LATENCY {CorrelationId} {Outcome} {Code} validate {ValidateMs} own {OwnMs} " +
        "egress {EgressMs} venue {VenueMs} total {TotalMs}")]
    public static partial void UnitLatency(this ILogger logger, string correlationId, UnitOutcome outcome,
        string? code, double validateMs, double ownMs, double egressMs, double venueMs, double totalMs);
}
```

| Rule | Value |
|---|---|
| Unit | a command closed by its first outcome (acknowledgement, reject, timeout); feed events never produce a line |
| Path | the owner writes a `LatencyRecord` to the telemetry channel (`DropWrite`, [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §3); the `LatencyReporter` worker formats it |
| Venue leg | measured by the egress adapter around the send with `timeProvider.GetTimestamp()`; carried on the outcome event |
| Fields | chain id, outcome, code, five values in ms as `double` (0.001 = 1 µs); `TotalMs` = `Stopwatch.GetElapsedTime(Marks.Ingress, ClosedAt)` |
| Volume | ≤ `MaxLinesPerSecond` lines per process; units above the cap increment `engine.latency.lines_suppressed` and stay in §3 |
| Contract | dashboards parse the name and the property set; a change is breaking and ships with the dashboard migration |

<!-- IF:dotnet.trading -->
Orders log `ORDER_LATENCY`: `validate` is the pre-trade risk chain
([domain/pre-trade-risk.md](domain/pre-trade-risk.md)), `venue` the submit round trip to `{{EXCHANGE}}`; an
order raised by a strategy also carries `TickToTradeMs` from the triggering tick's `Ingress` mark.
<!-- /IF -->

HARD RULE: the `*_LATENCY` line is written by the latency reporter, once per closed unit, never by per-event
code; its name and properties change only together with the dashboards that parse them.

## 6. `SLOW_OP`

| Rule | Value |
|---|---|
| Threshold | `Latency:SlowOpMs`, default 50 ms, validated range 1–60,000 |
| Measured by | adapters and egress writers around each IO call (submit round trip, persistence batch, publish, snapshot write, reconnect attempt); the reporter for every segment of a `LatencyRecord` |
| Line | `[LoggerMessage]` at `Warning`, event id 9002 in each measuring assembly, one template: `SLOW_OP {Step} took {ElapsedMs} ms over {ThresholdMs} ms for {CorrelationId}` |
| Volume | `engine.slow_ops{step}` counts every occurrence; the line is written at most once per step per second (template default) |

HARD RULE: per-event code never evaluates or logs `SLOW_OP`; an in-process overrun shows in the §3
histograms and in the unit's `*_LATENCY` line.

## 7. Diagnostics playbook

The generic playbook — GC-pause, CPU and heap-growth rows, tool caveats, trace and dump retention — is owned
by [standards/observability.md](standards/observability.md) §6. The engine adds its meter, rows and fix owners:

| Symptom | First look → then | Fix owner |
|---|---|---|
| p99 up, p50 flat · p50 and p99 up · heap grows for hours | the observability §6 rows | [standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md) · [architecture/hot-path.md](architecture/hot-path.md) · [standards/memory-and-allocation.md](standards/memory-and-allocation.md) |
| Periodic spikes | `dotnet.monitor.lock_contentions`, channel depth gauges → thread-time trace of the stage thread | [standards/concurrency-and-channels.md](standards/concurrency-and-channels.md) |
| Allocation rate step | `dotnet.gc.heap.total_allocated` → `[MemoryDiagnoser]` benchmark of the suspect path | [standards/memory-and-allocation.md](standards/memory-and-allocation.md) |
| One slow unit | its `*_LATENCY` and `SLOW_OP` lines → the segment with the largest share | that stage's doc |

- Counters include the engine meter: `dotnet-counters monitor -n <process> --counters
  System.Runtime,{{ROOT_NAMESPACE}}.Engine`; traces run `--duration 00:00:30`.
- dotnet-monitor runs as a sidecar in listen mode (the app sets `DOTNET_DiagnosticPorts`) with API-key auth;
  `--no-auth` is forbidden.

HARD RULE: no engine process in `Live` is the target of `dotnet-gcdump` or a heap dump; heap investigations
use a replica or a replayed session.

## Anti-patterns

- `Stopwatch.StartNew()` in per-event code — allocates; `Stopwatch.GetTimestamp()` marks.
- `CreateHistogram<double>(` for a duration without `advice:` — the §3 boundaries.
- `(p99HostA + p99HostB) / 2`, or a p99 averaged over intervals — merge buckets, then compute.
- One `LongHistogram` written by two threads — one `Recorder` per thread.
- `dotnet-trace collect --profile cpu-sampling` — `dotnet-sampled-thread-time,dotnet-common`.
- `dotnet-gcdump collect` against the live engine — a replica.
- A renamed `*_LATENCY` property without the dashboard change in the same PR.
- "p99 improved" backed only by a BenchmarkDotNet table — histogram or soak data.
- `kind.ToString()` or `$"{stage}"` as a tag value — `static readonly` strings.

## Sources

- BenchmarkDotNet good practices — https://benchmarkdotnet.org/articles/guides/good-practices.html
- HdrHistogram.NET — https://github.com/HdrHistogram/HdrHistogram.NET
- HdrHistogram on NuGet (2.5.0) — https://www.nuget.org/packages/HdrHistogram
- Creating metrics (System.Diagnostics.Metrics) —
  https://learn.microsoft.com/en-us/dotnet/core/diagnostics/metrics-instrumentation
- dotnet-counters — https://learn.microsoft.com/en-us/dotnet/core/diagnostics/dotnet-counters
- dotnet-trace — https://learn.microsoft.com/en-us/dotnet/core/diagnostics/dotnet-trace
- dotnet-gcdump — https://learn.microsoft.com/en-us/dotnet/core/diagnostics/dotnet-gcdump
- dotnet-monitor — https://learn.microsoft.com/en-us/dotnet/core/diagnostics/dotnet-monitor

See also: [architecture/hot-path.md](architecture/hot-path.md) ·
[standards/observability.md](standards/observability.md) · [standards/logging.md](standards/logging.md) ·
[quality/benchmarking.md](quality/benchmarking.md) ·
[standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md) ·
[standards/time-and-money.md](standards/time-and-money.md)

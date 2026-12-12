# Observability

Traces, metrics and logs as one OpenTelemetry pipeline: SDK wiring, `ActivitySource`/`Meter` naming,
metric cardinality rules, runtime counters, the Aspire ServiceDefaults contract and the dashboard/alert
minimum. Log line content is owned by [standards/logging.md](standards/logging.md); health-check
semantics and probe exposure by [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md).

## 1. Three signals, one SDK

| Signal | Code primitive (BCL, every project) | SDK wiring (Host project only; export §2) |
|---|---|---|
| Traces | `ActivitySource` | `AddOpenTelemetry().WithTracing(...)` |
| Metrics | `Meter` created by `IMeterFactory` | `.WithMetrics(...)` |
| Logs | `ILogger<T>` + `[LoggerMessage]` | `builder.Logging.AddOpenTelemetry(...)` |

| Package (NuGet, verified 2026-09-28) | Version | Profile |
|---|---|---|
| `OpenTelemetry`, `.Extensions.Hosting`, `.Exporter.OpenTelemetryProtocol` | 1.19.1 | both |
| `OpenTelemetry.Instrumentation.Http` | 1.19.0 | both (any `HttpClient`) |
| `OpenTelemetry.Instrumentation.AspNetCore` | 1.19.0 | service |
| `OpenTelemetry.Instrumentation.Runtime` | 1.19.0 | `net8.0` only; .NET 9+ has the built-in `System.Runtime` meter |

HARD RULE: Domain, Application and Infrastructure projects reference only the BCL primitives above;
every `OpenTelemetry.*` package and every exporter is registered in the Host (or ServiceDefaults) project.

## 2. Wiring contract

```csharp
builder.Logging.AddOpenTelemetry(o => { o.IncludeScopes = true; o.IncludeFormattedMessage = true; });
builder.Services.AddOpenTelemetry()
    .ConfigureResource(r => r.AddService("{{PROJECT_NAME}}", serviceVersion: informationalVersion))
    .WithTracing(t => t.AddSource("{{ROOT_NAMESPACE}}.*").AddHttpClientInstrumentation())
    .WithMetrics(m => m.AddMeter("{{ROOT_NAMESPACE}}.*", "System.Runtime", "System.Net.Http", "Polly"));
if (!string.IsNullOrWhiteSpace(builder.Configuration["OTEL_EXPORTER_OTLP_ENDPOINT"]))
{
    builder.Services.AddOpenTelemetry().UseOtlpExporter();   // all three signals; no AddOtlpExporter()
}
```

| Environment variable (names only) | Rule |
|---|---|
| `OTEL_EXPORTER_OTLP_ENDPOINT` | `UseOtlpExporter()` only when non-empty; no console fallback |
| `OTEL_EXPORTER_OTLP_PROTOCOL` | `grpc` (4317, default) or `http/protobuf` (4318); one per deployment |
| `OTEL_SERVICE_NAME` | `{{PROJECT_NAME}}` |
| `OTEL_RESOURCE_ATTRIBUTES` | `deployment.environment=<env>` always present |
| `OTEL_TRACES_SAMPLER` / `_ARG` | `parentbased_traceidratio`; 1.0 in Development, 0.1 in Production |
| `OTEL_EXPORTER_OTLP_HEADERS` | collector credential: a secret ([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md)) |

- Service profile adds `.AddAspNetCoreInstrumentation()` and the meters `Microsoft.AspNetCore.Hosting`,
  `Microsoft.AspNetCore.Server.Kestrel` and `Microsoft.AspNetCore.RateLimiting`; the primary latency signal
  is `http.server.request.duration`. The engine profile's primary signal is its own stage histogram (§4).
- The sampling ratios above are kit defaults; tail-based sampling belongs to the collector, the process
  only does head sampling.

## 3. Naming

| Artifact | Pattern | Example |
|---|---|---|
| `ActivitySource` | `{{ROOT_NAMESPACE}}.<Subsystem>`, one per project | `{{ROOT_NAMESPACE}}.Orders` |
| `Meter` | same name; one `sealed class <Subsystem>Metrics` owns it | `OrdersMetrics` |
| Instrument | lowercase dotted `<domain>.<object>.<measure>` | `orders.submit.duration` |
| Unit | UCUM: `s`, `ms`, `By`, `{order}`, `{event}`; durations exported in `s` | `unit: "s"` |
| Tag key | lowercase dotted; constants in one `static class Tags` | `result`, `venue`, `stage` |
| Span name | the operation, never the instance: route template, RPC method, stage | `POST /orders` |

- `ActivitySource` fields are `static readonly`; metrics classes are singletons that create their `Meter`
  through `IMeterFactory` (the factory owns disposal).
- Instrument names are ASCII, start with a letter, use `[A-Za-z0-9_.-/]` and are ≤ 255 characters.

HARD RULE: identifiers (order id, user id, request id, URL with ids) are span attributes or log
properties, never metric tag values and never part of a span or instrument name.

## 4. Metrics rules (`System.Diagnostics.Metrics`)

| Need | Instrument | Rule |
|---|---|---|
| Monotonic count | `Counter<long>` | one instrument with tag `result` ∈ {`ok`, `reject`, `error`} |
| In-flight, queue depth | `UpDownCounter<long>` / `ObservableGauge` | channel depth, open orders |
| Duration, size | `Histogram<double>` | boundaries declared per histogram (bullet below) |
| Value read on scrape | `ObservableGauge<T>` | callback uses `Volatile.Read` or the writer's `Lock` |
| > 1 000 000 calls/s/thread | `ObservableCounter` | thread-local `long`, reported on scrape |

- Instruments are created once in the metrics class constructor; `Add`/`Record` are the only per-call
  operations (< 10 ns and allocation-free with ≤ 3 tags; use `TagList` beyond 3).
- The OTel default explicit buckets `[0, 5, 10, 25, … 10 000]` (ms scale) are wrong for sub-second work:
  every duration histogram sets `InstrumentAdvice<double>.HistogramBucketBoundaries` or uses
  `Base2ExponentialBucketHistogramConfiguration` (`MaxSize` 160).
- A count or duration is a metric; the log line for the same event exists only when something failed
  ("never log what a metric should count").
<!-- IF:dotnet.profile=engine -->
- Hot-path stages record into a histogram after the stage, never inside it; per-entity latency lines
  and HdrHistogram percentiles are governed by
  [standards/latency-measurement.md](standards/latency-measurement.md).
<!-- /IF -->

HARD RULE: < 1 000 distinct tag combinations per instrument (the SDK caps a stream at 2 000 and folds the
rest into an overflow series); tag values come from closed enums or a bounded static list.

## 5. Tracing rules

- Every inbound boundary (HTTP request, gRPC call, message consume, cold-path command) starts an
  `Activity` with `ActivitySource.StartActivity(name)`; the result is null when nobody listens, so code
  uses `activity?.SetTag(...)` and never assumes a span exists.
- Context propagation is W3C `traceparent` (the .NET default `ActivityIdFormat.W3C`); `HttpClient` and
  gRPC propagate automatically; message headers carry `traceparent` explicitly on publish and consume.
- The business correlation key (`correlation.id`, e.g. a client order id) rides as a span attribute and as
  W3C `Baggage`; log scopes add it per [standards/logging.md](standards/logging.md).
- Spans record failures with `activity.SetStatus(ActivityStatusCode.Error, code)` where `code` is the
  semantic `Result` code from [standards/error-handling.md](standards/error-handling.md); a business
  reject is `Ok` with `result=reject`, not an error span.
<!-- IF:dotnet.profile=engine -->
- No `Activity` per event on the hot path ([architecture/hot-path.md](architecture/hot-path.md)); the
  ingress captures `ActivityContext` onto the event and the cold-path consumer starts the child span.
<!-- /IF -->

## 6. Runtime counters, dashboards and alerts (minimum)

| Panel | Metric | Alert (kit default; tuned value recorded beside the dashboard) |
|---|---|---|
| Errors | primary `Counter`, `result=error` share | > 1 % over 5 min |
| Latency | primary duration histogram p50 / p99 | p99 over budget for 5 min |
| Traffic | primary `Counter` rate | 0 for 5 min during expected activity |
| GC pauses | `dotnet.gc.pause.time`, `dotnet.gc.collections` | pause share > 5 % of wall time over 5 min |
| Allocation | `dotnet.gc.heap.total_allocated` | rate step > 2× baseline for 10 min |
| Thread pool | `dotnet.thread_pool.queue.length` | > 0 sustained for 1 min |
| Contention | `dotnet.monitor.lock_contentions` | rate step > 2× baseline for 5 min |
| Dependencies | `Polly` meter, `http.client.request.duration` | breaker open > 1 min |
| Saturation | queue / channel depth gauges | > 80 % of capacity for 1 min |

- Latency budget (service): p99 ≤ 500 ms per endpoint group, kit default until an SLO is recorded.
<!-- IF:dotnet.profile=engine -->
- Latency budget (engine): `{{LATENCY_BUDGET_US}}` µs end to end on the hot path.
<!-- /IF -->

Diagnostics playbook (every profile):

| Symptom | `dotnet-counters` first look | Then |
|---|---|---|
| p99 up, p50 flat | `dotnet.gc.pause.time`, `dotnet.gc.collections` | `dotnet-trace collect --profile gc-collect` over the spike |
| p50 and p99 up together | CPU, `dotnet.thread_pool.queue.length` | `dotnet-trace collect --profile dotnet-sampled-thread-time,dotnet-common` |
| Heap grows for hours | working set, gen2 size | two `dotnet-gcdump collect -p <pid>` snapshots, diffed |

- `dotnet-counters monitor -n <process> --counters System.Runtime` samples at ~1 s (trends, not spikes);
  `cpu-sampling` is no longer a trace profile. `dotnet-gcdump` forces a gen2 collection: replicas only.
  Traces and dumps hold process memory: restricted storage, deleted after 7 days.

<!-- IF:dotnet.aspire -->
## 7. Aspire ServiceDefaults

Aspire line and SDK prerequisites: [standards/platform-baseline.md](standards/platform-baseline.md).
`AddServiceDefaults()` is the single place that wires §2 for every Host in the solution: OTLP export when
`OTEL_EXPORTER_OTLP_ENDPOINT` is set, ASP.NET Core / `HttpClient` / runtime instrumentation, health
checks, and `AddStandardResilienceHandler()` + service discovery on every `HttpClient`
([standards/resilience.md](standards/resilience.md)). Local telemetry goes to the Aspire dashboard.

HARD RULE: a Host that calls `AddServiceDefaults()` does not call `AddOpenTelemetry()` again; meters and
sources are added through the ServiceDefaults extension points only.

`MapDefaultEndpoints()` maps `/health` and `/alive` in Development only; production hosts use the
all-environment mapping in [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md).
<!-- /IF -->

## Anti-patterns

- `using OpenTelemetry` / `AddOtlpExporter(` outside Host or ServiceDefaults — BCL primitives only.
- `new Meter(` in application code — `IMeterFactory.Create` inside the singleton metrics class.
- `new KeyValuePair<string, object?>("order.id"` / `("user.id"` on `Add(`/`Record(` — id as metric tag.
- `_logger.LogInformation(` per request/event to count or time it — `Counter`/`Histogram` instead.
- `Histogram<double>` created without `InstrumentAdvice` on a sub-second duration.
- `AddConsoleExporter(` in a non-Development branch.
- `activity.SetStatus(ActivityStatusCode.Error` for a business reject — `result=reject` tag, `Ok` status.
- `Activity.Current.TraceId` interpolated into a message template — scopes carry it (`IncludeScopes`).
- `MapDefaultEndpoints()` in a production Host; `MapHealthChecks(` inside `if (IsDevelopment())`.
- `OTEL_EXPORTER_OTLP_HEADERS` value committed to `appsettings*.json`.

## Sources

- .NET observability with OpenTelemetry —
  https://learn.microsoft.com/en-us/dotnet/core/diagnostics/observability-with-otel
- Creating metrics (System.Diagnostics.Metrics) —
  https://learn.microsoft.com/en-us/dotnet/core/diagnostics/metrics-instrumentation
- OpenTelemetry .NET getting started — https://opentelemetry.io/docs/languages/dotnet/getting-started/
- OpenTelemetry .NET logs — https://opentelemetry.io/docs/languages/dotnet/logs/getting-started-console/
- OpenTelemetry .NET metrics SDK customization —
  https://github.com/open-telemetry/opentelemetry-dotnet/blob/main/docs/metrics/customizing-the-sdk/README.md
- dotnet-counters — https://learn.microsoft.com/en-us/dotnet/core/diagnostics/dotnet-counters
- dotnet-trace — https://learn.microsoft.com/en-us/dotnet/core/diagnostics/dotnet-trace
- dotnet-gcdump — https://learn.microsoft.com/en-us/dotnet/core/diagnostics/dotnet-gcdump
- Aspire C# service defaults — https://aspire.dev/get-started/csharp-service-defaults/
- Aspire health checks — https://aspire.dev/fundamentals/health-checks/
- ASP.NET Core health checks — https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/health-checks

See also: [standards/logging.md](standards/logging.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[standards/resilience.md](standards/resilience.md) ·
[standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[quality/benchmarking.md](quality/benchmarking.md)

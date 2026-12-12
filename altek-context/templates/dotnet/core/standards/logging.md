# Logging

How code emits log events: the API, message templates, levels, categories and event ids, correlation
properties, redaction and volume rules, and the sink wiring. Metrics, traces and OTLP export settings belong
to [standards/observability.md](standards/observability.md); what is an error versus a `Result` to
[standards/error-handling.md](standards/error-handling.md). Stack: `{{LOGGING_STACK}}`.

## 1. Stack

| Layer | Choice | Rule |
|---|---|---|
| API | `Microsoft.Extensions.Logging` `ILogger<T>`, injected | the only logging type outside Host |
| Emission | `[LoggerMessage]` source-generated partial methods | required outside tests (CA1848) |
| Structure | message templates with named placeholders | CA2254, CA2017, CA2023 = error |
| Export | `builder.Logging.AddOpenTelemetry(o => o.IncludeScopes = true)`; OTLP: [standards/observability.md](standards/observability.md) §2 | Host only |
| Console | `AddJsonConsole()` in containers, `AddSimpleConsole()` in `Development` | one console provider |
| Serilog | sink layer only, when `dotnet.logging=serilog` (§7) | never referenced outside Host |

## 2. Log sites

```csharp
internal static partial class Log                        // EventId range from §3
{
    [LoggerMessage(EventId = 2001, Level = LogLevel.Information,
        Message = "Order {ClientOrderId} submitted to {Venue} as {OrderType}")]
    public static partial void OrderSubmitted(
        this ILogger logger, string clientOrderId, string venue, string orderType);

    [LoggerMessage(EventId = 1301, Level = LogLevel.Error, Message = "Event writer failed; retrying")]
    public static partial void EventWriterFailed(this ILogger logger, Exception ex);
}
```

| Rule | Value |
|---|---|
| Placement | `static partial class Log` per subsystem, or a `<Type>.Log.cs` companion per type |
| Placeholders | PascalCase nouns; one name per concept across the codebase (`ClientOrderId`) |
| Exceptions | the `Exception` parameter; never `{Ex}` in the template, never `ex.Message` as a string |
| Expensive args | `if (logger.IsEnabled(LogLevel.Debug))` guard (CA1873); generated methods check it |
| Objects | `[LogProperties]` expands members; no JSON strings, no `ToString()` of aggregates |
| Message text | English, no trailing punctuation, no data in the text; property names never change silently |
| Direct calls | `LogInformation("constant", args)` only in Host `Program.cs` and tests |

HARD RULE: no string interpolation, concatenation or `string.Format` inside a log call; templates are
compile-time constants (CA2254 = error).

## 3. Categories and event ids

Category = the `ILogger<T>` type name (namespace-qualified); level filters key on it. Event ids are unique
per assembly and allocated by range; one test reflects over `[LoggerMessage]` attributes and fails on a
duplicate.

| Range | Subsystem | Examples |
|---|---|---|
| 1000–1999 | host, lifecycle, workers, health, kill switch | started, stopping, worker degraded |
| 2000–2999 | `{{DOMAIN_A}}` | submitted, transitioned, rejected |
| 3000–3999 | `{{DOMAIN_B}}` | evaluated, limit breached |
| 4000–4999 | adapters and integrations | connected, reconnecting, session lost |
| 5000–5999 | transport: HTTP, gRPC, messaging | request rejected, deadline exceeded |
| 9000–9999 | diagnostics: latency lines, `SLOW_OP`, sampling summaries | `*_LATENCY`, `SLOW_OP` |

## 4. Levels

| Level | Use | Production |
|---|---|---|
| Trace | never | off |
| Debug | per-event detail, rule evaluation traces, redacted payload dumps | off |
| Information | lifecycle and business milestones (worker started, order filled); 1 summary / 10 s | on |
| Warning | expected failures: `Result` rejects, retries, reconnects, `SLOW_OP`, Degraded | alert on rate |
| Error | operation did not complete: persistence failed, adapter threw, worker loop caught | alert each |
| Critical | process cannot continue or a safety invariant tripped: journal failed, kill switch | page |

`Logging:LogLevel` ([standards/configuration-and-options.md](standards/configuration-and-options.md)) sets
`Default` Information, `Microsoft.AspNetCore` Warning, `Microsoft.Hosting.Lifetime` Information,
`System.Net.Http` Warning; `Debug` is switched on per category through the reloadable section, never by a
redeploy.

## 5. Correlation

| Property | Source | Attached by |
|---|---|---|
| `TraceId`, `SpanId` | `Activity.Current` | OTel provider; console needs `IncludeScopes = true` |
| `RequestId`, `RequestPath` | ASP.NET Core request scope | framework (service profile) |
| `CorrelationId` | message/job header; generated at the edge when absent | `BeginScope` in filter/consumer |
| chain id (`ClientOrderId`, `{{RESOURCE}}Id`) | domain | template parameter on EVERY line of the chain |
| `Worker` | hosted service name | `BeginScope` once at `ExecuteAsync` entry |

- A scope opens once per boundary (request, message, worker start); nested scopes for the same key are
  forbidden, and a per-event dequeue is not a boundary.
- Correlation property names are an observability contract; renaming one ships with its dashboard and alert
  migration in the same PR.

HARD RULE: every log line inside a business chain carries the chain id as a structured property — never
only inside the message text.

<!-- IF:dotnet.profile=engine -->
Hot-path lines (Warning and above only) pass the entity id as a template parameter; `BeginScope` per event
allocates and is forbidden there ([architecture/hot-path.md](architecture/hot-path.md)). The per-unit
latency line (`*_LATENCY`, stage ms) is owned by
[standards/latency-measurement.md](standards/latency-measurement.md) and emitted via `[LoggerMessage]`.
<!-- /IF -->

## 6. Redaction and volume

```csharp
public static class DataTaxonomy                                  // {{ROOT_NAMESPACE}}.Compliance
{
    public static DataClassification Secret   { get; } = new("{{PROJECT_NAME}}", nameof(Secret));
    public static DataClassification Personal { get; } = new("{{PROJECT_NAME}}", nameof(Personal));
}
public sealed class SecretAttribute() : DataClassificationAttribute(DataTaxonomy.Secret) { }
public sealed class PersonalAttribute() : DataClassificationAttribute(DataTaxonomy.Personal) { }

builder.Logging.EnableRedaction();                                // Host/Program.cs
builder.Services.AddRedaction(r =>
{
    r.SetRedactor<ErasingRedactor>(new DataClassificationSet(DataTaxonomy.Secret));
#pragma warning disable EXTEXP0002 // why: HmacRedactor is experimental; Key and KeyId come from the vault
    r.SetHmacRedactor(builder.Configuration.GetSection("Redaction:Hmac"),
        new DataClassificationSet(DataTaxonomy.Personal));
#pragma warning restore EXTEXP0002
});
// site: partial void UserInvited(this ILogger l, [Personal] string email, string role);
```

| Rule | Value |
|---|---|
| Classified data | every parameter/`[LogProperties]` member with a secret or personal value is annotated |
| Redactors | `ErasingRedactor` for `Secret`; `HmacRedactor` (key ≥ 44 base64 chars, experimental EXTEXP0002) for `Personal` |
| Never logged | API keys, tokens, `Authorization`/`Cookie` headers, connection strings, options objects |
| Hot path | no Information+ line per event; 1 summary / 10 s / stream; Debug only behind `IsEnabled` |
| Volume | a site above Warning firing > 60 times/min at steady state is a defect: aggregate or lower it |
| Sinks | batched async exporters (OTel batch processor defaults: queue 2048, batch 512) |
| Banned | `Console.WriteLine`, `Debug.WriteLine`, `Trace.WriteLine`, async wrappers, logging in `lock` |

HARD RULE: no per-event or per-tick log at Information or above on the hot path.

HARD RULE: a value classified as secret is never written to a log at any level; redaction covers personal
data and mistakes, it is not a licence to log secrets.

<!-- IF:dotnet.logging=serilog -->
## 7. Serilog variant

| Rule | Value |
|---|---|
| Where | Host only (`Serilog.AspNetCore` 10.x / `Serilog.Extensions.Hosting`); no `using Serilog` elsewhere |
| Bootstrap | `Log.Logger = new LoggerConfiguration()...CreateBootstrapLogger()` before the builder |
| Registration | `AddSerilog((sp, lc) => lc.ReadFrom.Configuration(cfg).ReadFrom.Services(sp))` in Host |
| Shutdown | `Log.CloseAndFlush()` in the `finally` of `Main` (drain step 4 of the hosting doc) |
| Code | unchanged: `ILogger<T>` + `[LoggerMessage]`, templates, correlation and redaction rules of §2–§6 |
| Sinks | console in `Development`; `Sinks.OpenTelemetry` or JSON file behind `Sinks.Async` in Production |
| Filters | the `Serilog` section (`MinimumLevel.Override` per category) replaces `Logging:LogLevel` |
| Forbidden | `Serilog.ILogger`, `Log.Information(`, `Log.Logger` outside `Program.cs`; `UseSerilog(` |
<!-- /IF -->

## Anti-patterns

- `LogInformation($"` / `LogWarning("..." + ` — CA2254; template plus parameters.
- `_logger.Log*(` in Domain/Application/Infrastructure without a `[LoggerMessage]` method — CA1848.
- `{Exception}` / `{ex.Message}` placeholders — pass the exception argument.
- `Console.WriteLine(` outside `Program.cs`; `Debug.WriteLine(`.
- `BeginScope(` inside a per-event loop; two `BeginScope` calls for the same key.
- `"ClientOrderId=" +` in message text — a property, not text.
- `LogLevel.Error` for a `Result` reject or a cancelled operation — Warning or nothing.
- `catch (Exception ex) { _logger.LogError(ex, ` without handling or rethrow outside a worker boundary.
- `Serilog.Log.` / `using Serilog` in non-Host projects; two console providers registered.
- `"Default": "Debug"` under `Logging:LogLevel` in `appsettings.Production.json`.

## Sources

- Logging in C# and .NET — https://learn.microsoft.com/en-us/dotnet/core/extensions/logging
- Compile-time logging source generation —
  https://learn.microsoft.com/en-us/dotnet/core/extensions/logging/source-generation
- CA2254 — https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/quality-rules/ca2254
- CA1848 — https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/quality-rules/ca1848
- Data redaction in .NET — https://learn.microsoft.com/en-us/dotnet/core/extensions/data-redaction
- OpenTelemetry .NET logs — https://opentelemetry.io/docs/languages/dotnet/logs/getting-started-console/
- .NET observability with OpenTelemetry —
  https://learn.microsoft.com/en-us/dotnet/core/diagnostics/observability-with-otel
- Serilog.Extensions.Hosting — https://github.com/serilog/serilog-extensions-hosting
- Serilog.AspNetCore — https://github.com/serilog/serilog-aspnetcore

See also: [standards/observability.md](standards/observability.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[standards/analyzers-and-warnings.md](standards/analyzers-and-warnings.md) ·
[examples/result-and-options.md](examples/result-and-options.md)

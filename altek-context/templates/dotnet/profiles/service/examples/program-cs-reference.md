# Example: service `Program.cs` reference

The composition root of `{{ROOT_NAMESPACE}}.Host` and the files it calls: container checks, logging,
OpenTelemetry, JSON, validation, ProblemDetails, security headers, rate limiting, Kestrel limits, OpenAPI,
options and probes. Code, not rules: middleware order belongs to
[architecture/request-pipeline.md](architecture/request-pipeline.md), each block's values to the doc in its
comment; a use case wired through it is [examples/feature-example.md](examples/feature-example.md).

## 1. Packages and conventions

Pins verified 2026-09-28 (`Directory.Packages.props`): `Microsoft.AspNetCore.OpenApi` 10.0.12,
`Scalar.AspNetCore` 2.17.10, `NetEscapades.AspNetCore.SecurityHeaders` 1.3.1, `OpenTelemetry.Extensions.Hosting`
and `.Exporter.OpenTelemetryProtocol` 1.19.1, `OpenTelemetry.Instrumentation.AspNetCore` and `.Http` 1.19.0,
`Microsoft.Extensions.Telemetry` and `.Compliance.Redaction` 10.10.0; in Infrastructure the store packages
of §4 and `Microsoft.Extensions.Diagnostics.HealthChecks` 10.0.12. Usings and XML docs are omitted.
Placement: [architecture/architecture.md](architecture/architecture.md) §4 (layers in `Add<Project>()`,
options sets in `AddHost()`, the rest in the numbered blocks).

## 2. `Program.cs`

```csharp
// src/{{ROOT_NAMESPACE}}.Host/Program.cs
WebApplicationBuilder builder = WebApplication.CreateBuilder(args);

// 1. Host and container — standards/dependency-injection.md §2, hosting-and-lifecycle.md §1, §6
builder.Host.UseDefaultServiceProvider((_, o) => { o.ValidateScopes = true; o.ValidateOnBuild = true; });
builder.Services.Configure<HostOptions>(o => o.ShutdownTimeout = TimeSpan.FromSeconds(20));
builder.Services.TryAddSingleton(TimeProvider.System);

// 2. Logging and telemetry — standards/logging.md §1, §6; standards/observability.md §2
<!-- IF:dotnet.logging=mel -->
builder.Logging.ClearProviders();
_ = builder.Environment.IsDevelopment()
    ? builder.Logging.AddSimpleConsole() : builder.Logging.AddJsonConsole();      // one console provider
<!-- /IF -->
<!-- IF:dotnet.logging=serilog -->
builder.Services.AddSerilog((sp, lc) =>
    lc.ReadFrom.Configuration(builder.Configuration).ReadFrom.Services(sp));      // logging.md §7
<!-- /IF -->
builder.Logging.AddOpenTelemetry(o => { o.IncludeScopes = true; o.IncludeFormattedMessage = true; });
builder.Logging.EnableRedaction();                            // + AddRedaction(...) exactly as logging.md §6
OpenTelemetryBuilder otel = builder.Services.AddOpenTelemetry()
    .ConfigureResource(r => r.AddService("{{PROJECT_NAME}}", serviceVersion: typeof(Program).Assembly
        .GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion))
    .WithTracing(t => t.AddSource("{{ROOT_NAMESPACE}}.*").AddAspNetCoreInstrumentation()
        .AddHttpClientInstrumentation())
    .WithMetrics(m => m.AddMeter("{{ROOT_NAMESPACE}}.*", "System.Runtime", "System.Net.Http", "Polly",
        "Microsoft.AspNetCore.Hosting", "Microsoft.AspNetCore.Server.Kestrel",
        "Microsoft.AspNetCore.RateLimiting"));
if (!string.IsNullOrWhiteSpace(builder.Configuration["OTEL_EXPORTER_OTLP_ENDPOINT"]))
{
    otel.UseOtlpExporter();                                   // traces, metrics, logs; no console fallback
}

// 3. HTTP surface — serialization.md §2, endpoints-and-validation.md §3, openapi.md §2, traffic-controls.md
builder.Services.ConfigureHttpJsonOptions(o =>
    o.SerializerOptions.TypeInfoResolverChain.Insert(0, ApiJsonContext.Default));
builder.Services.AddValidation();                             // attributes on Host request records → 400
builder.Services.AddProblemDetails(o => o.CustomizeProblemDetails = ctx =>
{
    ctx.ProblemDetails.Instance ??= ctx.HttpContext.Request.Path.Value;
    ctx.ProblemDetails.Extensions.TryAdd("code", Codes.ForStatus(ctx.ProblemDetails.Status));
    if (ctx.ProblemDetails.Status == 503) { ctx.HttpContext.Response.Headers.RetryAfter = "5"; }
});
builder.Services.AddExceptionHandler<ProblemExceptionHandler>();  // Host/Http/: endpoints-and-validation §5
builder.Services.AddOpenApi("v1", o => o.OpenApiVersion = OpenApiSpecVersion.OpenApi3_1);  // + openapi.md §2
builder.Services.AddSecurityHeaderPolicies()
    .SetDefaultPolicy(p => p.AddDefaultApiSecurityHeaders().AddReferrerPolicyNoReferrer());
builder.Services.Configure<ForwardedHeadersOptions>(o =>   // + KnownProxies: containers-and-deployment.md §4
    o.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto);
builder.Services.AddRequestTimeouts(o => o.DefaultPolicy = new() { Timeout = TimeSpan.FromSeconds(30) });
builder.Services.AddRateLimiter(_ => { });
builder.Services.AddOptions<RateLimiterOptions>().Configure<IOptions<TrafficOptions>>((o, t) =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    o.OnRejected = RateLimitRejection.WriteAsync;             // Retry-After; UseStatusCodePages writes the body
    o.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(http =>
        RateLimitPartition.GetFixedWindowLimiter(Partition.Key(http), key => new()
        {
            PermitLimit = key.StartsWith('u') ? t.Value.AuthenticatedPerMinute : t.Value.AnonymousPerMinute,
            Window = TimeSpan.FromMinutes(1), QueueLimit = 0,
        }));
    o.AddPolicy(RateLimitPolicies.Writes, http => RateLimitPartition.GetSlidingWindowLimiter(Partition.Key(http),
        _ => new() { PermitLimit = t.Value.WritesPerMinute, Window = TimeSpan.FromMinutes(1), SegmentsPerWindow = 6 }));
});
builder.Services.AddOptions<KestrelServerOptions>().Configure<IOptions<TrafficOptions>>((k, t) =>
    (k.AddServerHeader, k.Limits.MaxRequestBodySize, k.Limits.MaxConcurrentConnections) =
        (false, t.Value.MaxRequestBodyBytes, t.Value.MaxConcurrentConnections));   // traffic-controls §5
<!-- IF:auth.enabled -->
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer();  // options: auth §2
builder.Services.AddAuthorizationBuilder()
    .SetFallbackPolicy(new AuthorizationPolicyBuilder().RequireAuthenticatedUser().Build())
    .AddPolicy(Policies.Accounts, p => p.AddRequirements(new ScopeRequirement("accounts")));
builder.Services.AddSingleton<IAuthorizationHandler, ScopeHandler>();         // security/auth.md §3
<!-- /IF -->

// 4. Layers, then Host-only registrations — architecture/architecture.md §4
builder.Services.AddApplication();
builder.Services.AddInfrastructure();                         // store, unit of work, readiness check (§4)
builder.AddHost();                                            // options sets (§3)

WebApplication app = builder.Build();
ManagementOptions management = app.Services.GetRequiredService<IOptions<ManagementOptions>>().Value;

// 5. Middleware — the order table of architecture/request-pipeline.md §1; probes: hosting-and-lifecycle.md §5
app.UseForwardedHeaders();                                    // default trusts loopback proxies only
app.UseSecurityHeaders();
app.UseExceptionHandler();                                    // unhandled → logged once, masked 500
app.UseStatusCodePages();                                     // bodiless 401/404/429 → problem body
// probes answer only on the management port: this overload matches Connection.LocalPort, not Host
app.UseHealthChecks("/alive", management.Port, new() { Predicate = r => r.Tags.Contains("live") });
app.UseHealthChecks("/health", management.Port, new() { Predicate = r => r.Tags.Contains("ready") });
app.UseRouting();
<!-- IF:auth.enabled -->
app.UseAuthentication();
<!-- /IF -->
app.UseRateLimiter();
app.UseRequestTimeouts();
<!-- IF:auth.enabled -->
app.UseAuthorization();
<!-- /IF -->

// 6. Endpoints — the root group, one Map<Area>Endpoints() per area (request-pipeline.md §3)
RouteGroupBuilder api = app.MapGroup("{{API_BASE}}{{API_VERSION_PREFIX}}");
api.MapAccountsEndpoints();
if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();                                         // /openapi/v1.json
    app.MapScalarApiReference();                              // /scalar
}

await app.RunAsync();
public partial class Program;                                  // for WebApplicationFactory<Program>
```

- `DatabaseOptions` (section `ConnectionStrings`, env `ConnectionStrings__Main`) fails boot when missing.
- Kestrel listens on `8080` plus the management port (both in `ASPNETCORE_HTTP_PORTS`); the ingress routes
  `8080` only. `/alive` stays check-free until a worker adds a `live`-tagged heartbeat check.
<!-- IF:dotnet.aspire -->
- Aspire: `builder.AddServiceDefaults()` replaces the OpenTelemetry lines of block 2
  ([standards/observability.md](standards/observability.md) §7).
<!-- /IF -->

## 3. Host types

```csharp
// src/{{ROOT_NAMESPACE}}.Host/DependencyInjection.cs — options sets: configuration-and-options.md §2
public static class DependencyInjection
{
    public static IHostApplicationBuilder AddHost(this IHostApplicationBuilder builder)
    {
        builder.Services.AddOptionsWithValidateOnStart<DatabaseOptions, DatabaseOptionsValidator>()
            .BindConfiguration(DatabaseOptions.SectionName, o => o.ErrorOnUnknownConfiguration = true);
        builder.Services.AddOptionsWithValidateOnStart<ManagementOptions, ManagementOptionsValidator>()
            .BindConfiguration(ManagementOptions.SectionName, o => o.ErrorOnUnknownConfiguration = true);
        builder.Services.AddOptionsWithValidateOnStart<TrafficOptions, TrafficOptionsValidator>()
            .BindConfiguration(TrafficOptions.SectionName, o => o.ErrorOnUnknownConfiguration = true);
        return builder;                                       // one pair per new options type
    }
}

// src/{{ROOT_NAMESPACE}}.Host/Http/ManagementOptions.cs, TrafficOptions.cs (+ an [OptionsValidator] each)
public sealed class ManagementOptions
{
    public const string SectionName = "Management";
    [Range(1, 65_535)] public required int Port { get; init; }                // second port, never public
}
public sealed class TrafficOptions                                             // traffic-controls.md §1, §5
{
    public const string SectionName = "Traffic";
    [Range(1, 100_000)] public required int AnonymousPerMinute { get; init; }
    [Range(1, 100_000)] public required int AuthenticatedPerMinute { get; init; }
    [Range(1, 100_000)] public required int WritesPerMinute { get; init; }
    [Range(1_024, 104_857_600)] public required int MaxRequestBodyBytes { get; init; }
    [Range(1, 1_000_000)] public required int MaxConcurrentConnections { get; init; }
}

// src/{{ROOT_NAMESPACE}}.Host/Http/RateLimiting.cs — catalog names, partition key, rejection
public static class RateLimitPolicies { public const string Writes = "writes"; }  // + auth-sensitive, …
public static class Partition
{
    public static string Key(HttpContext http) => http.User.FindFirst("sub")?.Value is { } sub
        ? "u:" + sub : "ip:" + http.Connection.RemoteIpAddress;              // IP after forwarded headers
}
public static class RateLimitRejection
{
    public static ValueTask WriteAsync(OnRejectedContext context, CancellationToken cancellationToken)
    {
        context.HttpContext.Response.Headers.RetryAfter =
            context.Lease.TryGetMetadata(MetadataName.RetryAfter, out TimeSpan wait)
                ? ((int)Math.Ceiling(wait.TotalSeconds)).ToString(CultureInfo.InvariantCulture) : "1";
        return ValueTask.CompletedTask;
    }
}

// Host/Http/Codes.cs: the edge-code table of endpoints-and-validation.md §3, ForStatus(int?), StatusOf(string)
// src/{{ROOT_NAMESPACE}}.Host/Http/ResultHttpMapping.cs — the only Result → RFC 9457 mapping
internal static class ResultHttpMapping
{
    public const string ProblemTypeBase = "{{API_BASE}}/problems/";   // absolute once a docs host exists
    public static ProblemHttpResult ToProblem(this Result failure, bool preconditionSent = false) =>
        failure.IsFailure
            ? TypedResults.Problem(detail: failure.Reason, type: ProblemTypeBase + failure.Code,
                statusCode: preconditionSent && StatusFor(failure.Code) == StatusCodes.Status409Conflict
                    ? StatusCodes.Status412PreconditionFailed : StatusFor(failure.Code),
                extensions: new Dictionary<string, object?> { ["code"] = failure.Code })
            : throw new ArgumentException("Only a failure maps to a problem.", nameof(failure));
    public static ProblemHttpResult ToProblem<T>(this Result<T> failure, bool preconditionSent = false)
        where T : notnull => failure.ToResult().ToProblem(preconditionSent);
    public static int StatusFor(string code) => Codes.StatusOf(code) ?? code switch
    {
        _ when Ends(code, "_NOT_FOUND") => StatusCodes.Status404NotFound,
        _ when Ends(code, "_CONFLICT") => StatusCodes.Status409Conflict,
        _ when Ends(code, "_INVALID") => StatusCodes.Status400BadRequest,
        _ when Ends(code, "_LIMIT_EXCEEDED") => StatusCodes.Status422UnprocessableEntity,
        _ when Ends(code, "_UNAVAILABLE") => StatusCodes.Status503ServiceUnavailable,
        _ => StatusCodes.Status500InternalServerError,                     // *_INTERNAL or unmapped
    };
    private static bool Ends(string code, string suffix) => code.EndsWith(suffix, StringComparison.Ordinal);
}

// src/{{ROOT_NAMESPACE}}.Host/Http/ApiJsonContext.cs — one [JsonSerializable] line per body type
[JsonSourceGenerationOptions(JsonSerializerDefaults.Web, UseStringEnumConverter = true,
    DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull)]
[JsonSerializable(typeof(OpenAccountRequest))]
[JsonSerializable(typeof(OpenAccountResponse))]
internal sealed partial class ApiJsonContext : JsonSerializerContext;
```

The mapping test `StatusFor_EveryCatalogCode_ReturnsMappedStatus`
([standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) §4) reflects every `const` of
the Domain `Codes` classes (`typeof(Result).Assembly`) and asserts a status ≠ 500 for each non-`_INTERNAL` code.

## 4. Infrastructure registration and settings

```csharp
// src/{{ROOT_NAMESPACE}}.Infrastructure/Persistence/DatabaseOptions.cs (+ its [OptionsValidator])
public sealed class DatabaseOptions                          // one member per key under ConnectionStrings
{
    public const string SectionName = "ConnectionStrings";
    [Required] public required string Main { get; init; }    // env ConnectionStrings__Main, never in JSON
}

// src/{{ROOT_NAMESPACE}}.Infrastructure/DependencyInjection.cs — Program.cs calls AddInfrastructure once
public static class DependencyInjection
{
    public static IServiceCollection AddInfrastructure(this IServiceCollection services)
    {
<!-- IF:dotnet.data=efcore -->
        services.AddDbContextPool<AppDbContext>((sp, db) => db.UseNpgsql(
            sp.GetRequiredService<IOptions<DatabaseOptions>>().Value.Main,        // read on first use
            npgsql => npgsql.EnableRetryOnFailure(3, TimeSpan.FromSeconds(5), null)));   // data/ef-core.md
        services.AddScoped<IUnitOfWork, EfUnitOfWork>();                           // ef-core.md §4
<!-- /IF -->
<!-- IF:dotnet.data=dapper -->
        services.AddSingleton(sp => new NpgsqlDataSourceBuilder(
                sp.GetRequiredService<IOptions<DatabaseOptions>>().Value.Main)
            .UseLoggerFactory(sp.GetRequiredService<ILoggerFactory>()).Build());
        services.AddScoped<PostgresSession>();
        services.AddScoped<IUnitOfWork, PostgresUnitOfWork>();                     // dapper-and-npgsql.md §3
<!-- /IF -->
        services.AddHealthChecks()
            .AddCheck<StoreHealthCheck>("store", tags: ["ready"], timeout: TimeSpan.FromSeconds(1));
        return services;                                  // port registrations follow (feature example §5)
    }
}
```

`StoreHealthCheck` is an `internal sealed` `IHealthCheck` in `Persistence/`: Unhealthy when one round trip
to the store fails.
<!-- IF:dotnet.data=efcore -->
EF Core (`Npgsql.EntityFrameworkCore.PostgreSQL` 10.0.3; PostgreSQL stands for `{{DB_ENGINE}}`): the check
awaits `db.Database.CanConnectAsync(cancellationToken)`; `AppDbContext` gains its entity sets with the
features that need them ([examples/feature-example.md](examples/feature-example.md) §4).
<!-- /IF -->
<!-- IF:dotnet.data=dapper -->
Dapper (`Npgsql` 10.0.3, `Dapper` 2.1.89): the check runs `SELECT 1` through `dataSource.CreateCommand`
([data/dapper-and-npgsql.md](data/dapper-and-npgsql.md)).
<!-- /IF -->

```json
{
  "Management": { "Port": 8081 },
  "Traffic": { "AnonymousPerMinute": 300, "AuthenticatedPerMinute": 800, "WritesPerMinute": 60,
               "MaxRequestBodyBytes": 1048576, "MaxConcurrentConnections": 10000 }
}
```

`appsettings.json` (plus `Logging:LogLevel`, [standards/logging.md](standards/logging.md) §4) holds no
connection string, token or key — secrets arrive by the env NAMES of
[standards/configuration-and-options.md](standards/configuration-and-options.md) §4. `Traffic` holds the
traffic-controls starting values; `MaxConcurrentConnections` becomes the load-tested value.

## Anti-patterns

- `builder.Services.AddScoped<IAccountRepository` in `Program.cs` — the layer's `Add<Project>()` owns it.
- `builder.Configuration.GetConnectionString(` before `Build()` — a source the test factory adds arrives at
  `Build()`; read `DatabaseOptions` inside the DI factory.
- `ValidateOnBuild` inside `if (builder.Environment.IsDevelopment())` — both checks run everywhere.
- `RequireHost(` on a probe, or probes inside the Development branch — `UseHealthChecks(path, port, …)`.
- `app.UseHsts()` — HSTS comes from the header policy; `UseRateLimiter()` before `UseAuthentication()`.
- `Results.Problem(`, `new ProblemDetails {`, `Results.BadRequest(result.Reason)` in an endpoint.

## Sources

- ASP.NET Core middleware order — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/middleware/
- Handle errors (ProblemDetails) — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/error-handling
- What's new in ASP.NET Core in .NET 10 — https://learn.microsoft.com/en-us/aspnet/core/release-notes/aspnetcore-10.0
- Rate limiting middleware — https://learn.microsoft.com/en-us/aspnet/core/performance/rate-limit
- Health checks (port-restricted probes) — https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/health-checks
- .NET observability with OpenTelemetry — https://learn.microsoft.com/en-us/dotnet/core/diagnostics/observability-with-otel
- RFC 9457 Problem Details — https://www.rfc-editor.org/rfc/rfc9457.html

See also: [architecture/request-pipeline.md](architecture/request-pipeline.md) ·
[standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) ·
[standards/traffic-controls.md](standards/traffic-controls.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[examples/feature-example.md](examples/feature-example.md)

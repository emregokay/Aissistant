# Request pipeline

The `Program.cs` middleware order, the endpoint style decision, route groups, endpoint filters, API
versioning and the thin-endpoint shape of this ASP.NET Core service. NOT here: status codes, validation and
error bodies ([standards/endpoints-and-validation.md](standards/endpoints-and-validation.md)), OpenAPI
metadata ([standards/openapi.md](standards/openapi.md)), limits, timeouts, caching and response headers
([standards/traffic-controls.md](standards/traffic-controls.md)).

## 1. Middleware order

| # | Call in `Program.cs` | Rule |
|---|---|---|
| 1 | `UseForwardedHeaders()` | first behind any proxy: scheme and client IP are correct for every later row |
| 2 | `UseSecurityHeaders()` | after 1 (HSTS needs the forwarded scheme), before 3 (error responses carry the headers) |
| 3 | `UseExceptionHandler()` | in EVERY environment, Development included — tests see the production error shape |
| 4 | `UseStatusCodePages()` | problem body for every bodiless 4xx/5xx (401, 403, 404, 405, 415, 429, 504) |
| 5 | `UseHealthChecks(path, managementPort, options)` | probes only; this overload matches `Connection.LocalPort`, so a spoofed `Host` header never reaches them; ahead of CORS, authentication and the limiter |
| 6 | `UseRouting()` | explicit call (rule below) |
<!-- IF:i18n.multi -->
| 7 | `UseRequestLocalization()` | before anything that reads the request culture |
<!-- /IF -->
| 8 | `UseCors()` | only when a browser origin calls the API; before authentication and output caching |
<!-- IF:auth.enabled -->
| 9 | `UseAuthentication()` | before 10, so rate-limit partitions can key on the validated user |
<!-- /IF -->
| 10 | `UseRateLimiter()` | after routing (endpoint policies) and authentication (user partitions) |
| 11 | `UseRequestTimeouts()` | after routing, which resolves the endpoint's timeout policy |
<!-- IF:auth.enabled -->
| 12 | `UseAuthorization()` | fallback and endpoint policies |
| 13 | `UseAntiforgery()` | cookie-authenticated form posts only |
<!-- /IF -->
| 14 | `UseResponseCompression()` · `UseOutputCache()` | after CORS and authorization; each only where its owner enables it |
| 15 | `Map*` | OpenAPI, the API root group (§3), gRPC services; single-port probes via `MapHealthChecks(…).RequireAuthorization()` |

HARD RULE: `app.Use*` calls exist only in Host `Program.cs`, in the order of this table; middleware added by
a library, a module extension or an `IStartupFilter` fails review.

HARD RULE: an API Host never calls `UseHttpsRedirection()` or `UseHsts()` and never listens on a public
plain-HTTP port — API clients do not follow redirects safely, TLS ends at the ingress
([build/containers-and-deployment.md](build/containers-and-deployment.md)) and `Strict-Transport-Security`
comes from the row-2 header policy.

- Call `UseRouting()` explicitly, and with auth `UseAuthentication()`/`UseAuthorization()` too: when user
  code omits them, `WebApplication` inserts them at the START of the pipeline, ahead of CORS and the limiter.
- Also absent from API Hosts: `UseDeveloperExceptionPage()`, `UseSession()`, `UseStaticFiles()`.
- Setting owners: problem bodies —
  [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md); header policy, CORS,
  limits, timeouts, output cache, compression —
  [standards/traffic-controls.md](standards/traffic-controls.md); probe semantics and the management
  port — [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §5.
<!-- IF:auth.enabled -->
- Authentication schemes, authorization policies, antiforgery, credentialed CORS:
  [security/auth.md](security/auth.md).
<!-- /IF -->
<!-- IF:dotnet.grpc -->
- gRPC services and their interceptors: [standards/grpc.md](standards/grpc.md).
<!-- /IF -->

## 2. Endpoint style

| Need | Style |
|---|---|
| any new endpoint — Microsoft's recommendation for new projects (APIs overview, dated 2026-05) | minimal APIs in route groups |
| model binding (`IModelBinderProvider`, `IModelBinder`) or validation (`IModelValidator`) extensibility, application parts or the MVC application model, OData | controllers + ADR |
| native AOT Host | minimal APIs only — MVC controllers do not support native AOT |

HARD RULE: one endpoint style per Host; controllers exist only with an ADR that names one of the controller
reasons in the table above.

<!-- IF:dotnet.http=controllers -->
Controller Host: every controller is `sealed`, derives from `ControllerBase`, carries `[ApiController]` and an
attribute route under `{{API_BASE}}{{API_VERSION_PREFIX}}`; an action binds, calls one Application use case
and maps the `Result` exactly as §5 describes; `MapControllers()` is the only mapping call and the §1 order
is unchanged. Filters shared with minimal endpoints attach with `MapControllers().AddEndpointFilter<T>()`.
<!-- /IF -->

## 3. Route groups

```csharp
// src/{{ROOT_NAMESPACE}}.Host/Endpoints/Orders/OrdersEndpoints.cs — Program.cs calls api.MapOrdersEndpoints()
public static class OrdersEndpoints
{
    public static RouteGroupBuilder MapOrdersEndpoints(this RouteGroupBuilder api)
    {
        RouteGroupBuilder orders = api.MapGroup("/orders")
            .WithTags("Orders")                                  // one tag per area (openapi.md)
            .RequireAuthorization(Policies.OrdersRead);          // with auth: security/auth.md
        RouteGroupBuilder writes = orders.MapGroup("")           // empty prefix: conventions only
            .RequireRateLimiting(RateLimitPolicies.Writes);      // traffic-controls.md catalog
        GetOrderEndpoint.Map(orders);                            // one line per endpoint
        CreateOrderEndpoint.Map(writes);
        return orders;
    }
}
```

| Rule | Value |
|---|---|
| Root | one group `{{API_BASE}}{{API_VERSION_PREFIX}}` mapped in `Program.cs`; outside it only health, OpenAPI, gRPC |
| Area | one group per area: a plural kebab-case segment, exactly one `WithTags("<Area>")`, ≤ 2 path levels deep |
| Declared once | tags, authorization policy, rate-limit policy, timeout policy and shared filters live on the group |
| Filter order | outer group → inner group → endpoint; on one builder FIFO before `next`, FILO after it |

## 4. Filters versus middleware

| Concern | Mechanism |
|---|---|
| every request: headers, exceptions, authentication, limits, timeouts | the middleware row of §1 |
| needs endpoint arguments or metadata: validation variant, `If-Match` check, command audit | `IEndpointFilter` on the group or endpoint |
| a business decision | the Application use case — never a filter or a middleware |

- A filter is an `internal sealed class` implementing `IEndpointFilter`, added with `AddEndpointFilter<T>()`
  (constructor dependencies come from DI); it short-circuits only with a problem result and never catches.

## 5. Thin endpoints

```csharp
// src/{{ROOT_NAMESPACE}}.Host/Endpoints/Orders/CreateOrderEndpoint.cs — ≤ 30 lines, no logic
internal static class CreateOrderEndpoint
{
    public static void Map(RouteGroupBuilder group) =>
        group.MapPost("/", HandleAsync).WithName("CreateOrder")
             .ProducesValidationProblem().ProducesProblem(StatusCodes.Status409Conflict);

    /// <summary>Creates an order.</summary>
    internal static async Task<Results<CreatedAtRoute<OrderResponse>, ProblemHttpResult>> HandleAsync(
        CreateOrderRequest request, CreateOrderHandler handler, CancellationToken cancellationToken)
    {
        Result<OrderResponse> result = await handler.HandleAsync(request.ToCommand(), cancellationToken);
        return result.TryGetValue(out OrderResponse? order)
            ? TypedResults.CreatedAtRoute(order, routeName: "GetOrder", routeValues: new { id = order.Id })
            : result.ToProblem();
    }
}
```

| Rule | Value |
|---|---|
| File | one endpoint per `<UseCase>Endpoint.cs` in `Endpoints/<Area>/`, ≤ 30 lines, `internal static class` |
| Body | bind → exactly one Application use-case call → map the `Result`; no loops, no `try`/`catch` |
| Handler | a named `internal static` method, never a lambda — XML comments reach OpenAPI only from named methods |
| Parameters | request record, `[AsParameters]` query record, route values, the use-case handler, `CancellationToken` last |
| Returns | `Task<Results<…>>` built from `TypedResults`: every outcome is compile-checked and documented |
| Never inside | `DbContext`, repositories, `HttpClient`, `IServiceProvider`, writes to `HttpContext.Response` |

HARD RULE: an endpoint holds no business logic and no data access — it binds, calls exactly one Application
use case and maps the `Result` through the shared mapping of
[standards/endpoints-and-validation.md](standards/endpoints-and-validation.md).

## 6. Versioning

| Situation | Mechanism |
|---|---|
| one live major version | the root-group prefix `{{API_VERSION_PREFIX}}`; no versioning library |
| ≥ 2 live majors | `Asp.Versioning.Http` 10.2.3 (2026-08-22): `app.NewVersionedApi()`, `MapGroup("{{API_BASE}}/v{version:apiVersion}")`, `HasApiVersion(n)`, `HasDeprecatedApiVersion(n)` |
| reporting | `ReportApiVersions = true` → `api-supported-versions` and `api-deprecated-versions` headers |
| reader | `UrlSegmentApiVersionReader` only |
| breaking or not | the wire-change table of [standards/serialization.md](standards/serialization.md) §5 |

- A breaking change ships as the next major beside the current one; the previous major is marked deprecated
  and removed on the sunset date recorded in `CHANGELOG.md` — a live major is never changed in place.

HARD RULE: the API version lives in the URL path only; query-string, header and media-type version readers
are forbidden.

<!-- IF:dotnet.aot -->
Native AOT Host: `WebApplication.CreateSlimBuilder(args)`, minimal APIs only, every request and response type
in the source-generated JSON context ([standards/serialization.md](standards/serialization.md));
`AddValidation()` and `Microsoft.AspNetCore.OpenApi` are AOT-compatible.
<!-- /IF -->

## Anti-patterns

- `app.UseHttpsRedirection()`, `app.UseHsts()` in an API Host — TLS at the ingress, headers from row 2.
- `app.Use` in a class library, a module extension or an `IStartupFilter` — one ordered list in §1.
- `UseCors()`/`UseRateLimiter()` without an explicit `UseRouting()`, or the limiter before authentication.
- `MapHealthChecks(…).RequireHost(` for probes — the `Host` header is spoofable; row 5 matches the port.
- `app.MapGet("/…", async (…) => { … })` with a body — a named `HandleAsync` in `<UseCase>Endpoint.cs`.
- `[FromServices] AppDbContext`, a repository or `HttpClient` in an endpoint signature — call the use case.
- `MapControllers()` in a minimal-API Host without an ADR — one style per Host.
- `QueryStringApiVersionReader`, `HeaderApiVersionReader`, `ApiVersionReader.Combine(` — URL segment only.

## Sources

- ASP.NET Core middleware and middleware order — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/middleware/
- APIs overview: minimal APIs and controllers — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/apis
- Filters in minimal API apps — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/minimal-apis/min-api-filters
- Rate limiting middleware (placement) — https://learn.microsoft.com/en-us/aspnet/core/performance/rate-limit
- What's new in ASP.NET Core in .NET 10 — https://learn.microsoft.com/en-us/aspnet/core/release-notes/aspnetcore-10.0
- ASP.NET API Versioning — https://github.com/dotnet/aspnet-api-versioning

See also: [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) ·
[standards/openapi.md](standards/openapi.md) ·
[standards/traffic-controls.md](standards/traffic-controls.md) ·
[architecture/architecture.md](architecture/architecture.md) ·
[examples/program-cs-reference.md](examples/program-cs-reference.md)

# Traffic controls

Inbound protection and response shaping at the HTTP edge: rate limiting, request timeouts, output caching,
`HybridCache`, compression, Kestrel limits, HTTP/2 and HTTP/3, response headers and CORS. It is NOT
outbound resilience ([standards/resilience.md](standards/resilience.md)), middleware order
([architecture/request-pipeline.md](architecture/request-pipeline.md)) or health endpoints
([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md)).

## 1. Rate limiting

In-box `Microsoft.AspNetCore.RateLimiting` only (a token bucket only for bursty sync or import clients).
Catalog = `static class RateLimitPolicies` + the validated `Traffic` section; starting values — the
repository records measured ones and the replica count they assume:

| Policy | Limiter | Partition | Starting value | Applied to |
|---|---|---|---|---|
| global (`GlobalLimiter`) | fixed window, 60 s | user, else IP | 300 anonymous / 800 authenticated | every endpoint |
| `auth-sensitive` | fixed window, 60 s | IP | 20 | sign-in, token exchange, account recovery hosted here |
| `writes` | sliding window, 60 s, 6 segments | user, else IP | 60 | POST/PUT/PATCH/DELETE groups |
| `expensive` | concurrency | user | 2 in flight, queue 0 | export, report, full-text search |

```csharp
builder.Services.AddRateLimiter(_ => { });                  // values from the validated Traffic section
builder.Services.AddOptions<RateLimiterOptions>().Configure<IOptions<TrafficOptions>>((o, t) =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;        // framework default: 503
    o.OnRejected = RateLimitRejection.WriteAsync;           // Retry-After; body: UseStatusCodePages
    o.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(ctx =>
        RateLimitPartition.GetFixedWindowLimiter(Partition.Key(ctx), key => new()
        {
            PermitLimit = key.StartsWith('u') ? t.Value.AuthenticatedPerMinute : t.Value.AnonymousPerMinute,
            Window = TimeSpan.FromMinutes(1), QueueLimit = 0,
        }));
});
```

- `OnRejected` sets `Retry-After` (whole seconds, rounded up) from the lease's `MetadataName.RetryAfter`,
  or `1` for a concurrency limiter, which carries none (kit default); `UseStatusCodePages()` writes the
  `RATE_LIMIT_EXCEEDED` problem ([standards/endpoints-and-validation.md](standards/endpoints-and-validation.md)).
- User partitions need a validated principal: `UseRateLimiter()` sits after `UseAuthentication()` in the
  order table of [architecture/request-pipeline.md](architecture/request-pipeline.md); floods before
  authentication are stopped by the ingress and by Kestrel connection limits (§5).
- Counters are in-memory per instance (effective quota = value × replicas); a strict cluster-wide quota is
  enforced at the gateway (ADR), never by dividing app limits by a guessed replica count.
- A `MapGroup` names its catalog policy once (`RequireRateLimiting(RateLimitPolicies.X)`) on top of the
  global limiter; `QueueLimit = 0` unless the catalog row states a queue; `DisableRateLimiting()` only on
  management endpoints. Rejections are counted by the built-in `Microsoft.AspNetCore.RateLimiting` meter
  (added to the metrics wiring, [standards/observability.md](standards/observability.md)), never logged.

HARD RULE: every public endpoint is covered by the global limiter and rejects with 429 + `Retry-After`;
the framework's default 503 rejection is never shipped.

HARD RULE: `Partition.Key` returns `u:` + the validated principal's `sub`, else `ip:` + the remote address
behind named proxies ([build/containers-and-deployment.md](build/containers-and-deployment.md) §4) — never
a raw header, query, route or body value (a caller-chosen key is a fresh quota per request).

## 2. Request timeouts

- `AddRequestTimeouts(o => o.DefaultPolicy = new() { Timeout = TimeSpan.FromSeconds(30) })`: 30 s for every
  endpoint; the database replay budget (transactions doc §3, ≈ 9 s worst case) and outbound total timeouts
  ([standards/resilience.md](standards/resilience.md) §4) fit inside it. On expiry the middleware cancels
  `HttpContext.RequestAborted` and answers 504; handlers flow that token into every call.
- A longer named policy (`WithRequestTimeout(...)`) is a catalog row with a reason; a use case needing more
  than 30 s becomes a background job with a status resource.

## 3. Caching

| Need | Use | Never |
|---|---|---|
| Whole anonymous GET/HEAD response | output cache (+ Redis store with > 1 replica) | authenticated or per-user responses |
| Read-through object, stampede protection, L1 + L2 | `HybridCache` | hand-rolled `IDistributedCache` read-through |
| Single-process ephemeral value | `IMemoryCache` | state shared across replicas |
| Raw distributed bytes | `IDistributedCache` | output-cache storage |

```csharp
builder.Services.AddOutputCache(o => o.AddPolicy(OutputCachePolicies.Catalog, p => p
    .Expire(TimeSpan.FromMinutes(5)).SetVaryByQuery("cursor", "limit").Tag(CacheTags.Catalog)));
builder.Services.AddStackExchangeRedisOutputCache(o => o.InstanceName = "{{SOLUTION_NAME}}:oc:");
catalog.MapGet("/", ListCatalog).CacheOutput(OutputCachePolicies.Catalog);
CatalogItemView view = await cache.GetOrCreateAsync($"catalog/{id}", (store, id),    // HybridCache
    static (s, token) => s.store.LoadViewAsync(s.id, token), tags: [CacheTags.Catalog], cancellationToken: ct);
```

- Output cache defaults (kept): 60 s expiry; GET/HEAD and status 200 only; no response that sets a cookie,
  no authenticated request. A write that changes a cached resource evicts its tag in the same handler
  (`IOutputCacheStore.EvictByTagAsync`).
- `HybridCache` (`Microsoft.Extensions.Caching.Hybrid` 10.10.0, 2026-09-09) uses the registered
  `IDistributedCache` as L2 and collapses concurrent misses into one factory call; payload ≤ 1 MB and key
  ≤ 1 024 characters (defaults; larger values are not cached).
- Keys are `<area>/<id>` from validated ids, never raw query text; per-user data only under a key holding
  the user id; tokens, secrets and authorization decisions never enter a cache. Tag invalidation
  (`RemoveByTagAsync`) is logical — L2 entries stay until expiry, so every entry sets `Expiration`.
- Cached types are `sealed` records marked `[ImmutableObject(true)]`, so hits reuse the instance instead of
  deserializing; serializers follow [standards/serialization.md](standards/serialization.md).

HARD RULE: output caching serves anonymous GET/HEAD responses only; a policy that caches an authenticated
or per-user response is forbidden.

## 4. Response compression

Behind a proxy or ingress, compression happens there and the app registers no compression middleware; a
Kestrel instance facing clients directly uses `AddResponseCompression` (Brotli, then Gzip).

HARD RULE: `EnableForHttps` stays `false` unless an ADR shows no secret or token is reflected into a
compressed response (BREACH).

## 5. Kestrel limits and protocols

| Limit | Default | Service value |
|---|---|---|
| `MaxRequestBodySize` | 30,000,000 B | 1,048,576 B for JSON APIs; an upload endpoint raises its own (`RequestSizeLimitAttribute`) |
| `MaxConcurrentConnections` / `MaxConcurrentUpgradedConnections` | unlimited | the load-tested value, recorded |
| `KeepAliveTimeout` | 130 s | above the ingress idle timeout, so the proxy closes idle connections first |
| `RequestHeadersTimeout` / `MaxRequestHeadersTotalSize` / `MaxRequestHeaderCount` / `MaxRequestLineSize` | 30 s / 32 KB / 100 / 8 KB | defaults, stated |
| `MinRequestBodyDataRate` / `MinResponseDataRate` | 240 B/s after a 5 s grace | defaults; never `null` |
| HTTP/2 `MaxStreamsPerConnection` / `InitialConnectionWindowSize` / `InitialStreamWindowSize` | 100 / 1 MiB / 768 KiB | defaults |

```csharp
builder.Services.AddOptions<KestrelServerOptions>().Configure<IOptions<TrafficOptions>>((k, t) =>
{
    k.AddServerHeader = false;                              // no "Server: Kestrel" disclosure
    k.Limits.MaxRequestBodySize = t.Value.MaxRequestBodyBytes;
    k.Limits.MaxConcurrentConnections = t.Value.MaxConcurrentConnections;
});
```

- Protocols: `Http1AndHttp2` (ALPN over TLS); behind a TLS-terminating ingress the ingress negotiates
  HTTP/2 and HTTP/3 with clients. HTTP/3 (`Http1AndHttp2AndHttp3`) only on a TLS endpoint that faces QUIC
  clients directly: off by default, needs MsQuic, unavailable on macOS.
<!-- IF:dotnet.grpc -->
- gRPC endpoints, keep-alive pings and message sizes: [standards/grpc.md](standards/grpc.md) §5 and §8.
<!-- /IF -->

HARD RULE: `MaxRequestBodySize` and `MaxConcurrentConnections` come from the validated `Traffic` section;
`AllowSynchronousIO` stays `false` and the minimum data rates are never `null`.

## 6. Response-header baseline

`NetEscapades.AspNetCore.SecurityHeaders` 1.3.1: `AddSecurityHeaderPolicies().SetDefaultPolicy(p =>
p.AddDefaultApiSecurityHeaders().AddReferrerPolicyNoReferrer())` + `app.UseSecurityHeaders()` (position:
the request-pipeline order table). `Referrer-Policy` is set explicitly, so no package default decides it.

| Header | Value |
|---|---|
| `X-Content-Type-Options` / `X-Frame-Options` / `Referrer-Policy` | `nosniff` / `DENY` / `no-referrer` |
| `Content-Security-Policy` / `Permissions-Policy` | `default-src 'none'` (a JSON API loads nothing) / every feature off |
| `Strict-Transport-Security` | `max-age=31536000` on HTTPS requests; `includeSubDomains` only when every subdomain is HTTPS-only |
| `Cross-Origin-Opener-` / `-Embedder-` / `-Resource-Policy` | `same-origin` / `require-corp` / `same-site` |

- HSTS reaches clients only when `X-Forwarded-Proto` is processed
  ([build/containers-and-deployment.md](build/containers-and-deployment.md) §4); the Development-only
  OpenAPI UI gets its own named policy with a relaxed CSP ([standards/openapi.md](standards/openapi.md)).
<!-- IF:auth.enabled -->
- Cookie attributes and credentialed CORS belong to [security/auth.md](security/auth.md).
<!-- /IF -->

HARD RULE: every API response carries the baseline above; a relaxed policy exists only for the
Development-only OpenAPI UI.

## 7. CORS

- A policy exists only for browser clients on another origin; a server-to-server API registers none and
  never calls `UseCors()` (position: row 8 of the request-pipeline order table).
- One named policy per client (`CorsPolicies.WebApp`), applied with `RequireCors` on the groups it calls:
  `WithOrigins` = exact `scheme://host[:port]` values per environment from the validated `Cors` section
  (wildcard subdomains need an ADR); `WithMethods` = the verbs it calls; `WithHeaders` = every request
  header it sends (`Authorization`, `Content-Type`, `Idempotency-Key`, `If-Match`); `WithExposedHeaders`
  = every response header it reads (`Retry-After`, `ETag`, `Location`).
- `AllowAnyOrigin()` only on anonymous, credential-less public read groups. CORS is not access control: a
  disallowed origin only loses the CORS headers and the request still runs, so authorization protects data.

HARD RULE: origins are an explicit list from configuration — `WithOrigins("*")` and
`SetIsOriginAllowed(_ => true)` are forbidden.

## Anti-patterns

- `AddRateLimiter(` without `RejectionStatusCode = 429` and a `Retry-After` in `OnRejected`.
- `Request.Headers["X-` / `Request.Query[` / a hand-parsed `X-Forwarded-For` as a partition key.
- `DisableRateLimiting()` on a public route; `QueueLimit = 100` with no catalog reason.
- `CacheOutput(` on a group with `RequireAuthorization(`; `SetVaryByHeader("Authorization")`.
- `AddOutputCache(` without the Redis store on > 1 replica; `GetOrCreateAsync($"…{request.Query`.
- `EnableForHttps = true` without the BREACH ADR; `UseResponseCompression()` behind a compressing proxy.
- `MaxRequestBodySize = null` globally; `MinRequestBodyDataRate = null`; `AllowSynchronousIO = true`;
  `Http1AndHttp2AndHttp3` on an endpoint without `UseHttps()`.
- `Timeout.InfiniteTimeSpan` or `DisableRequestTimeout()` on a public endpoint — a background job instead.
- `WithOrigins("*")`, `SetIsOriginAllowed(_ => true)`, `UseCors()` in a server-to-server API.

## Sources

- ASP.NET Core — [rate limiting](https://learn.microsoft.com/en-us/aspnet/core/performance/rate-limit) · [output caching](https://learn.microsoft.com/en-us/aspnet/core/performance/caching/output) ·
  [HybridCache](https://learn.microsoft.com/en-us/aspnet/core/performance/caching/hybrid) · [response compression](https://learn.microsoft.com/en-us/aspnet/core/performance/response-compression) · [CORS](https://learn.microsoft.com/en-us/aspnet/core/security/cors)
- Kestrel — [options](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/servers/kestrel/options) · [HTTP/3](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/servers/kestrel/http3) ·
  [`KestrelServerLimits`](https://learn.microsoft.com/en-us/dotnet/api/microsoft.aspnetcore.server.kestrel.core.kestrelserverlimits) · [`Http2Limits`](https://learn.microsoft.com/en-us/dotnet/api/microsoft.aspnetcore.server.kestrel.core.http2limits)
- Headers — [NetEscapades.AspNetCore.SecurityHeaders](https://github.com/andrewlock/NetEscapades.AspNetCore.SecurityHeaders) · [OWASP .NET Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/DotNet_Security_Cheat_Sheet.html)

See also: [architecture/request-pipeline.md](architecture/request-pipeline.md) ·
[standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) ·
[standards/resilience.md](standards/resilience.md) ·
[build/containers-and-deployment.md](build/containers-and-deployment.md)

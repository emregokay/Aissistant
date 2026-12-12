# Resilience

How outbound calls survive a slow or failing dependency: the `Microsoft.Extensions.Http.Resilience`
standard handler, Polly v8 pipelines for non-HTTP dependencies, the retry ⇄ idempotency-key coupling,
timeouts and circuit breakers. Inbound protection (rate limiting, Kestrel limits) belongs to the service
profile's traffic doc; hosted-loop back-off to
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md).

## 1. One mechanism per dependency kind

| Dependency | Mechanism |
|---|---|
| Outbound HTTP | `IHttpClientFactory` + exactly one `AddStandardResilienceHandler()` per named client |
| gRPC client | deadline per call; resilience handler only on unary idempotent calls |
| Cache, broker publish, SDK client | named `ResiliencePipeline` from `AddResiliencePipeline(...)` |
| Database | the provider's execution strategy (EF `EnableRetryOnFailure`, Npgsql) |
| In-process channel or stage | bounded-channel back-pressure; no retry |
| Periodic work | `PeriodicTimer` inside a `BackgroundService`; retry is not a scheduler |

- gRPC clients need `Grpc.Net.ClientFactory` ≥ 2.64.0 before a resilience handler is added; streaming
  calls are never retried.
<!-- IF:dotnet.grpc -->
- gRPC deadlines and `RetryPolicy`: [standards/grpc.md](standards/grpc.md).
<!-- /IF -->
- A Polly retry around `SaveChangesAsync` or an execution-strategy call is a double retry and forbidden.
- Packages (verified 2026-09-28): `Microsoft.Extensions.Http.Resilience` 10.10.0, `Polly.Core` 8.8.0;
  `Microsoft.Extensions.Resilience` 10.10.0 (unverified) for telemetry enrichment. Polly v7 `Policy.*`
  APIs are forbidden.

## 2. Standard handler defaults (outer → inner)

| # | Strategy | Default | Change rule |
|---|---|---|---|
| 1 | Rate limiter | 1 000 concurrent permits, queue 0 | raise for fan-out clients; never remove |
| 2 | Total request timeout | 30 s | ≥ attempt timeout (validator rejects less) |
| 3 | Retry | 3 attempts, exponential back-off, jitter on, base delay 2 s | see §3 |
| 4 | Circuit breaker | ratio 0.1, min throughput 100, sampling 30 s, break 5 s | sampling ≥ 2× attempt |
| 5 | Attempt timeout | 10 s | per dependency class, table §4 |

```csharp
services.AddHttpClient<IVenueRestPort, VenueRestClient>(c => c.BaseAddress = new(options.BaseUrl))
    .AddStandardResilienceHandler(o => builder.Configuration.GetSection("Resilience:Venue").Bind(o));
```

- Defaults change only through `HttpStandardResilienceOptions` bound to `Resilience:<ClientName>` and
  validated on start like every options type
  ([standards/configuration-and-options.md](standards/configuration-and-options.md)); the package's own
  validator rejects inconsistent timeouts at startup, so a bad value fails the boot, not the first call.
- Raw Polly defaults differ from the handler (constant back-off, `UseJitter = false`): a hand-built
  pipeline states `BackoffType = DelayBackoffType.Exponential` and `UseJitter = true` explicitly.
- Breakers are keyed per authority (`SelectPipelineByAuthority()`), one per host:port, never per request.

## 3. Retries and idempotency

| Operation | Retry allowed | Condition |
|---|---|---|
| HTTP GET / HEAD / OPTIONS | yes | safe methods |
| HTTP POST / PUT / PATCH / DELETE | only with a key | `Idempotency-Key` or body client id, identical on every attempt |
| Venue / broker command | only with a key | same client order id each attempt; venue deduplicates |
| Message publish | yes | consumer is idempotent by message id (inbox) |
| Anything non-idempotent without a key | never | fail fast, surface a `Result` failure |

HARD RULE: retries are enabled for an unsafe HTTP method (POST, PUT, PATCH, DELETE) only when the
request carries a client-generated idempotency key; every other standard handler calls
`Retry.DisableForUnsafeHttpMethods()`, and an opting-in client names its key in a registration comment.

HARD RULE: the caller generates the idempotency key once per logical operation (`Guid.CreateVersion7()`)
before the first send and reuses it unchanged on every retry; a new intent gets a new key.

- Handled set: HTTP ≥ 500, 408, 429, `HttpRequestException`, `TimeoutRejectedException`; never other
  4xx. `Retry-After` is honoured (`ShouldRetryAfterHeader`, default true).
- `OperationCanceledException` carrying the caller's token is a cancellation, never a retry trigger; the
  token flows in through `ResilienceContext`.
- Retry budget: `2 × attempt timeout ≤ total timeout ≤ caller deadline` — one retry always fits and the
  total timeout cuts the remaining attempts, so a retry never outlives the request that started it.
- Server side of the key (service profile): key ≤ 255 chars, scoped per principal, fingerprint =
  SHA-256(method + path + body), stored with a successful response for 24 h (a refusal stores nothing, and a
  corrected resubmit runs fresh); same key + other fingerprint → 422,
  in-flight duplicate → 409, missing on a required route → 400, replay returns the stored status/body.
<!-- IF:dotnet.trading -->
- The order path's key is the client order id; duplicate-submit semantics are owned by
  [domain/order-lifecycle.md](domain/order-lifecycle.md).
<!-- /IF -->

## 4. Timeouts

| Dependency class | Attempt | Total | Note |
|---|---|---|---|
| Same-cluster service | 2 s | 10 s | kit default |
| External SaaS / partner API | 10 s | 30 s | package default |
| Venue / broker REST | 5 s | 10 s | plus venue `Retry-After` on 429 |
| Cache (Redis) | 500 ms | 2 s | no retry beyond 1 |

HARD RULE: every outbound call has an attempt timeout and a total timeout; `HttpClient.Timeout` (default
100 s) stays ≥ the total timeout and is never the only bound.

- Timeouts throw `TimeoutRejectedException` (Polly), not `TimeoutException`; `ShouldHandle` predicates
  name the Polly type.
- A timeout on a non-idempotent call is an unknown outcome: the caller reconciles (query by key) instead
  of assuming failure.

## 5. Circuit breaker

- `BrokenCircuitException` is mapped at the boundary to a `Result` failure with a `<PREFIX>_UNAVAILABLE`
  code ([standards/error-handling.md](standards/error-handling.md)); the same pipeline never retries it.
- Never read `CircuitState` before `ExecuteAsync` — a pre-check blocks the half-open probe.
- `CircuitBreakerManualControl` is the isolation switch exposed to operators; it is registered once per
  breaker and driven by the health/kill-switch owner, not by callers.
- Breaker transitions are observable: the `Polly` meter is exported and open/close events log one
  `Warning` each ([standards/observability.md](standards/observability.md)).

## 6. Polly v8 pipeline contract (non-HTTP)

```csharp
services.AddResiliencePipeline(Pipelines.Cache, (b, ctx) => b
    .AddTimeout(TimeSpan.FromSeconds(2))                                  // total
    .AddRetry(new RetryStrategyOptions { MaxRetryAttempts = 1, Delay = TimeSpan.FromMilliseconds(200),
        BackoffType = DelayBackoffType.Exponential, UseJitter = true,
        ShouldHandle = new PredicateBuilder().Handle<RedisTimeoutException>() })
    .AddCircuitBreaker(new CircuitBreakerStrategyOptions { FailureRatio = 0.1, MinimumThroughput = 100,
        SamplingDuration = TimeSpan.FromSeconds(30), BreakDuration = TimeSpan.FromSeconds(5) })
    .AddTimeout(TimeSpan.FromMilliseconds(500)));                        // attempt
```

- Order is fixed: total timeout → retry → circuit breaker → attempt timeout, as in the standard handler.
- Pipeline names are constants in one `static class Pipelines`; consumers resolve
  `ResiliencePipelineProvider<string>.GetPipeline(name)` once in the constructor, never per call.
- Execution uses `ExecuteAsync(static (ctx, state) => ..., context, state)` with
  `ResilienceContextPool.Shared.Get(cancellationToken)` — no capturing lambdas.
- Hedging is allowed only for idempotent reads with a measured tail-latency problem; fallback strategies
  return a `Result` failure, never a fabricated success value.
- Chaos strategies (`AddChaosLatency/Fault/Outcome`) sit last in the pipeline and are gated by an
  `EnabledGenerator` that returns false in Production; injection rates come from a validated
  `ChaosOptions` section (Polly's default `InjectionRate` is 0.001), never from code constants.
<!-- IF:dotnet.profile=engine -->
- Per-event handlers contain no resilience pipeline; keyed command retries and reconnects live in adapter
  cold paths, and a dependency outage becomes a health event, not a blocked hot loop
  ([architecture/hot-path.md](architecture/hot-path.md)).
<!-- /IF -->
<!-- IF:dotnet.trading -->
- Venue adapters: reconnect back-off, `BROKER_*` outcomes and chaos rates are owned by
  [domain/execution-adapters.md](domain/execution-adapters.md).
<!-- /IF -->

## Anti-patterns

- `new HttpClient(` outside `IHttpClientFactory`; `AddStandardResilienceHandler()` twice on one client.
- `AddRetry(` or a retrying client on POST/PUT/PATCH/DELETE with no `Idempotency-Key`/client id and
  `DisableForUnsafeHttpMethods()` removed.
- `catch (HttpRequestException)` + `Task.Delay(` inside a `for`/`while` — hand-rolled retry.
- `Task.Delay(5000)` or any constant back-off in a reconnect loop — exponential + jitter.
- `Policy.Handle<`, `Policy.WrapAsync(` — Polly v7 API.
- `.CircuitState == CircuitState.Open` before `ExecuteAsync` — blocks half-open.
- `new ResiliencePipelineBuilder()` inside a request or per call — build once in DI.
- `HttpClient.Timeout = Timeout.InfiniteTimeSpan` with no handler timeout.
- `Handle<TimeoutException>()` in `ShouldHandle` — the thrown type is `TimeoutRejectedException`.
- Polly retry around `SaveChangesAsync(`/`ExecuteAsync(` of a DB execution strategy — double retry.
- `AddChaos` without an `EnabledGenerator` that is false in Production.

## Sources

- Build resilient HTTP apps (Microsoft.Extensions.Http.Resilience) —
  https://learn.microsoft.com/en-us/dotnet/core/resilience/http-resilience
- Polly v8 retry strategy — https://www.pollydocs.org/strategies/retry.html
- Polly v8 circuit breaker strategy — https://www.pollydocs.org/strategies/circuit-breaker.html
- Polly chaos engineering (Simmy) — https://www.pollydocs.org/chaos/
- AWS Architecture Blog, Exponential backoff and jitter —
  https://aws.amazon.com/blogs/architecture/exponential-backoff-and-jitter/
- IETF draft-ietf-httpapi-idempotency-key-header —
  https://datatracker.ietf.org/doc/html/draft-ietf-httpapi-idempotency-key-header
- Stripe, Idempotent requests — https://docs.stripe.com/api/idempotent_requests
- gRPC client factory integration in .NET — https://learn.microsoft.com/en-us/aspnet/core/grpc/clientfactory
- EF Core connection resiliency —
  https://learn.microsoft.com/en-us/ef/core/miscellaneous/connection-resiliency
- Aspire C# service defaults — https://aspire.dev/get-started/csharp-service-defaults/

See also: [standards/error-handling.md](standards/error-handling.md) ·
[standards/observability.md](standards/observability.md) ·
[standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[standards/async-discipline.md](standards/async-discipline.md)

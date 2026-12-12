# Dependency injection

Governs service registration, lifetimes, scopes, keyed services and resolution with
`Microsoft.Extensions.DependencyInjection`. It is NOT the layer and dependency-direction rule
([architecture/architecture.md](architecture/architecture.md) says WHERE the composition root is; this doc
says what a registration looks like and how instances are resolved). Options registration belongs to
[standards/configuration-and-options.md](standards/configuration-and-options.md); the `BackgroundService`
contract to [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md).

## 1. Lifetimes

| Lifetime | Use for | Constraints |
|---|---|---|
| Singleton | caches, channels, pools, adapters, `TimeProvider` | thread-safe; singleton deps only |
| Scoped | one unit of work: request, message, job run (`DbContext`) | scope only; never held by a singleton |
| Transient | stateless helpers that are not `IDisposable` | disposable ones never resolved from the root |

- The container guarantees thread-safe RESOLUTION, not thread-safe instances: a singleton owns its own
  synchronization.
- Instances passed to `AddSingleton(instance)` are NOT disposed by the container; register the type
  instead, or dispose the instance on `IHostApplicationLifetime.ApplicationStopped`.
- `IOptions<T>` in singletons, `IOptionsSnapshot<T>` never in singletons: owner
  [standards/configuration-and-options.md](standards/configuration-and-options.md).

<!-- IF:dotnet.profile=engine -->
Engine default: every hot-path component is a `sealed` singleton that owns its state, channels and pools.
No scope exists on the event loop, so scoped services are forbidden in Application projects and
`IServiceScopeFactory` appears only in cold adapters (persistence writers, admin RPC handlers).
<!-- /IF -->
<!-- IF:dotnet.profile=service -->
Service default: scoped for request-bound state (`DbContext`, unit of work, tenant or principal),
transient for stateless handlers and validators, singleton for caches, clients and `HybridCache` users.
<!-- /IF -->

HARD RULE: no captive dependency — a singleton never takes a scoped service, or a transient service that
holds state or is `IDisposable`, through its constructor; §2 turns the attempt into a startup failure.

## 2. Validation on build

```csharp
// WebApplication host
builder.Host.UseDefaultServiceProvider((_, o) => { o.ValidateScopes = true; o.ValidateOnBuild = true; });

// Generic host (Host.CreateApplicationBuilder)
builder.ConfigureContainer(new DefaultServiceProviderFactory(
    new ServiceProviderOptions { ValidateScopes = true, ValidateOnBuild = true }));
```

| Check | Effect |
|---|---|
| `ValidateScopes` | resolving a scoped service from the root provider, or into a singleton, throws |
| `ValidateOnBuild` | every constructor graph is built at startup; a missing dependency fails boot |
| Not covered | factory lambdas (`sp => new X(...)`), runtime keyed lookups, `GetService` calls |

- Both flags are `true` in EVERY environment; the host enables them only in Development by default.
- Test `ServiceProviderTests.Host_BuildsAndResolvesAllHostedServices` builds the real registrations with
  both flags on and resolves every `IHostedService`; it runs in CI
  ([quality/testing-integration.md](quality/testing-integration.md)).
- Factory lambdas that need scoped services create the scope themselves (§5); they are never a way
  around the captive-dependency rule.

HARD RULE: `ValidateScopes = true` and `ValidateOnBuild = true` in every environment, plus the test above.

## 3. Registration

| Rule | Value |
|---|---|
| Composition root | Host `Program.cs` + at most ONE `Add<Project>()` extension per project (Host: `AddHost()`) |
| Injection | constructor only; one public constructor per type; no property, field or method injection |
| Abstractions | ports by interface: `AddScoped<IAccountRepository, PostgresAccountRepository>()` |
| Explicit | every registration is a literal `Add*` call; assembly scanning is forbidden |
| Ordered sets | `IEnumerable<IRule>` resolves in registration order; a chain is declared in ONE method |
| Defaults | `TryAdd*` only inside `Add<Project>()` helpers whose registrations the Host may override |
| `new` | a service is constructed with `new` only in tests and in the composition root |

- The `Add<Project>()` extension lives in `DependencyInjection.cs` of the project it registers and is
  called from `Program.cs`; no other file calls `services.Add*`.

```csharp
namespace {{ROOT_NAMESPACE}}.Infrastructure;

public static class DependencyInjection
{
    public static IServiceCollection AddInfrastructure(this IServiceCollection services)
    {
        services.AddScoped<IAccountRepository, PostgresAccountRepository>();      // one per unit of work
        services.AddSingleton<IOrderEventPublisher, RedisOrderEventPublisher>();  // thread-safe client
        return services;                    // TimeProvider is registered by Host (hosting-and-lifecycle §6)
    }
}
```

HARD RULE: constructor injection only; `IServiceProvider` is never a constructor parameter of a Domain,
Application or Infrastructure type — the two permitted locators are the `*Resolver` of §4 and the
`IServiceScopeFactory` of §5.

## 4. Keyed services

| Rule | Value |
|---|---|
| Registration | `AddKeyedSingleton<IExecutionPort, PaperExecutionPort>(ExecutionKeys.Paper)` (.NET 8+) |
| Keys | `public const string` members of ONE `static class <Family>Keys`; no literals at call sites |
| Static key | `[FromKeyedServices(ExecutionKeys.Paper)] IExecutionPort port` as a constructor parameter |
| Runtime key | ONE `sealed class <Family>Resolver` per family wraps `GetKeyedService<T>(key)` |
| Fallback | `KeyedService.AnyKey` as registered default only; `GetKeyedService(AnyKey)` throws (.NET 10) |
| Missing key | the lookup's `null` becomes a `Result` failure (`*_NOT_FOUND`); never a caught exception |

Keyed services replace factory-of-factories for adapter selection (venue × mode, tenant tier, storage
backend).
<!-- IF:dotnet.trading -->
Resolution by (venue, mode): [domain/execution-adapters.md](domain/execution-adapters.md).
<!-- /IF -->

## 5. Scopes and hosted services

| Rule | Value |
|---|---|
| Hosted services | singletons; scoped dependencies are never constructor-injected |
| Per unit of work | `scopeFactory.CreateAsyncScope()` + `scope.ServiceProvider.GetRequiredService<T>()` |
| Scope length | one message, job run or loop iteration; never one scope for the whole loop |
| Disposal | `CreateAsyncScope` (not `CreateScope`) whenever a scoped service may be `IAsyncDisposable` |
| Root resolution | `app.Services.GetRequiredService<T>()` only in `Program.cs` and only for singletons |

```csharp
public sealed class OutboxRelay(IServiceScopeFactory scopeFactory) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (!stoppingToken.IsCancellationRequested)
        {
            await using var scope = scopeFactory.CreateAsyncScope();
            var step = scope.ServiceProvider.GetRequiredService<IOutboxRelayStep>();
            await step.RunOnceAsync(stoppingToken);
        }
    }
}
```

HARD RULE: a `BackgroundService` never takes a scoped service in its constructor; it creates one scope
per unit of work through `IServiceScopeFactory`.

## 6. Forbidden resolution patterns

| Pattern | Why | Instead |
|---|---|---|
| `IServiceProvider` injected into application types | hides dependencies, defeats §2 | constructor params |
| `GetRequiredService<` outside Host, `*Resolver`, scope creation | locator | constructor parameters |
| `BuildServiceProvider()` in registration (ASP0000) | duplicate singletons | `IConfigureOptions<T>` |
| `Activator.CreateInstance` or reflection for services | bypasses lifetimes and §2 | a registration |
| static `ServiceLocator` / `Current` properties | global mutable state | injection |
| async factories (`Task<T>` registrations) | resolution is synchronous | `IHostedService` init |
| `Func<T>`/`Lazy<T>` registered to break a cycle | the cycle is the defect | redesign the graph |

HARD RULE: `BuildServiceProvider()` is never called inside service registration (ASP0000).

## Anti-patterns

- `AddSingleton<` type whose constructor takes a scoped or disposable transient — captive dependency.
- `IOptionsSnapshot<` inside a singleton — `IOptions<T>` or `IOptionsMonitor<T>`.
- `ValidateOnBuild = ` guarded by `IsDevelopment()` — both flags on in every environment.
- `services.Scan(`, `GetTypes().Where(` registration — explicit `Add*` calls.
- `[FromKeyedServices("paper")]` string literal — `ExecutionKeys.Paper`.
- `GetRequiredService<` in a class that is not Host, a `*Resolver` or a scope-creating hosted service.
- `BuildServiceProvider()` in `Program.cs` before `Build()` (ASP0000).
- `class Worker(IMyScopedService s) : BackgroundService` — `IServiceScopeFactory` + one scope per iteration.
- `new PostgresAccountRepository(` outside tests and `Program.cs` — resolve it.
- `AddSingleton(new HttpClient())` — `IHttpClientFactory` (owner: resilience.md).

## Sources

- DI guidelines — https://learn.microsoft.com/en-us/dotnet/core/extensions/dependency-injection-guidelines
- DI overview / keyed — https://learn.microsoft.com/en-us/dotnet/core/extensions/dependency-injection
- .NET Generic Host — https://learn.microsoft.com/en-us/dotnet/core/extensions/generic-host
- Hosted services — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/host/hosted-services
- Options pattern (`IOptions*` lifetimes) — https://learn.microsoft.com/en-us/dotnet/core/extensions/options
- ArchUnitNET — https://github.com/TNG/ArchUnitNET
- ASP.NET Core integration tests — https://learn.microsoft.com/en-us/aspnet/core/test/integration-tests

See also: [architecture/architecture.md](architecture/architecture.md) ·
[standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[quality/testing-integration.md](quality/testing-integration.md) ·
[standards/coding-style.md](standards/coding-style.md)

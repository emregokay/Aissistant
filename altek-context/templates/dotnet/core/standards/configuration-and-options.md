# Configuration & Options

How settings reach code: provider precedence, the Options pattern, validation at boot, interface choice,
secret sources per environment (names only) and the dead-config rule. Secret storage, rotation and scanning
belong to [security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md); service lifetimes to
[standards/dependency-injection.md](standards/dependency-injection.md).

## 1. Provider precedence

Registration order decides: the LAST provider holding a key wins. `Host.CreateApplicationBuilder` and
`WebApplication.CreateBuilder` register #1–#5 in this order; `Program.cs` adds #6.

| # | Provider | Key form | When |
|---|---|---|---|
| 1 | `appsettings.json` | `Section:Key` | always; non-secret defaults, committed |
| 2 | `appsettings.{Environment}.json` | `Section:Key` | always; per-environment deltas, committed |
| 3 | User secrets | `Section:Key` | `Development` only; `UserSecretsId` in the Host csproj |
| 4 | Environment variables | `Section__Key` (`__` = `:`) | always; how containers and units deliver secrets |
| 5 | Command line | `--Section:Key value` | always; one-off overrides, never in unit files |
| 6 | Key Vault / secret manager | `Section--Key` (`--` = `:`) | `Staging`/`Production`; added last, wins |

- Environment names are exactly `Development`, `Staging`, `Production` (`DOTNET_ENVIRONMENT`,
  `ASPNETCORE_ENVIRONMENT`); any other name needs an ADR.
- Providers are added, removed or reordered only in `Program.cs`; a custom `IConfigurationProvider` needs an
  ADR and is added after #6.
- JSON files reload on change by default; in containers set `DOTNET_USE_POLLING_FILE_WATCHER=1` (4 s poll)
  or treat configuration as immutable for the process lifetime.

HARD RULE: `IConfiguration[...]`, `GetValue<T>()` and `GetSection()` are called only in Host `Program.cs`
(or the `Add<Module>()` extensions it calls) to bind options; application code never depends on
`IConfiguration`.

## 2. Options types

| Rule | Value |
|---|---|
| One type per section | `sealed` class or record `<Section>Options` with `public const string SectionName` |
| Members | `required` + `init` for mandatory values; code defaults only for non-secret tunables |
| Validation | DataAnnotations on every member with a domain: `[Required]`, `[Range]`, `[Url]` |
| Nested graphs | `[ValidateObjectMembers]` on object members, `[ValidateEnumeratedItems]` on collections |
| Cross-member rules | `.Validate(o => ..., "message")` on the builder, or an `IValidateOptions<T>` |
| Location | type beside its first reader (Application/Infrastructure); registration in Host only |
| Unknown keys | `ErrorOnUnknownConfiguration = true`: a JSON key without a member fails boot |
| AOT / trim | MSBuild `EnableConfigurationBindingGenerator=true` when publishing trimmed or AOT |

```csharp
public sealed class VenueOptions
{
    public const string SectionName = "Venue";

    [Required, Url] public required string BaseUrl { get; init; }
    [Required] public required string ApiKey { get; init; }               // from env/vault, never JSON
    [Range(1, 60_000)] public int RequestTimeoutMs { get; init; } = 10_000;
    [ValidateObjectMembers] public required ReconnectOptions Reconnect { get; init; }
}

[OptionsValidator]
public sealed partial class VenueOptionsValidator : IValidateOptions<VenueOptions> { }

// Host DependencyInjection.AddHost(), called from Program.cs — the only binding site
builder.Services
    .AddOptionsWithValidateOnStart<VenueOptions, VenueOptionsValidator>()
    .BindConfiguration(VenueOptions.SectionName, o => o.ErrorOnUnknownConfiguration = true);
```

HARD RULE: every options type is registered with a validator and `ValidateOnStart` (through
`AddOptionsWithValidateOnStart`); a missing or invalid value stops the process at start-up, never on
first use.

HARD RULE: secrets, external endpoints and limits have no code default — they are `required` members.

## 3. Which interface

| Need | Inject | Lifetime | Rule |
|---|---|---|---|
| Fixed for the process | `IOptions<T>` | singleton | read `.Value` once, in the constructor |
| Per-scope snapshot | `IOptionsSnapshot<T>` | scoped | recomputed per scope; named via `.Get(name)` |
| Live reload | `IOptionsMonitor<T>` | singleton | `.CurrentValue` is a cached read; idempotent `OnChange` |
| One config per key | named options + `IOptionsMonitor<T>.Get(name)` | singleton | with keyed services |

`OnChange` can fire twice for one file edit — handlers compare the new value before acting.

HARD RULE: `IOptionsSnapshot<T>` is never injected into a singleton or a hosted service (captive scoped
dependency; fails under scope validation).

<!-- IF:dotnet.profile=engine -->
Stages never read options mid-event: a stage copies its options at start, and an
`IOptionsMonitor<T>.OnChange` handler posts a `ConfigChanged` event on the command channel
([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §4); no `CurrentValue`, `Bind`,
`Get(name)` or validation runs per event. Per-entity operating parameters (limits, rule sets, session
settings) are DATA delivered by commands or the store, never configuration.
<!-- /IF -->

## 4. Secret sources

| Environment | Source | Provider |
|---|---|---|
| `Development` | `dotnet user-secrets set "Venue:ApiKey" "<value>"` — per user, outside the repo | #3 |
| CI | pipeline secret → environment variable `Venue__ApiKey` | #4 |
| `Staging` / `Production` | env var from the orchestrator or a root-only `EnvironmentFile` | #4 |
| `Staging` / `Production` (vault) | vault key `Venue--ApiKey` via `AddAzureKeyVault(uri, credential)` | #6 |

- README, this rulebook and deployment docs list environment variable NAMES only (`Venue__ApiKey`,
  `ConnectionStrings__Main`, `OTEL_EXPORTER_OTLP_ENDPOINT`); a value in any committed file is a defect.
- Connection strings bind like any section: `DatabaseOptions` (section `ConnectionStrings`, one `required`
  member per name, `Main` = the primary database) with a validator; data sources read it inside their DI
  factory after `Build()` — `GetConnectionString()` before `Build()` misses sources a test factory adds.
- An options object is never logged, serialized or returned whole; secret-bearing members are annotated for
  redaction ([standards/logging.md](standards/logging.md)).

HARD RULE: `appsettings*.json` contains no secret, token, password, private key or credentialed connection
string — not even for `Development`.

## 5. Dead-config rule

- Every bound member has at least one reader in production code; the catalog names the consumer. The PR that
  removes the last reader deletes the member and its JSON key.
- Every JSON key maps to a member (`ErrorOnUnknownConfiguration` enforces it at boot).
- Every options type has one test: a valid sample passes, and each `[Required]` member removed fails with
  the member name in the message ([quality/testing.md](quality/testing.md)).

### Configuration catalog

One row per section; adding a section = options type + validator + registration + row + test in one PR.
The rows below are the template's examples — replace them with the repository's sections.

| Section | Options type | Consumers | Secret env names |
|---|---|---|---|
| `Logging` | framework (`Logging:LogLevel`) | `ILoggerFactory` | — |
| `Venue` | `VenueOptions` | execution/data adapters | `Venue__ApiKey` |
| `ConnectionStrings` | `DatabaseOptions` (`Main`) | data source DI factory, read after `Build()` | `ConnectionStrings__Main` |

## Anti-patterns

- `IConfiguration[` / `.GetValue<` / `GetSection(` outside Host registration code — bind an options type.
- `Environment.GetEnvironmentVariable(` in application code — the env provider already delivers it.
- `.Bind(` / `.Configure<` chains without `ValidateOnStart` — the process boots with a broken configuration.
- `IOptionsSnapshot<` in a type registered by `AddSingleton`/`AddHostedService` — use `IOptionsMonitor<`.
- `"ApiKey": "` / `"Password": "` / `"Secret": "` with a non-empty value in `appsettings*.json`.
- Options members with `public set;` and no attributes — mutable, unvalidated property bags.
- A `[Required]` member with a code default — the attribute can never fire.
- `new ConfigurationBuilder()` outside tests — a second, unvalidated configuration root.
- `builder.Configuration.GetConnectionString(` before `Build()` — read `DatabaseOptions` in the DI factory.
- Per-account limits, per-tenant flags or rule sets in `appsettings*.json` — data, not configuration.

## Sources

- Options pattern in .NET — https://learn.microsoft.com/en-us/dotnet/core/extensions/options
- Options validation source generator —
  https://learn.microsoft.com/en-us/dotnet/core/extensions/options-validation-generator
- Configuration in .NET — https://learn.microsoft.com/en-us/dotnet/core/extensions/configuration
- Safe storage of app secrets — https://learn.microsoft.com/en-us/aspnet/core/security/app-secrets
- Azure Key Vault configuration provider —
  https://learn.microsoft.com/en-us/aspnet/core/security/key-vault-configuration
- DI guidelines (captive dependencies, scope validation) —
  https://learn.microsoft.com/en-us/dotnet/core/extensions/dependency-injection-guidelines

See also: [standards/dependency-injection.md](standards/dependency-injection.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[standards/logging.md](standards/logging.md) ·
[security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) ·
[examples/result-and-options.md](examples/result-and-options.md)

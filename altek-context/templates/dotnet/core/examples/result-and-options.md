# Result, options and LoggerMessage — reference implementation

Reference code for the `Result` family and its code catalog, an options type with its source-generated
validator and Host registration, a `[LoggerMessage]` class, and their tests; the rules stay in
[standards/error-handling.md](standards/error-handling.md), [standards/logging.md](standards/logging.md) and
[standards/configuration-and-options.md](standards/configuration-and-options.md).

## 1. Files and how to adapt them

| File | Project | Contents |
|---|---|---|
| `Results/Result.cs` | `{{ROOT_NAMESPACE}}.Domain` | `Result`, `Result<T>` (§2), namespace `{{ROOT_NAMESPACE}}.Domain.Results` |
| `Accounts/Codes.cs` | `{{ROOT_NAMESPACE}}.Domain` | code catalog of one subsystem (§3) |
| `Accounts/Log.cs` | `{{ROOT_NAMESPACE}}.Application` | `[LoggerMessage]` sites of one subsystem (§5) |
| `Venues/VenueOptions.cs`, `ReconnectOptions.cs`, `VenueOptionsValidator.cs` | `{{ROOT_NAMESPACE}}.Infrastructure` | options, nested options, validator (§4) |
| `DependencyInjection.cs` | `{{ROOT_NAMESPACE}}.Host` | `AddHost()`: the only options binding site (§4) |
| `*Tests.cs` | the matching `*.Tests` projects | §6 |

- Blocks omit `using` directives, the file-scoped `namespace` (= folder path) and most XML docs; the
  repository files carry all three (CS1591 fails the build in shipped projects).
- `Accounts`/`ACCOUNT_` and `Venue` stand for the first subsystem and the first external dependency; a new
  subsystem = a `Codes` class + a `Log` class with its own event-id range; a new section = §4 + §6 tests.

HARD RULE: the `Result` family exists once, in `{{ROOT_NAMESPACE}}.Domain`; the member names `IsSuccess`,
`IsFailure`, `Value`, `Code`, `Reason` and `TryGetValue` are a contract that boundary mappers, greps and
tests in the other docs depend on — no renaming, no second copy in another project.

## 2. `Result` and `Result<T>`

```csharp
// src/{{ROOT_NAMESPACE}}.Domain/Results/Result.cs
public sealed record Result
{
    private static readonly Result s_success = new(true, null, null);
    private Result(bool isSuccess, string? code, string? reason) =>
        (IsSuccess, Code, Reason) = (isSuccess, code, reason);

    [MemberNotNullWhen(false, nameof(Code), nameof(Reason))] public bool IsSuccess { get; }
    [MemberNotNullWhen(true, nameof(Code), nameof(Reason))] public bool IsFailure => !IsSuccess;
    public string? Code { get; }       // catalog constant PREFIX_SNAKE_CASE (§3); null on success
    public string? Reason { get; }     // text for operators and API `detail`; never parsed, never secret

    public static Result Success() => s_success;                        // cached: no allocation
    public static Result Failure(string code, string reason)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(code);
        ArgumentException.ThrowIfNullOrWhiteSpace(reason);
        return new Result(false, code, reason);
    }
    public override string ToString() => IsSuccess ? "Success" : $"Failure {Code}: {Reason}";
}

public sealed record Result<T> where T : notnull
{
    private readonly T? _value;
    private Result(bool isSuccess, T? value, string? code, string? reason) =>
        (IsSuccess, _value, Code, Reason) = (isSuccess, value, code, reason);

    [MemberNotNullWhen(true, nameof(_value))]
    [MemberNotNullWhen(false, nameof(Code), nameof(Reason))]
    public bool IsSuccess { get; }
    [MemberNotNullWhen(true, nameof(Code), nameof(Reason))] public bool IsFailure => !IsSuccess;
    public string? Code { get; }
    public string? Reason { get; }

    public T Value => IsSuccess                                          // throws on a failure: test first
        ? _value
        : throw new InvalidOperationException($"Result<{typeof(T).Name}> is a failure ({Code}).");

    public static Result<T> Success(T value) => value is null            // no boxing when T is a struct
        ? throw new ArgumentNullException(nameof(value))
        : new Result<T>(true, value, null, null);
    public static Result<T> Failure(string code, string reason)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(code);
        ArgumentException.ThrowIfNullOrWhiteSpace(reason);
        return new Result<T>(false, default, code, reason);
    }
    public static Result<T> Failure(Result failed) => failed.IsFailure   // same code and reason, no `!`
        ? new Result<T>(false, default, failed.Code, failed.Reason)
        : throw new ArgumentException("Only a failure can be propagated.", nameof(failed));

    public bool TryGetValue([NotNullWhen(true)] out T? value)
    {
        if (IsSuccess)
        {
            value = _value;
            return true;
        }
        value = default;
        return false;
    }
    public Result ToResult() => IsSuccess ? Result.Success() : Result.Failure(Code, Reason);
    public override string ToString() => IsSuccess ? "Success" : $"Failure {Code}: {Reason}"; // never Value
}
```

- After `if (r.IsFailure)` the compiler knows `r.Code` is non-null (no `!`); cross-type propagation is
  `Result<B>.Failure(a.ToResult())`; `ToString()` is explicit because the synthesized one prints `Value`.

HARD RULE: `Result<T>.ToString()` never includes `Value` — the value may hold secrets or personal data; the
override travels with the file.

HARD RULE: `Success(value)` rejects null; a caller that has nothing to return returns a failure code.

<!-- IF:dotnet.profile=engine -->
`Result.Success()` allocates nothing, `Result<T>` one object per call; whether a per-event path may pay that
is decided by [architecture/hot-path.md](architecture/hot-path.md).
<!-- /IF -->

## 3. Code catalog and call sites

```csharp
// src/{{ROOT_NAMESPACE}}.Domain/Accounts/Codes.cs — one class per subsystem folder, prefix ACCOUNT_
public static class Codes
{
    /// <summary>The account does not exist for the calling principal.</summary>
    public const string AccountNotFound = "ACCOUNT_NOT_FOUND";
    /// <summary>An account with the same external reference already exists.</summary>
    public const string AccountConflict = "ACCOUNT_CONFLICT";
    /// <summary>A configured limit blocked the operation; Reason names the limit and the amount.</summary>
    public const string AccountLimitExceeded = "ACCOUNT_LIMIT_EXCEEDED";
    /// <summary>The account store is unreachable; the caller may retry after its backoff.</summary>
    public const string AccountUnavailable = "ACCOUNT_UNAVAILABLE";
}

// Application: outcomes are returned, never thrown; data goes into Reason, never into Code
public Result<Account> Reserve(AccountId id, decimal amount)
{
    if (!_accounts.TryGetValue(id, out var account))
    {
        return Result<Account>.Failure(Codes.AccountNotFound, $"account {id}");
    }
    return amount > account.AvailableLimit
        ? Result<Account>.Failure(Codes.AccountLimitExceeded,
            $"reserve {amount} exceeds available {account.AvailableLimit}")   // built on failure only
        : Result<Account>.Success(account.Reserve(amount));
}

// Boundary (handler, endpoint filter, consumer): the failure is logged ONCE, at Warning, Code as a property
var reserved = _accountService.Reserve(cmd.AccountId, cmd.Amount);
if (reserved.IsFailure)
{
    _logger.ReservationRejected(cmd.CorrelationId, reserved.Code);          // §5; Code is non-null here
    return reserved.ToResult();
}
Account account = reserved.Value;
```

## 4. Options type, validator and registration

```csharp
// src/{{ROOT_NAMESPACE}}.Infrastructure/Venues/VenueOptions.cs — beside its first reader
public sealed class VenueOptions
{
    public const string SectionName = "Venue";

    [Required, Url] public required string BaseUrl { get; init; }
    [Required] public required string ApiKey { get; init; }               // env Venue__ApiKey; never in JSON
    [Range(1, 60_000)] public int RequestTimeoutMs { get; init; } = 10_000; // non-secret tunable: default ok
    [Required, ValidateObjectMembers] public required ReconnectOptions Reconnect { get; init; }
}

// Venues/ReconnectOptions.cs — jittered back-off 1 s → 30 s (hosting §3); no attempt cap, retries go on
public sealed class ReconnectOptions
{
    [Range(100, 60_000)] public int InitialDelayMs { get; init; } = 1_000;
    [Range(1_000, 300_000)] public int MaxDelayMs { get; init; } = 30_000;
    [Range(1, 100)] public int ErrorLogAfterFailures { get; init; } = 3;
    [Range(1, 100)] public int DegradedAfterFailures { get; init; } = 5;
}

// Venues/VenueOptionsValidator.cs — reflection-free, AOT-safe
[OptionsValidator]
public sealed partial class VenueOptionsValidator : IValidateOptions<VenueOptions>;

// src/{{ROOT_NAMESPACE}}.Host/DependencyInjection.cs — Program.cs calls builder.AddHost()
public static class DependencyInjection
{
    public static IHostApplicationBuilder AddHost(this IHostApplicationBuilder builder)
    {
        builder.Services
            .AddOptionsWithValidateOnStart<VenueOptions, VenueOptionsValidator>()
            .BindConfiguration(VenueOptions.SectionName, o => o.ErrorOnUnknownConfiguration = true)
            .Validate(o => o.Reconnect is null || o.Reconnect.InitialDelayMs <= o.Reconnect.MaxDelayMs,
                "Venue:Reconnect:InitialDelayMs must not exceed Venue:Reconnect:MaxDelayMs"); // cross-member
        return builder;   // port → adapter registration: AddInfrastructure(); the adapter reads .Value once
    }
}
```

HARD RULE: an options type ships as a four-part set — type, `[OptionsValidator]` partial,
`AddOptionsWithValidateOnStart<,>().BindConfiguration(...)` in Host, catalog row — plus the `Validate_*` and
`Host_*` tests of §6; `Configure<T>` or `Bind` without validation is a defect.

## 5. `[LoggerMessage]` partial class

```csharp
// src/{{ROOT_NAMESPACE}}.Application/Accounts/Log.cs — event ids 2000–2999 (the {{DOMAIN_A}} range)
internal static partial class Log
{
    [LoggerMessage(EventId = 2001, Level = LogLevel.Warning,
        Message = "Reservation {CorrelationId} rejected with {Code}")]
    public static partial void ReservationRejected(this ILogger logger, string correlationId, string code);

    [LoggerMessage(EventId = 2002, Level = LogLevel.Error,
        Message = "Account store call failed for {CorrelationId} after {Attempts} attempts")]
    public static partial void AccountStoreFailed(
        this ILogger logger, Exception exception, string correlationId, int attempts);
}
```

HARD RULE: every assembly that declares `[LoggerMessage]` sites has the `LoggerMessage_EventIds_*` test of
§6 in its test project; a duplicate or out-of-range event id fails the test stage.

## 6. Tests (`xunit.v3` + AwesomeAssertions)

```csharp
// tests/{{ROOT_NAMESPACE}}.Domain.Tests/Results/ResultTests.cs
public sealed class ResultTests
{
    [Fact]
    public void Value_OnFailure_ThrowsWithCode() =>
        FluentActions.Invoking(() => Result<int>.Failure(Codes.AccountNotFound, "account 42").Value)
            .Should().Throw<InvalidOperationException>().WithMessage("*ACCOUNT_NOT_FOUND*");

    [Fact]
    public void ToString_OnSuccess_OmitsValue() =>
        Result<string>.Success("secret").ToString().Should().Be("Success");
}

// tests/{{ROOT_NAMESPACE}}.Host.Tests/VenueOptionsTests.cs — `Host` is fully qualified: inside
// {{ROOT_NAMESPACE}}.*, a bare `Host` binds to the {{ROOT_NAMESPACE}}.Host namespace
public sealed class VenueOptionsTests
{
    private static VenueOptions Valid() =>
        new() { BaseUrl = "https://api.venue.example", ApiKey = "test-key", Reconnect = new() };

    [Fact]
    public void Validate_ValidSample_Succeeds() =>
        new VenueOptionsValidator().Validate(null, Valid()).Succeeded.Should().BeTrue();

    [Fact]
    public async Task Host_MissingApiKey_FailsAtStart()
    {
        var builder = Microsoft.Extensions.Hosting.Host.CreateEmptyApplicationBuilder(new());
        builder.Configuration.AddInMemoryCollection([new("Venue:BaseUrl", "https://api.venue.example"),
            new("Venue:Reconnect:InitialDelayMs", "1000")]);
        builder.AddHost();
        using var host = builder.Build();

        var act = () => host.StartAsync(TestContext.Current.CancellationToken);

        (await act.Should().ThrowAsync<OptionsValidationException>())
            .Which.Failures.Should().ContainMatch("*ApiKey*");             // member name, not framework text
    }
}

// tests/{{ROOT_NAMESPACE}}.Application.Tests/Logging/LogTests.cs — `Log` is internal: InternalsVisibleTo;
// 1000–9999 spans the range table of logging §3 (narrow it when the assembly holds one subsystem)
public sealed class LogTests
{
    [Fact]
    public void LoggerMessage_EventIds_AreUniqueAndInRange() =>
        typeof(Log).Assembly.GetTypes()
            .SelectMany(t => t.GetMethods(BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic))
            .Select(m => m.GetCustomAttribute<LoggerMessageAttribute>()?.EventId).OfType<int>().ToList()
            .Should().OnlyHaveUniqueItems().And.AllSatisfy(id => id.Should().BeInRange(1000, 9999));
}
```

## Anti-patterns

- A second `record Result` or `class Result` in Application/Infrastructure — one family, in Domain.
- `.Value!` or `public T? Value` — the throwing getter plus `IsFailure`/`TryGetValue`; no null-forgiving.
- `Failure("ACCOUNT_` with an inline literal — the `Codes.` constant; the literal lives only in `Codes.cs`.
- `Failure(inner.Code!, inner.Reason!)` — `Failure(inner.ToResult())`; the overload exists to remove `!`.
- `Configure<VenueOptions>(` or `.Bind(builder.Configuration.GetSection(` in registration code — §4's chain.
- `class VenueOptions` without an `[OptionsValidator]` partner beside it — the attributes never run.
- `LoggerMessage(EventId = 0` or an id reused by two methods — allocate from the range; the §6 test.
- `_logger.LogWarning("Rejected {Code}"` in Application/Infrastructure — a `Log` method (CA1848).
- A test asserting the framework's full validation sentence — assert the member name (`*ApiKey*`) only.

## Sources

- Options pattern in .NET — https://learn.microsoft.com/en-us/dotnet/core/extensions/options
- Options validation source generator — https://learn.microsoft.com/en-us/dotnet/core/extensions/options-validation-generator
- .NET Generic Host — https://learn.microsoft.com/en-us/dotnet/core/extensions/generic-host
- Compile-time logging source generation — https://learn.microsoft.com/en-us/dotnet/core/extensions/logging/source-generation
- CA1848 — https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/quality-rules/ca1848
- Records — https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/types/records
- Nullable reference types — https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/null-safety/nullable-reference-types
- Milan Jovanović, Result pattern — https://www.milanjovanovic.tech/blog/functional-error-handling-in-dotnet-with-the-result-pattern
- xUnit v3, what's new — https://xunit.net/docs/getting-started/v3/whats-new
- AwesomeAssertions — https://github.com/AwesomeAssertions/AwesomeAssertions

See also: [standards/error-handling.md](standards/error-handling.md) ·
[standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[standards/logging.md](standards/logging.md) · [quality/testing.md](quality/testing.md)

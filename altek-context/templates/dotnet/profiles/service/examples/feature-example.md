# Example: end-to-end feature — open an account (service)

Reference walk for "open an account and read it back" in the `vertical-slice` layout: endpoint → validator →
handler → unit of work → repository → tests → OpenAPI → docs. Rules stay with the linked owners; host
plumbing lives in [examples/program-cs-reference.md](examples/program-cs-reference.md). `Accounts`/`ACCOUNT_`
stand for `{{DOMAIN_A}}`: rename folder, prefix and route together; keep the shape.

## 1. Contract

| Call | Success | Failures (`ResultHttpMapping` suffix table) |
|---|---|---|
| `POST {{API_BASE}}{{API_VERSION_PREFIX}}/accounts` | 201 + `Location` + account | 400 shape or `ACCOUNT_INVALID` · 409 `ACCOUNT_CONFLICT` · 422 `ACCOUNT_LIMIT_EXCEEDED` |
| `GET {{API_BASE}}{{API_VERSION_PREFIX}}/accounts/{id}` | 200 + account | 404 `ACCOUNT_NOT_FOUND` |

§2–§7 follow steps 2 → 11 of [development/feature-checklist.md](development/feature-checklist.md); usings
and most XML docs are omitted ([development/documentation.md](development/documentation.md)).

## 2. Domain

```csharp
// src/{{ROOT_NAMESPACE}}.Domain/Accounts/AccountId.cs
/// <summary>Account identity: a UUID v7 minted from the injected clock; a string on the wire.</summary>
public readonly record struct AccountId(Guid Value)
{
    public static AccountId New(DateTimeOffset now) => new(Guid.CreateVersion7(now));
    public override string ToString() => Value.ToString("D", CultureInfo.InvariantCulture);
}
// src/{{ROOT_NAMESPACE}}.Domain/Accounts/Account.cs — Codes.cs gains AccountInvalid = "ACCOUNT_INVALID"
/// <summary>An account; created only by <see cref="Open"/>, never through public setters.</summary>
public sealed class Account
{
    private Account() { }                                             // EF Core materialization
    public AccountId Id { get; private init; }
    public string ExternalRef { get; private init; } = "";
    public string Name { get; private init; } = "";
    public string Currency { get; private init; } = "";
    public decimal CreditLimit { get; private init; }
    public DateTimeOffset OpenedAt { get; private init; }

    public static Account Open(AccountId id, string externalRef, string name, string currency,
        decimal creditLimit, DateTimeOffset openedAt)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(externalRef);      // a throwing guard is a caller bug:
        ArgumentException.ThrowIfNullOrWhiteSpace(name);             // rejects were returned before this
        ArgumentException.ThrowIfNullOrWhiteSpace(currency);
        ArgumentOutOfRangeException.ThrowIfNegative(creditLimit);
        return new Account { Id = id, ExternalRef = externalRef, Name = name, Currency = currency,
            CreditLimit = creditLimit, OpenedAt = openedAt };
    }
}
```

## 3. Application: the area and the slice

```csharp
// src/{{ROOT_NAMESPACE}}.Application/Features/Accounts/Ports/IAccountRepository.cs
public interface IAccountRepository
{
    Task AddAsync(Account account, CancellationToken cancellationToken);    // stored when the unit commits
    ValueTask<Account?> FindAsync(AccountId id, CancellationToken cancellationToken);  // null = absent
}
// src/{{ROOT_NAMESPACE}}.Application/Features/Accounts/OpenAccount/OpenAccountCommand.cs — no wire attributes
public sealed record OpenAccountCommand(string ExternalRef, string Name, string Currency, decimal CreditLimit);
// src/{{ROOT_NAMESPACE}}.Application/Features/Accounts/OpenAccount/OpenAccountValidator.cs
public sealed class OpenAccountValidator(IOptions<AccountsOptions> options)
{
    private readonly AccountsOptions _policy = options.Value;                   // read once, transient
    public Result Validate(OpenAccountCommand command) =>
        !_policy.Currencies.Contains(command.Currency, StringComparer.Ordinal)
            ? Result.Failure(Codes.AccountInvalid, $"currency {command.Currency} is not offered")
            : command.CreditLimit > _policy.MaxCreditLimit
                ? Result.Failure(Codes.AccountLimitExceeded, $"credit limit exceeds {_policy.MaxCreditLimit}")
                : Result.Success();
}
// src/{{ROOT_NAMESPACE}}.Application/Features/Accounts/OpenAccount/OpenAccountHandler.cs
public sealed class OpenAccountHandler(OpenAccountValidator validator, IAccountRepository accounts,
    IUnitOfWork unitOfWork, TimeProvider time, ILogger<OpenAccountHandler> logger)
{
    public async Task<Result<OpenAccountResponse>> HandleAsync(OpenAccountCommand command,
        CancellationToken cancellationToken)
    {
        Result valid = validator.Validate(command);
        if (valid.IsFailure)
        {
            logger.AccountRejected(command.ExternalRef, valid.Code);          // the boundary logs once
            return Result<OpenAccountResponse>.Failure(valid);
        }
        DateTimeOffset now = time.GetUtcNow();
        AccountId id = AccountId.New(now);                                  // before the unit of work
        Result<Account> opened = await unitOfWork.ExecuteAsync(async token =>
        {
            Account? stored = await accounts.FindAsync(id, token);          // replay after an unknown commit
            Account account = stored ?? Account.Open(id, command.ExternalRef, command.Name,
                command.Currency, command.CreditLimit, now);
            if (stored is null) { await accounts.AddAsync(account, token); }
            return Result<Account>.Success(account);
        }, Codes.AccountConflict, cancellationToken);                        // duplicate ExternalRef → 409
        if (opened.IsFailure)
        {
            logger.AccountRejected(command.ExternalRef, opened.Code);
            return Result<OpenAccountResponse>.Failure(opened.ToResult());
        }
        logger.AccountOpened(command.ExternalRef, opened.Value.Id);
        return Result<OpenAccountResponse>.Success(OpenAccountResponse.From(opened.Value));
    }
}
// src/{{ROOT_NAMESPACE}}.Application/Features/Accounts/OpenAccount/OpenAccountResponse.cs
public sealed record OpenAccountResponse(Guid Id, string ExternalRef, string Name, string Currency,
    [property: JsonNumberHandling(
        JsonNumberHandling.WriteAsString | JsonNumberHandling.AllowReadingFromString)] decimal CreditLimit,
    DateTimeOffset OpenedAt)
{
    public static OpenAccountResponse From(Account account) => new(account.Id.Value, account.ExternalRef,
        account.Name, account.Currency, account.CreditLimit, account.OpenedAt);
}
```

- `Features/Accounts/AccountsOptions.cs` (section `Accounts`: `required` `Currencies` with `[Required,
  MinLength(1)]`, `required` `MaxCreditLimit` with `[Range(typeof(decimal), "1", "1000000000")]`) ships as
  the four-part set of [examples/result-and-options.md](examples/result-and-options.md) §4; the subsystem
  `Log` class of §5 there gains `AccountOpened` (2004, Information) and `AccountRejected` (2005, Warning).
- Three checks: Host request attributes check shape (400, [endpoints](standards/endpoints-and-validation.md)),
  the validator checks configured policy (a `Result` code), `Account.Open` guards invariants (exceptions);
  the unit of work maps a duplicate `ExternalRef` to `ACCOUNT_CONFLICT`, and a replay finds its minted id.
- `GetAccount/` has the same shape minus the validator and the unit of work: `FindAsync` → `null` becomes
  `Codes.AccountNotFound` (reason `account {id}`); `GetAccountResponse` repeats the members because slices
  never share types.

## 4. Infrastructure: store, mapping, migration

<!-- IF:dotnet.data=efcore -->
```csharp
// src/{{ROOT_NAMESPACE}}.Infrastructure/Persistence/AppDbContext.cs — the set and its mapping
internal sealed class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
    public DbSet<Account> Accounts => Set<Account>();

    protected override void OnModelCreating(ModelBuilder modelBuilder) => modelBuilder.Entity<Account>(a =>
    {
        a.HasKey(x => x.Id);
        a.Property(x => x.Id).HasConversion(id => id.Value, value => new AccountId(value)).ValueGeneratedNever();
        a.HasIndex(x => x.ExternalRef).IsUnique();                  // the conflict rule lives in the store
        a.Property(x => x.CreditLimit).HasPrecision(18, 2);
    });
}
// src/{{ROOT_NAMESPACE}}.Infrastructure/Persistence/EfAccountRepository.cs — stages; EfUnitOfWork saves
internal sealed class EfAccountRepository(AppDbContext db) : IAccountRepository
{
    public Task AddAsync(Account account, CancellationToken cancellationToken)
    {
        db.Accounts.Add(account);
        return Task.CompletedTask;
    }

    public async ValueTask<Account?> FindAsync(AccountId id, CancellationToken cancellationToken) =>
        await db.Accounts.AsNoTracking().SingleOrDefaultAsync(a => a.Id == id, cancellationToken);
}
```

`EfUnitOfWork` ([data/ef-core.md](data/ef-core.md) §4) saves. The migration is committed with the model change:
`dotnet ef migrations add AddAccounts --project src/{{ROOT_NAMESPACE}}.Infrastructure --startup-project
src/{{ROOT_NAMESPACE}}.Host`; `Migrations.ApplyAsync(connectionString, cancellationToken)` in `Persistence/`
runs `Database.MigrateAsync` for the test fixture only — deployments run the bundle.
<!-- /IF -->
<!-- IF:dotnet.data=dapper -->
Dapper: `PostgresAccountRepository(PostgresSession session)` implements the same port — `AddAsync` runs the
`INSERT` inside the unit of work, whose `23505` becomes `ACCOUNT_CONFLICT` — and the numbered script
`0001_create_accounts.sql` adds the table with its unique index
([data/dapper-and-npgsql.md](data/dapper-and-npgsql.md)).
<!-- /IF -->

## 5. Host: request, endpoints and registrations

```csharp
// src/{{ROOT_NAMESPACE}}.Host/Endpoints/Accounts/OpenAccountRequest.cs — the bound type: shape rules only
[JsonUnmappedMemberHandling(JsonUnmappedMemberHandling.Disallow)]          // unknown JSON member → 400
internal sealed record OpenAccountRequest(
    [Required, StringLength(64, MinimumLength = 1)] string ExternalRef,
    [Required, StringLength(200, MinimumLength = 1)] string Name,
    [Required, StringLength(3), RegularExpression("^[A-Z]{3}$")] string Currency,       // ISO 4217
    [property: JsonNumberHandling(
        JsonNumberHandling.WriteAsString | JsonNumberHandling.AllowReadingFromString)]
    [Range(typeof(decimal), "0", "1000000000")] decimal CreditLimit)
{
    public OpenAccountCommand ToCommand() => new(ExternalRef, Name, Currency, CreditLimit);
}
// src/{{ROOT_NAMESPACE}}.Host/Endpoints/Accounts/AccountsEndpoints.cs — tags, auth, limits once per group
internal static class AccountsEndpoints
{
    public static RouteGroupBuilder MapAccountsEndpoints(this RouteGroupBuilder api)
    {
        RouteGroupBuilder accounts = api.MapGroup("/accounts").WithTags("Accounts");
<!-- IF:auth.enabled -->
        accounts.RequireAuthorization(Policies.Accounts);
<!-- /IF -->
        OpenAccountEndpoint.Map(accounts.MapGroup("").RequireRateLimiting(RateLimitPolicies.Writes));
        GetAccountEndpoint.Map(accounts);
        return accounts;
    }
}
// src/{{ROOT_NAMESPACE}}.Host/Endpoints/Accounts/OpenAccountEndpoint.cs — bind, call, map; no logic
internal static class OpenAccountEndpoint
{
    public static void Map(RouteGroupBuilder group) =>
        group.MapPost("/", HandleAsync).WithName("OpenAccount").ProducesValidationProblem()
             .ProducesProblem(StatusCodes.Status409Conflict).ProducesProblem(StatusCodes.Status422UnprocessableEntity);

    /// <summary>Opens an account; the external reference is unique.</summary>
    internal static async Task<Results<CreatedAtRoute<OpenAccountResponse>, ProblemHttpResult>> HandleAsync(
        OpenAccountRequest request, OpenAccountHandler handler, CancellationToken cancellationToken)
    {
        Result<OpenAccountResponse> result = await handler.HandleAsync(request.ToCommand(), cancellationToken);
        return result.TryGetValue(out OpenAccountResponse? opened)
            ? TypedResults.CreatedAtRoute(opened, "GetAccount", new { id = opened.Id })
            : result.ToProblem();
    }
}
```

`GetAccountEndpoint` mirrors it (`MapGet("/{id:guid}", …).WithName("GetAccount")`, returning
`Results<Ok<GetAccountResponse>, ProblemHttpResult>`). Registrations, each in the file that owns it: the
validator and both handlers (transient) in `AddApplication()`; `AddScoped<IAccountRepository,
EfAccountRepository>()` (Dapper: `PostgresAccountRepository`) in `AddInfrastructure()`; `AccountsOptions`
in `AddHost()`; `GetAccountResponse` in `ApiJsonContext`. `appsettings.json` gains `"Accounts": {
"Currencies": [ "EUR", "USD" ], "MaxCreditLimit": 100000 }` — policy, validated at start.

## 6. Tests

Unit — `tests/{{ROOT_NAMESPACE}}.Application.Tests/Features/Accounts/OpenAccountHandlerTests.cs`: options
from `Options.Create(…)`, `Substitute.For<IAccountRepository>()`, a hand-written `FakeUnitOfWork` (runs the
delegate once), `FakeTimeProvider`; one `[Theory]` row per policy code (`"USD"` → `ACCOUNT_INVALID`, limit
above the maximum → `ACCOUNT_LIMIT_EXCEEDED`) asserts `result.Code` and `DidNotReceive().AddAsync(…)`
([quality/testing.md](quality/testing.md) §3). Integration — the real host and a real PostgreSQL:

```csharp
// tests/{{ROOT_NAMESPACE}}.IntegrationTests/Accounts/OpenAccountTests.cs
[Collection(nameof(ApiCollection))]
public sealed class OpenAccountTests(ApiFactory api)
{
    private const string Route = "{{API_BASE}}{{API_VERSION_PREFIX}}/accounts";
    private const string Body = """
        {"externalRef":"e-1","name":"Acme","currency":"EUR","creditLimit":"500.00"}
        """;

    [Fact]
    public async Task Post_NewExternalRef_Returns201WithStringMoney()
    {
        CancellationToken ct = TestContext.Current.CancellationToken;
        await api.ResetAsync();
        using HttpClient client = api.CreateClient();

        using HttpResponseMessage response = await client.PostAsync(Route, Json(Body), ct);

        response.StatusCode.Should().Be(HttpStatusCode.Created);
        (await response.Content.ReadAsStringAsync(ct)).Should().Contain("\"creditLimit\":\"500.00\"");
    }

    [Fact]
    public async Task Post_SameExternalRefTwice_Returns409WithCode()
    {
        CancellationToken ct = TestContext.Current.CancellationToken;
        await api.ResetAsync();
        using HttpClient client = api.CreateClient();
        (await client.PostAsync(Route, Json(Body), ct)).Dispose();

        using HttpResponseMessage response = await client.PostAsync(Route, Json(Body), ct);

        response.StatusCode.Should().Be(HttpStatusCode.Conflict);
        (await response.Content.ReadAsStringAsync(ct)).Should().Contain(Codes.AccountConflict);
    }

    private static StringContent Json(string body) => new(body, Encoding.UTF8, "application/json");
}
```

- `ApiFactory` + `ApiCollection` follow [quality/testing-integration.md](quality/testing-integration.md) §3;
  `ConfigureWebHost` only adds `builder.ConfigureAppConfiguration((_, c) => c.AddInMemoryCollection([new(
  "ConnectionStrings:Main", _db.GetConnectionString())]))` (last source wins); Respawn skips migration history.
- Same shape: `"name":""` → 400 with an `errors` member; GET of an unknown id → 404 `ACCOUNT_NOT_FOUND`.
<!-- IF:auth.enabled -->
- The factory registers the test authentication scheme of that doc §2; `Policies.Accounts` stays real.
<!-- /IF -->

## 7. OpenAPI and docs in the same PR

| Artifact | Update |
|---|---|
| `docs/openapi/{{ROOT_NAMESPACE}}.Host.json` | regenerated per [standards/openapi.md](standards/openapi.md) §5; the diff holds two operations and three schemas; `Document_EveryApiEndpoint_IsDocumented` passes unchanged |
| Code catalog | `ACCOUNT_INVALID` with its summary ([standards/error-handling.md](standards/error-handling.md) §3) |
| Configuration catalog | `Accounts` · `AccountsOptions` · consumer `OpenAccountValidator` · no secret ([standards/configuration-and-options.md](standards/configuration-and-options.md) §5) |
| [PROJECT_MAP.md](PROJECT_MAP.md) · `CHANGELOG.md` | `Features/Accounts/`, `Endpoints/Accounts/` · "Added: open and read accounts" |

Left out by decision: an outbox (no must-deliver event yet — the transactions doc applies once
`AccountOpened` is published), a cache, a concurrency token (the account is immutable after `Open`), and
`Idempotency-Key` — the unique `ExternalRef` turns a retried POST into a 409 that changes nothing.

## Anti-patterns

- An `if (` on business data or a repository call inside `*Endpoint.HandleAsync` — the handler owns it.
- `MapPost("/", (OpenAccountCommand command` — bind `OpenAccountRequest`, then `ToCommand()`.
- `AbstractValidator<` or `IValidator<` in Application — Host request attributes plus the policy validator.
- `Guid.NewGuid()` / `DateTimeOffset.UtcNow` for the id or `OpenedAt` — `AccountId.New(time.GetUtcNow())`.
- `SaveChangesAsync(` or `catch (DbUpdateException` in `EfAccountRepository` — `EfUnitOfWork` owns both.
- `using …Features.Accounts.OpenAccount` inside `GetAccount/` — slices never share types.
- `UseInMemoryDatabase(` or `EnsureCreated(` in `ApiFactory` — Testcontainers and the production migrations.

## Sources

- What's new in ASP.NET Core in .NET 10 (validation) — https://learn.microsoft.com/en-us/aspnet/core/release-notes/aspnetcore-10.0
- Integration tests in ASP.NET Core — https://learn.microsoft.com/en-us/aspnet/core/test/integration-tests
- Testcontainers for .NET — https://dotnet.testcontainers.org/
- Respawn — https://github.com/jbogard/Respawn
- Jimmy Bogard, vertical slice architecture — https://www.jimmybogard.com/vertical-slice-architecture/

See also: [development/feature-checklist.md](development/feature-checklist.md) ·
[architecture/request-pipeline.md](architecture/request-pipeline.md) ·
[standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) ·
[quality/testing-integration.md](quality/testing-integration.md) ·
[examples/program-cs-reference.md](examples/program-cs-reference.md)

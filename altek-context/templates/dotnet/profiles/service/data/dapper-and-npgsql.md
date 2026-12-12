# Dapper & Npgsql

Data access with Dapper over Npgsql: the data source and its connection settings, the session that joins a
unit of work, commands and parameters, row mapping, bulk work, retries and schema migrations. Transaction
scope, isolation, the outbox and the inbox belong to
[data/transactions-and-outbox.md](data/transactions-and-outbox.md); container fixtures to
[quality/testing-integration.md](quality/testing-integration.md).

## 1. Stack

| Package | Pin (nuget.org, verified 2026-09-28) | Rule |
|---|---|---|
| `Dapper` | 2.1.89 (2026-09-23) | the only data mapper; a second ORM is forbidden ([build/dependencies-nuget.md](build/dependencies-nuget.md)) |
| `Npgsql` | 10.0.3 (2026-05-27) | 11.0 is in development and removes `Multiplexing` |
| `Npgsql.OpenTelemetry` | 10.0.3 (2026-05-27) | `.AddNpgsql()` tracing + the `Npgsql` meter, registered in Host ([standards/observability.md](standards/observability.md)) |

## 2. Data source and connection settings

```csharp
// Infrastructure/DependencyInjection.cs, inside AddInfrastructure(); DatabaseOptions binds ConnectionStrings
services.AddSingleton(sp => new NpgsqlDataSourceBuilder(
        sp.GetRequiredService<IOptions<DatabaseOptions>>().Value.Main)   // ConnectionStrings__Main, read
    .UseLoggerFactory(sp.GetRequiredService<ILoggerFactory>())          // after Build(): tests override it
    .Build());                                                           // the one NpgsqlDataSource
services.AddScoped<PostgresSession>();
services.AddScoped<IUnitOfWork, PostgresUnitOfWork>();
services.AddScoped<IAccountRepository, PostgresAccountRepository>();
```

| Keyword (production connection string) | Value | Npgsql default |
|---|---|---|
| `Maximum Pool Size` | ≤ (`max_connections` − 10 reserved) ÷ processes on the database (replicas, job hosts, migration runner) | 100 |
| `Minimum Pool Size` | 2 | 0 |
| `Connection Idle Lifetime` · `Connection Lifetime` | 300 s · 3600 s — stated so an upgrade cannot move them | 300 s · 3600 s |
| `Timeout` (open) · `Command Timeout` | 15 s · 30 s | 15 s · 30 s |
| `Cancellation Timeout` | 2000 ms | 2000 ms |
| `Tcp Keepalive` | `true` | `false` |
| `Max Auto Prepare` · `Auto Prepare Min Usages` | 20 · 5 (constant SQL text gets prepared server-side) | 0 · 5 |
| `SSL Mode` | `VerifyFull` | `Prefer` |
| `Multiplexing` | absent — experimental in 5.0–10.x, removed in 11.0 | `false` |

HARD RULE: one `NpgsqlDataSource` per database, built once by `NpgsqlDataSourceBuilder` in a singleton
registration; `new NpgsqlConnection(` appears only in test fixtures, and no `NpgsqlConnection` is registered
in DI.

HARD RULE: every production connection string sets `Maximum Pool Size` and `SSL Mode=VerifyFull` explicitly
and never sets `Multiplexing`.

- The data source is injected into `PostgresSession`, `PostgresUnitOfWork`, health checks and the migration
  runner — nowhere else.
- `EnableParameterLogging()` runs only under `IsDevelopment()`: parameter values carry personal data.

## 3. Session and unit of work

```csharp
namespace {{ROOT_NAMESPACE}}.Infrastructure.Postgres;

// Scoped. Outside a unit of work every call rents a pooled connection; inside, all calls share one.
internal sealed class PostgresSession(NpgsqlDataSource dataSource) : IAsyncDisposable
{
    private NpgsqlConnection? _shared;
    public NpgsqlTransaction? Transaction { get; private set; }

    public async ValueTask<ConnectionLease> AcquireAsync(CancellationToken cancellationToken) =>
        _shared is not null
            ? new ConnectionLease(_shared, Owned: false)
            : new ConnectionLease(await dataSource.OpenConnectionAsync(cancellationToken), Owned: true);

    internal void Join(NpgsqlConnection connection, NpgsqlTransaction transaction) =>   // unit of work only
        (_shared, Transaction) = (connection, transaction);
    internal void Leave() => (_shared, Transaction) = (null, null);
    public ValueTask DisposeAsync() => _shared?.DisposeAsync() ?? ValueTask.CompletedTask;
}

internal readonly record struct ConnectionLease(NpgsqlConnection Connection, bool Owned) : IAsyncDisposable
{
    public ValueTask DisposeAsync() => Owned ? Connection.DisposeAsync() : ValueTask.CompletedTask;
}
```

| Rule | Value |
|---|---|
| Unit of work | `PostgresUnitOfWork.ExecuteAsync`: open one connection → `BeginTransactionAsync(IsolationLevel.ReadCommitted, ct)` → `Join` → work → staged outbox rows in one `NpgsqlBatch` → commit → `Leave`; a `PostgresException` `23505` (unique violation) raised inside returns the caller's `conflictCode` |
| Second connection | `dataSource.OpenConnectionAsync` inside a unit of work is forbidden: that work runs outside the transaction |
| Retry | ONE Polly pipeline `Pipelines.Database` wraps the whole body of `ExecuteAsync` (open → commit) and each standalone read; `ShouldHandle` = `NpgsqlException { IsTransient: true }`; exponential + jitter; attempts and max delay from the transactions doc §3 |
| Version check | `UPDATE … SET …, version = version + 1 WHERE id = @Id AND version = @Version`; 0 rows → `<PREFIX>_CONFLICT` |

## 4. Commands and parameters

```csharp
internal sealed class PostgresAccountRepository(PostgresSession session) : IAccountRepository
{
    private const string SelectById = """
        SELECT id, owner_id, status, balance, version, created_at FROM accounts WHERE id = @Id
        """;

    public async ValueTask<Account?> FindAsync(AccountId id, CancellationToken cancellationToken)
    {
        await using var lease = await session.AcquireAsync(cancellationToken);
        var row = await lease.Connection.QuerySingleOrDefaultAsync<AccountRow>(new CommandDefinition(
            SelectById, new { Id = id.Value }, session.Transaction, cancellationToken: cancellationToken));
        return row?.ToDomain();
    }
}
```

| Rule | Value |
|---|---|
| SQL text | `private const string` raw literal beside its method; one statement per constant; explicit column list |
| Parameters | anonymous object or `DynamicParameters`; `@PascalCase` names equal the property names |
| Lists | `= ANY(@Ids)` with an array — Dapper passes arrays natively to Npgsql, so `IN @Ids` is forbidden |
| Dynamic order or filter | an enum mapped by `switch` to a complete `const` statement or a `const` fragment; request text never reaches SQL text |
| Single row | `QuerySingleOrDefaultAsync` (throws on > 1 row); `QueryFirst*` only with `ORDER BY … LIMIT 1` |
| Multi-mapping | `splitOn` named explicitly; related result sets share one roundtrip via `QueryMultipleAsync` |
| Timeout | `commandTimeout` only to deviate from 30 s: 5 s on OLTP use cases, 120 s on reports and jobs |
| Blocking API | `Query<`, `Execute(` and every other synchronous overload are forbidden |
| Tests | every repository method has an integration test against the `{{DB_ENGINE}}` container |

HARD RULE: values reach SQL only as parameters; interpolation and `string.Format` in SQL text are forbidden,
and concatenation joins only `const` fragments chosen by a `switch` — identifiers included.

HARD RULE: every Dapper call goes through a `CommandDefinition` carrying the `CancellationToken` and
`session.Transaction`; the one exception, `QueryUnbufferedAsync`, is consumed with `.WithCancellation(ct)`.

## 5. Mapping

| .NET | PostgreSQL | Rule |
|---|---|---|
| `<Entity>Row` | row | `internal sealed record` with `init` properties in `Infrastructure/Postgres/`; `ToDomain()` rebuilds the entity through its factory — Dapper never materializes a Domain type |
| names | `snake_case` | `DefaultTypeMap.MatchNamesWithUnderscores = true` once in `Program.cs`, before the first query |
| `Guid` (v7) | `uuid` | created in code before the unit of work; no `DEFAULT gen_random_uuid()` on aggregate keys |
| `DateTimeOffset` | `timestamptz` | written with offset 0 (`time.GetUtcNow()`); Npgsql rejects other offsets and reads UTC; `timestamp` without zone is forbidden for instants |
| `decimal` | `numeric(p,s)` | precision and scale declared in the migration; `real`, `double precision`, `money` forbidden |
| enum | `text` + `CHECK` | parameter `value.ToString()`; the row parses with `Enum.Parse<T>`; an unknown value is a fault |
| JSON document | `jsonb` | serialized with the repo `JsonSerializerContext`, passed as `string`, cast `@Doc::jsonb` |
| version | `integer` | incremented by every update (§3) |

## 6. Bulk work and large results

| Case | Use |
|---|---|
| 2–1 000 rows written (kit default) | one `NpgsqlBatch` on the lease connection, or `INSERT … SELECT * FROM unnest(@Ids, @Amounts)` |
| > 1 000 rows written | binary `COPY` through `BeginBinaryImportAsync` |
| `ExecuteAsync(sql, list)` | one roundtrip per element — allowed up to 10 elements (kit default) |
| > 10 000 rows read | `QueryUnbufferedAsync` (`IAsyncEnumerable<T>`) or keyset paging; never a buffered list |
| Column > 8 KB (`bytea`, long `text`) | `ExecuteReaderAsync(definition, CommandBehavior.SequentialAccess)`, streamed |

## 7. Schema migrations

- Every schema change is a numbered, forward-only script `NNNN_<verb>_<object>.sql`
  (`0007_add_accounts_status.sql`) in `src/{{ROOT_NAMESPACE}}.Infrastructure/Migrations/`, embedded as a
  resource and applied in order by ONE runner (ADR) that records applied scripts in a history table.
- Renames and removals ship in 2 releases — expand (add, backfill, read both) then contract (drop) — so the
  previous version keeps working during a rolling deploy.
- The runner is a one-shot job before the new version starts, under a deployment identity that owns DDL; the
  runtime identity has DML rights only. Migrate-at-startup is allowed for a single-instance host only.

HARD RULE: DDL reaches a database only through a numbered script applied by the runner; a merged script is
never edited — a fix is a new script.

## Anti-patterns

- `new NpgsqlConnection(` in `src/`; an `NpgsqlConnection` constructor parameter — `PostgresSession`.
- `$"SELECT`, `$"… WHERE {`, `string.Format(` building SQL; `+` joining a non-`const` value — parameters.
- `QueryAsync<T>(sql,` / `ExecuteAsync(sql,` with a string first argument — `CommandDefinition` + token.
- `IN @` — `= ANY(@Ids)`; `SELECT *` — an explicit column list.
- `Multiplexing=true`; `SSL Mode=Prefer` or `Disable` in production; no `Maximum Pool Size`.
- `OpenConnectionAsync(` inside an `ExecuteAsync(` delegate — the session joins the unit of work.
- `Query<Account>(` — a Domain type as Dapper target; map `AccountRow` → `ToDomain()`.
- `double precision`, `money`, `timestamp without time zone` in a migration script.
- `ExecuteAsync(sql, list)` over more than 10 elements — `NpgsqlBatch`, `unnest` or `COPY`.
- `EnableParameterLogging()` outside an `IsDevelopment()` branch.

## Sources

- Npgsql basic usage (NpgsqlDataSource, batching) — https://www.npgsql.org/doc/basic-usage.html
- Npgsql connection string parameters — https://www.npgsql.org/doc/connection-string-parameters.html
- Npgsql performance (auto-prepare, pooling) — https://www.npgsql.org/doc/performance.html
- Npgsql 11.0 release notes (Multiplexing removed) — https://www.npgsql.org/doc/release-notes/11.0.html
- Npgsql on NuGet (10.0.3) — https://www.nuget.org/packages/Npgsql
- Dapper — https://github.com/DapperLib/Dapper
- Polly retry strategy — https://www.pollydocs.org/strategies/retry.html
- EF Core applying migrations (deployment identity, one-shot job) — https://learn.microsoft.com/en-us/ef/core/managing-schemas/migrations/applying

See also: [data/transactions-and-outbox.md](data/transactions-and-outbox.md) ·
[standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[standards/resilience.md](standards/resilience.md) ·
[quality/testing-integration.md](quality/testing-integration.md) ·
[architecture/architecture.md](architecture/architecture.md)

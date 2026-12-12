# EF Core

How the service uses EF Core 10 (LTS, requires .NET 10): placement, context pooling, query shape, the
execution strategy behind the unit of work, interceptors, named query filters, concurrency tokens and
migrations. It is NOT transaction boundaries, isolation or the outbox
([data/transactions-and-outbox.md](data/transactions-and-outbox.md)) or test fixtures
([quality/testing-integration.md](quality/testing-integration.md)).

## 1. Packages and placement

| Item | Value |
|---|---|
| EF Core | `Microsoft.EntityFrameworkCore` 10.0.12 (2026-09-08); 11.0 release candidates are not used |
| Provider for `{{DB_ENGINE}}` | PostgreSQL: `Npgsql.EntityFrameworkCore.PostgreSQL` 10.0.3 (2026-07-10) · SQL Server: `Microsoft.EntityFrameworkCore.SqlServer`, runtime-aligned `10.0.x` |
| Design time | `Microsoft.EntityFrameworkCore.Design` in the Host (startup) project, `PrivateAssets="all"`; `dotnet-ef` local tool at the same version as EF Core |
| Context and mapping | `AppDbContext` in `src/{{ROOT_NAMESPACE}}.Infrastructure/Persistence/`; one `IEntityTypeConfiguration<T>` per entity in `Persistence/Configurations/`, applied by `ApplyConfigurationsFromAssembly` |

- Domain types carry no EF attribute or package
  ([architecture/architecture.md](architecture/architecture.md)); value objects are complex types
  (`ComplexProperty`, `.ToJson()` for a JSON column, EF 10); owned entity types need an ADR. PostgreSQL
  identifiers are snake_case for the whole model (`UseSnakeCaseNamingConvention()`,
  `EFCore.NamingConventions`, version unverified), never per property.
<!-- IF:dotnet.layout=modular-monolith -->
- One context per module: `HasDefaultSchema("<module>")`, its own `MigrationsHistoryTable(
  "__EFMigrationsHistory", "<module>")` and migrations folder; a module never maps another module's tables.
<!-- /IF -->

## 2. Registration and lifetime

```csharp
// Infrastructure/DependencyInjection.cs — AddInfrastructure(), called from Program.cs
services.AddSingleton<AuditInterceptor>();                    // stateless; TimeProvider injected
services.AddDbContextPool<AppDbContext>((sp, o) => o
    .UseNpgsql(sp.GetRequiredService<IOptions<DatabaseOptions>>().Value.Main,   // ConnectionStrings__Main
        npgsql => npgsql.EnableRetryOnFailure(3, TimeSpan.FromSeconds(5), null))  // replay budget
    .AddInterceptors(sp.GetRequiredService<AuditInterceptor>())
    .ConfigureWarnings(w => w.Throw(RelationalEventId.MultipleCollectionIncludeWarning)),
    poolSize: 1024);                                          // context instances, not connections
```

- Handlers and use cases get the scoped, pooled context by constructor; hosted services, relays, jobs and
  consumers open one scope per unit of work
  ([standards/dependency-injection.md](standards/dependency-injection.md) §5); each parallel branch gets one.
- The pooled context has one public constructor `(DbContextOptions<AppDbContext>)` and no per-request state;
  the pool (default 1 024) caps context instances, the provider pool caps connections.
- `EnableRetryOnFailure` carries the replay budget of
  [data/transactions-and-outbox.md](data/transactions-and-outbox.md) §3: the request budget in a Host that
  serves requests, the relay/job budget in a worker Host — one registration per process.
- `EnableSensitiveDataLogging()` / `EnableDetailedErrors()` only under `IsDevelopment()`; the category
  `Microsoft.EntityFrameworkCore.Database.Command` is `Warning` outside Development (one line per command).
- PostgreSQL connection string (Npgsql 10.0.3): `Maximum Pool Size` ≤ (`max_connections` − 10) ÷ processes
  on the database — replicas, job hosts, migration runner (default 100); `SSL Mode=VerifyFull` in
  Production; never `Multiplexing=true` (experimental; removed in Npgsql 11.0). SQL Server: MARS off,
  because EF savepoints need it off.

HARD RULE: a context serves one unit of work and one operation at a time — never a singleton dependency,
never kept beyond its scope, never shared by concurrent tasks.

## 3. Queries

| Situation | Shape | Rule |
|---|---|---|
| Read for a response | `AsNoTracking()` + `Select` into a DTO record | only the columns the response needs |
| ≥ 2 collection navigations | `AsSplitQuery()` or `AsSingleQuery()`, chosen per query | the EF warning throws (§2) |
| Page | keyset: `Where(key > cursor)`, `OrderBy(key).ThenBy(id)`, `Take(limit)` | fully unique order; `Skip(` only for random-access pages; envelope and limits: [standards/endpoints-and-validation.md](standards/endpoints-and-validation.md) |
| Outer join | `LeftJoin` / `RightJoin` (.NET 10 LINQ, translated by EF 10) | not `GroupJoin` + `SelectMany` + `DefaultIfEmpty` |
| > 10 000 rows | `AsAsyncEnumerable()` or pages | a retrying strategy buffers whole results in memory |
| Raw SQL | `FromSql($"…")`, `SqlQuery<T>($"…")`, `ExecuteSqlAsync($"…")` | interpolation becomes parameters |

HARD RULE: a query that changes nothing is `AsNoTracking()` or a projection; tracked loads exist only inside
write use cases.

HARD RULE: raw SQL uses `FromSql`/`SqlQuery`/`ExecuteSql` interpolation only; `FromSqlRaw(`/`ExecuteSqlRaw(`
with concatenated or interpolated input is forbidden (the EF 10 analyzer warning fails the build).

## 4. Writes and the unit of work

The EF implementation of `IUnitOfWork` ([data/transactions-and-outbox.md](data/transactions-and-outbox.md)
§1) is the only code that begins, saves and commits:

```csharp
public Task<Result> ExecuteAsync(Func<CancellationToken, Task<Result>> work, string conflictCode,
    CancellationToken ct) =>
    db.Database.CreateExecutionStrategy().ExecuteAsync(async token =>
    {
        db.ChangeTracker.Clear();                                // a replay starts from a clean tracker
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, token);
        var result = await work(token);
        if (result.IsFailure) { return result; }                 // not committed: disposal rolls back
        try { await db.SaveChangesAsync(token); }
        catch (DbUpdateException ex) when (StoreErrors.IsConflict(ex))   // token mismatch, unique index
        {
            return Result.Failure(conflictCode, "the stored state changed or already exists");
        }
        await tx.CommitAsync(token);
        return result;
    }, ct);
```

- Repositories add, attach and query, never `SaveChangesAsync`; `AutoTransactionBehavior.Never` is forbidden;
  a Polly retry around this layer is a double retry ([standards/resilience.md](standards/resilience.md) §1).
- `StoreErrors.IsConflict` (Infrastructure) is true for `DbUpdateConcurrencyException` and for an inner
  PostgreSQL `23505` / SQL Server 2601, 2627 unique violation; neither is transient, so neither replays.
- Aggregate keys are `Guid.CreateVersion7()` values created before the unit of work (transactions doc §3),
  mapped `ValueGeneratedNever()`; a single-`SaveChanges` unit may use `ExecuteInTransactionAsync(db, op,
  verifySucceeded)` for the unknown-commit check.
- `ExecuteUpdateAsync`/`ExecuteDeleteAsync` run at once and bypass the change tracker and every SaveChanges
  interceptor (§5): they set audit columns in their setters, soft-delete through `ExecuteUpdateAsync` on
  `IsDeleted`, and add the version predicate of transactions doc §2 on versioned rows.

HARD RULE: with a retrying strategy every explicit transaction runs inside
`CreateExecutionStrategy().ExecuteAsync(...)` (a bare `BeginTransactionAsync` throws), and the replayed
delegate starts from a clean change tracker.

## 5. Interceptors and query filters

| Concern | Mechanism | Rule |
|---|---|---|
| Audit stamps | `SaveChangesInterceptor.SavingChangesAsync` | `CreatedAt` / `UpdatedAt` from `TimeProvider.GetUtcNow()` |
| Soft delete (write) | same interceptor | `Deleted` → `Modified` with `IsDeleted = true` and `DeletedAt` |
| Soft delete (read) | EF 10 named filter `HasQueryFilter(QueryFilters.SoftDelete, e => !e.IsDeleted)` | bypass only by name: `IgnoreQueryFilters([QueryFilters.SoftDelete])` |
| App-managed version (§6) | same interceptor | new `Guid` on every update |
| Materialization, query rewrite | `IMaterializationInterceptor`, `IQueryExpressionInterceptor` | EF singleton interceptors: one shared instance |

- Interceptors are stateless `sealed` DI singletons added with `AddInterceptors(sp.GetRequiredService<T>())`,
  never a new instance per context. They touch only the current save or command — no HTTP call, broker
  publish or second context; outbox rows come from `IOutbox` (transactions doc §4), never from here.
- Filter names are `public const string` members of `static class QueryFilters`; the parameterless
  `IgnoreQueryFilters()` is forbidden; unique indexes on soft-deletable tables cover live rows (`HasFilter`).
<!-- IF:modules.multi_tenancy -->
- Tenancy: `HasQueryFilter(QueryFilters.Tenant, e => e.TenantId == TenantId)` reads a context property that a
  scoped factory over `AddPooledDbContextFactory<AppDbContext>` sets (it replaces `AddDbContextPool` in §2);
  `IgnoreQueryFilters([QueryFilters.Tenant])` appears only in cross-tenant jobs with an ADR.
<!-- /IF -->

## 6. Concurrency tokens

| Provider | Token | Mapping |
|---|---|---|
| PostgreSQL | `xmin` system column | `public uint Version { get; private set; }` + `.IsRowVersion()` |
| SQL Server | `rowversion` | `public byte[] Version { get; private set; } = [];` + `.IsRowVersion()` |
| Other engines | app-managed `Guid` | `.IsConcurrencyToken()`, renewed by the interceptor (§5) |

- `DbUpdateConcurrencyException` is caught by the unit of work (§4) and returned as the use case's
  `<PREFIX>_CONFLICT` ([standards/error-handling.md](standards/error-handling.md)); conflict policy:
  transactions doc §2; the token is the HTTP `ETag` source (endpoints doc).

HARD RULE: every mutable aggregate root maps a concurrency token, and `DbUpdateConcurrencyException` becomes
a `*_CONFLICT` result — never swallowed, never answered by reloading and saving again.

## 7. Migrations

| Step | Command or artifact | Rule |
|---|---|---|
| Add | `dotnet ef migrations add <VerbSubject> --project src/{{ROOT_NAMESPACE}}.Infrastructure --startup-project src/{{ROOT_NAMESPACE}}.Host` | same PR as the model change; output in `Migrations/` |
| Gate | `dotnet ef migrations has-pending-model-changes` | CI step ([build/ci-pipeline.md](build/ci-pipeline.md)) |
| Review | `dotnet ef migrations script <from> <to> --idempotent -o artifacts/migrations/<name>.sql` | SQL read in review; DBA-gated repos deploy this script |
| Build | `dotnet ef migrations bundle --self-contained -r linux-x64 -o artifacts/efbundle` | one bundle per release |
| Apply | `efbundle` as a one-shot job before the rollout | migration identity; connection from `ConnectionStrings__Main` |

- Rolling deploys run two releases on one schema: each migration stays compatible with the previous release;
  drops, renames and type narrowing go expand → migrate data → contract across ≥ 2 releases.
- The bundle is re-runnable (history in `__EFMigrationsHistory`; EF 9+ takes a migration lock, so concurrent
  runs wait). DDL belongs to the migration identity, DML to the runtime identity
  ([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md)).

HARD RULE: the Host never changes the schema — `Database.Migrate()`, `MigrateAsync()` and `EnsureCreated()`
are forbidden in `Program.cs` and hosted services; the bundle job (or the reviewed script) is the only path.

HARD RULE: a migration that reached `main` is never edited, reordered or deleted; a correction is a new one.

## Anti-patterns

- `AddSingleton<AppDbContext>`; `AppDbContext` in a singleton or `BackgroundService` constructor.
- `Task.WhenAll(` over queries of one context; `UseLazyLoadingProxies(` (N+1 per navigation read).
- A read endpoint materializing tracked entities; two collection `.Include(` without a split decision.
- `FromSqlRaw($"`, `ExecuteSqlRaw("…" +` — `FromSql` / `ExecuteSql` interpolation.
- `IgnoreQueryFilters()` without names; `ExecuteDeleteAsync(` on a soft-deletable entity.
- `BeginTransactionAsync(` outside the unit of work; `SaveChangesAsync(` in a repository.
- `ValueGeneratedOnAdd()` or identity keys on aggregate roots; `catch (DbUpdateConcurrencyException) { }`.
- `Database.Migrate(`, `MigrateAsync(`, `EnsureCreated(` in `Program.cs` or a hosted service.
- `EnableSensitiveDataLogging(` outside `IsDevelopment()`; `Multiplexing=true`; `SSL Mode=Prefer` in prod.
- A change to a `Migrations/` file that exists on `main`; `efbundle --connection "Host=` (secret in args).

## Sources

- EF Core — [what's new in 10](https://learn.microsoft.com/en-us/ef/core/what-is-new/ef-core-10.0/whatsnew) · [advanced performance](https://learn.microsoft.com/en-us/ef/core/performance/advanced-performance-topics) · [single vs split queries](https://learn.microsoft.com/en-us/ef/core/querying/single-split-queries) ·
  [pagination](https://learn.microsoft.com/en-us/ef/core/querying/pagination) · [ExecuteUpdate/ExecuteDelete](https://learn.microsoft.com/en-us/ef/core/saving/execute-insert-update-delete) · [interceptors](https://learn.microsoft.com/en-us/ef/core/logging-events-diagnostics/interceptors)
- EF Core — [connection resiliency](https://learn.microsoft.com/en-us/ef/core/miscellaneous/connection-resiliency) · [`ExecutionStrategy.cs`](https://github.com/dotnet/efcore/blob/main/src/EFCore/Storage/ExecutionStrategy.cs) · [concurrency conflicts](https://learn.microsoft.com/en-us/ef/core/saving/concurrency) ·
  [applying migrations](https://learn.microsoft.com/en-us/ef/core/managing-schemas/migrations/applying)
- Npgsql — [EF concurrency (xmin)](https://www.npgsql.org/efcore/modeling/concurrency.html) · [connection string parameters](https://www.npgsql.org/doc/connection-string-parameters.html) · [11.0 release notes](https://www.npgsql.org/doc/release-notes/11.0.html)

See also: [data/transactions-and-outbox.md](data/transactions-and-outbox.md) ·
[quality/testing-integration.md](quality/testing-integration.md) ·
[build/ci-pipeline.md](build/ci-pipeline.md) · [standards/error-handling.md](standards/error-handling.md)

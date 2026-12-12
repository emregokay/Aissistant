# Transactions & outbox

How a use case changes state atomically and hands must-deliver messages to other processes: the
unit-of-work port, transaction scope and isolation, replay after transient faults, the outbox and the inbox.
Outbound-call retries belong to [standards/resilience.md](standards/resilience.md), the relay's worker
contract and drain budget to [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md).
<!-- IF:dotnet.data=efcore -->
EF Core mechanics (execution strategy, concurrency tokens): [data/ef-core.md](data/ef-core.md).
<!-- /IF -->
<!-- IF:dotnet.data=dapper -->
Dapper mechanics (session, commands, retry pipeline): [data/dapper-and-npgsql.md](data/dapper-and-npgsql.md).
<!-- /IF -->
<!-- IF:dotnet.messaging or dotnet.jobs -->
Brokers, consumers, dead-letter, jobs: [standards/messaging-and-jobs.md](standards/messaging-and-jobs.md).
<!-- /IF -->

## 1. Unit of work

```csharp
using {{ROOT_NAMESPACE}}.Domain.Results;

namespace {{ROOT_NAMESPACE}}.Application.Ports;

public interface IUnitOfWork                     // one transaction per call; the delegate is replayed (§3)
{
    Task<Result> ExecuteAsync(Func<CancellationToken, Task<Result>> work, string conflictCode,
        CancellationToken cancellationToken);
    Task<Result<T>> ExecuteAsync<T>(Func<CancellationToken, Task<Result<T>>> work,
        string conflictCode, CancellationToken cancellationToken) where T : notnull;
}

public interface IOutbox                         // stages a message; stored only if the unit of work commits
{
    void Add<TMessage>(TMessage message, string orderingKey) where TMessage : class;
}
```

| Rule | Value |
|---|---|
| Scope | one `ExecuteAsync` per use-case invocation (request, message, job run), inside one DI scope |
| Owner | the Application use case; endpoints, consumers, jobs and repositories never begin, commit or save |
| Commit | only on a successful `Result`; a failure `Result` or an exception rolls back |
| Conflict | a concurrency-token mismatch or unique-index violation inside the unit returns `conflictCode` (the use case's `<PREFIX>_CONFLICT`) — never replayed, never thrown to the caller |
| Content | database statements, `IOutbox.Add` and the HTTP idempotency record — nothing else |
| Nesting | a nested `ExecuteAsync` throws `InvalidOperationException`; compose use cases, not transactions |
| Queries | a read-only use case runs without `ExecuteAsync`; every write, even one statement, runs inside one |
| Duration | a unit of work open > 1 s logs `Warning` with the use-case name (kit default) |

- An HTTP `Idempotency-Key` record (semantics: [standards/resilience.md](standards/resilience.md) §3) is
  written in the same unit of work as the state it protects, so a replayed request finds both or neither.
- `TransactionScope` is not used: a second connection in the scope escalates to a distributed transaction,
  which .NET supports on Windows only; the unit of work's explicit transaction is the only API.

HARD RULE: the unit of work is the only code that begins, commits or rolls back a transaction;
`BeginTransaction`, `CommitAsync` and `new TransactionScope(` anywhere else are forbidden.

HARD RULE: no call to another process happens between begin and commit — no HTTP, gRPC or broker publish;
everything that leaves the process after a state change goes through the outbox (§4).

## 2. Isolation and concurrency

| Situation | Isolation | Rule |
|---|---|---|
| Business write (default) | `ReadCommitted`, stated explicitly | lost updates are blocked by the version check below |
| Consistent read over ≥ 2 statements (report, export) | `RepeatableRead` (SQL Server: `Snapshot`) | no writes inside it |
| Invariant over rows no version guards (sum of balances ≥ 0) | `Serializable` | serialization failures replay (§3) |
| Library-managed inbox/outbox | the library's level (MassTransit: `Serializable`) | never lowered |

- Optimistic concurrency: every mutable aggregate carries a version; an update matches the id AND the version
  it read, and 0 affected rows returns `<PREFIX>_CONFLICT`
  ([standards/error-handling.md](standards/error-handling.md) §3). Last-writer-wins is forbidden.
- Row locks (`SELECT … FOR UPDATE`) only for claims that end inside the 1 s unit-of-work budget.
- Deadlocks and serialization failures (PostgreSQL `40P01`, `40001`; SQL Server 1205) are transient: the
  unit of work replays (§3).

## 3. Replay after transient faults

| Rule | Value |
|---|---|
| Layer | ONE: the EF Core execution strategy or the Dapper unit-of-work pipeline wraps all of `ExecuteAsync` |
| Budget, request path | 3 retries, exponential from 1 s, max delay 5 s (≈ 9 s worst case, inside a 30 s request budget) |
| Budget, relays and jobs | 6 retries, max delay 30 s (≈ 86 s worst case; the EF Core defaults) |
| Transient set | connection loss, timeout, deadlock, serialization failure — never a constraint violation |
| Replay-safe delegate | loads everything it decides on inside the transaction; no entity captured from outside |
| Keys | ids and idempotency keys are created BEFORE `ExecuteAsync` and captured by the delegate |
| Unknown commit | a replay first looks up its pre-generated id; found = the first attempt committed → return its outcome |

- A retry inside a repository, or a Polly retry around `SaveChangesAsync`, on top of this layer is a double
  retry ([standards/resilience.md](standards/resilience.md) §1).
- One budget per process, carried by its single context or pipeline registration: a relay or job hosted in
  the API process runs on the request budget unless it registers its own context pool or pipeline.
<!-- IF:dotnet.data=efcore -->
- EF Core: `CreateExecutionStrategy().ExecuteAsync(...)` wraps begin → work → commit, and
  `ExecuteInTransactionAsync(..., verifySucceeded)` implements the unknown-commit check
  ([data/ef-core.md](data/ef-core.md)).
<!-- /IF -->

HARD RULE: identifiers and idempotency keys of a unit of work are generated before `ExecuteAsync` and reused
by every replay; generating them inside the retried delegate is forbidden.

## 4. Transactional outbox

| Message | Path |
|---|---|
| Must-deliver: integration event, command to another service, webhook, e-mail/SMS, job started by a state change | outbox row in the unit of work, published by a relay after commit |
| Best-effort: cache invalidation, UI refresh hint | direct publish after commit; the publish site states in a comment that loss is accepted |

HARD RULE: a must-deliver message is written to the outbox inside the unit of work that changes the state;
publishing to a broker, enqueuing a job or calling a webhook straight from a use case is forbidden.

| Implementation | When | Notes |
|---|---|---|
| Wolverine durable outbox + inbox | `dotnet.messaging=wolverine` | MIT; stores in PostgreSQL, SQL Server, EF Core, Marten |
| MassTransit transactional outbox + inbox | `dotnet.messaging=masstransit` | EF Core / Marten; license gate: [build/dependencies-nuget.md](build/dependencies-nuget.md) |
| Hand-rolled table + relay (below) | every other target: Kafka, in-process handlers, a job queue | `IOutbox` implemented in Infrastructure |

Hand-rolled table `outbox_messages` (PostgreSQL types, SQL Server in brackets):

| Column | Type | Rule |
|---|---|---|
| `id` | `uuid` [`uniqueidentifier`] PK | message id = `Guid.CreateVersion7()`; consumers dedupe on it |
| `seq` | `bigint` identity (PostgreSQL: `CACHE 1`, the default) | relay order; rows of one key follow commit order under the version check |
| `type` | `text` | contract name + major: `account-opened.v1` |
| `ordering_key` | `text` | aggregate id; the broker partition key |
| `payload`, `headers` | `jsonb` [`nvarchar(max)`] | repo `JsonSerializerContext`; headers hold `traceparent`, `correlation-id` |
| `created_at`, `published_at`, `dead_at` | `timestamptz` [`datetimeoffset`] | `published_at` NULL = pending |
| `attempts`, `last_error` | `int`, `text` | written by the relay on a failed publish |

A filtered index on `seq` WHERE `published_at IS NULL AND dead_at IS NULL` serves the relay on both engines.
The relay is one `BackgroundService` per Host process:

| Relay setting | Value | Basis |
|---|---|---|
| Leadership | one active relay per database: `pg_try_advisory_lock` [`sp_getapplock`] on a connection held for the relay's lifetime; standbys retry every 5 s | kit default; keeps per-key order |
| Poll | 1 s when idle; again at once while the last batch was full | MassTransit idles 5 s; 1 s is the kit latency budget |
| Batch | 100 rows `ORDER BY seq` | MassTransit `QueryMessageLimit` 100, Wolverine batch 100 |
| Timeouts | publish 5 s per batch; query 30 s | MassTransit `MessageDeliveryTimeout`, `QueryTimeout` |
| Transient failure | same batch again with the hosting back-off (1 s → 30 s); no row is skipped | order kept |
| Permanent failure (payload rejected) | row gets `dead_at` + `last_error`, `Error` log and alert; relay continues | — |
| Lag | oldest pending row older than 60 s → readiness `Degraded` + alert (kit default) | hosting doc §5 check |
| Retention | published rows purged after 7 d, 1 000 rows per statement, by a scheduled job or the relay leader | template choice |
| Scale-out | relay busy > 80 % → partition by `hash(ordering_key) % N`, one lock per partition (ADR) | — |

HARD RULE: the relay marks a row published only after the broker acknowledged it; the outbox delivers
at-least-once — never exactly-once — so every consumer is idempotent (§5).

## 5. Idempotent consumers (inbox)

Table `inbox_messages`: `consumer text`, `message_id uuid`, `received_at timestamptz`, primary key
(`consumer`, `message_id`). Libraries keep their own (Wolverine durable inbox, MassTransit inbox).

| Step | Action |
|---|---|
| 1 | begin the unit of work |
| 2 | insert (consumer, message id): PostgreSQL `ON CONFLICT DO NOTHING`, 0 rows = duplicate; SQL Server unique-key error 2627/2601 = duplicate |
| 3 | duplicate → roll back, acknowledge, count it; no side effect runs |
| 4 | otherwise run the use case in the same transaction (state + outbox rows), then commit |
| 5 | acknowledge only after the commit; a crash before the ack redelivers and ends in step 3 |

- The inbox is mandatory for every consumer that writes state or emits messages; a handler that is naturally
  idempotent (upsert by key + version check) states why it has none in its XML `<summary>`.
- Inbox rows live ≥ 30 min (MassTransit `DuplicateDetectionWindow` default) and longer than the retry
  policy's redelivery horizon; a scheduled job purges older rows.

HARD RULE: a consumer acknowledges a message (ack, offset store) only after the transaction holding its inbox
row, state change and outbox rows has committed.

## Anti-patterns

- `PublishAsync(` / `ProduceAsync(` / `BackgroundJob.Enqueue(` in a use case after `CommitAsync(` — outbox.
- `new TransactionScope(`; `BeginTransactionAsync(` outside the unit-of-work implementation.
- An `HttpClient` or gRPC call inside an `ExecuteAsync(` delegate — move it after commit, via the outbox.
- `Guid.CreateVersion7()` inside the `ExecuteAsync(` lambda — generate before, capture, reuse on replay.
- `UPDATE … WHERE id = @Id` on a versioned aggregate, no version predicate — `*_CONFLICT` on 0 rows.
- `IsolationLevel.ReadUncommitted`; `IsolationLevel.Serializable` in a path the replay layer does not wrap.
- Offset stored or message acked before the transaction commits; outbox row marked before the broker ack.
- `DELETE FROM outbox_messages` at publish time — mark `published_at`, purge after 7 d.
- A consumer with side effects and neither an inbox row nor a recorded natural-idempotency reason.

## Sources

- EF Core transactions — https://learn.microsoft.com/en-us/ef/core/saving/transactions
- EF Core connection resiliency — https://learn.microsoft.com/en-us/ef/core/miscellaneous/connection-resiliency
- EF Core `ExecutionStrategy` defaults — https://github.com/dotnet/efcore/blob/main/src/EFCore/Storage/ExecutionStrategy.cs
- EF Core concurrency conflicts — https://learn.microsoft.com/en-us/ef/core/saving/concurrency
- Wolverine durable messaging (inbox/outbox) — https://wolverinefx.net/guide/durability/
- MassTransit transactional outbox — https://masstransit.massient.com/documentation/configuration/middleware/outbox
- MassTransit outbox delivery defaults — https://github.com/MassTransit/MassTransit/blob/develop/src/MassTransit/Configuration/DependencyInjection/OutboxDeliveryServiceOptions.cs
- MassTransit inbox cleanup defaults — https://github.com/MassTransit/MassTransit/blob/develop/src/MassTransit/Configuration/DependencyInjection/InboxCleanupServiceOptions.cs

See also: [standards/resilience.md](standards/resilience.md) ·
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[standards/serialization.md](standards/serialization.md) ·
[quality/testing-integration.md](quality/testing-integration.md)

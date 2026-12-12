# Messaging & jobs

Broker libraries, message contracts, the consumer contract, the retry budget and dead-letter handling, and
scheduled jobs with their registry, locks and idempotency. The worker contract is owned by
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md), wire formats and versioning by
[standards/serialization.md](standards/serialization.md), the outbox and the inbox by the transactions doc.
<!-- IF:dotnet.data -->
Outbox, inbox, unit of work: [data/transactions-and-outbox.md](data/transactions-and-outbox.md).
<!-- /IF -->

## 1. Catalog

| `dotnet.messaging` | Library (nuget.org, verified 2026-09-28) | License | Choose when | Outbox / inbox |
|---|---|---|---|---|
| `wolverine` | `WolverineFx` 6.40.0 (2026-09-24) | MIT, JasperFx support | default for a new broker integration; sagas | built in, durable (§5) |
| `masstransit` | `MassTransit` 9.2.2 (2026-09-14) · 8.5.10 (2026-06-04) | v9 commercial (Massient, key `MT_LICENSE`, free below US$1M gross revenue) · v8 Apache-2.0, vendor-unsupported, no published end date | existing MassTransit code only | EF Core / Marten outbox + inbox |
| `kafka` | `Confluent.Kafka` 2.15.1 (2026-09-10) | Apache-2.0 | event streams: replay, per-key order, high volume | hand-rolled (transactions doc) |
| `channels` | `System.Threading.Channels` (BCL) | MIT | in-process, best-effort background work | none — not durable |

| `dotnet.jobs` | Library | License | Choose when | One run per job |
|---|---|---|---|---|
| `quartz` | `Quartz` 4.2.1 (2026-09-27) | Apache-2.0 | cron schedules, calendars, misfire policy | clustered ADO store + `[DisallowConcurrentExecution]` |
| `hangfire` | `Hangfire.Core` 1.8.25 (2026-08-28) | LGPL-3.0 core, Pro commercial | fire-and-forget, continuations, dashboard; storage SQL Server (core), Redis (Pro), community packages | `[DisableConcurrentExecution]` storage lock |
| `tickerq` | `TickerQ` 10.4.0 (2026-05-12) | MIT OR Apache-2.0 | `net10.0`, source-generated, trimmable; EF Core or Redis store | Redis heartbeats + locks |

- One broker library and one scheduler per solution; license tiers (LGPL, commercial keys) and the
  MassTransit ≥ 9 gate are owned by [build/dependencies-nuget.md](build/dependencies-nuget.md).

## 2. Message contracts

| Rule | Value |
|---|---|
| Type | `sealed record` in `<Family>Messages.cs` of the owning subsystem; data only, no behavior |
| Name | event in past tense (`AccountOpened`), command imperative (`CloseAccount`); one publisher per event type |
| Wire name | `<kebab-name>.v<major>` (`account-opened.v1`); a breaking change is a new major published in parallel ([standards/serialization.md](standards/serialization.md) §5) |
| Envelope | headers `message-id` (= outbox id, Guid v7), `message-type`, `correlation-id`, `traceparent`, `occurred-at` (UTC, `TimeProvider`); scopes and spans read them per [standards/logging.md](standards/logging.md) §5 and [standards/observability.md](standards/observability.md) §5 |
| Payload | ids and facts; never an entity graph, a secret or a token |
| Ordering key | the aggregate id: Kafka message key, outbox `ordering_key` |

## 3. Consumers

| Rule | Value |
|---|---|
| Shape | one consumer per message type, `src/{{ROOT_NAMESPACE}}.Host/Consumers/<Area>/<Message>Consumer.cs`: map → one Application use case → map the `Result` |
| Registration | explicit: MassTransit `AddConsumer<T>()`; Wolverine `Discovery.DisableConventionalDiscovery().IncludeType<T>()` |
| Scope | one DI scope per message ([standards/dependency-injection.md](standards/dependency-injection.md) §5) |
| Idempotency | inbox, ack after commit (transactions doc §5) |
| Duration | ≤ 30 s per message (kit default); longer work becomes a job |
| Concurrency | an explicit limit per consumer (kit default 16 in flight); order holds per ordering key only, Kafka processes each partition sequentially |

| Outcome | Action | Log |
|---|---|---|
| Success | commit, then ack | counted, no line |
| Duplicate (inbox hit) | ack; no side effect | counted |
| Business reject (`Result` failure) | commit the outcome (reject event via the outbox), ack; never retried | `Warning` + `Code` |
| Transient fault (timeout, `*_UNAVAILABLE`, deadlock) | retry budget (§4) | `Warning` per retry |
| Poison (undeserializable, unknown type, invariant fault) | dead-letter at once, no retry | `Error` + alert |

## 4. Retry budget and dead-letter (kit defaults)

| Stage | Value |
|---|---|
| In-process retries | 3, exponential + jitter: 1 s, 2 s, 4 s |
| Delayed redelivery (Wolverine, MassTransit) | 3, after 1 min, 5 min, 15 min |
| Dead-letter | the library's error queue or Kafka `<topic>.dlq`; original headers + `error-code`, `error-reason`, `failed-at` |
| Horizon | ≈ 22 min — below the inbox window of the transactions doc (≥ 30 min) |
| Replay | an operator command after the fix (consumers are idempotent); a purge needs a ticket reference |

HARD RULE: no message is dropped silently — after the retry budget it lands in the dead-letter destination
with its original headers, and an alert fires while that destination holds a message.

## 5. Library rules

<!-- IF:dotnet.messaging=wolverine -->
- Wolverine: `opts.Policies.UseDurableOutboxOnAllSendingEndpoints()` and `UseDurableInboxOnAllListeners()`;
  envelopes live in the service database, `IOutbox` delegates to Wolverine's outbox, and §4 is expressed
  with `OnException<T>().RetryWithCooldown(…)`, `.ScheduleRetry(…)`, `.MoveToErrorQueue()`; recovery
  defaults (batch 100, stale envelopes reclaimed after about 1 h) change only by ADR.
<!-- /IF -->
<!-- IF:dotnet.messaging=masstransit -->
- MassTransit: `AddEntityFrameworkOutbox<TDbContext>(o => o.UseBusOutbox())` with `DuplicateDetectionWindow`
  ≥ the §4 horizon (default 30 min); delivery defaults (`QueryDelay` 5 s, `QueryMessageLimit` 100,
  `MessageDeliveryTimeout` 5 s) stay; `UseMessageRetry` + `UseDelayedRedelivery` carry the §4 numbers.
<!-- /IF -->
<!-- IF:dotnet.messaging=kafka -->
| Kafka setting (`Confluent.Kafka`, librdkafka 2.15.1) | Value | librdkafka default |
|---|---|---|
| Producer instance | one `IProducer<string, byte[]>` singleton per process | — |
| `EnableIdempotence` | `true` (forces `Acks=All`, retries, `MaxInFlight` ≤ 5) | `false` |
| `CompressionType` · `LingerMs` | `Zstd` · 5 | `None` · 5 |
| `MessageTimeoutMs` · `SocketKeepaliveEnable` | 120 000 · `true` | 300 000 · `false` |
| Delivery report | awaited (`ProduceAsync`) or handled (`Produce` + handler); the outbox row is marked after it | — |
| `EnableAutoCommit` · `EnableAutoOffsetStore` | `false` · `false` | `true` · `true` |
| Offsets | `StoreOffset(result)` after the commit; `Commit()` every ≤ 5 s or 1 000 messages | — |
| Consumer loop | blocking `Consume(ct)` on a `Thread` owned by its `BackgroundService` (hosting doc §2) | — |
| `GroupId` | `<service>.<consumer>`, stable — a rename resets the group's offsets | — |
| Shutdown | producer `Flush(TimeSpan.FromSeconds(10))`; consumer `Close()` before dispose | — |

- A transactional producer (`TransactionalId`) only for consume-transform-produce exactly-once pipelines;
  every other publish goes through the outbox. Partitions per topic ≥ the maximum consumer instances.

HARD RULE: Kafka producers set `EnableIdempotence = true`; consumers set `EnableAutoCommit = false` and
`EnableAutoOffsetStore = false`.
<!-- /IF -->
<!-- IF:dotnet.messaging=channels -->
- In-process: `Channel.CreateBounded<T>(new BoundedChannelOptions(capacity) { FullMode =
  BoundedChannelFullMode.Wait, SingleReader = …, SingleWriter = … })`, power-of-two capacity stated at the
  creation site (kit default 1 024); the consumer is a `BackgroundService` with one DI scope per item.
- Items die with the process: only best-effort work goes here; must-deliver work goes through the outbox.
- A request-path producer calls `TryWrite`; `false` maps to a `*_UNAVAILABLE` `Result` (503), never to an
  unbounded wait inside the request.
<!-- /IF -->

## 6. Jobs

| Work | Host it as |
|---|---|
| Per-instance housekeeping; a lost tick is harmless (cache refresh, sampling) | `PeriodicTimer` in a `BackgroundService` ([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §2) |
| Once per schedule across replicas; survives restarts; needs history or catch-up | a scheduler job in the registry |
| Follow-up of a committed state change | outbox → consumer, or the relay enqueues the job (transactions doc §4) |

Job registry — the rows below are the template's examples; replace them with the repository's jobs:

| Job id | Schedule (UTC) | Use case | Timeout | Retries | Period key |
|---|---|---|---|---|---|
| `outbox.purge-published` | hourly at :05 | delete published outbox rows older than 7 d | 5 min | next fire | fire hour |
| `inbox.purge-expired` | every 10 min | delete inbox rows past the dedup window | 2 min | next fire | fire time |
| `{{RESOURCES}}.reconcile` | daily 02:30 | reconcile `{{RESOURCES}}` with the external system | 30 min | 3 | fire date |

| Rule | Value |
|---|---|
| Registry | `Host/Jobs/JobRegistry.cs`: `static class JobIds` (`const string` `<area>.<action>`) + ONE `Register(...)` called from `Program.cs`; job classes `Host/Jobs/<Name>Job.cs` call one use case |
| Schedule | cron in UTC with the zone passed explicitly (`TimeZoneInfo.Utc`); a business-local schedule names its IANA zone in its row |
| Timeout | explicit, ≤ 50 % of the interval: the scheduler's token linked with `new CancellationTokenSource(timeout, time)` |
| Arguments | ids and scalars only, ≤ 5; never entities, secrets or personal data — they persist in the job store |
| Period | derived from the scheduled fire time, never from `GetUtcNow()` at start, so a late or repeated run covers the same period |
| Retries | explicit per job: Hangfire's default is 10 attempts, so every job sets `[AutomaticRetry(Attempts = n)]`; Quartz retries at the next fire, `RefireImmediately` is forbidden |
| Removal | a job dropped from the registry is deleted from the store in the same release (`RemoveIfExists`, `DeleteJob`) |
| Store schema | created by migrations; Hangfire `PrepareSchemaIfNecessary = false` |
| Metrics | histogram `jobs.run.duration` with tags `job`, `result`; alert when a job has no success for 2 × its interval |

| Scheduler | One run per job across replicas |
|---|---|
| Quartz | `[DisallowConcurrentExecution]` on every job class + clustered persistent store (`UseClustering()`) with > 1 replica |
| Hangfire | `[DisableConcurrentExecution(timeoutInSeconds)]` with the timeout ≥ the job timeout |
| TickerQ | built-in Redis lock coordination |
| Hand-rolled singleton work | `pg_try_advisory_xact_lock(<const>)` [`sp_getapplock`] inside the run's transaction; not granted → skip the tick |

<!-- IF:dotnet.jobs=quartz -->
- Quartz: `AddQuartz(JobRegistry.Register)`, `AddQuartzHostedService(o => o.WaitForJobsToComplete = true)`;
  cron triggers use `InTimeZone(TimeZoneInfo.Utc)` and `WithMisfireHandlingInstructionDoNothing()`
  (`FireAndProceed` only for must-run daily jobs); the period comes from `context.ScheduledFireTimeUtc`.
<!-- /IF -->
<!-- IF:dotnet.jobs=hangfire -->
- Hangfire: `JobRegistry.Register(IRecurringJobManager jobs)` calls `jobs.AddOrUpdate<TJob>(JobIds.X,
  j => j.RunAsync(CancellationToken.None), cron, new RecurringJobOptions { TimeZone = TimeZoneInfo.Utc })`;
  the `None` is a placeholder Hangfire replaces with its shutdown token.
<!-- /IF -->

HARD RULE: every recurring job — scheduler job or hand-rolled singleton worker — has a `JobIds` constant and
a registry row; scheduler calls (`AddOrUpdate`, `ScheduleJob`, `AddTrigger`) exist only in
`JobRegistry.Register`.

HARD RULE: a job run is idempotent for its period — rerunning the same fire time yields the same state; a lock
or `[DisallowConcurrentExecution]` never replaces that, because locks expire and runs overlap.

HARD RULE: job dashboards (Hangfire, TickerQ) answer only on the management port — matched on
`Connection.LocalPort`, never `RequireHost` — behind `RequireAuthorization(<operator policy>)`; an
anonymous or public dashboard is forbidden.

## Anti-patterns

- `_ = PublishAsync(`, `Task.Run(() => producer.Produce(` — publish through the outbox relay.
- `EnableAutoCommit = true`; `EnableIdempotence = false`; `new ProducerBuilder` per message.
- `catch (Exception) { }` or `catch { return; }` in a consumer — retry budget, then dead-letter.
- `AddConsumers(typeof(`, Wolverine conventional discovery left on — explicit registration.
- `AddOrUpdate(` outside `JobRegistry`; a `new PeriodicTimer(` business schedule without a registry row.
- `GetUtcNow()` as a job's period — the scheduled fire time.
- `RefireImmediately = true`; a Hangfire job class without `[AutomaticRetry(Attempts =`.
- `MapHangfireDashboard(` without `RequireAuthorization(`.
- `Channel.CreateUnbounded<` or `DropOldest` for work items — bounded, `FullMode = Wait`.

## Sources

- librdkafka configuration — https://github.com/confluentinc/librdkafka/blob/master/CONFIGURATION.md
- Confluent .NET client — https://docs.confluent.io/kafka-clients/dotnet/current/overview.html
- Wolverine durable messaging — https://wolverinefx.net/guide/durability/
- MassTransit v9 announcement — https://masstransit.massient.com/introduction/v9-announcement
- Massient license agreement — https://massient.com/license
- Quartz.NET — https://www.quartz-scheduler.net/
- Hangfire — https://www.hangfire.io/
- TickerQ — https://github.com/Arcenox-co/TickerQ
- Hosted services in ASP.NET Core — https://learn.microsoft.com/en-us/aspnet/core/fundamentals/host/hosted-services

See also: [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[standards/error-handling.md](standards/error-handling.md) ·
[build/dependencies-nuget.md](build/dependencies-nuget.md)

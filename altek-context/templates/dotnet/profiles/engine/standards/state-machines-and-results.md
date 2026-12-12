# State machines and results

The contract every stateful engine entity follows — one status enum and one transition table, a single
`TryTransition` gate, the owner rule, what a failed transition does and the event an applied one publishes —
plus the engine's registry of `Result` code prefixes. The `Result` type and the code format are owned by
[standards/error-handling.md](standards/error-handling.md); channel modes by
[standards/concurrency-and-channels.md](standards/concurrency-and-channels.md).

## 1. Machines in an engine

| Machine | States (template) | Single writer | Defined in |
|---|---|---|---|
| Engine lifecycle | `Cold → Restore → Replay → Reconcile → Armed → Live` | host lifecycle worker | [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §6 |
| Adapter session | `Disconnected → Connecting → Syncing → Live → Degraded` | the adapter; published as events | [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §7 |
| Domain entity (`Job` below) | its table (§2) | its state-owner stage | `Domain/<Entity>/`, this contract |
| Worker or strategy run | `Stopped → Starting → Running → Stopping → Stopped`, `Failed` | its manager stage | this contract |
| Halt flag | not a machine: a `Volatile` flag | the halt owner | [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §2 |

- A status with ≥ 3 values, or one that other components react to, is a machine and follows this contract;
  two `bool` fields that together encode a status (`IsRunning`, `IsFailed`) are a machine written wrong.
- Domain holds the enums, the table and the gate (the invariant); the owner stage in Application runs the
  machine ([architecture/architecture.md](architecture/architecture.md) §2).
<!-- IF:dotnet.trading -->
- Orders follow this contract: [domain/order-lifecycle.md](domain/order-lifecycle.md) (table, codes, races),
  [examples/order-state-machine.md](examples/order-state-machine.md) (reference code).
<!-- /IF -->

## 2. One enum, one table

```csharp
using static {{ROOT_NAMESPACE}}.Domain.Jobs.JobStatus;          // rows read like the doc table
using static {{ROOT_NAMESPACE}}.Domain.Jobs.JobTrigger;

namespace {{ROOT_NAMESPACE}}.Domain.Jobs;   // one type per file; EdgeKind, Edge in Domain/StateMachines/

public enum JobStatus : byte { Pending = 0, Submitted = 1, Running = 2, Completed = 3, Rejected = 4 }
public enum JobTrigger : byte { Submit = 0, Accepted = 1, Progressed = 2, Finished = 3, Refused = 4 }
public enum EdgeKind : byte { Apply = 1, Ignore = 2 }            // shared by every machine; 0 is invalid
public readonly record struct Edge<TStatus>(TStatus To, EdgeKind Kind) where TStatus : struct, Enum;
public static class JobTransitions                               // the ONLY place a pair is decided
{
    public static readonly FrozenDictionary<(JobStatus From, JobTrigger On), Edge<JobStatus>> Table =
        new Dictionary<(JobStatus, JobTrigger), Edge<JobStatus>>
        {
            [(Pending, Submit)] = new(Submitted, EdgeKind.Apply),
            [(Submitted, Accepted)] = new(Running, EdgeKind.Apply),
            [(Submitted, Finished)] = new(Completed, EdgeKind.Apply),    // outcome before the ack
            [(Submitted, Refused)] = new(Rejected, EdgeKind.Apply),
            [(Running, Progressed)] = new(Running, EdgeKind.Apply),
            [(Running, Finished)] = new(Completed, EdgeKind.Apply),
            [(Completed, Accepted)] = new(Completed, EdgeKind.Ignore),   // late ack: success, no event
        }.ToFrozenDictionary();                                          // absent pair = invalid transition
}
```

| Rule | Value |
|---|---|
| Row kinds | `Apply` (target; may equal the source, e.g. progress), `Ignore` (benign repeat: success, no change, no event), absent (invalid) |
| Triggers | name a fact or a decision (`Accepted`, `Submit`), never a target (`SetCompleted`) |
| Terminal states | no `Apply` row leaves them; a test asserts it |
| Out-of-order facts | every arrival order the counterparty allows has a row (`Submitted + Finished` before `Accepted`) |
| Build and mirror | `FrozenDictionary` built once at type initialization; value-tuple lookups allocate nothing; a domain doc showing the table changes in the same PR |
| Tests | the per-change cases of [quality/testing.md](quality/testing.md) §6, plus one `[Theory]` over every (status, trigger) pair of the enums asserting `Apply`/`Ignore`/invalid as the table says — a new enum member fails until classified |

HARD RULE: the transition table is the only place a (status, trigger) pair is decided; a `switch` or `if`
chain that picks a next status anywhere else is a defect.

## 3. The single gate

```csharp
public sealed class Job
{
    private static readonly Result s_invalid =                     // cached: a failure allocates nothing
        Result.Failure(Codes.JobInvalidTransition, "transition not allowed by JobTransitions");

    public JobId Id { get; }
    public JobStatus Status { get; private set; }                  // written only by TryTransition
    public int Version { get; private set; }                       // +1 per applied edge

    // Contract only. Apply: Status + Version change, `applied` set. Ignore: Success, null. Absent: s_invalid.
    public Result TryTransition(JobTrigger on, in Cause cause, out JobTransitioned? applied);
}

public readonly record struct Cause(long Seq, DateTimeOffset Ts);          // the event that fired the trigger
public readonly record struct JobTransitioned(JobId Id, JobStatus From, JobStatus To, JobTrigger On,
    int Version, long CauseSeq, DateTimeOffset Ts);
```

- The gate is deterministic: its result depends on (`Status`, trigger, cause) only; a time-based transition
  arrives as a `TimerFired` cause ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §4).
- Failures are cached instances with a constant `Reason` (entity id, `From` and trigger are log properties,
  §5) and `Result.Success()` is cached too, so the gate allocates on neither path.

HARD RULE: `Status` has exactly one writer, the entity's `TryTransition`; `Status =` outside it, a public
setter or a reflection-based assignment is a defect.

## 4. The owner rule

| Actor | May | May not |
|---|---|---|
| Ingress or egress adapter | parse a counterparty message into a fact event (`Accepted`, `Progressed(qty)`) | hold an entity, call `TryTransition`, name a target status |
| Other stages, evaluators, RPC handlers | send a command to the owner's channel | touch the entity or its table |
| Owner stage | map fact → trigger, call `TryTransition` from its ONE `Apply` method, queue the event | IO, clock reads, buffering or reordering facts |

- One call site per machine: `grep -rn "\.TryTransition(" src` prints one line per machine; an ArchUnitNET
  rule forbids calls from outside the owner namespace
  ([quality/testing-integration.md](quality/testing-integration.md) §5).
- An outbound action whose outcome returns as a fact leaves after the transition that expects it:
  `Pending → Submitted` is applied, then the submit command is emitted, so an instant outcome finds the
  entity ready; a failed send arrives as `Refused` (`Submitted → Rejected`).

HARD RULE: adapters and other stages emit facts; only the owner stage turns a fact into a trigger and calls
`TryTransition`.

## 5. A failed transition

- The owner logs it once at `Warning` through `[LoggerMessage]` with `Code`, entity id, `From` and trigger
  (event id from the subsystem range of [standards/logging.md](standards/logging.md) §3), increments
  `engine.transition.rejected` (tags `machine`, `trigger`) and returns the failure to its caller, which maps
  it at the boundary ([standards/error-handling.md](standards/error-handling.md) §6).
- An invalid transition never throws and is never retried: the same trigger fails again until another fact
  changes the state.

HARD RULE: a transition `Result` is never discarded; `_ = job.TryTransition(`, a bare statement call or a
failure that is neither logged nor returned fails review.

## 6. Transition events

- An `Apply` edge queues exactly one `<Entity>Transitioned` event (`From`, `To`, trigger, `Version`, the
  cause's `Seq` and `Ts` — no clock read) into the handler's `EmitBuffer`; the stage loop drains it after the
  handler returns, so publication always follows the state change
  ([architecture/hot-path.md](architecture/hot-path.md) §3).
- Transition events travel on `Wait` channels and are never dropped; `Ignore` rows and failures emit
  nothing ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §3).
- Consumers apply events per entity in `Version` order; a gap raises an alert and a resync from the owner's
  snapshot, never a guessed state.

HARD RULE: every applied edge publishes exactly one transition event, after the state change — no event
without a transition, no transition without an event.

## 7. Result code registry

Code format and suffixes: [standards/error-handling.md](standards/error-handling.md) §3. Engine prefixes:

| Prefix | Subsystem | Owner doc |
|---|---|---|
| `ENGINE_` | lifecycle, journal, sequencer (`ENGINE_NOT_LIVE`, `ENGINE_JOURNAL_GAP`) | [architecture/engine-pipeline.md](architecture/engine-pipeline.md) |
| `<ENTITY>_` (e.g. `JOB_`) | one per machine | this doc |
| `<ADAPTER>_` (e.g. `FEED_`) | one per external system: `*_UNAVAILABLE`, `*_INVALID` | the adapter's port doc |
| `VALIDATION_` | inbound payloads rejected at ingress | [standards/error-handling.md](standards/error-handling.md) |
<!-- IF:dotnet.trading -->
| `RISK_` · `OMS_` · `BROKER_` | pre-trade risk · orders · venues | [domain/pre-trade-risk.md](domain/pre-trade-risk.md) · [domain/order-lifecycle.md](domain/order-lifecycle.md) · [domain/execution-adapters.md](domain/execution-adapters.md) |
<!-- /IF -->

| Code every machine owns (`<P>` = its prefix, optionally qualified: `OMS_ORDER_NOT_FOUND`) | Returned when |
|---|---|
| `<P>_INVALID_TRANSITION` | the table has no row for (status, trigger) |
| `<P>_NOT_FOUND` | a trigger names an unknown entity id |
| `<P>_CONFLICT` | a known id arrives with a different payload, or a version check fails |
| `<P>_INTERNAL` | the stage loop converted a fault ([architecture/hot-path.md](architecture/hot-path.md) §3) |

HARD RULE: a new prefix enters this registry in the same PR as its `Codes` class; a reflection test over
every `Codes` class fails on an unregistered prefix, a value duplicated across the solution or a registered
prefix without a class.

## Anti-patterns

- `Status =` / `.Status = ` outside `TryTransition`; `public JobStatus Status { get; set; }`.
- `_ = job.TryTransition(`; `job.TryTransition(...);` as a bare statement.
- `switch (job.Status)` in a handler choosing the next status — a table row.
- An adapter event named after a status (`SetCompleted`, `StatusChanged(Completed)`) — name the fact.
- `throw new InvalidOperationException("Invalid transition` — the cached `*_INVALID_TRANSITION` result.
- `Result.Failure(Codes.JobInvalidTransition, $"` in the gate — constant `Reason`, data as log properties.
- A transition event published before `Status` changes, or by an adapter.
- `GetUtcNow(` inside `TryTransition` — the cause's `Ts`.

## Sources

- Fowler, The LMAX Architecture — https://martinfowler.com/articles/lmax.html
- Aeron Cluster tutorial (deterministic state machines) — https://github.com/aeron-io/aeron/wiki/Cluster-Tutorial
- FrozenDictionary — https://learn.microsoft.com/en-us/dotnet/api/system.collections.frozen.frozendictionary
- CsCheck (model-based testing) — https://github.com/AnthonyLloyd/CsCheck
- FsCheck stateful testing — https://fscheck.github.io/FsCheck/StatefulTestingNew.html
- ArchUnitNET — https://github.com/TNG/ArchUnitNET
- Milan Jovanović, Functional error handling with the Result pattern —
  https://www.milanjovanovic.tech/blog/functional-error-handling-in-dotnet-with-the-result-pattern

See also: [standards/error-handling.md](standards/error-handling.md) ·
[architecture/engine-pipeline.md](architecture/engine-pipeline.md) ·
[architecture/hot-path.md](architecture/hot-path.md) · [quality/testing.md](quality/testing.md) ·
[examples/result-and-options.md](examples/result-and-options.md)

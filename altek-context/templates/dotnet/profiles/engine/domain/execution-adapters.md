# Execution adapters

Governs the venue-facing ports of the trading engine (execution, market data, instruments), their live and
paper implementations, routing by (venue, mode), sessions, symbol mapping and the `BROKER_*` codes. NOT here:
order status and idempotency ([domain/order-lifecycle.md](domain/order-lifecycle.md)), pre-trade checks and
the kill switch ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)), channel modes and replay
([architecture/engine-pipeline.md](architecture/engine-pipeline.md)).

## 1. Ports

```csharp
namespace {{ROOT_NAMESPACE}}.Application.Ports;
public interface IExecutionPort                     // consumer: the OMS stage only
{
    VenueCapabilities Capabilities { get; }        // resend, cancel-on-disconnect, mass cancel, rate limit
    ValueTask<Result<RequestAck>> SubmitAsync(OrderSubmit order, CancellationToken ct);
    ValueTask<Result<RequestAck>> CancelAsync(OrderCancel cancel, CancellationToken ct);
    ValueTask<Result<RequestAck>> CancelAllAsync(VenueId venue, CancellationToken ct);
    ValueTask<Result> RequestStatusAsync(ClientOrderId id, CancellationToken ct); // answer: StatusReport
}
public readonly record struct RequestAck(ClientOrderId ClientOrderId, long EnqueuedTimestamp);
```

- `RequestAck` = queued for the wire (`EnqueuedTimestamp` = `Stopwatch.GetTimestamp()`); a full send queue
  returns `BROKER_UNAVAILABLE` at once; the venue's answer is an execution event (§3). `CancelAllAsync` (kill
  switch, end of day) uses venue mass cancel when `Capabilities` offers it, else one cancel per OMS-open order.
- Sibling venue ports: `IMarketDataSource` (feed stage) and `IInstrumentSource` (instrument loader), §6. Port
  signatures carry Domain values only ([architecture/architecture.md](architecture/architecture.md) §5);
  submit and cancel are hot-path terminals ([architecture/hot-path.md](architecture/hot-path.md)).

HARD RULE: every `IExecutionPort` method returns a completed `ValueTask`; it enqueues and never awaits IO.

## 2. Routing by (venue, mode)

| `ExecutionMode` | Bound port (DI key) | Prices and instruments |
|---|---|---|
| `Live` | `<Vendor>ExecutionPort` (`ExecutionKeys.<Venue>`; one port may serve several venues) | the venue's own feed and instrument source |
| `Paper` | `PaperExecutionPort` (`ExecutionKeys.Paper`), one instance for every venue | the same live feed and instruments |
| host started with `--replay` | `ReplayAdapter` ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §4) | the journal |

- `ExecutionRoute(VenueId, ExecutionMode)` = `Symbol.Venue` + the account's mode. Registration is keyed
  ([standards/dependency-injection.md](standards/dependency-injection.md) §4); `ExecutionResolver` builds a
  `FrozenDictionary<ExecutionRoute, IExecutionPort>` once at start-up — an unbound configured route stops
  start-up, a lookup miss returns `BROKER_ROUTE_NOT_FOUND`.

HARD RULE: behaviour never branches on `ExecutionMode` outside Host registration and the route table; per-mode
limits are keyed data ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)).

## 3. Execution events

| `ExecutionEventKind` | Carries (plus venue, client order id, `VenueTs`, `Ts`, `Marks`) | Emitted when |
|---|---|---|
| `Acknowledged` | venue order id | the venue accepted the order (REST response, FIX `150=0`) |
| `Filled` | venue exec id, last qty and price, cumulative qty, fee | each partial or full fill |
| `Rejected` | `BROKER_REJECTED`, venue reason text and raw venue code | the venue refused the order |
| `Cancelled` / `CancelRejected` | reason | the venue confirmed / refused a cancel, or cancelled unsolicited |
| `Expired` | reason | the venue ended the time in force (IOC/FOK remainder, GTD, end of day) |
| `StatusReport` | venue status, cumulative qty, venue order id | `Syncing`, status request, overdue ack |
| `AckOverdue` | `BROKER_ACK_TIMEOUT` | no venue answer within `AckTimeoutMs` |
| `SessionChanged` / `ReconcileCompleted` | from, to, reason / report count | §4 |
| `UnknownExecution` | raw venue ids | a message naming an unknown client order id or symbol |

- `Ts` = `timeProvider.GetUtcNow()` at receipt (stage time), `VenueTs` = venue time, `Marks.Ingress` = socket
  `Stopwatch.GetTimestamp()` for latency only ([standards/time-and-money.md](standards/time-and-money.md)).
- Events enter through the execution-event ingress channel (`Wait`), each venue message once, in arrival
  order; exec-id dedupe, monotonic fills and the ack-before-submit race are
  [domain/order-lifecycle.md](domain/order-lifecycle.md) rules.
- The OMS sets the client order id; the adapter sends it unchanged (FIX `ClOrdID` 11), also on every resend.
- `AckTimeoutMs` expiry (template default 5 000 ms, the venue REST attempt timeout) or a venue reject for a
  duplicate client order id: emit `AckOverdue` (timeout only), request the status, emit the `StatusReport`;
  never resubmit, never emit `Rejected`.

HARD RULE: an adapter never sets, stores or infers `OrderStatus`; it reports venue facts, the OMS decides.

HARD RULE: an execution message is never dropped; an unknown order id or symbol becomes `UnknownExecution`.

## 4. Sessions, reconnect and health

| State | Entered on | Submit / cancel | Readiness `venue:<id>` |
|---|---|---|---|
| `Disconnected` | start, close, logout, dead peer | `BROKER_UNAVAILABLE` | Unhealthy |
| `Connecting` | back-off elapsed; socket, TLS, logon | `BROKER_UNAVAILABLE` | Degraded |
| `Syncing` | logon accepted; reconcile, instruments, book snapshots | `BROKER_UNAVAILABLE` | Degraded |
| `Live` | `ReconcileCompleted`, heartbeats flowing, clock skew in bounds | accepted | Healthy |
| `Degraded` | 5 consecutive failed connects, skew out of bounds, venue ban | `BROKER_UNAVAILABLE` | Unhealthy |

| Concern | Rule |
|---|---|
| Ownership | the connection loop is the only writer (transition table per [standards/state-machines-and-results.md](standards/state-machines-and-results.md)); each transition emits `SessionChanged`, sets gauge `venue.session.state{venue}` and logs one line (ids 4000–4999, [standards/logging.md](standards/logging.md) §3) |
| Gating | the OMS gates on the journaled `SessionChanged`, never on a live read; readiness reads the cached state ([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §5) |
| Split venues | order entry + user-data stream, or two FIX sessions: `Live` only while every connection is `Live` |
| Back-off | `DecorrelatedJitter` 1 s → 30 s ([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §3); Error log after 3 consecutive failures, `Degraded` after 5; retries continue at the cap |
| `Syncing` | bulk open-orders query (REST) or `OrderMassStatusRequest` (FIX 35=AF, `ExecType=I` answers), then a status request per OMS-open order missing from the answer → `StatusReport`s, then `ReconcileCompleted`; budget in [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §6 |
| Disconnect | in-flight orders stay open until reconciled, never rejected or resubmitted by the adapter; venue cancel-on-disconnect is enabled wherever `Capabilities` offers it |
| Clock skew | measured and bounded per [standards/time-and-money.md](standards/time-and-money.md) §2; signed requests valid ≤ 5 000 ms |
| Lifetime cap | replacement connection opened 1 h before the venue cap (24 h on common crypto venues), resynced, switched, old one closed — within the venue's connection-rate limit |
| Throttle | per-session (per-connection) token bucket at 80 % of the venue's contractual order-rate limit; empty → `BROKER_RATE_LIMIT_EXCEEDED`, nothing sent; the per-account/strategy message limit is pre-trade-risk rule 10 ([domain/pre-trade-risk.md](domain/pre-trade-risk.md) §2) — neither replaces the other |
| WebSocket | `ClientWebSocket` `KeepAliveInterval` 20 s + `KeepAliveTimeout` 10 s (.NET 9+); no inbound frame for 60 s → reconnect; one receive + one send loop (sends through a channel); 64 KiB pooled buffers read to `EndOfMessage` |
| FIX | QuickFIX/n (version unverified): TestRequest after 1.2 × `HeartBtInt` of silence; `ReconnectInterval` 30 s, `LogonTimeout` 10 s, `PersistMessages=Y`, `ValidateLengthAndChecksum=Y`, `MaxLatency` ≤ 120 s; `ResetOnLogon=Y` only without ResendRequest |
| REST | timeouts and retries per [standards/resilience.md](standards/resilience.md) §3–§4; `Retry-After` on 429; an IP ban (418 on some venues) stops all REST for its duration and pages on-call; stop at 80 % of the usage-header limit |

HARD RULE: submit and cancel succeed only in `Live`; otherwise `BROKER_UNAVAILABLE` at once, nothing buffered.

HARD RULE: every connect and reconnect passes `Syncing` before `Live`.

## 5. Paper port

| Case | `PaperExecutionPort` (`{{ROOT_NAMESPACE}}.Adapters.Paper`) behaviour |
|---|---|
| Contract | the live one: same events, codes, throttle and instrument checks; `Syncing` answers from its own book; `Live` after start |
| Market | `Acknowledged`, then one full `Filled` at the symbol's last price |
| Limit, marketable on arrival (buy ≥ last, sell ≤ last) | `Acknowledged`, then one full fill at the last price |
| Limit, not marketable | `Acknowledged`; rests in the per-symbol paper book; full fill at the limit price on the first tick at or through it |
| Cancel | resting → `Cancelled`; filled or unknown → `CancelRejected` with `BROKER_ORDER_NOT_FOUND` |
| No last price; paper funds short | `Rejected` with `BROKER_REJECTED`, the cause in the reason |
| Prices, time | own `DropOldest` feed channel + the feed stage's read-only last-value cache; injected `TimeProvider`; no venue connection, credential or SDK (`Adapters.Paper` references Application and Domain only) |
| `PaperOptions` | validated on start: starting cash per account; entry/response delays (default 0 ms, set from measured live values); the six fault modes of [quality/testing-integration.md](quality/testing-integration.md) §2, refused in `Production` |
| Restart | resting book and balances rebuilt from the journaled paper events before `Syncing`; a restart test with a resting order asserts zero reconciliation breaks |

HARD RULE: the paper port implements exactly the live contract: no paper-only member, no OMS paper branch.

## 6. Market data, symbols and instruments

| Concern | Rule |
|---|---|
| Symbol | `readonly record struct Symbol(VenueId Venue, string Code)`, `Code` venue-native, built only by the adapter's mapper at ingress; Application and Domain never take a raw `string symbol` |
| Mapping | per venue a boot-built `FrozenDictionary<string, Symbol>` with a span lookup ([standards/memory-and-allocation.md](standards/memory-and-allocation.md) §8); side, type, time-in-force and status strings map in one `<Vendor>Mapping` class; an unmapped value is `BROKER_INTERNAL` + Error, never a default |
| Numbers | prices and quantities parse from UTF-8 bytes to `decimal`, never `double` ([standards/time-and-money.md](standards/time-and-money.md)) |
| Instruments | `InstrumentSpec` records ([domain/pre-trade-risk.md](domain/pre-trade-risk.md) §3) loaded at boot and every 24 h from the venue's reference endpoint with effective dates; enter the engine as a journaled `InstrumentsLoaded` event; no entry or not trading → `BROKER_SYMBOL_NOT_FOUND` |
| Unknown code | market-data message: dropped, `venue.messages.unknown{kind}` +1; execution message: `UnknownExecution` (§3) |
| Sequence | `seq > expected` → book `Invalid` and resync (snapshot + buffered deltas); `seq < expected` → ignored; venue checksums verified per update, mismatch → resubscribe |
| Crossed, stale | `bestBid ≥ bestAsk` → `Invalid` + resync; no update for `StaleAfter` (template default 5 s liquid, 60 s illiquid) → `Stale` |
| Book quality | `Valid` / `Stale` / `Invalid` rides on every tick; the risk chain decides what it blocks and owns tick, lot and notional rejects ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)) |
| No venue credentials | A simulated source implements the feed port, so the paper path runs end to end: anchored to a delayed real price, small mean-reverting steps, selected at Host registration, off by default in code. Every tick carries `source: "SIMULATED"`, and the API returns that as its data mode, never the live label. It may fill paper orders; it never satisfies a live-data gate and never fires a user price alert. Binding it next to a live route stops start-up |

## 7. `BROKER_*` codes and the venue catalog

| Code | Returned when | Submit class → order status | Caller |
|---|---|---|---|
| `BROKER_UNAVAILABLE` | session not `Live`, send queue full, breaker open, port stopping | not sent → `Rejected` | waits for `SessionChanged(Live)`; no auto-resubmit |
| `BROKER_RATE_LIMIT_EXCEEDED` | token bucket empty; venue 429 or ban | not sent or not accepted → `Rejected` | retries after refill or `Retry-After` |
| `BROKER_REJECTED` | the venue refused an order or cancel | not accepted → `Rejected` | a new intent gets a new client order id |
| `BROKER_ACK_TIMEOUT` | no venue answer within `AckTimeoutMs` | outcome unknown → `Unknown` | waits for the `StatusReport` |
| `BROKER_SYMBOL_NOT_FOUND` | symbol unmapped, no instrument entry, not trading | not sent → `Rejected` | none — configuration or venue data |
| `BROKER_ORDER_NOT_FOUND` | the venue does not know the order | — (cancel, status query) | reconciliation decides |
| `BROKER_ROUTE_NOT_FOUND` | no port registered for (venue, mode) | not sent → `Rejected` | none — configuration defect |
| `BROKER_INTERNAL` | unexpected adapter fault converted at the adapter boundary | not sent → `Rejected` (returned by `SubmitAsync`) | logged once, counted |

Members live in `Domain/Execution/Codes.cs` ([standards/error-handling.md](standards/error-handling.md) §3);
transport exceptions never cross a port.

<!-- GENERATOR: one row per registered port from discovery; keep the paper row; fill known deviations. -->
| Venue | Mode | Port (project) | Transport | Cancel-on-disconnect |
|---|---|---|---|---|
| `{{EXCHANGE}}` | `Live` | `<Vendor>ExecutionPort` (`{{ROOT_NAMESPACE}}.Adapters.<Vendor>`) | — | — |
| every venue | `Paper` | `PaperExecutionPort` (`{{ROOT_NAMESPACE}}.Adapters.Paper`) | in-process | n/a |

| Known deviation (rule violated today) | Location | Removal task / date |
|---|---|---|

A new venue ships one `{{ROOT_NAMESPACE}}.Adapters.<Vendor>` project (Application and Domain unchanged; a
capability they need becomes a typed port member listed here), `<Vendor>Options` validated on start, secret
NAMES only ([standards/configuration-and-options.md](standards/configuration-and-options.md)), a keyed
registration, a catalog row and a green `ExecutionPortContract<TPort>` suite shared with the fake and the
paper port (ack before fill, reject code, duplicate id → `StatusReport`, not `Live` → `BROKER_UNAVAILABLE`,
`Syncing`) on recorded fixtures with `FakeTimeProvider`. Integration and soak runs append Polly.Core 8.8.0
chaos last in each adapter pipeline, off in Production; `ChaosOptions` defaults per adapter
([standards/resilience.md](standards/resilience.md) §6): latency 0.05 at 50–500 ms, fault 0.02, outcome 0.02.

## Anti-patterns

- `.Status =` or `OrderStatus.` assigned inside `Adapters.*` — emit an execution event.
- `await` on `SendAsync(`, `PostAsync(` or a FIX send inside `SubmitAsync` — enqueue for the send loop.
- `_pending.Enqueue(order)` while disconnected — `BROKER_UNAVAILABLE`, nothing buffered.
- `Task.Delay(5000` or any constant delay in a reconnect loop — `DecorrelatedJitter` 1 s → 30 s.
- `new ClientWebSocket()` without `KeepAliveTimeout`; two tasks calling `SendAsync(` on one socket.
- A new client order id (`Guid.CreateVersion7()`) on a resend or after `AckOverdue` — status request.
- `continue;` past an unknown client order id in a receive loop — `UnknownExecution`.
- `string symbol` or `double price` in Application, Domain or a port — `Symbol`, `decimal`.
- `if (mode == ExecutionMode.Paper)` outside Host registration and the route table — bind another port.
- `GetRequiredKeyedService<IExecutionPort>(` per order — the frozen route table built at start-up.

## Sources

.NET — [ClientWebSocket](https://learn.microsoft.com/en-us/dotnet/api/system.net.websockets.clientwebsocket) · [KeepAliveTimeout](https://learn.microsoft.com/en-us/dotnet/api/system.net.websockets.clientwebsocketoptions.keepalivetimeout) · [.NET 9 networking (WebSocket keep-alive)](https://devblogs.microsoft.com/dotnet/dotnet-9-networking-improvements/) · [keyed services](https://learn.microsoft.com/en-us/dotnet/core/extensions/dependency-injection) · [Polly chaos](https://www.pollydocs.org/chaos/).
FIX — [QuickFIX/n configuration](https://quickfixengine.org/n/documentation/configuration.html) · [FIX 4.4 OrderMassStatusRequest (AF)](https://www.onixs.biz/fix-dictionary/4.4/msgType_AF_6570.html).
Venues — [Binance Spot REST API](https://github.com/binance/binance-spot-api-docs/blob/master/rest-api.md) · [Binance WebSocket streams](https://github.com/binance/binance-spot-api-docs/blob/master/web-socket-streams.md) · [Binance request security](https://developers.binance.com/docs/binance-spot-api-docs/rest-api/request-security) · [Binance symbol filters](https://developers.binance.com/docs/binance-spot-api-docs/filters) · [Kraken book checksum](https://docs.kraken.com/api/docs/guides/spot-ws-book-v2).
Other — [AWS backoff and jitter](https://aws.amazon.com/blogs/architecture/exponential-backoff-and-jitter/) · [17 CFR § 242.610 locked/crossed quotes](https://www.law.cornell.edu/cfr/text/17/242.610).

See also: [domain/order-lifecycle.md](domain/order-lifecycle.md) ·
[domain/pre-trade-risk.md](domain/pre-trade-risk.md) · [standards/resilience.md](standards/resilience.md) ·
[architecture/engine-pipeline.md](architecture/engine-pipeline.md) ·
[quality/testing-integration.md](quality/testing-integration.md)

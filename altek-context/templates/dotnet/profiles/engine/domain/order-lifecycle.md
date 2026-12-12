# Order lifecycle (OMS)

Governs the order management system of the trading engine: the `OrderStatus` set and transition table, the
submit race, idempotent client order ids, fill accounting, cancel rules and the `OMS_*` catalog. The
generic transition gate is owned by
[standards/state-machines-and-results.md](standards/state-machines-and-results.md), the checks every new
order passes by [domain/pre-trade-risk.md](domain/pre-trade-risk.md), the venue port and `BROKER_*` codes by
[domain/execution-adapters.md](domain/execution-adapters.md).

## 1. One owner, one path

```csharp
namespace {{ROOT_NAMESPACE}}.Application.Orders;

public interface IOrderService                          // the only entry point for order commands
{
    ValueTask<Result<OrderSnapshot>> SubmitAsync(OrderRequest request, CancellationToken cancellationToken);
    ValueTask<Result<OrderSnapshot>> CancelAsync(ClientOrderId id, CancellationToken cancellationToken);
}
```

`OrderRequest` is a `readonly record struct` of `ClientOrderId`, `Mode` (`Paper`/`Live`), `Account`,
`Symbol`, `Strategy?`, `Side`, `Type`, `TimeInForce`, `Quantity`, `LimitPrice?`, `AllowRepeat` and `Ts`
(stamped at ingress, [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §4). The id type is
`readonly record struct ClientOrderId(string Value)` in `Domain/Orders`; no port, event or snapshot carries a
bare `string` id.

| Step in the submit handler (OMS stage thread) | Stops with |
|---|---|
| 1 · look up `ClientOrderId` (§5) | the stored snapshot or `OMS_CLIENT_ID_CONFLICT` |
| 2 · run the risk chain ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)) | `Rejected`, recorded with the `RISK_*` code |
| 3 · assign `OrderId`, record `PendingNew`, commit risk counters | — |
| 4 · return the snapshot; the stage loop calls `IExecutionPort.SubmitAsync` once the command's journal record is flushed (Sync tier, [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §5) | §3 |

`OrderId` is a strictly increasing 64-bit value assigned by the OMS and restored from the snapshot; the
adapter maps it or the client id to the venue's id format.

HARD RULE: only the OMS transition gate writes `OrderStatus`, `CumQty`, `CumNotional` and the order table;
adapters, strategies, the risk chain and RPC handlers emit events or commands and never assign them.

## 2. Statuses and transitions

| `OrderStatus` | Value | FIX `OrdStatus(39)` | Meaning | Terminal |
|---|---|---|---|---|
| `PendingNew` | 0 | `A` | recorded; submit in flight, no ack yet | no |
| `New` | 1 | `0` | acknowledged; `VenueOrderId` stored | no |
| `PartiallyFilled` | 2 | `1` | `0 < CumQty < Quantity` | no |
| `Filled` | 3 | `2` | `CumQty == Quantity` | yes |
| `PendingCancel` | 4 | `6` | cancel sent, not yet confirmed | no |
| `Canceled` | 5 | `4` | cancel confirmed by the venue, or venue-initiated | yes |
| `Rejected` | 6 | `8` | refused by the chain (`RISK_*`) or the venue (`BROKER_*`) | yes |
| `Expired` | 7 | `C` | time in force ended (IOC/FOK remainder, GTD, end of day) | yes |
| `Unknown` | 8 | — | venue outcome unknown; reconciliation pending | no |

| From | Event | To |
|---|---|---|
| (none) | the chain accepts the request | `PendingNew` |
| (none) | the chain rejects the request | `Rejected` (`RISK_*`; the port is never called) |
| `PendingNew` | ack | `New` |
| `PendingNew`, `Unknown` | submit refused, order known not accepted (`Unknown`: a late venue reject, or the venue does not know the order) | `Rejected` (`BROKER_*`) |
| `PendingNew` | submit outcome unknown (ack overdue) | `Unknown` |
| `PendingNew`, `New`, `PartiallyFilled` | fill with `CumQty < Quantity` | `PartiallyFilled` |
| `PendingCancel`, `Unknown` | fill with `CumQty < Quantity` | unchanged (quantities update) |
| every non-terminal status, `Filled` | fill with `CumQty ≥ Quantity` | `Filled` (above `Quantity`: overfill, §4) |
| `PendingNew`, `New`, `PartiallyFilled` | cancel accepted by the OMS (§6) | `PendingCancel` |
| every non-terminal status | cancel confirmed (venue-initiated unless `PendingCancel`) | `Canceled` |
| `PendingCancel` | cancel rejected by the venue | `PartiallyFilled` if `CumQty > 0`, else `New` once acked, else `PendingNew` |
| every non-terminal status | venue expiry | `Expired` |
| `PendingNew`, `New`, `PartiallyFilled`, `PendingCancel` | venue session lost | `Unknown` |
| `Unknown` | status report "working", after its missing fills (§3) | `New` if `CumQty` = 0, else `PartiallyFilled` |

- A row whose target depends on the fact's data (cancel rejected, report "working") becomes one trigger per
  target, chosen by the owner from that data; a report of canceled, rejected or expired uses those rows.
- Ignore rows (success, no change, no event): an ack in every status after `PendingNew` except `Rejected`
  (it stores `VenueOrderId` only); session lost while `Unknown`; a refused cancel on `Filled`.
- Every other (status, event) pair returns `OMS_INVALID_TRANSITION`, is logged and triggers a status query;
  a report that differs from the local status is a break (§3). The table is the model of the model-based
  test ([quality/testing.md](quality/testing.md) §6).
- Modify = cancel plus a new order with a new client order id; a venue-native replace adds
  `PendingReplace`/`Replaced` rows here in the same PR.

## 3. Submit race

The port's `SubmitAsync` returns a `RequestAck` — queued for the wire, not the venue's answer
([domain/execution-adapters.md](domain/execution-adapters.md) §1); the venue's ack, fills, rejects and
expiries stream back as execution events, and a paper twin can fill before `SubmitAsync` returns.

| Rule | Value |
|---|---|
| Record first | `PendingNew` is recorded before the port call, never after it returns |
| Early events | fills, rejects, cancels and expiries are legal from `PendingNew` (§2): the venue may answer before the ack |
| Late results | an ack or cancel response arriving after a later status only stores ids; a status never moves back |
| Refused vs unknown | each `BROKER_*` failure carries its class ([domain/execution-adapters.md](domain/execution-adapters.md) §7): *not sent* or *not accepted* → `Rejected`, *outcome unknown* → `Unknown` |
| Reconciliation | an `Unknown` order is queried by client order id; its missing fills are applied first (§4), then the reported status (§2); venue state wins, the journal keeps intent |
| Unknown execution | an `UnknownExecution` event (venue message for no known order) never creates an order: `Error` log and a break on the session's account |
| Break | a mismatch the table cannot express (local `Filled`, venue `New`) is logged at `Error` and blocks the account (`RISK_RECONCILIATION_BREAK`) until an operator resolves it |

HARD RULE: the OMS records `PendingNew` before calling `IExecutionPort.SubmitAsync`, and a submit whose
outcome is unknown moves the order to `Unknown` — a timeout is never a reject.

## 4. Fills

A fill event carries `ClientOrderId`, `ExecId`, `LastQty`, `LastPx`, the venue's `CumQty` and `Ts`
([domain/execution-adapters.md](domain/execution-adapters.md)). Checks run in this order:

| Check | Outcome |
|---|---|
| `ExecId` already applied to the order | ignored; `orders.fill.duplicates` +1; no transition |
| no matching order, or `LastQty ≤ 0` | not applied; `OMS_FILL_INVALID`; reconciliation break |
| venue `CumQty` ≠ local `CumQty` + `LastQty` | not applied; `OMS_FILL_GAP`; reconciliation break until the order is reconciled |
| venue `CumQty` > `Quantity` | applied (the venue executed it); `OMS_OVERFILL` at `Critical`; kill-switch trigger |
| otherwise | `CumQty += LastQty`, `CumNotional += LastQty × LastPx`, transition per §2 |

- `LeavesQty = Quantity − CumQty` while working, 0 once terminal; `AvgPx = CumNotional / CumQty` in
  `decimal`, computed on read, never an incrementally re-rounded average (display rounding:
  [standards/time-and-money.md](standards/time-and-money.md)).
- Applied `ExecId`s belong to the order record in the journal and snapshot: replay and restart dedupe alike.

HARD RULE: a fill is applied at most once per `ExecId`, and `CumQty` never decreases.

## 5. Idempotent client order ids

| Situation | Outcome | Port submits |
|---|---|---|
| First request for the id | chain → `PendingNew` or `Rejected`, recorded under the id | 1 or 0 |
| Same id, every field except `Ts` equal | the stored snapshot in its current status; a `Rejected` keeps its code | 0 |
| Same id, any other field differs | `OMS_CLIENT_ID_CONFLICT` | 0 |
| Request ended in `OMS_INTERNAL`, or refused before the chain (`ENGINE_NOT_LIVE`) | nothing recorded; a retry is evaluated as new | 0 |

- The caller generates the id once per logical order (`Guid.CreateVersion7()`, ≤ 255 characters,
  [standards/resilience.md](standards/resilience.md) §3); a retry after a reject uses a new id.
- The id table lives in the journal and snapshot (engine-pipeline §5) and keeps every id ≥ 24 h and ≥ the
  venue's client-id uniqueness window; an id is never reused inside that window.

HARD RULE: a duplicate client order id never produces a second `IExecutionPort.SubmitAsync` call; it returns
the stored snapshot or `OMS_CLIENT_ID_CONFLICT`.

## 6. Cancel rules

| Status at `CancelAsync` | Outcome | Port cancels |
|---|---|---|
| `PendingNew`, `New`, `PartiallyFilled` | `PendingCancel`; snapshot returned | 1 |
| `PendingCancel` | current snapshot (idempotent) | 0 |
| `Filled`, `Canceled`, `Rejected`, `Expired` | `OMS_ORDER_NOT_CANCELLABLE` | 0 |
| `Unknown` | `OMS_ORDER_STATE_UNKNOWN` until reconciled; venue cancel-on-disconnect covers the gap | 0 |
| id not in the table | `OMS_ORDER_NOT_FOUND` | 0 |

HARD RULE: a cancel reduces risk — the risk chain never evaluates it and the kill switch never refuses it; a
terminal order never produces a port cancel.

## 7. Events and codes

Each applied transition emits exactly one `OrderTransitioned` (snapshot, previous status, trigger, code) on an
event channel that never drops
([standards/concurrency-and-channels.md](standards/concurrency-and-channels.md)); a completed order emits
its latency record ([standards/latency-measurement.md](standards/latency-measurement.md)).

| Code (`Domain/Orders/Codes.cs`) | Returned when |
|---|---|
| `OMS_INVALID_TRANSITION` | the event has no row for the current status (§2) |
| `OMS_CLIENT_ID_CONFLICT` | a known client order id arrives with different fields |
| `OMS_ORDER_NOT_FOUND` | cancel or query for an id the table does not hold |
| `OMS_ORDER_NOT_CANCELLABLE` | cancel of a terminal order |
| `OMS_ORDER_STATE_UNKNOWN` | a command on an `Unknown` order before reconciliation |
| `OMS_FILL_INVALID` | a fill with `LastQty ≤ 0` or without a matching order |
| `OMS_FILL_GAP` | venue `CumQty` ≠ local `CumQty` + `LastQty` |
| `OMS_OVERFILL` | venue `CumQty` > `Quantity` |
| `OMS_INTERNAL` | an exception converted by the stage loop ([architecture/hot-path.md](architecture/hot-path.md) §3) |

Tests beyond [quality/testing.md](quality/testing.md) §6: fill before ack (`PendingNew → Filled`; the late
ack stores `VenueOrderId` only) · submit timeout → `Unknown` → reconciled status · conflicting duplicate
with the port `Received(1)` · duplicate `ExecId` · cancel racing a completing fill ends `Filled`.

## Anti-patterns

- `order.Status =`, `with { Status =` outside the OMS gate — emit an event; the OMS transitions.
- `_ = order.TryTransition(` (a discarded result) — log and return `OMS_INVALID_TRANSITION`.
- `await port.SubmitAsync(` before `PendingNew` is recorded — record first, then submit.
- A submit timeout or `DEADLINE_EXCEEDED` mapped to `Rejected` — `Unknown`, then reconciliation.
- A duplicate id answered with an error or submitted again; a retry reusing a rejected id — §5.
- `AvgPx = (AvgPx * oldQty + px * qty) / newQty` — `CumNotional / CumQty`.
- `CumQty = fill.CumQty` without the `ExecId` and gap checks — the §4 order.
- A cancel passed through the risk chain or refused under the kill switch — cancels always flow.
- `string clientOrderId`, `Dictionary<string, Order>` in the OMS or a port — the `ClientOrderId` type.

## Sources

- OnixS FIX 4.4 Appendix D, order state change matrices — https://www.onixs.biz/fix-dictionary/4.4/app_d.html · OnixS, Inside the FIX session layer — https://www.onixs.biz/insights/inside-the-fix-session-layer
- OnixS FIX 4.4 OrderMassStatusRequest (AF) — https://www.onixs.biz/fix-dictionary/4.4/msgType_AF_6570.html · NautilusTrader, Orders — https://nautilustrader.io/docs/latest/concepts/orders/
- Stripe, Idempotent requests — https://docs.stripe.com/api/idempotent_requests · IETF Idempotency-Key header draft — https://datatracker.ietf.org/doc/html/draft-ietf-httpapi-idempotency-key-header
- Binance Spot REST API — https://github.com/binance/binance-spot-api-docs/blob/master/rest-api.md · M. Fowler, The LMAX Architecture — https://martinfowler.com/articles/lmax.html

See also: [domain/pre-trade-risk.md](domain/pre-trade-risk.md) ·
[domain/execution-adapters.md](domain/execution-adapters.md) ·
[examples/order-state-machine.md](examples/order-state-machine.md) ·
[standards/state-machines-and-results.md](standards/state-machines-and-results.md) ·
[architecture/engine-pipeline.md](architecture/engine-pipeline.md)

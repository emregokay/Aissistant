# Order Lifecycle

The OMS of {{PROJECT_NAME}}: states, FIX mapping, ids and attribution, idempotency, fills, cancel/replace,
session loss, `OMS_*` codes. NOT here: risk checks ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)),
sessions and their codes ([standards/protocols-and-sessions.md](standards/protocols-and-sessions.md)),
price and quantity types ([standards/numerics-and-time.md](standards/numerics-and-time.md)).

## 1. One owner, one path

The OMS is the only entry for new, cancel and replace requests
([architecture/trading-architecture.md](architecture/trading-architecture.md) §1). It runs on the engine
thread — no I/O, no clock read, no allocation after init: the order and client-id tables are pools sized at
init. `OrderRequest` is one trivially copyable value of ≤ 64 B — one cache line, one `orders.<venue>` slot:
ids, venue, instrument, side, `OrdType`, `TimeInForce`, quantity, price; never the client order id (§4).

| `submit` step | Stops with |
|---|---|
| 1 · form the client order id from the calling source and its counter, then look it up (§4) | the existing order, or `OMS_CLIENT_ID_CONFLICT` |
| 2 · static checks: tick and lot from the instrument reference data, time in force against the venue's `tif_mask` | `OMS_PRICE_NOT_ON_TICK`, `OMS_QTY_NOT_LOT_MULTIPLE`, `OMS_TIF_UNSUPPORTED`; nothing recorded |
| 3 · a free slot in `orders.<venue>` and in the order table | `OMS_EGRESS_FULL`, `OMS_ORDER_TABLE_FULL`; nothing recorded |
| 4 · take the order slot, assign `OrderId` and the venue request id, write the record as `kPendingNew` | — |
| 5 · call the risk chain ([domain/pre-trade-risk.md](domain/pre-trade-risk.md) §1): approved → the chain pushes the request into `orders.<venue>`; denied → the record becomes `kDenied` | the `RISK_*` code; nothing sent |

| Call | C++: `app::oms::Oms` member, `[[nodiscard]] … noexcept` | C: `APP_NODISCARD oms_status_t` |
|---|---|---|
| submit | `app::expected<OrderId, app::ErrorCode> submit(std::uint16_t source_id, std::uint64_t counter, const OrderRequest& req)` | `oms_submit(oms_t* oms, uint16_t source_id, uint64_t counter, const order_request_t* req, oms_order_id_t* out)` |
| cancel | `app::expected<void, app::ErrorCode> cancel(OrderId id)` | `oms_cancel(oms_t* oms, oms_order_id_t id)` |
| replace | `app::expected<void, app::ErrorCode> replace(OrderId id, const Amend& amend)` | `oms_replace(oms_t* oms, oms_order_id_t id, const oms_amend_t* amend)` |
| apply | `app::expected<void, app::ErrorCode> apply(const VenueEvent& ev)` — §3 | `oms_apply(oms_t* oms, const venue_event_t* ev)` |

| Enum (`app::ports`, `std::uint8_t`, defined here only; C `ORD_TYPE_*`, `TIF_*`) | Values — FIX code: meaning |
|---|---|
| `OrdType` — `OrdType(40)` | `kLimit` — `2`: executes at `px` or better · `kMarket` — `1`: executes at the prices available; `px` carries the protection limit the price collar checks (kit rule) |
| `TimeInForce` — `TimeInForce(59)` | `kDay` — `0`: ends with the venue's trading day (`kExpired`) · `kGtc` — `1`: works across sessions until filled or canceled · `kIoc` — `3`: executes at once, the rest is canceled · `kFok` — `4`: executes in full at once or is canceled |

HARD RULE: only the OMS writes order state — `OrderState`, `PendingOp`, `cum_qty`, `leaves_qty`, the order
table and the id maps; gateways, strategies, the risk chain and `ctl` handlers emit requests or events.

HARD RULE: the OMS writes the order record before it calls the risk chain, and an unknown outcome moves the
order to `kUnknown` — a timeout or a lost session is never a reject.

## 2. States and the FIX mapping

| `OrderState` (C `OMS_STATE_*`) | `OrdStatus(39)` | Terminal | Meaning |
|---|---|---|---|
| `kPendingNew` | `A` Pending New | no | approved by the risk chain and handed to the gateway; no venue ack yet |
| `kDenied` | `8` Rejected | yes | denied by the risk chain (`RISK_*`); never sent |
| `kNew` | `0` New | no | acknowledged; the venue order id `OrderID(37)` stored |
| `kPartiallyFilled` | `1` Partially Filled | no | `0 < cum_qty < order_qty` |
| `kFilled` | `2` Filled | yes | `cum_qty == order_qty` |
| `kDoneForDay` | `3` Done for Day | no | no more fills this session; a multi-day order resumes in the next one |
| `kCanceled` | `4` Canceled | yes | by request or by the venue, cause recorded (§3) |
| `kSuspended` | `9` Suspended | no | suspended by the venue |
| `kRejected` | `8` Rejected | yes | rejected by the venue (`VENUE_*`) |
| `kExpired` | `C` Expired | yes | time in force ended |
| `kUnknown` | — | no | internal only: outcome unknown until reconciled (§7) |

`PendingOp` overlays the state while a request is outstanding (`kCancel` reports `6` Pending Cancel,
`kReplace` `E` Pending Replace). Concurrent statuses report by the FIX Appendix D precedence 12 Pending
Cancel > 11 Pending Replace > 10 Done for Day > 8 Filled > 7 Stopped > 6 Suspended > 5 Canceled, Expired >
4 Partially Filled > 2 New, Pending New, Rejected; the Suspended and Expired ranks are template defaults.

HARD RULE: the reported `OrdStatus` follows this precedence, never "latest event wins", and `Replaced (5)`
(FIX 4.2 only) is never emitted.

## 3. Events and transitions

The `{{ORDER_PROTOCOL}}` gateway maps each venue message to a `VenueEvent`; the OMS looks up (state, event):

| From | Event (`ExecType(150)`) | To |
|---|---|---|
| — | `submit` step 5: approved / denied | `kPendingNew` / `kDenied` (`RISK_*`) |
| `kPendingNew` | `ack` (`0`) / `rejected` (`8`) | `kNew` / `kRejected` (`VENUE_*`) |
| `kPendingNew` · a state with an overlay | `local_reject` (`kLocalReject`: nothing left the host — `VENUE_FIELD_RANGE`, `SESSION_NOT_ESTABLISHED`, `SESSION_STORE_FAILED`) of the new order · of the outstanding cancel or replace | `kRejected` with that code · state kept, overlay cleared (as a `35=9`) |
| `kPendingNew`, `kNew`, `kPartiallyFilled` | `fill` (`F`; FIX 4.2 `1`, `2`) | `kPartiallyFilled` or `kFilled` by `cum_qty` (§5) |
| `kNew`, `kPartiallyFilled` | `replaced` (`5`) | `kNew`, `kPartiallyFilled` or `kFilled` under the new quantity |
| `kNew`, `kPartiallyFilled` | `done_for_day` (`3`) / `suspended` (`9`) | `kDoneForDay` / `kSuspended` |
| `kDoneForDay`, `kSuspended` | `restated` (`D`) to working, or `ack` (`0`) | `kNew` or `kPartiallyFilled` |
| every non-terminal state | `canceled` (`4`) / `expired` (`C`) / `unknown` (from the gateway: session lost, ack overdue; from §5: a fill gap) | `kCanceled` / `kExpired` / `kUnknown` |
| `kUnknown` | `fill`, then `status` (`I`) | quantities first, then the state the venue reports |
| overlay set | `cancel_rejected` / `replace_rejected` (`35=9`, `CxlRejResponseTo(434)` `1` / `2`) | state kept |
| any | `pending` (`A`, `6`, `E`) | ids stored, no transition |
| any | `bust` (`H`, `G`) | unchanged; `OMS_TRADE_BUST`, the account blocked until an operator reconciles (kit rule) |

- `canceled`, `replaced` and both rejects clear the overlay; a `fill` under an overlay updates the state and
  leaves the overlay until its answer arrives. A late `ack`, `pending` or `replaced` stores ids only.
- An unsolicited `canceled` or `restated` keeps the cause the gateway mapped: cancel on disconnect, venue
  kill `378=106`, end of day ([standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) §3).
- Each `submit` outcome and applied transition emits one `OrderEvent` (order id, old and new state, event,
  code, sequence number) into `out`; the first venue response, a `local_reject` or `kDenied` closes the order's
  latency record ([standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md) §4).

HARD RULE: a (state, event) pair missing from the table returns `OMS_INVALID_TRANSITION`, is logged with the
order id and alerted, and changes nothing — states never move back.

## 4. Ids, attribution and idempotency

| Id | Form | Assigned by | Rule |
|---|---|---|---|
| `OrderId` | `uint64_t`, 0 invalid | the OMS: strictly increasing, never reset, restored from snapshot + journal | key of every event, log line and latency record |
| client order id | `uint64_t`, 0 invalid: `source_id << 48 \| counter` | the OMS inside `submit`, from the calling source (a strategy or a `ctl` source: console, order API; paper and sim have their own) and the counter that source gives each logical order — a retry repeats it | idempotency key (below), deduplicated inside `submit`; kept in the order record and the client-id table, never a member of `OrderRequest` |
| venue request id | FIX `ClOrdID(11)` string; Coinbase lowercase UUIDv4 (8-4-4-4-12); OUCH `UserRefNum` `uint32`, day-unique, strictly increasing per port from 1 | the OMS, deterministic from the journal; the gateway formats and parses it | new for every new, cancel and replace request; both directions of the map live in the snapshot, so replay and a promoted follower resolve venue messages like the leader |
| venue order id | FIX `OrderID(37)` or the venue form | the venue, in the ack | status queries, drop-copy matching |
| execution id | FIX `ExecID(17)` | the venue, per execution | fill dedupe (§5) |
| attribution | `algo_id`, `trader_id`, `desk_id` (`uint16_t`) and `account_id` (`uint32_t`: the client, or the firm's own account for proprietary flow); dense ids from reference data, 0 = missing | the caller | fixed for the order's life (a replace keeps them); they scope the kill and attribute the order (RTS 6 Art. 12, [standards/regulatory-map.md](standards/regulatory-map.md)); a 0 is denied `RISK_ATTRIBUTION_MISSING` ([domain/pre-trade-risk.md](domain/pre-trade-risk.md) §2) |

- A known client order id with equal fields returns the existing `OrderId` and state (a `kDenied` keeps its
  code; a step 2–3 stop recorded nothing, so its retry is new); a differing field returns
  `OMS_CLIENT_ID_CONFLICT`; neither sends anything. The client-id table lives in the snapshot and keeps every
  id for ≥ the trading day and ≥ the venue's client-id uniqueness window.

HARD RULE: a duplicate client order id never produces a second venue request.

## 5. Fills

A `fill` carries `exec_id`, `last_qty`, `last_px`, `cum_qty` and `leaves_qty`; the checks run top to bottom:

| Check | Outcome |
|---|---|
| no order matches the venue ids | not applied; `OMS_UNKNOWN_EXECUTION`; reconciliation break — never creates an order |
| `exec_id` already applied to the order — `PossDupFlag(43)=Y` and `PossResend(97)=Y` messages included (applied ids are part of the order record and the snapshot) | ignored; duplicate counter + 1 |
| `last_qty ≤ 0` | not applied; `OMS_FILL_INVALID`; reconciliation break |
| venue `cum_qty` ≠ local `cum_qty` + `last_qty` | quantities not applied; the order moves to `kUnknown` (`OMS_FILL_GAP`, alerted) and a status query resolves it (§3, §7) |
| venue `cum_qty` > `order_qty` | applied — the venue executed it; `OMS_OVERFILL` critical alert ([domain/pre-trade-risk.md](domain/pre-trade-risk.md) decides the kill) |
| otherwise | `cum_qty += last_qty`, `cum_notional += last_qty × last_px` in 128-bit ([standards/numerics-and-time.md](standards/numerics-and-time.md)); transition per §3 |

- `leaves_qty = order_qty − cum_qty` while working, 0 once terminal; the average price is `cum_notional /
  cum_qty` on read, never a running re-rounded average.

HARD RULE: a fill is applied at most once per `exec_id`, and `cum_qty` never decreases — a bust goes through
reconciliation, not through `apply`.

## 6. Cancel and replace

| State at the request | `cancel` | `replace` |
|---|---|---|
| `kNew`, `kPartiallyFilled` | overlay `kCancel`, sent | overlay `kReplace`, sent |
| `kPendingNew` (not acknowledged), `kDoneForDay`, `kSuspended` | overlay `kCancel`, sent | `OMS_ORDER_NOT_REPLACEABLE` |
| overlay `kCancel` | current state, nothing sent (idempotent) | `OMS_REQUEST_PENDING` |
| overlay `kReplace` | queued, sent when the replace is answered | `OMS_REQUEST_PENDING` |
| terminal | `OMS_ORDER_NOT_CANCELLABLE` | `OMS_ORDER_NOT_REPLACEABLE` |
| `kUnknown` | `OMS_ORDER_STATE_UNKNOWN`; venue cancel-on-disconnect covers the gap | `OMS_ORDER_STATE_UNKNOWN` |

- `OrigClOrdID(41)` names the last accepted id, not a pending one; one open request per order (kit rule).
- Replace quantity follows the capability `qty_is_total` (OUCH counts executed shares: 500 ordered, 100
  filled, replace to 500 leaves 400); a total ≤ `cum_qty` is `OMS_REPLACE_QTY_INVALID`. A size cut uses the
  venue's priority-keeping form (OUCH: cancel to the new size); a price change or size increase replaces.
- Both requests reach the gateway only through the risk chain: a replace is checked as the order it would
  become; a cancel skips the limit checks, uses its own throttle bucket and passes an active kill
  ([domain/pre-trade-risk.md](domain/pre-trade-risk.md) §1, §3).

## 7. Session loss and reconciliation

- `unknown` for a venue moves its open orders to `kUnknown`; new orders to that venue return
  `OMS_VENUE_RECONCILING` until each is resolved by an order-status reply or the drop copy — missing fills
  first, then the reported state. A report the table cannot express (local `kFilled`, venue working) is a
  break: logged, the account blocked for new orders until an operator resolves it (runbooks:
  [operations/trading-operations.md](operations/trading-operations.md) §6).

## 8. Code catalog (`OMS_*`, block 2000–2999)

Numbering and spelling: [standards/error-handling.md](standards/error-handling.md).

| Code | Name — returned when | Code | Name — returned when |
|---|---|---|---|
| 2001 | `OMS_INVALID_TRANSITION` — (state, event) without a row in §3 | 2011 | `OMS_ORDER_TABLE_FULL` — no free order or client-id slot |
| 2002 | `OMS_CLIENT_ID_CONFLICT` — known client order id, different fields | 2012 | `OMS_TIF_UNSUPPORTED` — time in force outside the venue capability |
| 2003 | `OMS_ORDER_NOT_FOUND` — cancel, replace or query for an unknown id | 2013 | `OMS_PRICE_NOT_ON_TICK` — price not a multiple of the tick |
| 2004 | `OMS_ORDER_NOT_CANCELLABLE` — cancel of a terminal order | 2014 | `OMS_QTY_NOT_LOT_MULTIPLE` — quantity not a multiple of the lot |
| 2005 | `OMS_ORDER_NOT_REPLACEABLE` — replace of a terminal, unacknowledged, done-for-day or suspended order | 2015 | `OMS_FILL_INVALID` — `last_qty ≤ 0` |
| 2006 | `OMS_REQUEST_PENDING` — replace while a request is outstanding | 2016 | `OMS_FILL_GAP` — venue `cum_qty` ≠ local `cum_qty` + `last_qty` |
| 2007 | `OMS_REPLACE_QTY_INVALID` — replace to a total ≤ `cum_qty` | 2017 | `OMS_OVERFILL` — venue `cum_qty` > `order_qty` |
| 2008 | `OMS_ORDER_STATE_UNKNOWN` — cancel or replace of a `kUnknown` order | 2018 | `OMS_UNKNOWN_EXECUTION` — venue message for no known order |
| 2009 | `OMS_VENUE_RECONCILING` — new order to a venue under reconciliation | 2019 | `OMS_TRADE_BUST` — trade cancel or correction (`150=H` / `G`) |
| 2010 | `OMS_EGRESS_FULL` — no free slot in `orders.<venue>` | | |

The §3 table drives a table-based transition test ([quality/testing.md](quality/testing.md)): fill before
ack, risk denial, cancel racing the last fill, duplicate `exec_id`, both `qty_is_total` values, session loss.

## Anti-patterns

- `order.state =`, `o->state =` outside `libs/oms/` — emit a `VenueEvent`; the OMS applies it.
- `static_cast<void>(oms.apply(` — log and alert `OMS_INVALID_TRANSITION`.
- A risk-chain call before the order record exists; a push around the chain — record, then call the chain.
- An ack timeout, a lost session or a fill gap mapped to `kRejected` — `kUnknown`, then reconciliation.
- `cum_qty = ev.cum_qty`, or a dedupe on `PossDupFlag` alone — run the §5 checks keyed by `exec_id`.
- `avg_px = (avg_px * old_qty + px * qty) / new_qty` — `cum_notional / cum_qty`.
- `round(px / tick) * tick` inside the OMS — reject with `OMS_PRICE_NOT_ON_TICK`.
- `std::string` client order ids in ring messages, or attribution ids patched after submit — fixed values.

## Sources

- OnixS FIX 4.4 Appendix D — https://www.onixs.biz/fix-dictionary/4.4/app_d.html · FIX 5.0 SP2 Appendix D — https://www.onixs.biz/fix-dictionary/5.0.SP2/app_d.html · B2BITS, FIX 4.2 Appendix D — https://www.b2bits.com/fixopaedia/appendices/fix_42_appendix_d.html · InfoReach, OrdStatus(39) — https://www.inforeachinc.com/fix-dictionary/fix_4_4_fields_ordstatus · OnixS, Inside the FIX session layer — https://www.onixs.biz/insights/inside-the-fix-session-layer · NautilusTrader, Orders — https://nautilustrader.io/docs/latest/concepts/orders/
- Nasdaq OUCH 5.0 — https://nasdaqtrader.com/content/technicalsupport/specifications/TradingProducts/Ouch5.0.pdf · Coinbase Exchange FIX order entry — https://docs.cdp.coinbase.com/exchange/fix-api/order-entry-messages/order-entry-messages5 · CME Cancel on Disconnect — https://cmegroupclientsite.atlassian.net/wiki/display/EPICSANDBOX/Cancel+on+Disconnect · CME Kill Switch — https://cmegroupclientsite.atlassian.net/wiki/spaces/EPICSANDBOX/pages/457088324/Kill+Switch · Delegated Regulation (EU) 2017/589 (RTS 6) — https://eur-lex.europa.eu/eli/reg_del/2017/589/oj/eng

See also: [domain/pre-trade-risk.md](domain/pre-trade-risk.md) ·
[standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) ·
[architecture/trading-architecture.md](architecture/trading-architecture.md) ·
[examples/order-state-machine.md](examples/order-state-machine.md)

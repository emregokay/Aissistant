# Pre-trade Risk

The chain every order crosses before it reaches a venue: its place in the order path, the limit catalog and
`RISK_*` codes, throttles, self-trade prevention, the kill switch, limit changes and overrides. Order states
belong to [domain/order-lifecycle.md](domain/order-lifecycle.md); the control → regulation matrix to
[standards/regulatory-map.md](standards/regulatory-map.md).

## 1. The only path to a venue

Order path ([architecture/trading-architecture.md](architecture/trading-architecture.md)): strategy → OMS →
risk chain → gateway. Operator orders, the paper twin and replay take it too; `live` and `paper` keep separate
limit sets.

HARD RULE: the risk chain is the only object bound to the `gateway` port — the composition root passes the
port to `risk::Chain` / `risk_create()` alone, and in C++ `send` accepts only an `ApprovedOrder`, which only
`risk::Chain` can construct. No strategy, OMS, tool or operator path reaches a gateway around it.

- The chain runs on the business thread, is `noexcept`, allocates nothing and reads only in-memory state;
  budget: [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md), code
  rules: [standards/hot-path-discipline.md](standards/hot-path-discipline.md).
- The first reject ends the chain; the OMS records the order as denied with that code, `Error.detail` =
  limit-row id ([standards/error-handling.md](standards/error-handling.md)). Windows and buckets advance
  on journaled event time, never a clock read ([standards/time-and-clocks.md](standards/time-and-clocks.md)).
- Cancels skip the limit checks and use their own bucket (§3); a replace is checked as the order it would
  become; while a kill is active only cancels leave the engine.

HARD RULE: the chain fails closed — a check that cannot evaluate (no reference price, book not `kValid`,
no limit row, unknown account) rejects; nothing is approved by default.

<!-- IF:lowlevel.language=cpp -->
```cpp
// <app/ports/gateway.hpp> holds the token, <app/risk/chain.hpp> the chain — contracts only
namespace app::risk { template <class Gateway> class Chain; }
namespace app::ports {
class ApprovedOrder {  // proof of approval: the gateway port's send() accepts nothing else
 public:
  [[nodiscard]] const OrderRequest& order() const noexcept { return order_; }
 private:
  template <class Gateway> friend class risk::Chain;
  explicit ApprovedOrder(const OrderRequest& order) noexcept : order_(order) {}
  OrderRequest order_;  // value copy, at most one cache line
};
}  // namespace app::ports
namespace app::risk {
template <class Gateway> class Chain {  // the only object bound to the gateway
  static_assert(ports::GatewayPort<Gateway>);
 public:
  Chain(Gateway& gateway, const LimitTable& limits) noexcept;
  [[nodiscard]] expected<void, Error> submit(const OrderRequest& request) noexcept;
  void on_event(const RiskEvent& event) noexcept;  // fill, cancel ack, limit change, kill, reset
};
}  // namespace app::risk
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* <app/risk/risk_chain.h> — the composition root passes the gateway port to risk_create() only */
typedef struct risk_chain risk_chain_t;
typedef uint16_t risk_status_t; /* 0 = approved and handed to the gateway, else the rejecting code */
APP_NODISCARD risk_status_t risk_create(const risk_cfg_t* cfg, gateway_port_t gw, risk_chain_t** out);
APP_NODISCARD risk_status_t risk_submit(risk_chain_t* chain, const order_request_t* request);
void risk_on_event(risk_chain_t* chain, const risk_event_t* event); /* fill, limit, kill, reset */
```
<!-- /IF -->

## 2. Limit catalog and `RISK_*` codes

Rows in evaluation order; codes use the `RISK_` block 1000–1999 of
[standards/error-handling.md](standards/error-handling.md) (C++ enumerators spell them `kRiskPriceCollar`).

| # | Control | Rejects when | Keyed by | Code |
|---|---|---|---|---|
| 1 | Kill switch | a scope the order carries is killed (§5) | firm, desk, trader, strategy, account, venue | `RISK_KILL_SWITCH_ACTIVE` 1001 |
| 2 | Strategy disabled | the repeated-execution throttle disabled the strategy (§3) | strategy | `RISK_STRATEGY_DISABLED` 1002 |
| 3 | Attribution | `algo_id`, `trader_id`, `desk_id` or `account_id` is 0 | order | `RISK_ATTRIBUTION_MISSING` 1003 |
| 4 | Restricted | instrument on the restricted list, or trader not authorised for the account | instrument, trader | `RISK_RESTRICTED` 1004 |
| 5 | Limit row | no complete limit row exists | instrument × account | `RISK_LIMITS_MISSING` 1005 |
| 6 | Reference price | none, book not `kValid` ([domain/market-data.md](domain/market-data.md)), or older than `ref_max_age_ms` | instrument | `RISK_REF_PRICE_STALE` 1006 |
| 7 | Price collar | `abs(px − ref) > band` | instrument | `RISK_PRICE_COLLAR` 1007 |
| 8 | Collar window | `abs(px − ref_w) > band`, `ref_w` = reference 10 s of event time earlier (kit default) | instrument | `RISK_PRICE_COLLAR_WINDOW` 1008 |
| 9 | Max order volume | `qty > max_order_qty` | instrument × account | `RISK_MAX_ORDER_QTY` 1009 |
| 10 | Max order value | `px × qty > max_order_value` | instrument × account | `RISK_MAX_ORDER_VALUE` 1010 |
| 11 | Duplicate | same account, instrument, side, qty and px within 1 s (kit default), `intentional_repeat` unset | account | `RISK_DUPLICATE_ORDER` 1011 |
| 12 | Self-trade | crosses an own resting order of the same STP group (§4) | instrument × STP group | `RISK_SELF_TRADE` 1012 |
| 13 | Position | worst-case position beyond `max_long` / `max_short` | account × instrument | `RISK_POSITION_LIMIT` 1013 |
| 14 | Exposure, credit | gross notional of open + filled + this order > limit | account, desk, firm | `RISK_EXPOSURE_LIMIT` 1014 |
| 15 | Order-to-trade | projected ratio ≥ venue limit − 0.5 (§3) | venue user | `RISK_ORDER_TRADE_RATIO` 1015 |
| 16 | Message rate | the session bucket of the message class is empty (§3) | venue session | `RISK_MSG_RATE` 1016 |
| — | Daily loss (post-trade) | realised + marked P&L ≤ −`max_daily_loss` → kill at that scope | account, strategy | `RISK_DAILY_LOSS_LIMIT` 1017 (kill cause) |

- Rows 7–10 (fat-finger), row 16 and the repeated-execution throttle are the five RTS 6 Art. 15 controls,
  required per instrument, quotes included; one judged not pertinent is recorded in the self-assessment.
- Collar reference = last trade, else mid, else settlement or previous close; the band is set per
  instrument in ticks and in bps (the tighter applies) and sits inside the venue's band (CME price banding,
  Nasdaq ±10 % halt-cross collars). Venue controls are used, never relied on alone.
- Worst-case position: buy `pos + open_buy + qty ≤ max_long`, sell `pos − open_sell − qty ≥ −max_short`;
  notional math per [standards/numerics-and-time.md](standards/numerics-and-time.md). Lookups are O(1):
  dense-id arrays, own best bid/ask per STP group, a fixed 1 s duplicate table; no check scans open orders.

HARD RULE: an order counts against position, exposure and credit from approval — not the venue ack — until
its fill or cancel is confirmed; an order left unknown by a session loss keeps its weight until reconciled.

## 3. Throttles

| Throttle | Rule | Code |
|---|---|---|
| Message rate | token bucket per venue session and message class (new/replace, cancel/mass action, quote, admin); size and refill = 80 % of the venue limit in the capability row ([standards/protocols-and-sessions.md](standards/protocols-and-sessions.md)), e.g. CME iLink 3 new orders 500 → 400 per s over 3 s, Binance FIX order entry 10,000 → 8,000 per 10 s | `RISK_MSG_RATE` |
| Repeated execution | after `N` executions of one strategy within `T` seconds (both per-strategy config; boot fails without them) the strategy is `DISABLED` until a designated person re-enables it | `RISK_STRATEGY_DISABLED` |
| Order-to-trade | per venue user `(entries + modifications + cancels) / trades` with the venue's exclusions as config (BIST: modifications or cancels ≥ 10 s after entry and trades < 500 TRY do not count); alert at `limit − 1`, reject non-reducing actions from `limit − 0.5` | `RISK_ORDER_TRADE_RATIO` |

- A token is taken only after every other check passed; an empty bucket rejects and a new order is never
  queued for later sending. Cancels have their own bucket; a cancel that meets an empty cancel bucket
  (`RISK_MSG_RATE`) or a full `orders.<venue>` ring (`OMS_EGRESS_FULL`) returns to the OMS, which keeps it
  first in its cancel FIFO and resubmits it on its next record, before any new order — never dropped.
- The order-to-trade limit is a runtime parameter, never a constant: BIST prints 5:1 and has imposed 3:1 in
  emergencies; EU venues compute it per RTS 9 as `orders / transactions − 1` in number and volume terms.

## 4. Self-trade prevention

Row 12 rejects the incoming order locally (cancel newest, kit default). Every order (or session) also sets
the venue STP mode and identifier level explicitly — Cboe EFID / Firm / Port, BIST SMP tags 21114–21116 —
never the venue default; a venue STP cancel returns as `VENUE_SELF_TRADE`.

| Mode | Cboe `7928` | Coinbase `7928` | Binance |
|---|---|---|---|
| Cancel newest | `N` | `N` | `EXPIRE_TAKER` |
| Cancel oldest | `O` | `O` | `EXPIRE_MAKER` |
| Cancel both | `B` | `B` | `EXPIRE_BOTH` |
| Decrement and cancel | `D` | `D` (venue default) | `DECREMENT` |

## 5. Kill switch

| Aspect | Rule |
|---|---|
| Scopes | firm, desk, trader, strategy, account, venue; an order is blocked when any scope it carries is killed |
| Effect | latch the scope → reject new orders `RISK_KILL_SWITCH_ACTIVE` → stop the strategies in scope → cancel every open order in scope at every venue |
| Timing | every cancel issued ≤ 1 s after the kill is sequenced (kit default); the alert follows [standards/regulatory-map.md](standards/regulatory-map.md) |
| Operator trigger | ≤ 2 steps from the operator console (select scope, confirm); firm-wide kill is one command |
| Automatic triggers | `RISK_DAILY_LOSS_LIMIT`; a position or exposure breach after a fill; a reconciliation break ([operations/trading-operations.md](operations/trading-operations.md)); the repeated-execution throttle (strategy scope) |
| Engine not responding | an out-of-process kill tool closes the venue sessions (venue Cancel on Disconnect cancels resting orders) and uses the venue's kill or mass-cancel tools; it needs no engine thread |
| Reset | a journaled reset by a designated person, confirmed by a second; it reopens order entry only — each strategy stays `DISABLED` until re-enabled one by one |
| Venue kill switches | thresholds ≤ 120 % of the firm's own limits (CME SenderComp / Execution Firm levels; Nasdaq per-MPID gross executed and gross notional); post-trade, best-effort, manual reset — the last layer, never the primary control |

- Kill, reset, limit changes and overrides are journaled operator events applied by the business thread;
  gateways also check a latched per-scope mask (acquire load) and reject queued orders of a killed scope.
- Mass cancel uses the venue's mass-cancel message where the capability row declares one; otherwise open
  orders per session are capped at the cancel rate × 1 s so the 1 s target holds (kit rule).

HARD RULE: the kill switch latches — only a journaled reset by a designated person reopens order entry —
and its out-of-process path works while the engine is stopped.

## 6. Limits, changes and overrides

- Limits are typed config validated at boot
  ([operations/trading-operations.md](operations/trading-operations.md)); every (instrument, account) row
  sets every limit, and an instrument added intraday without a row is untradable (`RISK_LIMITS_MISSING`).

HARD RULE: no limit is unlimited — `INT64_MAX`, negative values and `0 = disabled` fail validation, and a
missing limit is a boot failure, never a default.

- Changes: risk role only, journaled (who, when, old, new, reason); an intraday raise needs a second
  approver, a reduction applies at once; the limit report shows each limit's drift since the last annual
  review; a change to a default, the kill path or an alert trigger reruns §7 before deployment.
- Override of a blocked order (temporary, exceptional): one order id, one code, single use, expiring at
  session end (kit default); requested by a trader, verified by risk, authorised by a designated person
  other than the requester, journaled with a reason. Rows 1–6 and 16 are never overridable (kit rule).

HARD RULE: strategies and automated flows never change a limit, reset a kill or request an override — these
arrive only as operator commands carrying a human identity.

## 7. Verification

- Every catalog row has an accept test and a reject test asserting the exact code (order-path coverage:
  [quality/testing.md](quality/testing.md)); a property test drives random order, fill, cancel and price
  sequences and asserts that no approved order breaks a position, exposure or credit limit.
- Kill drill on the paper venue with the engine stopped (`SIGSTOP`): the out-of-process path leaves zero
  resting orders; it runs on every change to the kill path and at least once a year.

## Anti-patterns

- `gateway.send(` / `->ops->send(` outside `libs/risk/`; a gateway port held by a strategy or OMS type — §1.
- `max_order_value = INT64_MAX`, `limit = 0; // disabled`, `otr_limit = 5` as a constant — config, §6.
- `clock_gettime(` / `std::chrono::system_clock::now()` in `libs/risk/` — journaled event time.
- Exposure incremented in an ack or accepted-order handler — count at approval (§2).
- An order encoded without an explicit STP mode (`7928` or the venue's field) — §4.
- A kill flag checked only inside strategies, or a kill that needs the engine alive — §5.
- A risk decision read from the drop copy — it reconciles, never gates.
- `if (override)` keyed by trader name; an override without order id, code and expiry — §6.

## Sources

- 17 CFR § 240.15c3-5 — https://www.law.cornell.edu/cfr/text/17/240.15c3-5 · SEC staff FAQ on Rule 15c3-5 — https://www.sec.gov/rules-regulations/staff-guidance/trading-markets-frequently-asked-questions/divisionsmarketregfaq-0
- FINRA Regulatory Notice 15-09 — https://www.finra.org/rules-guidance/notices/15-09 · RTS 6, Delegated Regulation (EU) 2017/589 — https://eur-lex.europa.eu/eli/reg_del/2017/589/oj/eng · ESMA Supervisory Briefing on Algorithmic Trading (2026-02) — https://www.esma.europa.eu/sites/default/files/2026-02/ESMA74-1505669079-10311_Supervisory_Briefing_on_Algorithmic_Trading_in_the_EU.pdf
- RTS 9, order-to-trade ratio — https://ec.europa.eu/finance/securities/docs/isd/mifid/rts/160518-rts-9_en.pdf · Cboe Match Trade Prevention — https://cdn.cboe.com/resources/features/Cboe_Options_MTP.pdf · Binance Spot FIX API — https://developers.binance.com/docs/binance-spot-api-docs/fix-api · CME Kill Switch — https://cmegroupclientsite.atlassian.net/wiki/spaces/EPICSANDBOX/pages/457088324/Kill+Switch · CME Limits and Banding — https://cmegroupclientsite.atlassian.net/wiki/display/EPICSANDBOX/Limits+and+Banding · Nasdaq Equity Kill Switch FAQ — https://www.nasdaqtrader.com/content/productsservices/trading/killswitchfaqs.pdf

See also: [examples/risk-chain.md](examples/risk-chain.md) ·
[standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) ·
[operations/trading-operations.md](operations/trading-operations.md) ·
[standards/simulation-and-replay.md](standards/simulation-and-replay.md)

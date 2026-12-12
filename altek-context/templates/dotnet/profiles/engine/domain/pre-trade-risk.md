# Pre-trade risk

Governs the validation chain every new order passes before it can reach a venue: the `IRiskRule` contract,
chain order, the `RISK_*` catalog, `RiskContext`, limits per execution mode, the kill switch and the rule
test gate. The order state machine is [domain/order-lifecycle.md](domain/order-lifecycle.md); the chain's
place among the stages is [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §1.

## 1. The chain

```csharp
namespace {{ROOT_NAMESPACE}}.Application.Risk.HotPath;

public interface IRiskRule
{
    string Code { get; }                                              // its one RISK_* code (§2)
    [HotPath]
    Result Evaluate(in OrderRequest order, RiskContext context);      // pure: no IO, clock, await, mutation
}
```

| Rule | Value |
|---|---|
| Placement | in the OMS submit handler behind `IOrderService.SubmitAsync`, on the OMS stage thread, after the id lookup and before `PendingNew`, so each decision sees every order accepted before it |
| Order | one `IRiskRule[]` built in Host at boot in catalog order (§2); the first failure stops the chain and its code is returned unchanged |
| Purity | `Evaluate` reads `order` and `context` only; no IO, clock, logging, allocation or `await` ([architecture/hot-path.md](architecture/hot-path.md)) |
| Commit | rate tokens, exposure reservations and duplicate fingerprints change only after the whole chain accepts, applied by the OMS |
| Codes | one `RISK_*` code per rule, a `const` in `Domain/Risk/Codes.cs`; `Reason` is constant text, so a rule returns a cached `static readonly` failure `Result` |
| Limits | inclusive: `value ≤ limit` passes, `value > limit` rejects |
| Modes | one rule array for `Paper` and `Live`; only limits and exposure differ (§4) |

HARD RULE: every new order passes the full chain inside the OMS entry point; no path reaches
`IExecutionPort.SubmitAsync` for a request the chain did not accept, and no option, flag or build symbol
disables a rule.

HARD RULE: a rule is pure — it reads the order and the `RiskContext`, returns a `Result` and changes
nothing; counters are committed by the OMS after the whole chain accepted.

## 2. Catalog (chain order)

| # | Rule | Code | Rejects when | Basis |
|---|---|---|---|---|
| 1 | `KillSwitchRule` | `RISK_KILL_SWITCH_ACTIVE` | a kill flag covering the order is set: global, its account or its strategy (§5) | RTS 6 Art. 12 |
| 2 | `ReconciliationBreakRule` | `RISK_RECONCILIATION_BREAK` | the account has an open break: fill gap, unmatched fill, reconciliation mismatch | RTS 6 Art. 17 |
| 3 | `InstrumentRule` | `RISK_INSTRUMENT_NOT_TRADABLE` | no `InstrumentSpec` loaded, symbol halted or on the restricted list | 15c3-5 |
| 4 | `TickSizeRule` | `RISK_TICK_SIZE_INVALID` | limit price with `(price − minPrice) % tickSize ≠ 0` | venue filter |
| 5 | `LotSizeRule` | `RISK_LOT_SIZE_INVALID` | `qty < minQty` or `(qty − minQty) % stepSize ≠ 0` | venue filter |
| 6 | `MinNotionalRule` | `RISK_NOTIONAL_TOO_SMALL` | `price × qty < minNotional` | venue filter |
| 7 | `PriceCollarRule` | `RISK_PRICE_COLLAR_EXCEEDED` | `\|price − ref\| > ref × PriceCollarBps / 10,000`, or no fresh `ref` | RTS 6 Art. 15 |
| 8 | `OrderValueRule` | `RISK_ORDER_VALUE_LIMIT_EXCEEDED` | `price × qty > MaxOrderValue` | RTS 6 Art. 15 |
| 9 | `OrderQuantityRule` | `RISK_ORDER_QUANTITY_LIMIT_EXCEEDED` | `qty > MaxOrderQuantity` | RTS 6 Art. 15 |
| 10 | `OrderRateRule` | `RISK_ORDER_RATE_LIMIT_EXCEEDED` | the account's or strategy's message token bucket is empty | RTS 6 Art. 15 |
| 11 | `DuplicateOrderRule` | `RISK_DUPLICATE_ORDER` | same account, symbol, side, qty and price accepted < 1 s ago and `AllowRepeat` is false | 15c3-5 |
| 12 | `SelfTradeRule` | `RISK_SELF_TRADE` | the order would execute against the account's own resting order on the symbol | venue STP modes differ |
| 13 | `PositionRule` | `RISK_POSITION_LIMIT_EXCEEDED` | \|net filled + signed open leaves on the order's side + signed qty\| > `MaxPosition` | 15c3-5 |
| 14 | `ExposureRule` | `RISK_EXPOSURE_LIMIT_EXCEEDED` | account gross notional (filled + open + this order) > `MaxGrossExposure` | 15c3-5 |
| 15 | `DailyLossRule` | `RISK_DAILY_LOSS_LIMIT_EXCEEDED` | realized + unrealized PnL of the trading day < −`MaxDailyLoss` | 15c3-5 |

- `ref` = last trade, else mid, else previous close; it is stale after the symbol's `StaleAfter`
  ([domain/execution-adapters.md](domain/execution-adapters.md) §6). Market orders skip rule 4, need a fresh
  `ref` in rule 7 and are valued at `ref` moved by the collar against the order in rules 6, 8, 13 and 14.
- Rule 10 limits the message rate per account and per strategy (regulatory message limits); each bucket
  refills at 80 % of its own `MaxMessagesPerSecond` (§4), takes one token per accepted new order, and
  cancels never consume tokens. The venue's contractual per-session limit is the adapter's throttle
  ([domain/execution-adapters.md](domain/execution-adapters.md) §4); neither replaces the other.
- Rule 15's trading day follows the venue calendar (`TradingDayStart`), not UTC midnight.
- A new rule is inserted by the same order — absolute blocks, instrument conformance, per-order limits,
  rate, aggregate limits — and never adjusts the order: an off-grid price is rejected, not rounded
  ([standards/time-and-money.md](standards/time-and-money.md) owns rounding).

## 3. `RiskContext`

| Member | Content | Written by |
|---|---|---|
| `Limits` | effective limits for (mode, account, symbol) (§4), read with `Limits.For(in order)` | config stage, on journaled `ConfigChanged` / `SetRiskLimits` events |
| `Instruments` | `InstrumentSpec`: tick, step, min qty, min notional, tradable, restricted | adapter at boot, refreshed daily ([domain/execution-adapters.md](domain/execution-adapters.md)) |
| `References` | reference price and its `Ts` per symbol; the values a decision used are recorded on its event ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §4) | feed stage (last-value cache) |
| `Exposure` | per (mode, account, symbol), read with `Exposure.For(in order)`: net filled qty, average cost, open buy/sell leaves, open notional, realized PnL today | OMS, on every transition |
| `KillFlags` | one flag per scope (§5) | halt owner (§5) |
| `Rate`, `Recent`, `Breaks` | token buckets per account and per strategy; fingerprints of the last 1 s; accounts with an open break | OMS, after acceptance or reconciliation |

- Orders in `PendingNew`, `New`, `PartiallyFilled`, `PendingCancel` and `Unknown` count as open at their
  full leaves quantity: an order counts from the moment it is accepted, not from the ack.
- A rule's "now" is the command's `Ts`
  ([architecture/engine-pipeline.md](architecture/engine-pipeline.md) §4).

HARD RULE: `RiskContext` is in memory; a rule never reads a database, file, socket, cache server or clock,
and a missing value (no spec, no fresh reference price) is a reject, never a fetch.

## 4. Limits per execution mode

| Limit | Scope | Used by |
|---|---|---|
| `PriceCollarBps` | symbol class | rule 7 |
| `MaxOrderValue`, `MaxOrderQuantity`, `MaxPosition` | account × symbol | rules 8, 9, 13 |
| `MaxMessagesPerSecond` | account; strategy | rule 10 (bucket rate = 80 % of it) |
| `MaxGrossExposure`, `MaxDailyLoss` | account | rules 14, 15 |
| `MaxExecutionsPerWindow`, `ExecutionWindow` | strategy | kill trigger (§5) |

- Limits and exposure are keyed by `ExecutionMode` (`Paper`, `Live`): Paper orders never consume Live limits
  and Live decisions never see Paper exposure.
- Baselines per mode come from `RiskOptions` sections `Risk:Paper` and `Risk:Live` with `required` members
  validated on start ([standards/configuration-and-options.md](standards/configuration-and-options.md) §2).
- Overrides per account or symbol are data: the privileged `SetRiskLimits` command, journaled (Sync) and
  audited with who, when, old value, new value and reason; the effective limit is the override, else the
  baseline. Strategies never change limits; a raise above the baseline carries an approver id different
  from the requester's.

HARD RULE: every limit has an explicit value per mode at boot; values ≤ 0 and "unlimited" sentinels
(`decimal.MaxValue`, `int.MaxValue`) fail the options validator.

## 5. Kill switch

| Aspect | Rule |
|---|---|
| Owner | the halt owner of [architecture/engine-pipeline.md](architecture/engine-pipeline.md) §2 is the only writer of the flags; `IKillSwitch.Activate(scope, reason)` hands it the request on a path that never carries order commands |
| Scopes | `Global` (mandatory), `Account`, `Strategy` |
| Actions | 1 flag (`Volatile.Write`) · 2 journal the activation (Sync) · 3 stop strategies in scope · 4 cancel every working order in scope, by mass cancel where the adapter offers it · 5 `KillSwitchActivated` health event and one `Critical` log |
| Budgets | all cancels issued ≤ 1 s after activation (kit target for RTS 6 "immediately"); operator alert ≤ 5 s (RTS 6 Art. 16) |
| Manual trigger | one privileged `EmergencyStop` command, ≤ 2 operator steps, no confirmation round-trip inside the engine |
| Reset | privileged `ResetKillSwitch` only; refused with `RISK_KILL_SWITCH_RESET_BLOCKED` while an order in scope is `PendingCancel` or `Unknown` |
| Restart | the flag is journaled state: replay restores it and the scope stays halted until reset |
| Health | readiness `Degraded` while any flag is set; gauge `risk.kill_switch.active` tagged with the scope kind, never an id |

| Automatic trigger | Condition | Scope |
|---|---|---|
| Daily loss | PnL of the trading day < −`MaxDailyLoss`, checked on every fill and every reference-price change of a symbol with an open position | account (global in a single-account engine) |
| Overfill | `OMS_OVERFILL` ([domain/order-lifecycle.md](domain/order-lifecycle.md) §4) | global |
| Repeated executions | a strategy exceeds `MaxExecutionsPerWindow` within `ExecutionWindow` (RTS 6 Art. 15) | strategy; a designated operator re-enables it |

- The runbook also names each venue's cancel-on-disconnect or venue-side kill function
  ([domain/execution-adapters.md](domain/execution-adapters.md)): a kill that needs a healthy engine is not
  the only kill.
<!-- IF:dotnet.grpc -->
- `EmergencyStop`, `ResetKillSwitch` and `SetRiskLimits` are privileged RPCs with deadline, `request_id`,
  `reason`, audit and operator policy per [standards/grpc.md](standards/grpc.md) §4, §6, §8, each listed in
  its RPC catalog.
<!-- /IF -->

HARD RULE: a kill activation never queues behind order commands — the halt owner writes the flag before any
other action, and from that write on rule 1 rejects every new order in scope.

HARD RULE: only an explicit, audited `ResetKillSwitch` clears a kill flag; a restart, timeout, configuration
reload or strategy never does.

## 6. Test gate

| Artifact | Tests merged with it |
|---|---|
| Each rule | accept exactly at the limit; reject one increment above (tick, lot step or minor unit) with the exact code; a missing context value rejects |
| Each rule | CsCheck property: for generated (order, context, limits) the rule rejects iff its invariant is violated; 1,000 iterations per PR; the suite hits every `RISK_*` code |
| Chain | a request failing two rules returns the earlier code; two orders under a limit that exceed it together → the second rejects |
| Modes | a Paper order leaves Live exposure and buckets unchanged |
| Kill switch | the next order rejects with 0 port calls; one cancel per working order; reset refused while `PendingCancel`; replay restores the flag |

Coverage of the order path: [quality/testing.md](quality/testing.md) §5; a new rule end to end:
[examples/feature-example.md](examples/feature-example.md).

## Anti-patterns

- `IExecutionPort.SubmitAsync(` outside the OMS stage; a strategy or RPC handler holding the port.
- `Risk:Enabled`, `SkipRiskChecks`, `#if DEBUG` around a rule — the chain has no off switch.
- `MaxOrderValue = decimal.MaxValue`, `= 0 // unlimited` — explicit limits per mode.
- `await`, a repository, `HttpClient` or `GetUtcNow(` inside `Evaluate` — context data and the command `Ts`.
- `_bucket.TryTake()` or `_exposure +=` inside a rule — the OMS commits after acceptance.
- `Failure(Codes.X, $"limit {limit} exceeded")` — constant reason; numbers as event fields.
- `IEnumerable<IRiskRule>` enumerated per order — `IRiskRule[]` built at boot.
- A kill switch implemented as a queued command or checked only inside strategies — rule 1 reads the flag.
- A cancel routed through the chain or refused while a kill flag is set.
- `ResetKillSwitch` called on startup or by a timer; Paper and Live sharing one `RiskLimits` instance.

## Sources

- 17 CFR § 240.15c3-5, market access risk controls — https://www.law.cornell.edu/cfr/text/17/240.15c3-5
- Commission Delegated Regulation (EU) 2017/589 (RTS 6) — https://eur-lex.europa.eu/eli/reg_del/2017/589/oj/eng
- FINRA Regulatory Notice 15-09 — https://www.finra.org/rules-guidance/notices/15-09
- ESMA, Supervisory briefing on algorithmic trading (2026) — https://www.esma.europa.eu/sites/default/files/2026-02/ESMA74-1505669079-10311_Supervisory_Briefing_on_Algorithmic_Trading_in_the_EU.pdf
- Binance symbol filters — https://developers.binance.com/docs/binance-spot-api-docs/filters
- Binance Spot REST API (request weights) — https://github.com/binance/binance-spot-api-docs/blob/master/rest-api.md
- gRPC authentication and authorization — https://learn.microsoft.com/en-us/aspnet/core/grpc/authn-and-authz
- CsCheck — https://github.com/AnthonyLloyd/CsCheck
- M. Fowler, The LMAX Architecture — https://martinfowler.com/articles/lmax.html

See also: [domain/order-lifecycle.md](domain/order-lifecycle.md) ·
[domain/execution-adapters.md](domain/execution-adapters.md) ·
[architecture/engine-pipeline.md](architecture/engine-pipeline.md) ·
[standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[examples/feature-example.md](examples/feature-example.md)

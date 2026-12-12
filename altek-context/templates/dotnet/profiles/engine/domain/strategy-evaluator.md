# Strategy evaluator

Governs the derived-view stage that turns ticks and candles into order commands. NOT here: order status
([domain/order-lifecycle.md](domain/order-lifecycle.md)), pre-trade checks ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)),
the stage model ([architecture/engine-pipeline.md](architecture/engine-pipeline.md)).

## 1. Two speeds

| Rules | Run | Why |
|---|---|---|
| Protective: stop loss, take profit, trailing stop, max hold | On every tick while a position is open | A stop checked at candle close on a daily candle lets a loss run a day |
| Indicator | On candle close only | A half-built candle is not a signal |
| Guards: session window, daily trades, daily loss | Only when flat, with one skip event per reason | An exit is never blocked by a guard |

- Raising an exit sets an in-flight latch, so no second exit fires; an OMS reject clears it and leaves the position open. Without the latch every tick re-fires the exit.
- Day counters roll on the event timestamp in the venue calendar, never on the wall clock.
- Position and daily PnL move on fill events, never on OMS acceptance: acceptance-based position is correct only for instant paper fills, and it blocks a live route.
- The value window is capped (600 values) and seeded at start with closes passed in the start command, since the engine has no database.

## 2. A rule set crossing to the engine is a contract

- The API sends every rule parameter explicitly, so engine defaults never decide.
- One catalog (type, allowed side, parameter, range) is enforced at the API and again at parse in the engine.
- A type in the wrong list, an unknown type or a candle interval ≤ 0 rejects the start. It never silently evaluates to false: a stop loss placed in the buy list means the buy never fires, and interval 0 crashes the loop on a modulo by zero.
- A new rule type changes the evaluator, the API catalog and this doc's table in one change.
- A test compares the two catalogs by name and default. Two catalogs once disagreed on three defaults (30 and 50, 20 and 50, LOWER and UPPER), so a form showed one value and the engine applied another.

## Anti-patterns

- A stop evaluated only at candle close.
- A position counted from an acceptance.
- A rule that returns `false` for a shape it does not recognise.
- An engine default filling a parameter the API left out.

## Sources

Shipped on a paper route: per-tick stops have a test and a real take-profit round trip. The reject path of the latch has no test yet; the fill clause comes from reading the code, not from a live route.

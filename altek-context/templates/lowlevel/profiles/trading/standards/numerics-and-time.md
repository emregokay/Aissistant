# Numerics and Time

How a trading repo represents, parses, computes and rounds prices, quantities, notionals and money, which
regulatory clock tier it meets and where its regulatory timestamps are taken. NOT clock types, sources or
stamping ([standards/time-and-clocks.md](standards/time-and-clocks.md)), checked-arithmetic mechanics
([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md)) or latency
points ([standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md)).

## 1. Representation

| Value | C++ | C | One mantissa unit | Null |
|---|---|---|---|---|
| Price | `app::Price` | `app_price_t` | 10^−`kPriceScale` of the quote currency; `kPriceScale` = {{PRICE_SCALE}}, engine-wide | `INT64_MIN` |
| Quantity | `app::Qty` | `app_qty_t` | 10^−`qty_exp` units; `qty_exp` from the instrument's reference data (0 for shares) | `INT64_MIN` |
| Notional, P&L, average-price numerator | `app::Wide` | `app_i128_t` | price unit × quantity unit | — |
| Cash, fee, booked P&L | `app::Money` | `app_money_t` | minor unit of its ISO 4217 currency: exponent 0 (JPY), 2 (USD, EUR), 3 (BHD), 4 (CLF) | — |
| FX rate | `app::Rate` | `app_rate_t` | 10^−8 | — |
| Ratio parameter: collar width, fee rate, threshold | `std::int32_t` | `int32_t` | 1 basis point | — |
| Analytics: volatility, correlation, model output | `double` | `double` | — | NaN |

- `kPriceScale` is a `build_config.h` constant written from the preset cache variable `APP_PRICE_SCALE`
  ([build/optimization-flags.md](build/optimization-flags.md) §Compile-time configuration): every price in
  the engine has one scale, so no engine arithmetic mixes exponents.
- Reference data carries each instrument's dated tick table, lot size, `min_notional`, `qty_exp` and price
  decimals; the loader stops startup on an instrument whose tick needs more than {{PRICE_SCALE}} decimals —
  never a silent rescale.
- Wire exponents convert exactly in the codec: OUCH/ITCH 4 implied decimals, CME `PRICE9` (−9), SBE
  `decimal64` (int64 mantissa + schema-constant exponent), Databento 10^−9. A non-zero digit beyond
  {{PRICE_SCALE}} decimals is a `VENUE_*` error value, never rounded.
- Null is `INT64_MIN` (the SBE null value, Databento `UNDEF_PRICE`); 0 is a valid price. A `Qty` means
  something only with its instrument; totals across instruments are notionals or `Money`.
- `app::Wide` is `__int128` (GCC and Clang, 64-bit targets): one `int64` × `int64` product always fits; sums
  and narrowing back to `int64` are checked
  ([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md) §3) and an
  overflow is an error value of the computing stage — never a wrap, never a clamp.

HARD RULE: prices, quantities, notionals, fees and money use the integer types of this table; `double`,
`float` and `long double` never hold them and never cross into the OMS or the risk chain —
`grep -rniE '\b(double|float) +\w*(price|px|qty|notional|amount)' libs/` prints nothing.

<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/common/include/app/common/fixed_point.hpp — the money-path numeric types
#include <compare>
#include <cstdint>
#include <string_view>
#include <app/common/expected.hpp>
#include "build_config.h"                                  // app::kPriceScale = {{PRICE_SCALE}}
namespace app {
__extension__ typedef __int128 Wide;                       // __extension__: clean under -Wpedantic
template <class Tag>
struct Fixed {                                             // strong type: a Price never becomes a Qty
    std::int64_t m;                                        // mantissa
    static constexpr std::int64_t kNull = INT64_MIN;
    friend constexpr auto operator<=>(const Fixed&, const Fixed&) = default;
};
using Price = Fixed<struct PriceTag>;
using Qty = Fixed<struct QtyTag>;
enum class Side : std::uint8_t { kBuy, kSell };
struct TickTable;                                          // dated reference data of one instrument
[[nodiscard]] constexpr Wide notional(Price px, Qty qty) noexcept { return Wide{px.m} * qty.m; }
[[nodiscard]] expected<Price, ErrorCode> parse_price(std::string_view text) noexcept;
[[nodiscard]] expected<Price, ErrorCode> to_tick(double model_px, Side side, const TickTable& t) noexcept;
}  // namespace app
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* libs/common/include/app/common/fixed_point.h — the money-path numeric types */
#include <stddef.h>
#include <stdint.h>
#include <app/common/compiler.h>                  /* APP_NODISCARD */
#include "build_config.h"                         /* APP_PRICE_SCALE = {{PRICE_SCALE}} */
__extension__ typedef __int128 app_i128_t;        /* notional, P&L, average-price numerators */
typedef struct { int64_t m; } app_price_t;        /* one-member structs: a price is not a quantity */
typedef struct { int64_t m; } app_qty_t;
typedef struct { int64_t minor; uint16_t ccy; } app_money_t;  /* ccy: ISO 4217 numeric code */
typedef uint16_t fixed_status_t;                  /* FIXED_OK = 0; codes per error-handling.md */
#define APP_PRICE_NULL INT64_MIN
APP_NODISCARD fixed_status_t fixed_parse_price(const char* text, size_t len, app_price_t* out);
```
<!-- /IF -->

## 2. Arithmetic and rounding

| Value | Rounding | Where |
|---|---|---|
| Order price derived from a model | toward the passive side onto the tick grid — buy down, sell up (`to_tick`) | strategy, before the request leaves it |
| Price or quantity that arrives off-grid | none: reject `OMS_PRICE_NOT_ON_TICK` or `OMS_QTY_NOT_LOT_MULTIPLE` | OMS validation |
| Quantity sized from capital | down to whole lots | strategy |
| Cash, fees, FX results | half away from zero to the minor unit — Reg. 1103/97 Art. 5 rounds an exact half up | booking |
| Averages, statistics, indicator outputs | half to even | report time |
| Average fill price | none: `Wide` numerator over the filled `Qty` until reported | OMS |

- Each value is rounded once, at its boundary in the table; intermediates stay in `Wide`. Limits compare
  exactly: the risk chain scales a limit up into notional units and never scales a notional down.
- Tick tables are dated reference data: EU shares and depositary receipts follow the RTS 11 Annex (6
  liquidity bands × 19 price ranges, ticks 0.0001–500; ETFs take the highest band); other venues load their
  own ladders.
- Fee = half-away(notional × `fee_bps` / 10 000) in the fee currency, which may differ from the
  instrument's; a rebate is a negative fee. FX = `Rate` × amount in one `Wide` product, one rounding, the
  rate's date stored with the result.
- Every `Money` operation checks `EXPECT(a.ccy == b.ccy)`; a currency change goes through the FX rule.

HARD RULE: the OMS and the risk chain never round a price or a quantity — off-tick is
`OMS_PRICE_NOT_ON_TICK` and off-lot is `OMS_QTY_NOT_LOT_MULTIPLE`
([domain/order-lifecycle.md](domain/order-lifecycle.md)); only the strategy rounds, through `to_tick`.

## 3. Parsing and formatting

- Decimal text — FIX `Price(44)` and `OrderQty(38)`, JSON, config — parses straight into the mantissa:
  optional `-`, digits, optional `.` and fraction. Trailing zeros beyond the scale are accepted; a non-zero
  digit beyond it, an exponent, a locale separator or whitespace is an error value.
- Analytics floats parse with `std::from_chars` (libstdc++ ≥ 12 builds it on fast_float: exact
  round-to-even, 4–10× faster than `strtod`) or fast_float 8.3.0 (2026-09-15); money never does. Output
  goes through `std::to_chars` or the fixed-point formatter into a caller-provided buffer.
- `std::stod`, `std::stof`, `atof`, `strtod`, `sscanf` with `%lf` and `%f`/`%g` formats never touch a price,
  quantity or amount; `std::round`, `lround` and `round(px / tick) * tick` never appear in the money path.

## 4. Clock domains in the trading core

| Use | Domain |
|---|---|
| Regulatory and audit stamps, journal event time, venue times after conversion | wall UTC (`app::WallTime`) |
| Risk windows, throttles and order expiry inside the deterministic core | event time — the journaled wall stamp, non-decreasing |
| Latency, adapter timeouts, heartbeats, reconnect backoff | monotonic (`app::MonoTime`) |
| Wire-to-wire tick-to-trade | one capture clock (tap or NIC) |

Types, sources and stamping rules: [standards/time-and-clocks.md](standards/time-and-clocks.md).

## 5. Regulatory clock tier

| Regime | Applies to | Max divergence | Granularity |
|---|---|---|---|
| RTS 25, HFT technique | EU member meeting the HFT test below | 100 µs from UTC | 1 µs or finer |
| RTS 25, any other trading activity | EU algorithmic or electronic trading below the HFT test | 1 ms from UTC | 1 ms or finer |
| RTS 25, voice, RFQ with human response, negotiated | EU flows with human intervention | 1 s from UTC | 1 s or finer |
| CAT (FINRA 6820) and FINRA 4590 | US Industry Member clocks recording NMS or OTC equity events | 50 ms from NIST | ≥ 1 ms, and the engine's finer native granularity when it stamps finer (Rule 613(d)(3)) |
| FINRA 4590 and CAT | other business clocks; manual order events | 1 s | 1 s |
| Venue without a published member rule | kit default | 100 µs (HFT users) / 1 ms | as stored (ns) |

- HFT test (Delegated Regulation 2017/565 Art. 19): on average ≥ 2 messages/s in one instrument, or ≥ 4
  messages/s across all instruments on one venue, over the preceding 12 months. It selects the RTS 25 row;
  the latency class does not (a `low`-class engine can be HFT).
- PROJECT_MAP.md records the rows in force and the HFT-test evidence (message rates per venue); the sync
  mechanism per row: [standards/time-and-clocks.md](standards/time-and-clocks.md) §Synchronisation.
- The sync monitor writes a daily record — max |offset|, breaches, reference-source state; retention and
  review: [standards/regulatory-map.md](standards/regulatory-map.md); the start-of-day check:
  [operations/trading-operations.md](operations/trading-operations.md).

HARD RULE: the repo meets the strictest row that applies to any of its venues or flows — EU HFT means
≤ 100 µs divergence from UTC and 1 µs granularity — and no report or export truncates a stamp below its
row's granularity.

## 6. Regulatory timestamp points

RTS 25 Art. 4 requires the point where each timestamp is applied to be documented, kept stable and its
traceability reviewed annually; this table is that record.

| Record field | Event | Stamp point | Clock |
|---|---|---|---|
| `ts_event` | an inbound tick, command or venue message is sequenced | `seq`, the sequencer ([architecture/trading-architecture.md](architecture/trading-architecture.md)) | wall, non-decreasing |
| `ts_decision` | the strategy emits an order request | `ts_event` of the triggering event — the core reads no clock | event time |
| `ts_sent` | an order, cancel or replace leaves | the statement after the gateway's send call returns | wall |
| `ts_venue` | the venue's own time: `TransactTime(60)`, ITCH ns since midnight + trading date | codec conversion | venue |
| `ts_received` | an ack, fill or reject arrives | the gateway's capture point | wall |

- The generated copy of this table names each row's code location (`libs/<component>/src/…:function`);
  moving a stamp point is a change under [standards/regulatory-map.md](standards/regulatory-map.md).
- Stamps are journaled with their events as signed 64-bit ns UTC; wire encodings convert in the codec.

HARD RULE: order records (RTS 6 Annex II, CAT events) take every timestamp from a point of this table; a
stamp taken elsewhere, or re-stamped downstream, is a defect.

## Anti-patterns

- `double price`, `float qty`, `long double notional` in an adapter, the OMS or risk — `app::Price`, `Qty`.
- `int64_t notional = px.m * qty.m;` — `app::notional()` in `Wide`, checked when narrowed.
- `if (px.m == 0)` as "no price" — `Price::kNull`.
- `round(px / tick) * tick` or `std::round(` in the OMS — reject off-tick; only the strategy rounds.
- `std::stod(`, `atof(`, `strtod(`, `"%f"` on a price or amount — the fixed-point parser and formatter.
- `double pct`, `float fee_rate` in a rule or config schema — `int32_t` basis points.
- `fpm::fixed` or `cnl::scaled_integer` for prices (binary fractions; CNL last released in 2020).
- A millisecond-truncated `TransactTime` or CAT export from a ns engine — keep the stored granularity.
- A clock tier chosen from `lowlevel.latency_class` — the HFT test chooses it.

## Sources

- FIX SBE v1.0, field encoding — https://github.com/FIXTradingCommunity/fix-simple-binary-encoding/blob/master/v1-0-RC4/doc/02FieldEncoding.md
- Databento, MBO schema — https://databento.com/docs/schemas-and-data-formats/mbo · Nasdaq OUCH 5.0 — https://nasdaqtrader.com/content/technicalsupport/specifications/TradingProducts/Ouch5.0.pdf
- RTS 11 (Reg. 2017/588) — https://www.legislation.gov.uk/eur/2017/588/pdfs/eur_20170588_adopted_en.pdf · Reg. 1103/97 Art. 5 — https://www.legislation.gov.uk/eur/1997/1103/pdfs/eur_19971103_2001-01-01_en.pdf
- ISO 4217 — https://www.iso.org/iso-4217-currency-codes.html · fast_float — https://github.com/fastfloat/fast_float · GCC overflow built-ins — https://gcc.gnu.org/onlinedocs/gcc/Integer-Overflow-Builtins.html
- RTS 25 (Reg. 2017/574) — https://ec.europa.eu/finance/securities/docs/isd/mifid/rts/160607-rts-25_en.pdf · Reg. 2017/565 — https://eur-lex.europa.eu/eli/reg_del/2017/565/oj · 17 CFR 242.613 — https://www.law.cornell.edu/cfr/text/17/242.613
- FINRA Rule 4590 — https://www.finra.org/rules-guidance/rulebooks/finra-rules/4590 · FINRA Rule 6820 — https://www.finra.org/rules-guidance/rulebooks/finra-rules/6820 · CAT NMS Plan FAQ R1 — https://www.catnmsplan.com/faq/r1

See also: [standards/time-and-clocks.md](standards/time-and-clocks.md) ·
[standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md) ·
[domain/order-lifecycle.md](domain/order-lifecycle.md) · [domain/pre-trade-risk.md](domain/pre-trade-risk.md) ·
[standards/regulatory-map.md](standards/regulatory-map.md)

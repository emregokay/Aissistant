# Example: pre-trade risk chain

`app::risk::Chain<Gateway>` for [domain/pre-trade-risk.md](domain/pre-trade-risk.md): rows 1–16 in one flag
word, one cold reject path, state committed after the push, tests, a benchmark. Limits, codes and kill
semantics stay there; per-event rules: [standards/hot-path-discipline.md](standards/hot-path-discipline.md).

## 1. How to adapt it

- Listings start with their paths; `app` is the package of [PROJECT_MAP.md](PROJECT_MAP.md); codes 1001–1016
  are `ErrorCode::kRisk…` in row order ([standards/error-handling.md](standards/error-handling.md)).
- The OMS writes the order record, then calls `submit()` for news, replaces and cancels
  ([domain/order-lifecycle.md](domain/order-lifecycle.md) §1): approved = pushed into `orders.<venue>`,
  denied = `kDenied` with the code; `Error.detail` = the limit-row id.
- A cancel meets only the id check and its own bucket, and passes a kill. If it cannot leave (bucket empty:
  `RISK_MSG_RATE`; ring full: `OMS_EGRESS_FULL`) the error returns to the OMS, which keeps the cancel first in
  its FIFO and resubmits it on the next record — a cancel is never dropped.
- Not shown: `on_event()` — `kFill` moves open weight to `net` at the fill price, `kDone` (canceled,
  expired, rejected, `kLocalReject`) releases it; automatic kills and the repeated-execution disable arrive
  from the post-trade monitor — plus replaces, order-to-trade exclusions, limit changes, the constructor.
- Kit heuristics that pre-trade-risk.md leaves open: the 10-s-earlier reference arrives with `kReference`
  (`px2`); one STP group per account; row 15 treats the session as the venue user and counts 0 trades as 1
  so the day's first orders pass (the BIST fee still charges every action of a user with 0 trades).
<!-- IF:lowlevel.language=c -->
- C: the same rows behind `risk_submit()` of pre-trade-risk.md §1; `__builtin_ctz(flags)` picks the row.
<!-- /IF -->

## 2. Contract

```cpp
// libs/ports/include/app/ports/gateway.hpp (excerpt) — RequestKind: examples/feature-example.md §2;
// OrdType and TimeInForce: domain/order-lifecycle.md §1, defined there only
namespace app::ports {
inline constexpr std::uint8_t kIntentionalRepeat = 1U;  // OrderRequest::flags: row 11 skipped
struct OrderRequest {                  // one orders.<venue> slot; the client order id stays in the OMS
    std::uint64_t req_id, orig_req_id; // venue request ids (domain/order-lifecycle.md §4)
    Price px;
    Qty qty;
    WallTime ts;                       // event time of the triggering record: the chain reads no clock
    std::uint32_t instrument, account_id;        // dense ids; attribution ids: 0 = missing (row 3)
    std::uint16_t algo_id, trader_id, desk_id;
    std::uint8_t venue, session;       // session: also the venue user of row 15
    RequestKind kind;
    Side side;
    OrdType ord_type;
    TimeInForce tif;
    std::uint8_t flags;
};
static_assert(sizeof(OrderRequest) <= kCacheLine && std::is_trivially_copyable_v<OrderRequest>);
}  // namespace app::ports
```
```cpp
// libs/risk/include/app/risk/chain.hpp — Allocation: init-only (every table sized from the LimitTable)
#pragma once
#include <array>
#include <cstdint>
#include <vector>

#include <app/common/cacheline.hpp>  // app::kCacheLine
#include <app/common/compiler.h>     // APP_COLD
#include <app/ports/gateway.hpp>     // OrderRequest, ApprovedOrder, GatewayPort
namespace app::risk {
enum class Scope : std::uint8_t { kFirm, kDesk, kTrader, kStrategy, kAccount, kVenue, kCount };
inline constexpr auto kScopes = static_cast<std::size_t>(Scope::kCount);
struct LimitRow { Qty max_order_qty; Wide max_order_value; Qty max_long; Qty max_short; };  // rows 9, 10, 13
struct InstrumentLimits { Price band_px; std::int32_t band_bps; Nanos ref_max_age; bool restricted; };
struct SessionLimits { std::array<std::int64_t, 2> tokens; Nanos window; std::int32_t otr_limit_bps; };
struct LimitTable {                                  // validated at boot: complete, nothing unlimited
    std::vector<LimitRow> rows;                      // rows[0] = "no row", all zero (row 5)
    std::vector<std::uint32_t> row_of;               // [instrument × accounts + account] → row
    std::vector<InstrumentLimits> instruments;       // band_px: the tick band in price units
    std::vector<SessionLimits> sessions;             // tokens: new/replace, cancel (80 % of the venue's)
    std::vector<std::uint16_t> stp_group_of;         // per account
    std::vector<std::uint8_t> authorised;            // [trader × accounts + account]: 1 = may trade
    std::array<std::vector<Wide>, kScopes> max_exposure;  // row 14: kAccount, kDesk, kFirm
    std::array<std::uint32_t, kScopes> ids;          // dense id count per scope
    std::uint32_t stp_groups, dup_buckets;           // dup_buckets: a power of two
};
struct RiskEvent {                                   // a journaled record, applied on the engine thread
    enum class Kind : std::uint8_t { kReference, kOwnTop, kFill, kDone, kKill, kReset, kStrategy };
    Kind kind;
    Scope scope;                                     // kKill, kReset
    bool flag;                                       // kReference: book kValid · kStrategy: enabled
    std::uint32_t id, group;                         // instrument, scope or strategy id · STP group
    Price px, px2;                                   // reference, 10 s earlier · own bid, ask · fill price
    Qty qty;                                         // kFill: last qty · kDone: unfilled qty
    WallTime ts;
    const ports::OrderRequest* order;                // kFill, kDone: the approved request in its OMS slot
};
class Checks {                                       // engine thread; hot members in src/hot/checks.cpp
  public:
    explicit Checks(const LimitTable& limits);       // src/checks.cpp, at boot
    [[nodiscard]] std::uint32_t evaluate(const ports::OrderRequest& r, std::uint32_t& row) const noexcept;
    void commit(const ports::OrderRequest& r, std::uint32_t row) noexcept;
    void on_event(const RiskEvent& e) noexcept;
    APP_COLD Error reject(std::uint32_t flags, std::uint32_t row) noexcept;
  private:
    struct Reference { Price px, px_10s; WallTime ts; std::int64_t band; bool valid; };  // rows 6–8
    struct Position { std::int64_t net = 0, open_buy = 0, open_sell = 0; };             // row 13
    struct OwnTop { Price bid{Price::kNull}, ask{Price::kNull}; };                      // row 12
    struct Recent { std::uint64_t key = 0; WallTime ts{}; };                             // row 11
    struct Bucket { std::int64_t level = 0; WallTime last{}; };  // row 16, tokens × window-ns units
    struct Otr { std::int64_t msgs = 0, trades = 0; };           // row 15
    [[nodiscard]] std::int64_t refilled(const ports::OrderRequest& r) const noexcept;
    LimitTable limits_;                              // own copy: a limit change overwrites one row
    std::vector<Reference> ref_;                     // per instrument
    std::vector<Position> pos_;                      // per limit row, Qty mantissas
    std::vector<OwnTop> own_;                        // [instrument × stp_groups + group]
    std::vector<std::array<Recent, kCacheLine / sizeof(Recent)>> dup_;  // 4 ways = one cache line
    std::vector<std::array<Bucket, 2>> buckets_;     // per session: new/replace, cancel
    std::vector<Otr> otr_;                           // per session
    std::vector<std::uint8_t> enabled_;              // per strategy
    std::array<std::vector<std::uint8_t>, kScopes> killed_;  // latched until a journaled reset
    std::array<std::vector<Wide>, kScopes> exposure_;        // gross notional: open + filled
    std::array<std::uint64_t, 16> rejects_{};        // per row, exported as counters
};
using RiskResult = expected<void, Error>;            // Error{kRisk… code, limit-row id}
template <class Gateway>
class Chain {                                        // the only object bound to the gateway port
    static_assert(ports::GatewayPort<Gateway>);
  public:  // boot-only constructor: a bad_alloc ends in the project terminate handler
    Chain(Gateway& gateway, const LimitTable& limits) noexcept : gateway_{&gateway}, checks_{limits} {}
    [[nodiscard]] RiskResult submit(const ports::OrderRequest& request) noexcept {  // new, replace, cancel
        std::uint32_t row = 0;
        if (const std::uint32_t flags = checks_.evaluate(request, row); flags != 0) [[unlikely]] {
            return fail(checks_.reject(flags, row));
        }
        if (auto sent = gateway_->send(ports::ApprovedOrder{request}); !sent.has_value()) {
            return fail(Error{sent.error(), 0});     // try_push false: nothing committed, the OMS keeps it
        }
        checks_.commit(request, row);                // counts from approval, never from the venue ack
        return {};
    }
    void on_event(const RiskEvent& event) noexcept { checks_.on_event(event); }
  private:
    Gateway* gateway_;                               // borrowed: the composition root owns the ring
    Checks checks_;
};
}  // namespace app::risk
```

## 3. The checks

```cpp
// libs/risk/src/hot/checks.cpp — per request and per record: no allocation, lock, clock read or throw
#include <app/risk/chain.hpp>

#include <algorithm>
#include <bit>
#include <utility>
namespace app::risk {
namespace {
enum class Row : std::uint8_t {  // pre-trade-risk.md §2 rows 1–16; catalog order = reporting precedence
    kKill, kStrategy, kAttribution, kRestricted, kLimitRow, kReference, kCollar, kCollarWindow, kOrderQty,
    kOrderValue, kDuplicate, kSelfTrade, kPosition, kExposure, kOrderTradeRatio, kMsgRate, kCount
};
constexpr ErrorCode code_of(std::size_t row) noexcept { return static_cast<ErrorCode>(1001U + row); }  // §2
constexpr std::size_t at(Scope s) noexcept { return static_cast<std::size_t>(s); }
constexpr std::uint32_t bit(Row row, bool failed) noexcept {
    return static_cast<std::uint32_t>(failed) << static_cast<std::uint32_t>(row);
}
constexpr Wide gross(Price px, Qty qty) noexcept {  // sign-free notional
    return notional(px, qty) < 0 ? -notional(px, qty) : notional(px, qty);
}
constexpr bool outside(Price px, Price ref, std::int64_t band) noexcept {  // no reference: fail closed
    return ref.m == Price::kNull || Wide{px.m} - ref.m > band || Wide{ref.m} - px.m > band;
}
std::uint64_t dup_key(const ports::OrderRequest& r) noexcept {  // multiply-xor mix of the row 11 fields
    const auto side = static_cast<std::uint64_t>(r.side) << 63U;
    std::uint64_t x = ((std::uint64_t{r.account_id} << 32U) | r.instrument) * 0x9E3779B97F4A7C15ULL;
    x = (x ^ static_cast<std::uint64_t>(r.px.m) ^ side) * 0xBF58476D1CE4E5B9ULL;
    x = (x ^ static_cast<std::uint64_t>(r.qty.m)) * 0x94D049BB133111EBULL;
    return x ^ (x >> 31U);
}
std::array<std::pair<Scope, std::uint32_t>, 3> exposure_keys(const ports::OrderRequest& o) noexcept {
    return {{{Scope::kAccount, o.account_id}, {Scope::kDesk, o.desk_id}, {Scope::kFirm, 0U}}};  // row 14
}
}  // namespace

std::uint32_t Checks::evaluate(const ports::OrderRequest& r, std::uint32_t& row) const noexcept {
    const std::size_t accounts = limits_.ids[at(Scope::kAccount)];
    if (r.instrument >= ref_.size() || r.session >= otr_.size() || r.account_id >= accounts ||
        r.algo_id >= limits_.ids[at(Scope::kStrategy)] || r.trader_id >= limits_.ids[at(Scope::kTrader)] ||
        r.desk_id >= limits_.ids[at(Scope::kDesk)] || r.venue >= limits_.ids[at(Scope::kVenue)]) {
        return bit(Row::kLimitRow, true);            // an id outside the tables indexes nothing
    }
    const SessionLimits& ses = limits_.sessions[r.session];
    if (r.kind == ports::RequestKind::kCancel) {     // no limit row, passes a kill: its own bucket only
        return bit(Row::kMsgRate, refilled(r) < ses.window.count());
    }
    row = limits_.row_of[std::size_t{r.instrument} * accounts + r.account_id];
    const LimitRow& lim = limits_.rows[row];         // rows[0] is all zero; row 5 still reports first
    const InstrumentLimits& ins = limits_.instruments[r.instrument];
    const Reference& ref = ref_[r.instrument];
    const Position& pos = pos_[row];
    const Otr& otr = otr_[r.session];
    const std::size_t auth = std::size_t{r.trader_id} * accounts + r.account_id;  // row 4
    const std::int64_t trades = std::max<std::int64_t>(otr.trades, 1);  // row 15 in basis points
    const OwnTop& own =
        own_[std::size_t{r.instrument} * limits_.stp_groups + limits_.stp_group_of[r.account_id]];
    const bool buy = r.side == Side::kBuy;
    const Wide value = gross(r.px, r.qty);
    const Wide worst = Wide{pos.net} + (buy ? Wide{pos.open_buy} + r.qty.m : -Wide{pos.open_sell} - r.qty.m);
    const std::uint64_t key = dup_key(r);
    const auto seen = [&](const Recent& s) { return s.key == key && r.ts - s.ts < Nanos{1'000'000'000}; };
    const auto killed = [this](Scope s, std::uint32_t id) { return killed_[at(s)][id] != 0; };
    const auto over = [&](const auto& k) {
        return exposure_[at(k.first)][k.second] + value > limits_.max_exposure[at(k.first)][k.second];
    };
    return bit(Row::kKill, killed(Scope::kFirm, 0) || killed(Scope::kDesk, r.desk_id) ||
                               killed(Scope::kTrader, r.trader_id) || killed(Scope::kStrategy, r.algo_id) ||
                               killed(Scope::kAccount, r.account_id) || killed(Scope::kVenue, r.venue)) |
           bit(Row::kStrategy, enabled_[r.algo_id] == 0) |
           bit(Row::kAttribution, r.algo_id == 0 || r.trader_id == 0 || r.desk_id == 0 || r.account_id == 0) |
           bit(Row::kRestricted, ins.restricted || limits_.authorised[auth] == 0) |
           bit(Row::kLimitRow, row == 0) |
           bit(Row::kReference, !ref.valid || r.ts - ref.ts > ins.ref_max_age) |
           bit(Row::kCollar, outside(r.px, ref.px, ref.band)) |
           bit(Row::kCollarWindow, outside(r.px, ref.px_10s, ref.band)) |
           bit(Row::kOrderQty, r.qty > lim.max_order_qty) |
           bit(Row::kOrderValue, value > lim.max_order_value) |
           bit(Row::kDuplicate, (r.flags & ports::kIntentionalRepeat) == 0 &&
                                    std::ranges::any_of(dup_[key & (dup_.size() - 1)], seen)) |
           bit(Row::kSelfTrade, buy ? own.ask.m != Price::kNull && r.px >= own.ask
                                    : own.bid.m != Price::kNull && r.px <= own.bid) |
           bit(Row::kPosition, buy ? worst > lim.max_long.m : worst < -Wide{lim.max_short.m}) |
           bit(Row::kExposure, std::ranges::any_of(exposure_keys(r), over)) |
           bit(Row::kOrderTradeRatio, (otr.msgs + 1) * 10'000 >= (ses.otr_limit_bps - 5'000) * trades) |
           bit(Row::kMsgRate, refilled(r) < ses.window.count());
}
void Checks::commit(const ports::OrderRequest& r, std::uint32_t row) noexcept {
    const auto cls = static_cast<std::size_t>(r.kind == ports::RequestKind::kCancel);
    ++otr_[r.session].msgs;                          // entries, modifications and cancels (row 15)
    buckets_[r.session][cls] = Bucket{refilled(r) - limits_.sessions[r.session].window.count(), r.ts};
    if (cls == 1) {
        return;                                      // a cancel moves no limit state
    }
    Position& pos = pos_[row];
    (r.side == Side::kBuy ? pos.open_buy : pos.open_sell) += r.qty.m;  // bounded by row 13
    const Wide value = gross(r.px, r.qty);           // bounded by row 14
    std::ranges::for_each(exposure_keys(r),
                          [&](const auto& k) { exposure_[at(k.first)][k.second] += value; });
    const std::uint64_t key = dup_key(r);            // row 11: a stale or equal way, else the oldest
    const auto age = [key](const Recent& s) { return s.key == key ? WallTime{} : s.ts; };
    *std::ranges::min_element(dup_[key & (dup_.size() - 1)], {}, age) = Recent{key, r.ts};
}
Error Checks::reject(std::uint32_t flags, std::uint32_t row) noexcept {
    const auto first = static_cast<std::size_t>(std::countr_zero(flags));
    ++rejects_[first];                               // the OMS logs the denial once, with the code
    return Error{code_of(first), static_cast<std::int32_t>(row)};
}
std::int64_t Checks::refilled(const ports::OrderRequest& r) const noexcept {  // boot: tokens × window < 2^62
    const auto cls = static_cast<std::size_t>(r.kind == ports::RequestKind::kCancel);
    const SessionLimits& s = limits_.sessions[r.session];
    const Bucket& b = buckets_[r.session][cls];
    const std::int64_t elapsed = std::min((r.ts - b.last).count(), s.window.count());
    return std::min(b.level + elapsed * s.tokens[cls], s.tokens[cls] * s.window.count());
}
}  // namespace app::risk
```

## 4. Tests (`libs/risk/tests/chain_test.cpp`, one accept and one deny test per row besides these)

| Test | Asserts |
|---|---|
| `ReportsKillAndLimitRowWhenSeveralRowsFail` | firm kill + collar + qty failing: `kRiskKillSwitchActive`, `detail` 1, no push |
| `DeniesRefPriceStaleWhenBookIsNotValid` | `kReference` with `flag` false: `kRiskRefPriceStale` (fail closed) |
| `TakesNoTokenFromDeniedOrderWhenBucketEmpties` | a collar denial, 4 approvals, then `kRiskMsgRate` (4 per s) |
| `ReleasesExposureWhenOrderIsDone` | third order `kRiskExposureLimit`; pushed after `kDone` of the first |
| `PushesCancelWhenFirmIsKilled` | the cancel is pushed; a new order gets `kRiskKillSwitchActive` |
| `CommitsNothingWhenRingRefusesCancel` | the fake egress refuses: its code returns, no token or message counted |

## 5. Benchmark

```cpp
// tests/bench/risk/risk_chain_bench.cpp — checks + fill per order; gate: quality/benchmarking-and-profiling
#include <app/risk/chain.hpp>
#include <benchmark/benchmark.h>

static void BM_RiskCheckAndFill(benchmark::State& state) {
    constexpr std::int64_t kBig = std::int64_t{1} << 60;  // finite limits the run never reaches
    const app::risk::LimitTable limits{
        .rows = {{}, {app::Qty{kBig}, kBig, app::Qty{kBig}, app::Qty{kBig}}}, .row_of = {0, 0, 0, 1},
        .instruments = {{}, {app::Price{kBig}, 10'000, app::Nanos{kBig}, false}},
        .sessions = {{{1'000'000, 1'000'000}, app::Nanos{1'000'000'000}, 50'000}}, .stp_group_of = {0, 0},
        .authorised = {0, 0, 0, 1}, .max_exposure = {{{kBig}, {0, kBig}, {}, {}, {0, kBig}, {}}},
        .ids = {1, 2, 2, 2, 2, 1}, .stp_groups = 1, .dup_buckets = 1024};
    app::risk::Checks checks{limits};
    app::ports::OrderRequest req{.px = app::Price{10'000}, .qty = app::Qty{1}, .instrument = 1,
                                 .account_id = 1, .algo_id = 1, .trader_id = 1, .desk_id = 1};
    using Kind = app::risk::RiskEvent::Kind;
    checks.on_event({.kind = Kind::kReference, .flag = true, .id = 1, .px = req.px, .px2 = req.px});
    for (auto _ : state) {
        req.ts = req.ts + app::Nanos{1'000'000'001};  // past the duplicate window; buckets refilled
        std::uint32_t row = 0;
        std::uint32_t flags = checks.evaluate(req, row);
        if (flags == 0) {
            checks.commit(req, row);
        }
        checks.on_event({.kind = Kind::kFill, .px = req.px, .qty = req.qty, .ts = req.ts, .order = &req});
        benchmark::DoNotOptimize(flags);
    }
    state.SetItemsProcessed(state.iterations());
}
BENCHMARK(BM_RiskCheckAndFill);
```

## Anti-patterns

- A `send(` overload taking `OrderRequest` on the engine side — only `ApprovedOrder` enters the ring.
- `open_buy +=`, `exposure_` writes or a token taken in `evaluate()` — state moves in `commit()` only.
- `return fail(` after each row in the hot function — one flag word, one `[[unlikely]]` branch.
- A cancel counted as sent, or dropped, after `send()` failed — the error returns; the OMS resubmits it.

## Sources

- RTS 6, Delegated Regulation (EU) 2017/589 — https://eur-lex.europa.eu/eli/reg_del/2017/589/oj/eng · 17 CFR § 240.15c3-5 — https://www.law.cornell.edu/cfr/text/17/240.15c3-5 · FINRA Regulatory Notice 15-09 — https://www.finra.org/rules-guidance/notices/15-09 · CME Kill Switch — https://cmegroupclientsite.atlassian.net/wiki/spaces/EPICSANDBOX/pages/457088324/Kill+Switch
- C. Cook, When a Microsecond Is an Eternity (CppCon 2017) — https://github.com/CppCon/CppCon2017/blob/master/Presentations/When%20a%20Microsecond%20Is%20an%20Eternity/When%20a%20Microsecond%20Is%20an%20Eternity%20-%20Carl%20Cook%20-%20CppCon%202017.pdf · google/benchmark user guide — https://github.com/google/benchmark/blob/main/docs/user_guide.md

See also: [examples/order-state-machine.md](examples/order-state-machine.md) ·
[examples/feature-example.md](examples/feature-example.md) · [quality/testing.md](quality/testing.md)

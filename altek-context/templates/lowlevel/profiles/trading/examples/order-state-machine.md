# Example: order state machine

The C++ reference of [domain/order-lifecycle.md](domain/order-lifecycle.md): `OrderState`, the `PendingOp`
overlay, the (state, event) table, fill checks, cancel and replace admission, the reported `OrdStatus` and
the table-driven test; rules stay in that doc. Risk chain: [examples/risk-chain.md](examples/risk-chain.md).

## 1. How to adapt it

- Listings: `order.hpp`, the `src/hot/` transitions and the unit test, each headed by its path; codes are
  `ErrorCode::kOms…` ([standards/error-handling.md](standards/error-handling.md)), `ErrorCode{}` (0) = none;
  `ports::VenueEvent`, `RequestKind`, `Cause`: [examples/feature-example.md](examples/feature-example.md) §2.
  The benchmark `tests/bench/oms/transitions_bench.cpp` (not shown) times `apply()` per event kind.
- Keep the mechanics: `apply()`, `cancel()` and `replace()` return the next `Order`, so a refused event
  changes nothing; one `kTable` lookup decides every pair; an owner-doc row change edits `kTable` and the
  test oracle in the same PR.
- The caller, `Oms::apply()`, resolves the order by the id maps (none: `OMS_UNKNOWN_EXECUTION`), applies a
  session-wide `kUnknown` (`req_id` 0) to each open order in `OrderId` order, passes `exec_id_seen` from
  the order's applied-id list, stores the result and emits one `OrderEvent`; refusals and alerts go to
  `APP_COLD` handlers ([standards/hot-path-discipline.md](standards/hot-path-discipline.md)), and an
  `OMS_FILL_GAP` alert also sends a status query; `send_cancel`: call `cancel()`. Overflow rules:
  [standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md) §3.

## 2. Types and transitions

```cpp
// libs/oms/include/app/oms/order.hpp — Allocation: none (Order values live in the order-table pool)
#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>

#include <app/common/expected.hpp>
#include <app/common/fixed_point.hpp>  // Price, Qty, Wide, notional()
#include <app/ports/gateway.hpp>       // VenueEvent, RequestKind, Cause
namespace app::oms {
using ports::RequestKind;
enum class OrderState : std::uint8_t {  // owner doc §2 order; C: OMS_STATE_*
    kPendingNew, kDenied, kNew, kPartiallyFilled, kFilled, kDoneForDay,
    kCanceled, kSuspended, kRejected, kExpired, kUnknown, kCount
};
enum class PendingOp : std::uint8_t { kNone, kCancel, kReplace };  // overlay while a request is out
// OrdStatus(39) and App. D rank (higher wins) per state; kSuspended 6 and kExpired 5 are template defaults
struct Status { char ord_status; std::uint8_t rank; };
inline constexpr std::array<Status, 11> kStatusOf{{{'A', 2}, {'8', 2}, {'0', 2}, {'1', 4}, {'2', 8},
                                                   {'3', 10}, {'4', 5}, {'9', 6}, {'8', 2}, {'C', 5},
                                                   {'\0', 0}}};  // kUnknown: internal, never reported
inline constexpr std::array<Status, 3> kOverlayStatus{{{'\0', 0}, {'6', 12}, {'E', 11}}};
struct Order {                   // one slot of the order table; only the OMS writes it
    std::uint64_t id;            // OrderId
    std::uint64_t accepted_req;  // the request id the venue knows: the next OrigClOrdID(41)
    std::uint64_t pending_req;   // the outstanding cancel or replace; 0 = none
    Wide cum_notional;           // Σ last_qty × last_px
    Price px;
    Price pending_px;            // replace in flight
    Qty order_qty;
    Qty pending_qty;             // replace in flight: the new total
    Qty cum_qty;
    Qty leaves_qty;
    ErrorCode code;              // RISK_* (kDenied); VENUE_*, SESSION_* (rejects, unsolicited cancel); {} none
    OrderState state;
    PendingOp op;
    ports::Cause cause;          // cancel on disconnect, venue risk control, end of day
    bool cancel_queued;          // cancel asked while a replace was out (owner doc §6)
    friend constexpr bool operator==(const Order&, const Order&) = default;
};
struct Amend { Price px; Qty qty; };  // qty: the new total, as FIX OrderQty(38)
// Cancel or replace → the OrderRequest for risk::Chain. req_id: a new ClOrdID(11); orig_req_id: the last
// accepted id, never a pending one (OrigClOrdID(41)); qty: the wire quantity per the venue's qty_is_total.
struct Outbound { RequestKind kind; std::uint64_t req_id; std::uint64_t orig_req_id; Price px; Qty qty; };
struct Applied { Order order; ErrorCode alert; bool send_cancel; bool duplicate; };  // alert: overfill, fill gap
struct Admitted { Order order; std::optional<Outbound> send; };                     // empty: nothing leaves
[[nodiscard]] constexpr bool terminal(OrderState s) noexcept {
    return s == OrderState::kDenied || s == OrderState::kFilled || s == OrderState::kCanceled ||
           s == OrderState::kRejected || s == OrderState::kExpired;
}
[[nodiscard]] constexpr std::optional<char> ord_status(const Order& o) noexcept {  // never latest-wins
    if (o.state == OrderState::kUnknown) { return std::nullopt; }
    const Status s = kStatusOf[static_cast<std::size_t>(o.state)];
    const Status p = kOverlayStatus[static_cast<std::size_t>(o.op)];
    return p.rank > s.rank ? p.ord_status : s.ord_status;
}
[[nodiscard]] constexpr Order denied(Order o, ErrorCode risk) noexcept {  // submit step 5: never sent
    o.state = OrderState::kDenied;
    o.code = risk;  // the RISK_* code
    o.leaves_qty = Qty{0};
    return o;
}
[[nodiscard]] expected<Applied, ErrorCode> apply(const Order& o, const ports::VenueEvent& ev,
                                                 bool exec_id_seen) noexcept;
[[nodiscard]] expected<Admitted, ErrorCode> cancel(const Order& o, std::uint64_t req_id) noexcept;
[[nodiscard]] expected<Admitted, ErrorCode> replace(const Order& o, const Amend& a, std::uint64_t req_id,
                                                    bool qty_is_total) noexcept;
}  // namespace app::oms
```
```cpp
// libs/oms/src/hot/transitions.cpp — per event: no allocation, lock, clock read or throw
#include <app/oms/order.hpp>

#include <algorithm>
#include <array>
#include <app/common/checked.hpp>  // app::checked_add
namespace app::oms {
namespace {
using S = OrderState;
using K = ports::VenueEvent::Kind;
enum class Rule : std::uint8_t { kInvalid, kTo, kByQty, kStay, kReported, kBust };
struct Cell { Rule rule; S to; };
template <class E> constexpr std::size_t at(E e) noexcept { return static_cast<std::size_t>(e); }
constexpr auto kTable = [] {  // owner doc §3, row by row; every other pair stays kInvalid
    std::array<std::array<Cell, at(K::kCount)>, at(S::kCount)> t{};
    const auto set = [&t](auto from, K ev, Rule rule, S to = S::kCount) {  // from: a predicate on states
        for (std::size_t s = 0; s < t.size(); ++s) {                        // hot-loop: transitions_bench
            if (from(static_cast<S>(s))) { t[s][at(ev)] = Cell{rule, to}; }
        }
    };
    const auto any = [](S) { return true; };
    const auto sent = [](S s) { return s != S::kDenied; };  // "late" needs a request that left
    const auto open = [](S s) { return !terminal(s); };
    const auto in = [](auto... v) { return [=](S s) { return ((s == v) || ...); }; };
    set(sent, K::kAck, Rule::kStay);  // a late ack, replaced or pending stores ids only
    set(sent, K::kReplaced, Rule::kStay);
    set(any, K::kPending, Rule::kStay);
    set(any, K::kCancelRejected, Rule::kStay);  // only under its own overlay: refusal()
    set(any, K::kReplaceRejected, Rule::kStay);
    set(any, K::kBust, Rule::kBust);
    set(in(S::kPendingNew), K::kAck, Rule::kTo, S::kNew);
    set(in(S::kPendingNew), K::kRejected, Rule::kTo, S::kRejected);
    set(in(S::kPendingNew), K::kLocalReject, Rule::kTo, S::kRejected);  // the new order never left
    set(in(S::kPendingNew, S::kNew, S::kPartiallyFilled), K::kFill, Rule::kByQty);
    set(in(S::kNew, S::kPartiallyFilled), K::kReplaced, Rule::kByQty);
    set(in(S::kNew, S::kPartiallyFilled), K::kDoneForDay, Rule::kTo, S::kDoneForDay);
    set(in(S::kNew, S::kPartiallyFilled), K::kSuspended, Rule::kTo, S::kSuspended);
    set(in(S::kDoneForDay, S::kSuspended), K::kRestated, Rule::kByQty);
    set(in(S::kDoneForDay, S::kSuspended), K::kAck, Rule::kByQty);
    set(open, K::kCanceled, Rule::kTo, S::kCanceled);
    set(open, K::kExpired, Rule::kTo, S::kExpired);
    set(open, K::kUnknown, Rule::kTo, S::kUnknown);
    set(in(S::kUnknown), K::kFill, Rule::kStay);        // quantities first,
    set(in(S::kUnknown), K::kStatus, Rule::kReported);  // then the state the venue reports
    return t;
}();
constexpr S by_qty(const Order& o) noexcept {
    return o.cum_qty.m == 0 ? S::kNew : o.cum_qty < o.order_qty ? S::kPartiallyFilled : S::kFilled;
}
constexpr std::optional<S> reported(const Order& o, char status) noexcept {  // OrdStatus of a status reply
    if (status == '6' || status == 'E') { return by_qty(o); }  // a request pending at the venue: working
    for (std::size_t s = 0; s < kStatusOf.size(); ++s) {       // hot-loop: transitions_bench
        const bool match = status != '\0' && kStatusOf[s].ord_status == status;
        if (match && static_cast<S>(s) != S::kDenied) { return static_cast<S>(s); }
    }
    return std::nullopt;  // Stopped, Calculated: the table cannot express it, a break (owner doc §7)
}
ErrorCode refusal(const Order& o, const ports::VenueEvent& ev, Cell cell) noexcept {  // {} = applies
    const bool unanswered = (ev.kind == K::kCancelRejected && o.op != PendingOp::kCancel) ||
                            (ev.kind == K::kReplaceRejected && o.op != PendingOp::kReplace);
    if (cell.rule == Rule::kInvalid || unanswered ||
        (cell.rule == Rule::kReported && !reported(o, ev.ord_status).has_value())) {
        return ErrorCode::kOmsInvalidTransition;
    }
    if (cell.rule == Rule::kBust) { return ErrorCode::kOmsTradeBust; }
    if (ev.kind == K::kFill && ev.last_qty.m <= 0) { return ErrorCode::kOmsFillInvalid; }
    const auto cum = checked_add(o.cum_qty.m, ev.kind == K::kFill ? ev.last_qty.m : std::int64_t{0});
    const bool counts = ev.kind == K::kFill || cell.rule == Rule::kReported;  // missing fills come first
    return counts && (!cum.has_value() || *cum != ev.cum_qty.m) ? ErrorCode::kOmsFillGap : ErrorCode{};
}
}  // namespace
expected<Applied, ErrorCode> apply(const Order& o, const ports::VenueEvent& msg,
                                   bool exec_id_seen) noexcept {
    if (exec_id_seen) { return Applied{o, ErrorCode{}, false, true}; }  // ignored; the caller counts it
    ports::VenueEvent ev = msg;  // a local reject of the outstanding request answers it like a 35=9
    const bool answers = ev.kind == K::kLocalReject && o.op != PendingOp::kNone && ev.req_id == o.pending_req;
    ev.kind = !answers ? ev.kind : o.op == PendingOp::kCancel ? K::kCancelRejected : K::kReplaceRejected;
    const Cell cell = kTable[at(o.state)][at(ev.kind)];
    const ErrorCode refused = refusal(o, ev, cell);
    Applied out{o, refused, false, false};  // alert: OMS_FILL_GAP here, OMS_OVERFILL below
    Order& n = out.order;
    if (refused == ErrorCode::kOmsFillGap) [[unlikely]] { n.state = S::kUnknown; return out; }
    if (refused != ErrorCode{}) [[unlikely]] { return fail(refused); }
    if (ev.kind == K::kFill) {  // refusal() proved the sum fits and equals the venue's cum_qty
        n.cum_qty = Qty{o.cum_qty.m + ev.last_qty.m};
        n.cum_notional += notional(ev.last_px, ev.last_qty);  // |Σ| ≤ 2^63 · 2^63: fits in 128 bits
        out.alert = n.cum_qty > n.order_qty ? ErrorCode::kOmsOverfill : ErrorCode{};  // applied anyway
    }
    if (ev.kind == K::kReplaced && o.op == PendingOp::kReplace) {  // the venue knows the replace id now
        n.accepted_req = o.pending_req;
        if (cell.rule == Rule::kByQty) { n.px = o.pending_px; n.order_qty = o.pending_qty; }
    }
    const bool has_cause = cell.to == S::kRejected || ev.kind == K::kCanceled || ev.kind == K::kRestated;
    n.code = has_cause ? ev.code : n.code;  // VENUE_*, SESSION_*; ErrorCode{} for a requested cancel
    n.cause = has_cause ? ev.cause : n.cause;
    if (cell.rule == Rule::kTo) { n.state = cell.to; }
    if (cell.rule == Rule::kByQty) { n.state = by_qty(n); }
    if (cell.rule == Rule::kReported) { n.state = *reported(n, ev.ord_status); }
    const bool replace_answered = ev.kind == K::kReplaced || ev.kind == K::kReplaceRejected;
    if (replace_answered || ev.kind == K::kCanceled || ev.kind == K::kCancelRejected) {
        n.op = PendingOp::kNone;  // answered; a fill leaves the overlay until then
        n.pending_req = 0;
    }
    out.send_cancel = o.cancel_queued && replace_answered && !terminal(n.state);
    n.cancel_queued = o.cancel_queued && !out.send_cancel && !terminal(n.state);
    n.leaves_qty = Qty{terminal(n.state) ? 0 : std::max<std::int64_t>(0, n.order_qty.m - n.cum_qty.m)};
    return out;
}
expected<Admitted, ErrorCode> cancel(const Order& o, std::uint64_t req_id) noexcept {
    const ErrorCode refused = o.state == S::kUnknown ? ErrorCode::kOmsOrderStateUnknown
                              : terminal(o.state)    ? ErrorCode::kOmsOrderNotCancellable
                                                     : ErrorCode{};
    if (refused != ErrorCode{}) [[unlikely]] { return fail(refused); }
    Admitted out{o, std::nullopt};  // a cancel already out: idempotent, nothing sent
    if (o.op == PendingOp::kReplace) { out.order.cancel_queued = true; }  // sent when the replace is answered
    if (o.op == PendingOp::kNone) {
        out.order.op = PendingOp::kCancel;
        out.order.pending_req = req_id;
        out.send = Outbound{RequestKind::kCancel, req_id, o.accepted_req, o.px, o.order_qty};
    }
    return out;
}
expected<Admitted, ErrorCode> replace(const Order& o, const Amend& a, std::uint64_t req_id,
                                      bool qty_is_total) noexcept {
    const bool working = o.state == S::kNew || o.state == S::kPartiallyFilled;
    const ErrorCode refused = o.state == S::kUnknown     ? ErrorCode::kOmsOrderStateUnknown
                              : !working                 ? ErrorCode::kOmsOrderNotReplaceable
                              : o.op != PendingOp::kNone ? ErrorCode::kOmsRequestPending
                              : a.qty <= o.cum_qty       ? ErrorCode::kOmsReplaceQtyInvalid
                                                         : ErrorCode{};
    if (refused != ErrorCode{}) [[unlikely]] { return fail(refused); }
    const Qty wire = qty_is_total ? a.qty : Qty{a.qty.m - o.cum_qty.m};  // 500 total, 100 done: 500 | 400
    Admitted out{o, Outbound{RequestKind::kReplace, req_id, o.accepted_req, a.px, wire}};
    out.order.op = PendingOp::kReplace;
    out.order.pending_req = req_id;
    out.order.pending_px = a.px;
    out.order.pending_qty = a.qty;
    return out;
}
}  // namespace app::oms
```

## 3. Tests

```cpp
// libs/oms/tests/transitions_test.cpp — the oracle is the owner doc's §3 table, written apart from kTable
#include <app/oms/order.hpp>
#include <gtest/gtest.h>

#include <array>
#include <string_view>
namespace {
using app::ErrorCode;
using app::oms::Order;
using S = app::oms::OrderState;
using K = app::ports::VenueEvent::Kind;
// Rows follow VenueEvent::Kind, columns OrderState. P d N p F D X S R E U: the state after the event;
// '.' unchanged, '-' OMS_INVALID_TRANSITION, 'B' OMS_TRADE_BUST. No overlay is set in these orders.
constexpr std::string_view kStates = "PdNpFDXSREU";
constexpr std::array<std::string_view, 16> kOracle{
    "N-...p.N...", "R----------", "p-pp------.",   // ack, rejected, fill
    ".-Np.......", "--DD-------", "--SS-------",   // replaced, done_for_day, suspended
    "-----p-N---", "X-XX-X-X--X", "E-EE-E-E--E",   // restated, canceled, expired
    "U-UU-U-U--U", "----------p", "-----------",   // unknown, status "1", cancel_rejected
    "-----------", "...........", "BBBBBBBBBBB",   // replace_rejected, pending, bust
    "R----------"};                                 // local_reject; no overlay here, so the new order
constexpr std::array<std::int64_t, 11> kCum{0, 0, 0, 100, 500, 100, 100, 0, 0, 0, 100};  // per state
Order in(S state, std::int64_t cum) {  // 500 at 10 000, request 7 accepted
    return {.id = 1, .accepted_req = 7, .px = app::Price{10'000}, .order_qty = app::Qty{500},
            .cum_qty = app::Qty{cum}, .leaves_qty = app::Qty{500 - cum}, .state = state};
}
app::ports::VenueEvent event(K kind, const Order& o) {  // a fill adds 100 at 10 000; a status says "1"
    return {.last_px = app::Price{10'000}, .last_qty = app::Qty{100},
            .cum_qty = app::Qty{o.cum_qty.m + (kind == K::kFill ? 100 : 0)}, .kind = kind, .ord_status = '1'};
}
ErrorCode code_of(const auto& r) { return r.has_value() ? ErrorCode{} : r.error(); }
TEST(OrderTransitionTest, MatchesOwnerTableWhenEveryPairIsApplied) {
    for (std::size_t s = 0; s < kStates.size(); ++s) {  // raw-loop: index-pairing (state, event)
        for (std::size_t k = 0; k < kOracle.size(); ++k) {
            SCOPED_TRACE(::testing::Message() << "state " << kStates[s] << ", event " << k);
            const Order before = in(static_cast<S>(s), kCum[s]);
            const auto r = app::oms::apply(before, event(static_cast<K>(k), before), false);
            const char want = kOracle[k][s];
            const ErrorCode code = want == '-' ? ErrorCode::kOmsInvalidTransition : ErrorCode::kOmsTradeBust;
            if (want == '-' || want == 'B') {
                EXPECT_EQ(code_of(r), code);
            } else {
                ASSERT_TRUE(r.has_value());
                EXPECT_EQ(kStates[static_cast<std::size_t>(r->order.state)], want == '.' ? kStates[s] : want);
            }
        }
    }
}
}  // namespace
```

The required cases of the owner doc §8 sit in the same file, built from `in()` and `event()`:

| Case | Test | Steps → expected |
|---|---|---|
| fill before ack | `KeepsFillWhenAckArrivesAfterIt` | `kPendingNew` + fill 100 → `kPartiallyFilled`; the late ack keeps it, `leaves_qty` 400 |
| risk denial | `KeepsRiskCodeWhenDenied` | `denied(o, kRiskPriceCollar)` → `kDenied`, the code kept, `ord_status` `8`; `cancel()` → `OMS_ORDER_NOT_CANCELLABLE` |
| cancel racing the last fill | `ReportsPendingCancelOverFilledWhenCancelRacesLastFill` | 400 of 500 filled; `cancel(o, 8)` sends `orig_req_id` 7; fill 100 → `kFilled`, `ord_status` `6` (12 > 8); `cancel_rejected` → `2`, overlay cleared |
| duplicate `exec_id` | `IgnoresReportWhenExecIdWasApplied` | a resent `canceled` on `kCanceled` with `exec_id_seen` → `duplicate`, the order equal, no `OMS_INVALID_TRANSITION` |
| both `qty_is_total` values | `SendsTotalOrOpenQtyByCapabilityWhenReplacing` | 100 of 500 filled, amend to 500: `true` → wire 500, `false` → wire 400; `replaced` → `leaves_qty` 400; amend to 100 → `OMS_REPLACE_QTY_INVALID`; a cancel during the replace is queued and `replaced` returns `send_cancel` |
| session loss | `ResolvesFillsThenStatusWhenSessionIsLost` | `kNew` + unknown → `kUnknown`; `cancel()` → `OMS_ORDER_STATE_UNKNOWN`; status with `cum_qty` 100 → alert `OMS_FILL_GAP`, still `kUnknown`; fill 100 → still `kUnknown`; status `1` → `kPartiallyFilled` |
| local reject | `KeepsStateWhenCancelIsRejectedLocally` | `kNew`, `cancel(o, 8)`; `kLocalReject` for `req_id` 8 with `SESSION_NOT_ESTABLISHED` → still `kNew`, overlay cleared, `code` unchanged; the same event under a replace with a queued cancel returns `send_cancel` |

## Anti-patterns

- A `switch (ev.kind)` per handler choosing the next state — one `kTable[state][event]` lookup.
- `o.cum_qty.m +=` or `o.op =` on the stored slot before `refusal()` passed — return the next value.
- `orig_req_id = o.pending_req` — `OrigClOrdID(41)` comes from `accepted_req`.
- A cancel sent while `op == PendingOp::kReplace` — set `cancel_queued`; `apply()` returns `send_cancel`.
- `ord_status(o) == '8'` to tell a risk denial from a venue reject — compare `OrderState`.
- An oracle row copied from `kTable`; a refused pair checked by `has_value()` alone — assert `code_of(r)`.

## Sources

- OnixS FIX 4.4 Appendix D — https://www.onixs.biz/fix-dictionary/4.4/app_d.html · FIX 5.0 SP2 Appendix D — https://www.onixs.biz/fix-dictionary/5.0.SP2/app_d.html · B2BITS, FIX 4.2 Appendix D — https://www.b2bits.com/fixopaedia/appendices/fix_42_appendix_d.html · InfoReach, OrdStatus(39) — https://www.inforeachinc.com/fix-dictionary/fix_4_4_fields_ordstatus · OnixS, Inside the FIX session layer — https://www.onixs.biz/insights/inside-the-fix-session-layer
- NautilusTrader, Orders — https://nautilustrader.io/docs/latest/concepts/orders/ · Nasdaq OUCH 5.0 — https://www.nasdaqtrader.com/content/technicalsupport/specifications/TradingProducts/Ouch5.0.pdf

See also: [domain/order-lifecycle.md](domain/order-lifecycle.md) · [quality/testing.md](quality/testing.md) ·
[examples/risk-chain.md](examples/risk-chain.md) · [examples/feature-example.md](examples/feature-example.md)

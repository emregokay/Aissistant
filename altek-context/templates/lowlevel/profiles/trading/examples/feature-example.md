# Example: feature — venue adapter

One feature through the gateway layer of {{PROJECT_NAME}}: order entry at a second venue, `acme` (FIX 4.4
over TCP), beside {{EXCHANGE}} — capability row, session, codec, order mapping, the paper twin, wiring and
tests. Rules stay in the linked owner docs; `acme`, its limits and its tags are feature values.

## 1. Walkthrough

| # | Step | Files (package `app`) | Owner |
|---|---|---|---|
| 1 | capability row for `acme` in the validated configuration (§2) | configuration schema and file | [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) §2 · [operations/trading-operations.md](operations/trading-operations.md) §4 |
| 2 | codec: acme's dictionary delta, the regenerated `fix_codec`, fuzz seeds (§3) | `libs/fix_codec/schema/acme.xml`, `tests/fuzz/corpus/fix_codec/` | [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) §5 |
| 3 | session: one `fix_session` instance configured from the row (§3) | `libs/fix_session/` (`platform`) | [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) §3–4 |
| 4 | adapter `acme_gateway`: `OrderRequest` → FIX, execution reports → `VenueEvent` (§4) | `libs/acme_gateway/` (`adapters`) | [architecture/trading-architecture.md](architecture/trading-architecture.md) §4 |
| 5 | paper twin, composition root and the rows of the owner tables (§5) | `libs/app/src/main.cpp` | [standards/simulation-and-replay.md](standards/simulation-and-replay.md) §1–2 |
| 6 | tests: mapping, session, conformance of both adapters, golden replay (§6) | `libs/acme_gateway/tests/`, `tests/integration/`, `tests/replay/` | [quality/testing.md](quality/testing.md) |
| 7 | PR and go-live: checklist, conformance run in acme's test environment, change record | PR, `docs/changes/` | [development/feature-checklist.md](development/feature-checklist.md) · [standards/regulatory-map.md](standards/regulatory-map.md) §5 |

- The order path does not change: the OMS writes the `kPendingNew` record, `risk::Chain` pushes the approved
  request into `orders.acme`, a denial ends in `kDenied`, and cancels take the same chain
  ([domain/order-lifecycle.md](domain/order-lifecycle.md) §1). A diff that also edits `libs/oms/`,
  `libs/risk/` or a strategy fails review ([architecture/architecture.md](architecture/architecture.md) §3).
<!-- IF:lowlevel.language=c -->
- C: `acme_gateway_create(const acme_gateway_config_t* cfg, acme_gateway_t** out)` returns a status and
  `acme_gateway_port()` the `gateway_port_t` (`send`, `caps`, `poll`) of
  [architecture/trading-architecture.md](architecture/trading-architecture.md) §4; `k_kind_of` is a
  `static const` array and the conformance suite runs over the port.
<!-- /IF -->

## 2. Port types and the capability row

The adapter is a `VenueAdapter` ([architecture/trading-architecture.md](architecture/trading-architecture.md)
§4) over the types below; the OMS applies each `VenueEvent`
([examples/order-state-machine.md](examples/order-state-machine.md)).

```cpp
// libs/ports/include/app/ports/gateway.hpp (excerpt) — ApprovedOrder, GatewayPort, VenueAdapter: owner docs
namespace app::ports {
enum class RequestKind : std::uint8_t { kNew, kCancel, kReplace };
// OrderRequest (examples/risk-chain.md §2) also carries RequestKind kind, std::uint64_t req_id and
// orig_req_id (venue request ids), OrdType ord_type, TimeInForce tif: domain/order-lifecycle.md §1, §4.
enum class Cause : std::uint8_t { kNone, kCancelOnDisconnect, kVenueRiskControl, kEndOfDay };
using ExecId = std::array<char, 32>;  // ExecID(17), zero-padded; all zero = the message has none
struct VenueEvent {                   // one venue message, written into a venue.<venue> slot
    enum class Kind : std::uint8_t {  // from ExecType(150) or 35=9 (§4), or from the session
        kAck, kRejected, kFill, kReplaced, kDoneForDay, kSuspended, kRestated, kCanceled, kExpired,
        kUnknown, kStatus, kCancelRejected, kReplaceRejected, kPending, kBust, kLocalReject, kCount
    };
    std::uint64_t req_id;             // parsed from ClOrdID(11); 0 = the whole session
    ExecId exec_id;
    Price last_px;                    // mantissas: the codec parsed the decimal text
    Qty last_qty;
    Qty cum_qty;                      // CumQty(14) as the venue reports it
    Qty leaves_qty;
    MonoTime t5_sent;                 // T5 and T7 of standards/latency-budget-and-measurement.md §4
    MonoTime t7_response;
    std::int32_t detail;              // venue reason: OrdRejReason(103), CxlRejReason(102)
    ErrorCode code;                   // VENUE_* or SESSION_*; ErrorCode{} = none
    std::uint16_t venue;
    Kind kind;
    Cause cause;                      // from ExecRestatementReason(378) or venue text
    char ord_status;                  // OrdStatus(39), read for kStatus
};
static_assert(std::is_trivially_copyable_v<VenueEvent> && sizeof(VenueEvent) <= 2 * kCacheLine);

struct VenueCaps {                    // the row of standards/protocols-and-sessions.md §2
    enum class Cod : std::uint8_t { kNone, kCancelAll, kCancelDay };
    enum class IdFormat : std::uint8_t { kFixString, kUuidV4, kUint32, kToken14 };
    struct Limit { std::uint32_t count; Nanos window; };
    std::array<Limit, 4> msg_limits;  // new/replace, cancel/mass action, quote, admin
    Nanos cod_interval;               // disconnect → venue cancel
    std::uint32_t replay_limit;       // largest retransmission the venue serves
    std::uint16_t heartbeat_min_s;
    std::uint16_t heartbeat_max_s;
    std::uint8_t stp_modes;           // bit set over the STP table of domain/pre-trade-risk.md
    std::uint8_t stp_level;           // identifier level the venue applies STP at
    std::uint8_t tif_mask;            // TimeInForce(59) values the venue accepts (OMS submit step 2)
    Cod cancel_on_disconnect;
    IdFormat client_id_format;
    bool resend_supported;
    bool qty_is_total;
    bool mass_cancel;
    bool kill_switch;
};
}  // namespace app::ports
```

| Field | `acme` (feature values from acme's specification) | Read by |
|---|---|---|
| `resend_supported` | `true`: gaps are recovered by `ResendRequest`; `141=Y` is never sent | `fix_session` (§3) |
| `cancel_on_disconnect`, `cod_interval` | `kCancelAll` after 1 s | session logon; the `venue-session-loss` runbook |
| `msg_limits` | new/replace 200 per s, cancel 400 per s, admin 20 per s; no quote class | risk buckets at 80 %: 160, 320, 16 ([domain/pre-trade-risk.md](domain/pre-trade-risk.md) §3) |
| `heartbeat_min_s`, `heartbeat_max_s` | 10 and 60; the session asks for 30 | `fix_session` |
| `client_id_format` | `kFixString`, ≤ 20 characters | the ClOrdID formatter (§4) |
| `qty_is_total` | `true`: `OrderQty(38)` of a replace is the new total | OMS `replace()` |
| `tif_mask` | Day, IOC, GTC | OMS submit step 2 |
| `stp_modes`, `stp_level` | none — the local STP row applies | [domain/pre-trade-risk.md](domain/pre-trade-risk.md) |
| `mass_cancel`, `kill_switch` | `OrderMassCancelRequest` (`35=q`); no venue kill switch | the kill path of [domain/pre-trade-risk.md](domain/pre-trade-risk.md) |
| `replay_limit` | 10 000 messages | `fix_session` recovery |

## 3. Session and codec

- `acme` reuses the `fix_session` and `fix_codec` platform components: its dictionary delta
  (`libs/fix_codec/schema/acme.xml`: custom tags and enum values) regenerates the codec into `build/`, and
  the session takes the configuration below — nothing is hand-written per venue
  ([standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) §5).
- Recovery follows the FIX rules of that doc §4 (acme serves `ResendRequest`: a gap is filled, never reset);
  credentials: the secret store of [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md).

```cpp
// libs/fix_session/include/app/fix_session/session.hpp (excerpt) — one engine for every FIX venue
namespace app::fix_session {
enum class State : std::uint8_t { kDisconnected, kConnecting, kLoggingOn, kRecovering, kActive, kLoggingOut };
struct Config {                           // built at boot from the capability row and the configuration
    std::array<char, 16> sender_comp_id;  // SenderCompID(49)
    std::array<char, 16> target_comp_id;  // TargetCompID(56)
    std::array<char, 4> cl_ord_prefix;    // live, paper and sim prefixes differ
    std::uint16_t heartbeat_s;            // HeartBtInt(108), inside the row's bounds
    bool reset_on_logon;                  // = !resend_supported: 141=Y only there
};
}  // namespace app::fix_session

// libs/acme_gateway/include/app/acme_gateway/acme_gateway.hpp — adapters layer, gw_acme thread only
namespace app::acme_gateway {
struct Config { ports::VenueCaps caps; fix_session::Config session; };  // validated at boot
class AcmeGateway {
  public:
    explicit AcmeGateway(const Config& cfg) noexcept;  // cold: store, buffers and id table sized here
    [[nodiscard]] expected<void, ErrorCode> send(const ports::ApprovedOrder& order) noexcept;  // 35=D, F, G
    [[nodiscard]] const ports::VenueCaps& caps() const noexcept { return cfg_.caps; }
    [[nodiscard]] std::uint32_t poll(ports::VenueSink& sink) noexcept;  // frames → VenueEvents; count
  private:
    Config cfg_;
    fix_session::Session session_;  // store before bytes; SESSION_NOT_ESTABLISHED outside kActive
};
static_assert(ports::VenueAdapter<AcmeGateway>);
}  // namespace app::acme_gateway
```

## 4. Order mapping

| `OrderRequest` | NewOrderSingle `35=D` | OrderCancelReplaceRequest `35=G` | OrderCancelRequest `35=F` |
|---|---|---|---|
| `req_id` | `ClOrdID(11)`: prefix + decimal | `ClOrdID(11)` | `ClOrdID(11)` |
| `orig_req_id` | — | `OrigClOrdID(41)` | `OrigClOrdID(41)` |
| `side` | `Side(54)`: 1 buy, 2 sell | `54` | `54` |
| `qty` | `OrderQty(38)` | `38`: the wire quantity of `replace()` | `38` |
| `px`, `ord_type` | `Price(44)` from the mantissa; `OrdType(40)`: 2 limit, 1 market | `44`, `40` | — |
| `tif` | `TimeInForce(59)`: 0 day, 1 GTC, 3 IOC | `59` | — |
| `instrument`, `account_id` | `SecurityID(48)` with `SecurityIDSource(22)`, `Account(1)`: from reference data | same | same |
| `ts` | `TransactTime(60)`: the request's event time, never re-stamped | `60` | `60` |

| Inbound | `VenueEvent::Kind` | Fields and code |
|---|---|---|
| `35=8`, `150=0` / `150=8` | `kAck` / `kRejected` | reject: `VENUE_REJECTED`, `detail` = `OrdRejReason(103)` |
| `150=F` | `kFill` | `ExecID(17)`, `LastQty(32)`, `LastPx(31)`, `CumQty(14)`, `LeavesQty(151)` |
| `150=5`, `3`, `9`, `D`, `C` | `kReplaced`, `kDoneForDay`, `kSuspended`, `kRestated`, `kExpired` | `D`: `cause` from `378` |
| `150=4` | `kCanceled` | acme's `378` or disconnect text: `VENUE_UNSOLICITED_CANCEL` and `cause` |
| `150=I` | `kStatus` | `OrdStatus(39)`, `CumQty(14)`; `ExecID` is `0` there, stored as none |
| `150=A`, `6`, `E` / `150=H`, `G` | `kPending` / `kBust` | ids only / the OMS blocks the account |
| `35=9`, `434=1` / `434=2` | `kCancelRejected` / `kReplaceRejected` | `CxlRejReason(102)=1` → `VENUE_UNKNOWN_ORDER`, else `VENUE_REJECTED` |
| session lost, ack overdue | `kUnknown` | from `fix_session`; `req_id` 0 for the whole session |
| `send()` refused before the wire: `VENUE_FIELD_RANGE`, `SESSION_NOT_ESTABLISHED`, `SESSION_STORE_FAILED` | `kLocalReject` | the code and the refused request's `req_id` ([standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) §3) |

```cpp
// libs/acme_gateway/src/hot/map_inbound.cpp — ExecutionReport → VenueEvent; pure: no clock, no OMS state
#include "map_inbound.hpp"  // fix_codec::ExecutionReport: mantissas and views into the receive buffer

#include <algorithm>
#include <array>
#include <string_view>

namespace app::acme_gateway {
namespace {
using K = ports::VenueEvent::Kind;
struct KindOf { char exec_type; K kind; };
constexpr std::array<KindOf, 15> kKindOf{{
    {'0', K::kAck}, {'8', K::kRejected}, {'F', K::kFill}, {'5', K::kReplaced}, {'3', K::kDoneForDay},
    {'9', K::kSuspended}, {'D', K::kRestated}, {'4', K::kCanceled}, {'C', K::kExpired}, {'I', K::kStatus},
    {'A', K::kPending}, {'6', K::kPending}, {'E', K::kPending}, {'H', K::kBust}, {'G', K::kBust}}};
}  // namespace

ErrorCode map(const fix_codec::ExecutionReport& er, std::string_view prefix,
              ports::VenueEvent& ev) noexcept {
    const auto hit = std::ranges::find(kKindOf, er.exec_type, &KindOf::exec_type);
    const auto req = parse_req_id(er.cl_ord_id, prefix);  // expected<std::uint64_t, ErrorCode>
    const auto exec = to_exec_id(er.exec_type == 'I' ? std::string_view{} : er.exec_id);  // ≤ 32 bytes
    if (hit == kKindOf.end() || !req.has_value() || !exec.has_value()) [[unlikely]] {
        return ErrorCode::kVenueDecodeFailed;  // poll() counts it and skips the frame
    }
    ev = ports::VenueEvent{.req_id = *req, .exec_id = *exec, .last_px = Price{er.last_px},
                           .last_qty = Qty{er.last_qty}, .cum_qty = Qty{er.cum_qty},
                           .leaves_qty = Qty{er.leaves_qty}, .detail = er.ord_rej_reason,
                           .kind = hit->kind, .cause = cause_of(er), .ord_status = er.ord_status};
    const bool unsolicited = ev.kind == K::kCanceled && ev.cause != ports::Cause::kNone;
    ev.code = ev.kind == K::kRejected ? ErrorCode::kVenueRejected
              : unsolicited           ? ErrorCode::kVenueUnsolicitedCancel
                                      : ErrorCode{};
    return ErrorCode{};
}
}  // namespace app::acme_gateway
```

- The `OrderCancelReject` overload (not shown) maps `434` and `102` per the table. `poll()` stamps
  `t7_response` at capture, adds the `t5_sent` kept for that `req_id` and the venue id, and pushes into
  `venue.acme`. `encode()` (not shown) writes `35=D`, `F` or `G` into the session's preallocated buffer; a
  value the wire cannot carry is `VENUE_FIELD_RANGE`, nothing sent. A `send()` error reaches the OMS as a
  `kLocalReject` event for that request ([domain/order-lifecycle.md](domain/order-lifecycle.md) §3).

## 5. Paper twin and wiring

- The paper twin is `paper_gateway` built with acme's `VenueCaps`, so it refuses with the codes acme returns;
  `libs/paper_gateway/` gains no acme code. The boot validation of
  [standards/simulation-and-replay.md](standards/simulation-and-replay.md) §1 lists acme's production
  endpoint and credential names.

```cpp
// libs/app/src/main.cpp (excerpt) — the mode binds gw_acme's adapter once (architecture/architecture.md §4)
switch (cfg.mode) {  // start_gateway<A>: A in static storage, gw_acme started from the thread catalog
    case Mode::kLive:
        start_gateway<acme_gateway::AcmeGateway>(cfg.venues.acme, rings.acme);
        break;
    case Mode::kPaper:
    case Mode::kSim:
        start_gateway<paper_gateway::PaperGateway>(cfg.venues.acme, rings.acme);
        break;
    case Mode::kReplay:
        start_gateway<replay_gateway::ReplayGateway>(cfg.venues.acme, rings.acme);
        break;
}
```

| Record | This feature |
|---|---|
| Threads and rings ([architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md)) | `gw_acme` (hot, its own core); `orders.acme` and `venue.acme`, 4 096 slots each, `Wait` |
| Latency budget ([standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md)) | the acme gateway stage (T4 → T5) and its round trip (T5 → T7), from a measured baseline |
| Operations ([operations/trading-operations.md](operations/trading-operations.md)) | the start-of-day session check, `venue-session-loss` with acme's cancel-on-disconnect mode, `<svc>_session_up{venue="acme"}` |
| Risk ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)) | acme's session buckets (80 % of §2) and the venue scope of the kill switch |

## 6. Tests

| Tier | Where | Cases |
|---|---|---|
| mapping | `libs/acme_gateway/tests/map_test.cpp` | every `kKindOf` row → its kind and fields; `150=4` with acme's disconnect `378` → `kCanceled`, `VENUE_UNSOLICITED_CANCEL`, `kCancelOnDisconnect`; `35=9` with `434=1` / `2` and `102=1` → `VENUE_UNKNOWN_ORDER`; a ClOrdID without the prefix, a 33-byte ExecID or `150=L` → `VENUE_DECODE_FAILED`; `35=D`, `F`, `G` fields per §4; a quantity the wire cannot carry → `VENUE_FIELD_RANGE`, 0 bytes written |
| session | `libs/acme_gateway/tests/session_test.cpp` on `fake_acme_venue` (in-memory transport) and `fake_clock` | send before logon → `SESSION_NOT_ESTABLISHED` and one `kLocalReject`; inbound 5 then 9 → `ResendRequest` `7=6`, `16=0`; 36 s of silence (1.2 × 30 s) → TestRequest, 30 s more → `SESSION_HEARTBEAT_TIMEOUT`; a resend request over a `35=D` → gap fill `123=Y`; a failed store write → `SESSION_STORE_FAILED`, nothing on the wire |
| fuzz | `tests/fuzz/fix_codec_fuzz.cc` | seeds `tests/fuzz/corpus/fix_codec/acme_*`, one per acme message type; the per-PR budget of [quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) |
| conformance | `tests/integration/venue_conformance/` | the typed suite below: both adapters of acme give the same kinds and codes |
| replay | `tests/replay/acme/` | a golden journal of a paper session, credentials removed, with its hashes; the CI `replay` job runs it twice ([standards/simulation-and-replay.md](standards/simulation-and-replay.md) §4) |
| venue | acme's test environment | the conformance run before the first live connection, kept as change evidence (same doc §6) |

```cpp
// tests/integration/venue_conformance/venue_conformance_test.cpp — the paper twin answers like acme
#include <app/acme_gateway/acme_gateway.hpp>
#include <app/paper_gateway/paper_gateway.hpp>
#include <gtest/gtest.h>

#include "venue_harness.hpp"  // Harness<A>: A on acme's row behind a risk::Chain with non-binding limits
namespace {
using app::ErrorCode;
using K = app::ports::VenueEvent::Kind;

template <class Adapter>
class VenueConformanceTest : public ::testing::Test {
  protected:
    app::venue_test::Harness<Adapter> venue_{app::venue_test::kAcmeConfig};  // AcmeGateway: fake_acme_venue
};
using Adapters = ::testing::Types<app::acme_gateway::AcmeGateway, app::paper_gateway::PaperGateway>;
TYPED_TEST_SUITE(VenueConformanceTest, Adapters);

TYPED_TEST(VenueConformanceTest, RefusesSendWhenSessionIsNotActive) {
    EXPECT_EQ(this->venue_.send_new(app::Price{10'000}, app::Qty{100}), ErrorCode::kSessionNotEstablished);
}

TYPED_TEST(VenueConformanceTest, RejectsCancelWhenVenueDoesNotKnowOrder) {
    this->venue_.log_on();
    ASSERT_EQ(this->venue_.send_cancel(/*orig_req_id=*/999), ErrorCode{});
    const auto events = this->venue_.drain();  // poll() until quiet, ≤ 1 s of fake time
    ASSERT_EQ(events.size(), 1U);
    EXPECT_EQ(events[0].kind, K::kCancelRejected);
    EXPECT_EQ(events[0].code, ErrorCode::kVenueUnknownOrder);
}

TYPED_TEST(VenueConformanceTest, LeavesOpenQtyWhenReplacedToTotal) {
    this->venue_.log_on();
    this->venue_.working(app::Qty{500}, app::Qty{100});  // 500 ordered, 100 filled
    ASSERT_EQ(this->venue_.send_replace(app::Qty{500}), ErrorCode{});
    const auto events = this->venue_.drain();
    ASSERT_FALSE(events.empty());
    EXPECT_EQ(events.back().kind, K::kReplaced);
    EXPECT_EQ(events.back().leaves_qty, app::Qty{400});
}
}  // namespace
```

## Anti-patterns

- `if (venue == kAcme)` or `#ifdef ACME` outside the composition root — the capability row and one `case`.
- A session engine, codec or tag map inside `libs/acme_gateway/` — configure and regenerate the shared ones.
- `std::stod(` or `atof(` on `LastPx` or `CumQty` in the adapter — the codec yields mantissas.
- `clock_gettime(` or order state inside `map()` — `poll()` stamps T5 and T7; the OMS owns the state.
- A `send()` error that only increments a counter — it reaches the OMS as a `kLocalReject` event.
- A conformance suite over `AcmeGateway` alone, or asserting `events.size()` alone — both adapters, codes.

## Sources

- OnixS, Inside the FIX session layer — https://www.onixs.biz/insights/inside-the-fix-session-layer · FIX Technical Standards — https://www.fixtrading.org/standards/technical-standards/
- QuickFIX C++ — https://github.com/quickfix/quickfix · Coinbase Exchange FIX order entry — https://docs.cdp.coinbase.com/exchange/fix-api/order-entry-messages/order-entry-messages5
- NautilusTrader — https://github.com/nautechsystems/nautilus_trader · HftBacktest documentation — https://hftbacktest.readthedocs.io/
- Google FuzzTest, quickstart with CMake — https://github.com/google/fuzztest/blob/main/doc/quickstart-cmake.md · RTS 6, Delegated Regulation (EU) 2017/589 — https://eur-lex.europa.eu/eli/reg_del/2017/589/oj/eng

See also: [architecture/trading-architecture.md](architecture/trading-architecture.md) ·
[standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) ·
[standards/simulation-and-replay.md](standards/simulation-and-replay.md) ·
[examples/order-state-machine.md](examples/order-state-machine.md) ·
[development/feature-checklist.md](development/feature-checklist.md)

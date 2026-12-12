# Protocols and Sessions

Venue wire protocols: the protocol catalog, the capability row every venue adapter declares, the session
contract and per-protocol recovery, codec rules and the `VENUE_*` / `SESSION_*` codes. Order states and ids:
[domain/order-lifecycle.md](domain/order-lifecycle.md); books: [domain/market-data.md](domain/market-data.md);
sockets and NICs: [operations/network-and-nic.md](operations/network-and-nic.md).

This repository: `{{EXCHANGE}}` — market data `{{FEED_PROTOCOL}}`, order entry `{{ORDER_PROTOCOL}}`.

## 1. Protocol catalog

| Venue class | Market data | Order entry | Encoding | Sequencing and recovery |
|---|---|---|---|---|
| Generic broker or venue | FIX `MarketDataIncrementalRefresh` | FIX 4.4, or FIXT 1.1 + FIX 5.0 SP2 | tag-value (ISO 3531-1; session ISO 3531-2) | `MsgSeqNum`, `ResendRequest`, gap fill |
| CME Globex | MDP 3.0: UDP multicast A/B + snapshot + TCP replay | iLink 3 (SBE, FIXP-style) | SBE (ISO/IEC 25390:2025), `PRICE9` | `MsgSeqNum`, `RptSeq(83)`; FIXP flows |
| Nasdaq equities | TotalView-ITCH 5.0 over MoldUDP64 | OUCH 5.0 (rev 1.05, 2025-10-07) over SoupBinTCP | big-endian binary, `Price(4)` | Mold sequence; sequenced outbound Soup stream |
| BIST (Genium INET) | ITCH v2112 over MoldUDP64 (MBO) | FIX v1.0.65 (FIXT 1.1 + FIX 5.0 SP2) or OUCH over SoupBinTCP | tag-value / big-endian binary | as above; FIX drop copy rev 1.43 |
| Binance spot | WebSocket diff depth (100 ms / 1000 ms), FIX market data | FIX 4.4, Ed25519-signed logon | tag-value / JSON | no `ResendRequest`; `U` / `u` book sync |
| Coinbase Exchange | WebSocket, FIX 5.0 market data | FIXT 1.1 + FIX 5.0 SP2 | tag-value | `MsgSeqNum=1` at every logon |

## 2. Venue capability row

Every gateway adapter and its paper twin declare one row (`ports::VenueCaps`), validated at boot; venue
behaviour is read only here — tick, lot and price bands are instrument reference data, not capabilities.

| Field | Meaning | Examples |
|---|---|---|
| `resend_supported` | inbound gaps recovered by resend | Binance FIX: `false` → reset at logon + reconciliation |
| `cancel_on_disconnect`, `cod_interval` | mode; disconnect interval | CME: on, mandatory, excludes GTC/GTD; BIST: opt-in none / cancel all / cancel day |
| `stp_modes`, `stp_level` | accepted STP modes and identifier level ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)) | Cboe / Coinbase `7928`; BIST tags 21114–21116 |
| `msg_limits[class]` | venue count per window: new/replace, cancel/mass action, quote, admin | CME iLink 3, per s over 3 s: new/replace 500 reject · 750 terminate; cancel/mass action 1000 · 1500; mass quote 400 · 750; admin 100 · 200. Binance FIX order entry 10,000 per 10 s |
| `heartbeat_min_s`, `heartbeat_max_s` | allowed heartbeat interval | Binance 5–60 s; BIST > 10 s, 30 s recommended |
| `client_id_format`, `qty_is_total` | id form and replace semantics ([domain/order-lifecycle.md](domain/order-lifecycle.md)) | FIX string; Coinbase UUIDv4; OUCH `UserRefNum` uint32; BIST OUCH 14-character token |
| `tif_mask` | `TimeInForce` values the venue accepts ([domain/order-lifecycle.md](domain/order-lifecycle.md) §1); others fail submit with `OMS_TIF_UNSUPPORTED` | Coinbase: GTC, IOC, FOK |
| `mass_cancel`, `kill_switch` | venue mass-cancel message; venue kill levels and reset path | CME Order Mass Action, SenderComp / Execution Firm / LCE; Nasdaq MPID kill, Trade Desk reset |
| `replay_limit` | largest retransmission the venue serves | per venue specification |

HARD RULE: no venue behaviour is a constant in code — resend support, Cancel on Disconnect, STP, message
limits, heartbeat bounds, time in force, id format and replace semantics come from the capability row.

## 3. Session contract (every protocol)

| Rule | Value |
|---|---|
| States | `Disconnected → Connecting → LoggingOn → Recovering → Active → LoggingOut`; order-entry messages leave only in `Active`, else `SESSION_NOT_ESTABLISHED` |
| Store | every outbound message and both sequence counters are in the session store (a journal stream, durability per [architecture/trading-architecture.md](architecture/trading-architecture.md)) before the bytes leave; a failed write is `SESSION_STORE_FAILED` and nothing is sent |
| One sender | one process holds the send side of a venue session (lease); a standby's resends carry `PossResend(97)=Y`, never `max(primary, secondary)` sequence math |
| Logon attempts | ≤ 4 per 60 s per session (kit default; CME closes the port at 5 invalid Negotiate/Establish in 60 s) |
| Heartbeat | silence for 1.2 × the negotiated interval → test request; no answer within one more interval → disconnect, `SESSION_HEARTBEAT_TIMEOUT` |
| After reconnect | the gateway emits `SessionUp`; new orders wait until the OMS has reconciled open orders ([domain/order-lifecycle.md](domain/order-lifecycle.md)) |
| Events to the OMS | venue messages become `VenueEvent` kinds by `ExecType(150)` ([domain/order-lifecycle.md](domain/order-lifecycle.md) §3); the gateway itself emits `kUnknown` (session lost, ack overdue; `req_id` 0 = the whole session) and `kLocalReject` — a request refused before any byte left the host (`VENUE_FIELD_RANGE`, `SESSION_NOT_ESTABLISHED`, `SESSION_STORE_FAILED`), carrying the code and the request's `req_id` |
| Unsolicited cancels | Cancel on Disconnect, a venue kill (CME `378=106`), BIST "Cancelled due to connection termination" → `VENUE_UNSOLICITED_CANCEL` events to the OMS |
| Credentials | API keys and Ed25519 / HMAC secrets come from the secret store at boot ([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)); never in config files, fixtures or logs |

HARD RULE: Cancel on Disconnect is enabled on every session whose venue offers it (CME: mandatory; BIST: on
request — "cancel all" for HFT users, "cancel day" for GTD-carrying flows).

HARD RULE: a sequence gap is never skipped — above the expected number the session requests a resend (or,
without resend support, resets and reconciles); below it without `PossDupFlag` the session ends.

## 4. Per-protocol recovery

<!-- IF:lowlevel.market_data_protocols.fix -->
### FIX tag-value

- On an inbound gap send `ResendRequest` (`BeginSeqNo(7)`, `EndSeqNo(16)`, `16=0` = to infinity); answer a
  resend of admin messages and stale orders with a `SequenceReset` gap fill (`123=Y`, `NewSeqNo(36)`).
- `PossDupFlag(43)=Y` (with `OrigSendingTime(122)`) is applied only when its `ExecID` is unseen.
- `ResetSeqNumFlag(141)=Y` only where the venue has no resend (Binance FIX: reset at logon, reconcile via
  drop copy or order status at every reconnect); at resend-capable venues it hides gaps and is forbidden.
- Coinbase: `1137=9`, `MsgSeqNum=1` on logon both ways, one session per API key, HMAC in `RawData`;
  Binance: separate order-entry, drop-copy and market-data sessions; BIST: `DefaultApplVerID=9`, and its
  drop copy omits rejects.
- QuickFIX C++ v1.16.0 (2026-05-09; FIX 4.0–5.0 SP2, FIXT 1.1; C++17) may run drop-copy, admin and
  `standard`-class sessions; a hot order-entry session uses a codec that allocates nothing per message.

HARD RULE: an order-entry message is never replayed from the store — a resend request over it is answered
with a gap fill, and the OMS decides whether a fresh order is sent.
<!-- /IF -->

<!-- IF:lowlevel.market_data_protocols.sbe -->
### FIXP and SBE (binary FIX, CME)

| FIXP flow | Guarantee | Gap handling | Use for |
|---|---|---|---|
| Recoverable | exactly-once | `RetransmitRequest`, one in flight per session | execution reports, drop copy |
| Idempotent | at-most-once | `NotApplied(FromSeqNo, Count)` → `SESSION_NOT_APPLIED`; the OMS decides | order entry |
| Unsequenced | best effort | application ids | heartbeats, quotes with application sequencing |
| None | one-way | — | multicast data |

- Session id = client-assigned UUIDv4; `KeepaliveInterval` in ms; codecs from the SBE tool 1.40.2 (2026-09-17).
- SBE schemas: prices `decimal64` (int64 mantissa, constant exponent), or `decimal` (9 octets) when the
  exponent varies; timestamps `uint64` ns since epoch; null = the type's minimum; byte order per schema.
- CME iLink 3: `380=8` raises an alert, `39012=9` is `SESSION_TERMINATED_BY_VENUE`; Cancel on Disconnect
  acts per session id + trader id after a missed heartbeat, a Test Request and one more interval; a
  fault-tolerant failover does not trigger it.
<!-- /IF -->

<!-- IF:lowlevel.market_data_protocols.itch or lowlevel.market_data_protocols.ouch -->
### ITCH and OUCH (MoldUDP64, SoupBinTCP)

- Fields are big-endian. Nasdaq ITCH stamps 6-byte ns since midnight; ITCH `Price(4)` and OUCH `Price`
  carry 4 implied decimals (Nasdaq OUCH maximum $199,999.99).
- OUCH 5.0: inbound unsequenced, outbound sequenced; `UserRefNum` uint32, day-unique, strictly increasing
  per port from 1; after a reconnect the outbound stream resumes at the last applied sequence + 1.
- BIST OUCH: 14-character order token, fresh per replacement; price scaled by the ITCH order book directory
  decimals; no partial cancel (replace instead); reason 46 = SMP delete (`VENUE_SELF_TRADE`). Every OUCH
  user in BIST co-location is an HFT user, subject to order-to-trade limits.
- BIST ITCH v2112: ≥ 4 sessions (one per partition), glimpse snapshot, rewinder for MoldUDP64 gaps,
  Ranking Time and Ranking Sequence Number kept for queue models.
<!-- /IF -->

<!-- IF:lowlevel.market_data_protocols.websocket-json -->
### Crypto WebSocket (JSON)

- Forced disconnect at 24 h: open the replacement and resynchronise its book before closing the old one
  (make-before-break, kit rule); answer pings (every 20 s) within 60 s; request `timeUnit=MICROSECOND`.
- Decimal strings become `int64` mantissas inside the decoder; no JSON DOM, no `double` (§5).
<!-- /IF -->

## 5. Codec rules

- A codec is one `platform` component per wire format and knows no port or domain type (the adapter maps);
  generated sources go to `build/`, never into the repository
  ([architecture/project-structure.md](architecture/project-structure.md)).
- Decode reads fields in place from the receive buffer into a fixed-size message value written straight
  into its ring slot — no intermediate string, DOM or copy; byte order is converted explicitly per protocol.
- Decode and encode are `noexcept`, allocate nothing and return bytes consumed or written; bounds follow
  [standards/buffers-and-strings.md](standards/buffers-and-strings.md); every decoder has a fuzz target and
  a round-trip property ([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)).
- Unknown message types are skipped by framed length and counted; tag-value input is checked against
  `BodyLength(9)` and `CheckSum(10)` before dispatch; encoders write into a per-session buffer preallocated
  at init, and a value the wire cannot carry is `VENUE_FIELD_RANGE` with nothing sent.

HARD RULE: codecs are generated from the venue schema where one exists (SBE XML, FIX dictionary); a
hand-written decoder exists only for a venue format without one and ships with its fuzz target.

HARD RULE: no wire schema or codec message type declares `float` or `double` for price, quantity or
notional; text prices (tag-value, JSON) become `int64` mantissas inside the decoder.

<!-- IF:lowlevel.language=cpp -->
```cpp
// <app/sbe_codec/codec.hpp> — one codec component per wire format (sbe_codec, fix_codec, ouch_codec)
namespace app::sbe_codec {
[[nodiscard]] expected<std::size_t, Error> decode(std::span<const std::byte> in, Inbound& out) noexcept;
[[nodiscard]] expected<std::size_t, Error> encode(const NewOrder& msg, std::span<std::byte> out) noexcept;
}  // namespace app::sbe_codec
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* <app/ouch_codec/ouch_codec.h> — written from the venue specification; fuzz target required */
APP_NODISCARD ouch_status_t ouch_decode(const uint8_t* in, size_t len, ouch_msg_t* out, size_t* used);
APP_NODISCARD ouch_status_t ouch_encode(const ouch_order_t* msg, uint8_t* out, size_t cap, size_t* used);
```
<!-- /IF -->

## 6. `VENUE_*` and `SESSION_*` codes

Blocks 3000–3999 and 4000–4999 of [standards/error-handling.md](standards/error-handling.md); the paper
twin returns the same codes.

| Code | Value | Raised when |
|---|---|---|
| `VENUE_REJECTED` | 3001 | venue business reject of an order, replace or cancel; `Error.detail` = venue reason |
| `VENUE_THROTTLED` | 3002 | venue throttle reject (CME `380=8`); also an alert |
| `VENUE_UNKNOWN_ORDER` | 3003 | cancel or replace for an order the venue does not know |
| `VENUE_UNSOLICITED_CANCEL` | 3004 | venue-initiated cancel: Cancel on Disconnect, venue kill, connection termination |
| `VENUE_SELF_TRADE` | 3005 | venue STP removed the order (BIST OUCH reason 46, Binance `EXPIRE_*`) |
| `VENUE_FIELD_RANGE` | 3006 | a value the wire format cannot carry; nothing sent, `kLocalReject` |
| `VENUE_DECODE_FAILED` | 3007 | malformed inbound message; counted, frame skipped |
| `VENUE_CAPABILITY_MISSING` | 3008 | the request needs a capability the row lacks (partial cancel on BIST OUCH) |
| `SESSION_NOT_ESTABLISHED` | 4001 | send attempted outside `Active`; nothing sent, `kLocalReject` |
| `SESSION_LOGON_REJECTED` | 4002 | logon, Negotiate or Establish rejected |
| `SESSION_SEQ_GAP` | 4003 | inbound gap; resend or retransmission requested |
| `SESSION_SEQ_TOO_LOW` | 4004 | lower sequence without `PossDupFlag`; the session ends |
| `SESSION_HEARTBEAT_TIMEOUT` | 4005 | test request unanswered |
| `SESSION_NOT_APPLIED` | 4006 | FIXP `NotApplied` for sent requests; the OMS reconciles |
| `SESSION_STORE_FAILED` | 4007 | session store write failed; nothing sent, `kLocalReject` |
| `SESSION_TERMINATED_BY_VENUE` | 4008 | venue logout or terminate (CME `39012=9`) |

## Anti-patterns

- `NewOrderSingle` re-sent from the store; `141=Y` at every logon on a resend-capable venue — §4.
- `if (venue == "CME")`, `kCmeMaxMsgs = 500`, a hard-coded `HeartBtInt` — the capability row (§2).
- A hand-written decoder for a venue that publishes a schema; `reinterpret_cast<const Msg*>(buf)` on a
  receive buffer ([standards/buffers-and-strings.md](standards/buffers-and-strings.md)).
- `double` / `float` / `std::stod(` / `atof(` in a codec; a JSON DOM on the feed path.
- Logon retried in a tight loop; two processes sending on one session; Cancel on Disconnect switched off.

## Sources

- FIXP v1.1 — https://github.com/FIXTradingCommunity/fixp-specification/tree/master/v1-1/doc · SBE v1.0 field encoding — https://github.com/FIXTradingCommunity/fix-simple-binary-encoding/blob/master/v1-0-RC4/doc/02FieldEncoding.md · FIX Technical Standards — https://www.fixtrading.org/standards/technical-standards/
- OnixS, Inside the FIX session layer — https://www.onixs.biz/insights/inside-the-fix-session-layer · QuickFIX C++ — https://github.com/quickfix/quickfix · CME Messaging Controls — https://www.cmegroup.com/confluence/display/EPICSANDBOX/Messaging+Controls · CME Cancel on Disconnect — https://cmegroupclientsite.atlassian.net/wiki/display/EPICSANDBOX/Cancel+on+Disconnect
- Nasdaq OUCH 5.0 — https://www.nasdaqtrader.com/content/technicalsupport/specifications/TradingProducts/Ouch5.0.pdf · Nasdaq TotalView-ITCH 5.0 — https://www.nasdaqtrader.com/content/technicalsupport/specifications/dataproducts/NQTVITCHSpecification.pdf · Genium INET FIX for BIST v1.0.65 — https://www.borsaistanbul.com/files/genium-inet-fix-protocol-specification.pdf · BIST FIX drop copy rev 1.43 — https://www.borsaistanbul.com/files/genium-inet-fix-drop-copy-protocol-specification.pdf · Binance Spot FIX API — https://developers.binance.com/docs/binance-spot-api-docs/fix-api · Binance WebSocket streams — https://github.com/binance/binance-spot-api-docs/blob/master/web-socket-streams.md · Coinbase FIX 5.0 order entry — https://docs.cdp.coinbase.com/exchange/fix-api/order-entry-messages/order-entry-messages5

See also: [domain/order-lifecycle.md](domain/order-lifecycle.md) · [domain/market-data.md](domain/market-data.md) ·
[domain/pre-trade-risk.md](domain/pre-trade-risk.md) · [examples/feature-example.md](examples/feature-example.md) ·
[standards/simulation-and-replay.md](standards/simulation-and-replay.md)

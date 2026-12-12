# Market Data

How venue feeds become order books: feed levels, book structure, snapshot-plus-incremental sync, gaps and
A/B arbitration, quality states and conflation per consumer. Wire formats and session recovery belong to
[standards/protocols-and-sessions.md](standards/protocols-and-sessions.md); sockets, NICs and kernel bypass
to [operations/network-and-nic.md](operations/network-and-nic.md).

## 1. Feed levels and event fields

| Level | Content | Use |
|---|---|---|
| MBO (L3) | every order add, modify, cancel and execution | book building wherever offered; queue-position models ([standards/simulation-and-replay.md](standards/simulation-and-replay.md)) |
| MBP-10 | aggregated depth, 10 levels per side | strategies that need depth only |
| MBP-1 / L1 | best bid and ask, last trade | risk reference prices and marks ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)) |

- Prices and sizes are `int64` mantissas at the instrument exponent from decode onward
  ([standards/numerics-and-time.md](standards/numerics-and-time.md)); no feed value passes through `double`.
- Every event carries `ts_exchange` (venue, UTC ns), `ts_recv` (capture stamp, hardware RX where the NIC
  offers it — [standards/time-and-clocks.md](standards/time-and-clocks.md)) and `ts_book_applied`
  (monotonic); venue times since midnight are converted at decode with the venue trading date.
- One sequence tracker per channel, partition or session; its state is exported with the book (§5).

## 2. Book structure

| Situation | Structure | Cost |
|---|---|---|
| Bounded price range, fixed or banded tick (equities, futures) | array ladder indexed by tick + occupancy bitmap + intrusive FIFO per level + open-addressing `order_id → node` index; nodes pooled | O(1) add, cancel and best price (`lzcnt` / `tzcnt` on the bitmap); ≈ 1 MB per book for 15,000 ticks |
| Unbounded range or > 1,000,000 levels (crypto perpetuals, bonds) | hash by price + sorted set of the top N levels | O(log P) per update |
| Research and prototype tools outside the engine | `std::map` / tree | never linked into the engine |
| UI and analytics consumers | coalescing buffer keyed by instrument (§6) | latest value only |

- Ladder size = `(px_max − px_min) / tick` from reference data (daily price limits or the static band);
  price-banded tick tables (RTS 11) index by the finest tick in the range.
- `OrderNode` fits one cache line, `static_assert`ed beside the type
  ([standards/data-layout-and-cache.md](standards/data-layout-and-cache.md)). Pool capacity = 2 × the
  recorded peak of resting orders for the instrument; index capacity = the next power of two ≥ 2 × pool
  capacity (kit defaults); both are fixed at init
  ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)).
- `apply` never fails outward: an unknown order id, an exhausted pool or index, or a price outside the
  ladder sets `kSuspect` (§5), counts the cause and schedules a rebuild on a re-based ladder.

HARD RULE: every engine book is a row of the table above, fully allocated at init from reference data; no
book path allocates, grows a container or clamps a price after init.

<!-- IF:lowlevel.language=cpp -->
```cpp
// <app/book/order_book.hpp> — contract; reference implementation: examples/market-data-book.md
namespace app::book {
enum class Quality : std::uint8_t { kRecovering, kValid, kSuspect };
struct OrderNode {           // pool slot linked by 32-bit indices, kNil = 0xFFFF'FFFF
  std::uint64_t order_id;
  std::int64_t qty;          // fixed-point mantissa
  std::uint32_t prev, next;  // FIFO neighbours at the level
  std::uint32_t level;       // ladder index
  std::uint8_t side;
};
static_assert(sizeof(OrderNode) <= kCacheLine);
class OrderBook {            // ladder, bitmap, node pool and index: storage fixed at init
 public:
  void apply(const BookEvent& event) noexcept;  // one venue message; faults set kSuspect
  void end_of_event() noexcept;                 // the only publish point (§4)
  [[nodiscard]] Quality quality() const noexcept;
  [[nodiscard]] std::int64_t best_bid() const noexcept;  // null-price sentinel when empty
};
}  // namespace app::book
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
/* <app/book/order_book.h> */
typedef enum { BOOK_RECOVERING = 0, BOOK_VALID = 1, BOOK_SUSPECT = 2 } book_quality_t;
typedef struct {
    uint64_t order_id;
    int64_t qty;         /* fixed-point mantissa */
    uint32_t prev, next; /* FIFO neighbours, BOOK_NIL = 0xFFFFFFFF */
    uint32_t level;      /* ladder index */
    uint8_t side;
} book_node_t;
_Static_assert(sizeof(book_node_t) <= APP_CACHE_LINE, "one cache line");
typedef struct order_book order_book_t; /* ladder, bitmap, pool and index allocated in _create */
void order_book_apply(order_book_t* book, const book_event_t* event); /* faults set BOOK_SUSPECT */
void order_book_end_of_event(order_book_t* book);                      /* the only publish point */
book_quality_t order_book_quality(const order_book_t* book);
```
<!-- /IF -->

## 3. Snapshot plus incrementals

1. Subscribe to the incremental stream and buffer it from the first message.
2. Take the snapshot; discard buffered incrementals at or before its sequence; apply the rest in order.
3. Set `kValid` once the applied stream continues the snapshot sequence without a break; then stream live.

| Feed | Snapshot | Sequences tracked | Continuity | Publish boundary |
|---|---|---|---|---|
| CME MDP 3.0 (SBE, UDP A/B) | snapshot channel, `LastMsgSeqNumProcessed(369)` | packet `MsgSeqNum` + per-instrument `RptSeq(83)` | + 1 per channel and per instrument | `MatchEventIndicator` end of event |
| ITCH over MoldUDP64 (Nasdaq, BIST) | the venue snapshot service (BIST: glimpse) | MoldUDP64 sequence per session | + 1 per session | each message |
| Binance WebSocket diff depth | REST depth `limit=5000`, `lastUpdateId` | `U` first / `u` last update id | drop `u ≤ lastUpdateId`; first kept event has `U ≤ lastUpdateId + 1 ≤ u`; then `U = prev_u + 1` | each event |
| FIX market data | `MarketDataSnapshotFullRefresh (35=W)` | session `MsgSeqNum` | FIX resend ([standards/protocols-and-sessions.md](standards/protocols-and-sessions.md)) | each message |

HARD RULE: a book is built only from a snapshot plus the incrementals after it; any break in a tracked
sequence sets `kRecovering` at once, and the risk chain rejects new orders on that instrument until `kValid`.

## 4. Gaps, arbitration and transactional apply

- A/B lines are arbitrated by sequence number: first arrival wins, the later copy is discarded. CME reports
  ≈ 58× fewer gaps with arbitration (1,988 → 34 per 100,000 packets at 0.98 delivery per line).
- A gap is declared when a sequence is missing on both lines after the arbitration window — a per-feed
  config value set from the measured p99.9 A/B skew, with no built-in default.
- Recovery: retransmission where the protocol offers it and the gap fits the venue's replay limit in the
  capability row (MoldUDP64 rewinder, CME TCP replay, FIX resend); otherwise a new snapshot (§3).
- A and B lines arrive on different NICs, or at least different RX queues
  ([operations/network-and-nic.md](operations/network-and-nic.md)); a moved socket drop counter feeds §5.
- Every message of one venue event is applied before the book is published (CME `MatchEventIndicator` end
  of event, Databento `F_LAST`); consumers never see a half-applied event.

HARD RULE: book state reaches consumers only at an end-of-event boundary.

## 5. Quality states and flags

| State | Entered on | Strategies | Risk chain |
|---|---|---|---|
| `kRecovering` | start, sequence reset, confirmed gap, snapshot in progress | receive nothing for the instrument; may cancel | rejects new orders (`RISK_REF_PRICE_STALE`) |
| `kValid` | continuity restored (§3) | every update | normal checks |
| `kSuspect` | `F_MAYBE_BAD_BOOK`; crossed book at end of event in continuous trading (kit rule); socket drop counter moved without a gap; unknown order id; pool or index exhausted; price outside the ladder | receive updates with the flag; may cancel | rejects new orders; snapshot recovery starts |

- Record flags (Databento MBO): `F_BAD_TS_RECV` → excluded from latency statistics; `F_SNAPSHOT` records
  rebuild the book and never count as trades; `F_LAST` marks the publish boundary.
- Exported per channel and line: gaps, arbitration wins, recoveries with their duration, time per state.

## 6. Conflation per consumer

| Consumer | Receives | On overload |
|---|---|---|
| Book builder (`engine`, from the sequenced feed records) | every decoded message, in order | never drops — a lost message is a gap (§4) |
| Strategies, risk marks | every book update in order: full depth, never conflated | `DropOldest` ring as a last resort; each overflow is counted and alerted, and the consumer resynchronises from the current book view |
| UI, analytics, monitors | coalescing buffer keyed by instrument: latest wins, duplicates possible | overwrites by design |

Ring policies: [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md); capacities:
[architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md).

HARD RULE: order events, fills, acks and risk decisions never travel on a market-data ring and are never
dropped; drop-oldest exists only for market-data consumers downstream of the book.

## Anti-patterns

- `std::map<` / `std::set<` / `std::unordered_map<` keyed by price or order id in a book — §2.
- `new OrderNode` / `malloc(` / `push_back(` on the book path after init — pool slots.
- Incrementals applied without a snapshot; a skipped `U = prev_u + 1` or `RptSeq` check — §3.
- `std::clamp(` on an incoming price to fit the ladder — `kSuspect` and rebuild.
- Publishing the book per message inside a CME event — end of event only (§4).
- A and B lines on one RX queue; arbitration by arrival time instead of sequence number.
- A market-data ring carrying order events; a `Wait` ring feeding a UI — §6.
- Latency statistics that include `F_BAD_TS_RECV` records.
- Trading on a `kRecovering` or `kSuspect` book because the last price looks right.

## Sources

- HFT Engineer's Roadmap, order-book data structures — https://hftengineer.com/posts/order-book-data-structures/ · liquibook — https://github.com/enewhuis/liquibook
- EPAM CME MDP 3.0 handler (recovery, RptSeq, MatchEventIndicator) — http://epam.github.io/java-cme-mdp3-handler/ · CME MDP 3.0 glossary (A/B arbitration) — https://www.submillisecond.com/glossary/protocols/cme-mdp
- Binance, managing a local order book — https://github.com/binance/binance-spot-api-docs/blob/master/web-socket-streams.md · Databento MBO schema and flags — https://databento.com/docs/schemas-and-data-formats/mbo
- LMAX, The Coalescing Ring Buffer — https://technology.lmax.com/posts/the-coalescing-ring-buffer/ · OnixS, lost multicast feed packets — https://help.onixs.biz/migration/kb/lost-multicast-packets-troubleshooting-guide
- Borsa Istanbul technical documents (ITCH, glimpse) — https://www.borsaistanbul.com/en/technical-resources/technical-documents

See also: [examples/market-data-book.md](examples/market-data-book.md) ·
[standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) ·
[architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) ·
[operations/network-and-nic.md](operations/network-and-nic.md)

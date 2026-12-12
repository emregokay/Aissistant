# Example: market-data order book

`app::book::OrderBook` for [domain/market-data.md](domain/market-data.md): array ladder, two-level bitmap,
intrusive FIFO per level, pooled nodes, open-addressing id index, snapshot plus sequenced incrementals and
end-of-event publication, with tests and a benchmark. Wire decoding stays in the venue codec.

## 1. How to adapt it

- Paths head the listings; `app` is the package of [PROJECT_MAP.md](PROJECT_MAP.md); sizes follow
  market-data.md §2, and `buffer` holds one recovery (message rate × snapshot time × 2).
- The `engine` thread calls `apply()` per sequenced message and `end_of_event()` at the venue boundary; when
  `quality()` leaves `kValid` it runs `begin_snapshot()` re-based on the reference price, `apply_snapshot()`
  per order and `end_snapshot()`; other threads get `top()` through a seqlock.
- `seq` is the per-instrument sequence (CME `RptSeq`); the codec turns a modify into `kCancel` of the cut
  (priority kept) or `kCancel` + `kAdd` (priority lost), as the venue specifies.
<!-- IF:lowlevel.language=c -->
- C: the same structures behind `order_book_apply()` / `order_book_end_of_event()` of market-data.md §2.
<!-- /IF -->

## 2. Contract

```cpp
// libs/book/include/app/book/order_book.hpp — Allocation: init-only (ladder, bitmaps, pool, index, buffer)
#pragma once
#include <array>
#include <cstdint>
#include <vector>
#include <app/common/cacheline.hpp>    // app::kCacheLine
#include <app/common/compiler.h>       // APP_COLD
#include <app/common/fixed_point.hpp>  // app::Price, app::Qty, app::Side
namespace app::book {
inline constexpr std::uint32_t kNil = 0xFFFF'FFFF;
enum class Quality : std::uint8_t { kRecovering, kValid, kSuspect };
struct BookEvent {                   // book fields of one MBO message; its §1 stamps travel beside it
    enum class Kind : std::uint8_t { kAdd, kCancel, kExecute, kPhase };
    Kind kind;
    Side side;
    bool continuous;                 // kPhase: continuous trading, where a crossed book is a fault
    std::uint64_t order_id, seq;     // seq: per instrument, e.g. CME RptSeq(83)
    Price px;                        // kAdd
    Qty qty;                         // kAdd: resting size · kCancel, kExecute: size removed
};
struct OrderNode {                   // pool slot linked by 32-bit indices (market-data.md §2)
    std::uint64_t order_id;
    std::int64_t qty;                // fixed-point mantissa
    std::uint32_t prev, next;        // FIFO neighbours at the level; next also chains the free list
    std::uint32_t level;             // ladder index
    std::uint8_t side;
};
static_assert(sizeof(OrderNode) <= kCacheLine);
struct BookTop { Price bid, ask; Qty bid_qty, ask_qty; std::uint64_t seq; Quality quality; };
struct BookConfig { Price px_min, tick; std::uint32_t levels, max_orders, buffer; };  // tick: the finest
class OrderBook {                    // one instrument, engine thread only
  public:
    enum Fault : std::uint8_t { kGap, kOrderId, kPoolFull, kOutsideLadder, kCrossed, kBufferFull, kFaults };
    explicit OrderBook(const BookConfig& cfg);       // src/order_book.cpp: every array sized here
    void apply(const BookEvent& e) noexcept;         // one incremental; never fails outward
    void end_of_event() noexcept;                    // the only publish point
    APP_COLD void begin_snapshot(std::uint64_t last_seq, Price px_min) noexcept;  // empty, re-based ladder
    APP_COLD void apply_snapshot(const BookEvent& e) noexcept { add(e); }        // one resting order
    APP_COLD void end_snapshot() noexcept;           // replays the buffered incrementals after last_seq
    [[nodiscard]] Quality quality() const noexcept { return quality_; }
    [[nodiscard]] std::int64_t best_bid() const noexcept { return top_.bid.m; }  // kNull when empty
    [[nodiscard]] const BookTop& top() const noexcept { return top_; }           // as of end_of_event()
    [[nodiscard]] const std::array<std::uint64_t, kFaults>& faults() const noexcept { return faults_; }
  private:
    struct Level { std::int64_t qty = 0; std::uint32_t head = kNil, tail = kNil; };
    struct Ladder { std::vector<Level> levels; std::vector<std::uint64_t> words, top; };  // top: words ≠ 0
    struct Slot { std::uint64_t order_id = 0; std::uint32_t node = kNil; };
    void mutate(const BookEvent& e) noexcept;
    void add(const BookEvent& e) noexcept;
    void reduce(std::uint64_t order_id, std::int64_t qty) noexcept;
    [[nodiscard]] std::size_t find(std::uint64_t order_id) const noexcept;
    void erase(std::size_t slot) noexcept;
    [[nodiscard]] std::uint32_t level_of(Price px) const noexcept;
    [[nodiscard]] std::uint32_t best(Side s) const noexcept;
    APP_COLD void resync(const BookEvent& e) noexcept;
    APP_COLD void fault(Fault f) noexcept;
    std::int64_t px_min_ = 0, px_max_ = 0, tick_;
    std::array<Ladder, 2> sides_;                    // [Side]
    std::vector<OrderNode> nodes_;                   // the pool
    std::vector<Slot> index_;                        // order_id → node, load ≤ 0.5 by sizing
    std::vector<BookEvent> buf_;                     // incrementals while kRecovering
    unsigned shift_;                                 // 64 − log2(index size): Fibonacci hashing
    std::size_t buffered_ = 0;
    std::uint32_t free_ = kNil;
    std::uint64_t next_seq_ = 0, snap_seq_ = 0;
    Quality quality_ = Quality::kRecovering;
    bool continuous_ = false, faulted_ = false;
    BookTop top_{Price{Price::kNull}, Price{Price::kNull}, Qty{0}, Qty{0}, 0, Quality::kRecovering};
    std::array<std::uint64_t, kFaults> faults_{};    // exported per instrument
};
}  // namespace app::book
```

## 3. Apply path and recovery

```cpp
// libs/book/src/hot/order_book_apply.cpp — per message: no allocation, no growth, no clamp, no throw
#include <app/book/order_book.hpp>
#include <bit>
namespace app::book {
namespace {
constexpr std::uint64_t bit(std::uint32_t i) noexcept { return std::uint64_t{1} << (i % 64U); }
constexpr std::size_t index_of(std::uint64_t word, bool highest) noexcept {  // word != 0
    return static_cast<std::size_t>(highest ? 63 - std::countl_zero(word) : std::countr_zero(word));
}
constexpr std::size_t home(std::uint64_t id, unsigned shift) noexcept {  // Fibonacci hashing
    return static_cast<std::size_t>((id * 0x9E3779B97F4A7C15ULL) >> shift);
}
}  // namespace
void OrderBook::apply(const BookEvent& e) noexcept {
    if (quality_ == Quality::kRecovering || e.seq != next_seq_) [[unlikely]] {
        return resync(e);                            // a gap, or a snapshot in progress: buffer, never apply
    }
    ++next_seq_;
    mutate(e);
}
void OrderBook::end_of_event() noexcept {            // consumers see whole venue events only
    const std::uint32_t b = best(Side::kBuy);
    const std::uint32_t a = best(Side::kSell);
    if (continuous_ && quality_ == Quality::kValid && b != kNil && a != kNil && b >= a) [[unlikely]] {
        fault(kCrossed);                             // bid ≥ ask in continuous trading
    }
    const auto px = [this](std::uint32_t i) { return Price{i == kNil ? Price::kNull : px_min_ + i * tick_}; };
    const auto qty = [](const Ladder& d, std::uint32_t i) { return Qty{i == kNil ? 0 : d.levels[i].qty}; };
    top_ = BookTop{px(b), px(a), qty(sides_[0], b), qty(sides_[1], a), next_seq_ - 1, quality_};
}
void OrderBook::mutate(const BookEvent& e) noexcept {
    switch (e.kind) {
        case BookEvent::Kind::kAdd: add(e); break;
        case BookEvent::Kind::kCancel:
        case BookEvent::Kind::kExecute: reduce(e.order_id, e.qty.m); break;
        case BookEvent::Kind::kPhase: continuous_ = e.continuous; break;
    }
}
void OrderBook::add(const BookEvent& e) noexcept {   // also the snapshot path
    const std::uint32_t lvl = level_of(e.px);
    const std::size_t slot = find(e.order_id);
    if (lvl == kNil || free_ == kNil || index_[slot].node != kNil) [[unlikely]] {
        return fault(lvl == kNil ? kOutsideLadder : free_ == kNil ? kPoolFull : kOrderId);  // never a clamp
    }
    const std::uint32_t n = free_;
    Ladder& side = sides_[static_cast<std::size_t>(e.side)];
    Level& l = side.levels[lvl];
    free_ = nodes_[n].next;
    nodes_[n] = OrderNode{e.order_id, e.qty.m, l.tail, kNil, lvl, static_cast<std::uint8_t>(e.side)};
    index_[slot] = Slot{e.order_id, n};
    (l.tail == kNil ? l.head : nodes_[l.tail].next) = n;  // append at the tail: FIFO priority
    l.tail = n;
    l.qty += e.qty.m;
    side.words[lvl / 64] |= bit(lvl);
    side.top[lvl / 4096] |= bit(lvl / 64);
}
void OrderBook::reduce(std::uint64_t order_id, std::int64_t qty) noexcept {  // cancel, execution
    const std::size_t slot = find(order_id);
    const std::uint32_t n = index_[slot].node;
    if (n == kNil) [[unlikely]] {
        return fault(kOrderId);
    }
    OrderNode& node = nodes_[n];
    if (qty < node.qty) {                            // partial: the order keeps its place
        node.qty -= qty;
        sides_[node.side].levels[node.level].qty -= qty;
        return;
    }
    Ladder& side = sides_[node.side];
    Level& l = side.levels[node.level];
    (node.prev == kNil ? l.head : nodes_[node.prev].next) = node.next;
    (node.next == kNil ? l.tail : nodes_[node.next].prev) = node.prev;
    l.qty -= node.qty;
    if (l.head == kNil && (side.words[node.level / 64] &= ~bit(node.level)) == 0) {
        side.top[node.level / 4096] &= ~bit(node.level / 64);
    }
    erase(slot);
    node.next = free_;
    free_ = n;
}
std::size_t OrderBook::find(std::uint64_t order_id) const noexcept {  // its slot, or the empty one for it
    const std::size_t mask = index_.size() - 1;
    std::size_t i = home(order_id, shift_);
    while (index_[i].node != kNil && index_[i].order_id != order_id) {  // hot-loop: BM_BookApply
        i = (i + 1) & mask;
    }
    return i;
}
void OrderBook::erase(std::size_t i) noexcept {     // backward-shift deletion: no tombstones
    const std::size_t mask = index_.size() - 1;
    for (auto j = (i + 1) & mask; index_[j].node != kNil; j = (j + 1) & mask) {  // hot-loop: BM_BookApply
        if (((j - home(index_[j].order_id, shift_)) & mask) >= ((j - i) & mask)) {  // home outside (i, j]
            index_[i] = index_[j];
            i = j;
        }
    }
    index_[i] = Slot{};
}
std::uint32_t OrderBook::level_of(Price px) const noexcept {  // kNil: outside the ladder or off its grid
    const bool on = px.m >= px_min_ && px.m <= px_max_ && (px.m - px_min_) % tick_ == 0;
    return on ? static_cast<std::uint32_t>((px.m - px_min_) / tick_) : kNil;
}
std::uint32_t OrderBook::best(Side s) const noexcept {  // highest bid or lowest ask level, kNil when empty
    const Ladder& side = sides_[static_cast<std::size_t>(s)];
    const bool bid = s == Side::kBuy;
    for (std::size_t k = 0; k < side.top.size(); ++k) {  // hot-loop: BM_BookApply — ≤ levels / 4096 words
        const std::size_t t = bid ? side.top.size() - 1 - k : k;
        if (side.top[t] != 0) {
            const std::size_t w = t * 64 + index_of(side.top[t], bid);
            return static_cast<std::uint32_t>(w * 64 + index_of(side.words[w], bid));
        }
    }
    return kNil;
}
void OrderBook::resync(const BookEvent& e) noexcept {  // kRecovering at once; kept for end_snapshot()
    if (quality_ != Quality::kRecovering || buffered_ == buf_.size()) {  // a new gap, or an overflow
        ++faults_[quality_ != Quality::kRecovering ? kGap : kBufferFull];
        quality_ = Quality::kRecovering;
        buffered_ = 0;                               // after an overflow only a newer snapshot bridges
    }
    buf_[buffered_++] = e;
}
void OrderBook::fault(Fault f) noexcept {           // counted; a valid book turns kSuspect and recovers
    ++faults_[f];
    faulted_ = true;
    quality_ = quality_ == Quality::kValid ? Quality::kSuspect : quality_;
}
}  // namespace app::book
```
```cpp
// libs/book/src/order_book.cpp — cold: construction and snapshot recovery
#include <app/book/order_book.hpp>
#include <algorithm>
#include <bit>
namespace app::book {
OrderBook::OrderBook(const BookConfig& cfg)
    : tick_{cfg.tick.m}, nodes_(cfg.max_orders), index_(std::bit_ceil(2 * std::size_t{cfg.max_orders})),
      buf_(cfg.buffer), shift_{64U - static_cast<unsigned>(std::countr_zero(index_.size()))} {
    sides_.fill(Ladder{std::vector<Level>(cfg.levels), std::vector<std::uint64_t>((cfg.levels + 63U) / 64U),
                       std::vector<std::uint64_t>((cfg.levels + 4095U) / 4096U)});
    begin_snapshot(0, cfg.px_min);                   // empty and kRecovering until the first snapshot
}
void OrderBook::begin_snapshot(std::uint64_t last_seq, Price px_min) noexcept {
    for (Ladder& side : sides_) {                    // raw-loop: the two sides
        std::ranges::fill(side.levels, Level{});
        std::ranges::fill(side.words, 0U);
        std::ranges::fill(side.top, 0U);
    }
    std::ranges::fill(index_, Slot{});
    for (std::uint32_t i = 0; i < nodes_.size(); ++i) {  // raw-loop: chain the free list
        nodes_[i].next = i + 1 < nodes_.size() ? i + 1 : kNil;
    }
    free_ = nodes_.empty() ? kNil : 0;
    px_min_ = px_min.m;
    px_max_ = px_min.m + static_cast<std::int64_t>(sides_[0].levels.size() - 1) * tick_;
    snap_seq_ = last_seq;
    quality_ = Quality::kRecovering;
    faulted_ = false;
}
void OrderBook::end_snapshot() noexcept {            // drop ≤ the snapshot seq, then apply until a break
    next_seq_ = snap_seq_ + 1;
    std::size_t i = 0;                               // raw-loop below: buffered messages in arrival order
    for (; i < buffered_ && (buf_[i].seq <= snap_seq_ || buf_[i].seq == next_seq_); ++i) {
        if (buf_[i].seq == next_seq_) {
            ++next_seq_;
            mutate(buf_[i]);
        }
    }
    quality_ = i < buffered_ ? Quality::kRecovering : faulted_ ? Quality::kSuspect : Quality::kValid;
    buffered_ = 0;
}
}  // namespace app::book
```

## 4. Tests (`libs/book/tests/order_book_test.cpp`, `OrderBookTest`)

| Test | Asserts |
|---|---|
| `DiscardsCoveredIncrementalsWhenSnapshotEnds` | seq 9–12 buffered, snapshot at 10: 11 and 12 applied once, `kValid`; with 13 missing it stays `kRecovering` |
| `EntersRecoveringWhenSequenceSkips` | seq n + 2 after n: `kRecovering` at once, `faults()[kGap]` 1, book unchanged |
| `MovesBestBidWhenBestLevelEmpties` | cancel of the best level: `top().bid` is the next level; a partial cancel keeps the FIFO head |
| `FaultsWithoutClampWhenPriceIsOutsideLadder` | book unchanged, `kSuspect`, `faults()[kOutsideLadder]` 1 |
| `FaultsWhenPoolIsExhaustedOrBookCrosses` | `max_orders` + 1 adds: `kPoolFull`; bid ≥ ask while continuous: `kCrossed` |

## 5. Benchmark

```cpp
// tests/bench/book/order_book_bench.cpp — add + cancel at an empty level, then publish, per iteration
#include <app/book/order_book.hpp>
#include <benchmark/benchmark.h>
static void BM_BookApply(benchmark::State& state) {
    using Kind = app::book::BookEvent::Kind;
    app::book::OrderBook book{{.px_min = app::Price{0}, .tick = app::Price{1}, .levels = 15'000,
                               .max_orders = 1U << 16U, .buffer = 1'024}};
    book.end_snapshot();                             // an empty book, valid from seq 1
    for (std::uint64_t seq = 1; auto _ : state) {
        book.apply({.kind = Kind::kAdd, .side = app::Side::kBuy, .order_id = seq, .seq = seq,
                    .px = app::Price{6'000}, .qty = app::Qty{10}});
        book.apply({.kind = Kind::kCancel, .order_id = seq, .seq = seq + 1, .qty = app::Qty{10}});
        seq += 2;
        book.end_of_event();
        benchmark::DoNotOptimize(book);
    }
    state.SetItemsProcessed(2 * state.iterations());
}
BENCHMARK(BM_BookApply);
```

## Anti-patterns

- `std::clamp(` or a nearest level for an incoming price — fault `kOutsideLadder`, re-base, snapshot.
- `resize(`, `push_back(` or `new` outside the constructor — the book never grows after init.
- Book levels read by another thread, or between `apply()` calls — consumers read `top()` only.

## Sources

- HFT Engineer's Roadmap, order-book data structures — https://hftengineer.com/posts/order-book-data-structures/ · liquibook — https://github.com/enewhuis/liquibook
- EPAM CME MDP 3.0 handler — http://epam.github.io/java-cme-mdp3-handler/ · Databento MBO schema and flags — https://databento.com/docs/schemas-and-data-formats/mbo
- Binance, managing a local order book — https://github.com/binance/binance-spot-api-docs/blob/master/web-socket-streams.md · google/benchmark user guide — https://github.com/google/benchmark/blob/main/docs/user_guide.md

See also: [domain/market-data.md](domain/market-data.md) · [examples/risk-chain.md](examples/risk-chain.md)
· [standards/data-layout-and-cache.md](standards/data-layout-and-cache.md)

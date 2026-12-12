# Example: SPSC ring buffer

The repository's one single-producer/single-consumer ring — C++20 `SpscRing` and its C11 twin — with the
tests and benchmark every change to it reruns. Policies, memory-order table and sizes:
[standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md); padding constants:
[standards/data-layout-and-cache.md](standards/data-layout-and-cache.md); `app` = package (PROJECT_MAP).
The ring is copied whole — memory orders, line groups, slot-sequence protocol, single-writer counters — and a
change reruns the `stress` tests (`tsan` preset), the model check and the benchmark before/after.

<!-- IF:lowlevel.language=cpp -->
## 1. C++20 ring

```cpp
// libs/common/include/app/common/spsc_ring.hpp — static storage or created once at init
#pragma once
#include <app/common/compiler.h>  // APP_MODULAR: sequence arithmetic wraps by design on MCUs

#include <array>
#include <atomic>
#include <bit>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <optional>
#include <type_traits>
#if defined(__x86_64__) || defined(__aarch64__)
#include <app/cacheline.hpp>
#endif
namespace app::common {
#if defined(__x86_64__) || defined(__aarch64__)  // hosted: 64-bit monotonic sequences, padded lines
using RingSeq = std::uint64_t;
inline constexpr std::size_t kRingPad = kDestructiveInterference;
static_assert(std::atomic<RingSeq>::is_always_lock_free);
#else  // MCU: 32-bit wrapping sequences; one core, nothing to pad against
using RingSeq = std::uint32_t;
inline constexpr std::size_t kRingPad = alignof(RingSeq);
#endif
enum class FullPolicy : std::uint8_t { DropOldest, DropNewest, Wait };

template <typename T, std::size_t N, FullPolicy Policy>
    requires std::is_trivially_copyable_v<T> && std::is_nothrow_move_constructible_v<T> &&
             (std::has_single_bit(N)) && (N <= (1U << 30))
class SpscRing {
    using enum std::memory_order;
    using Cell = std::array<std::byte, sizeof(T)>;  // one element's bytes; std::bit_cast rebuilds the T
    static constexpr RingSeq kMask = N - 1;
    static constexpr std::size_t kWords = (sizeof(T) + sizeof(RingSeq) - 1) / sizeof(RingSeq);
    // DropOldest slot: seq 2k+1 while element k is written, 2k+2 after; payload as atomic words (no race)
    struct Slot { std::atomic<RingSeq> seq{0}; std::array<std::atomic<RingSeq>, kWords> words{}; };
    using Slots = std::conditional_t<Policy == FullPolicy::DropOldest, std::array<Slot, N>, std::array<Cell, N>>;
public:
    // Producer only; false = full, `value` untouched, overflows() grows; Wait retries with `_mm_pause()`.
    [[nodiscard]] APP_MODULAR bool try_push(T&& value) noexcept {
        const RingSeq head = head_.load(relaxed);          // own index
        if constexpr (Policy == FullPolicy::DropOldest) {  // never full: overwrite
            std::array<RingSeq, kWords> buf{};
            std::memcpy(buf.data(), &value, sizeof(T));
            Slot& slot = slots_[head & kMask];  // NOLINT(cppcoreguidelines-pro-bounds-constant-array-index): masked index
            slot.seq.store(2 * head + 1, relaxed);  // odd: seen by whoever loads a new word
            for (std::size_t i = 0; i < kWords; ++i) { slot.words[i].store(buf[i], release); }
            slot.seq.store(2 * head + 2, release);  // even: complete
        } else {
            if (head - tail_cache_ == N) {  // looks full: reload the peer index
                tail_cache_ = tail_.load(acquire);
                if (head - tail_cache_ == N) { bump(full_hits_, 1); return false; }
            }
            std::memcpy(slots_[head & kMask].data(), &value, sizeof(T));  // NOLINT(cppcoreguidelines-pro-bounds-constant-array-index): masked index
        }
        head_.store(head + 1, release);  // publish the slot
        return true;
    }
    [[nodiscard]] APP_MODULAR std::optional<T> try_pop() noexcept {  // consumer only; nullopt = empty
        if constexpr (Policy == FullPolicy::DropOldest) {
            for (;;) {
                const RingSeq want = tail_.load(relaxed);
                Slot& slot = slots_[want & kMask];  // NOLINT(cppcoreguidelines-pro-bounds-constant-array-index): masked index
                const RingSeq s1 = slot.seq.load(acquire);
                if (static_cast<std::make_signed_t<RingSeq>>(s1 - 2 * want - 2) < 0) { return std::nullopt; }
                std::array<RingSeq, kWords> buf{};
                for (std::size_t i = 0; i < kWords; ++i) { buf[i] = slot.words[i].load(acquire); }
                const RingSeq s2 = slot.seq.load(relaxed);  // ordered after the acquire word loads
                if (s1 == 2 * want + 2 && s2 == s1) {
                    Cell bytes{};
                    std::memcpy(bytes.data(), buf.data(), sizeof(T));
                    tail_.store(want + 1, relaxed);
                    return std::bit_cast<T>(bytes);
                }
                const RingSeq oldest = want + (s2 - 2 * want - 1) / 2 - kMask;  // lapped: resync
                bump(lapped_, oldest - want);
                tail_.store(oldest, relaxed);
            }
        } else {
            const RingSeq tail = tail_.load(relaxed);
            if (tail == head_cache_) {  // looks empty: reload the peer index
                head_cache_ = head_.load(acquire);
                if (tail == head_cache_) { return std::nullopt; }
            }
            const T out = std::bit_cast<T>(slots_[tail & kMask]);  // NOLINT(cppcoreguidelines-pro-bounds-constant-array-index): masked; copied out before the slot goes back
            tail_.store(tail + 1, release);                          // hand the slot back
            return out;
        }
    }
    [[nodiscard]] std::uint64_t overflows() const noexcept {  // any thread: full hits + skipped elements
        return std::uint64_t{full_hits_.load(relaxed)} + lapped_.load(relaxed);
    }
private:
    static void bump(std::atomic<RingSeq>& c, RingSeq n) noexcept { c.store(c.load(relaxed) + n, relaxed); }  // 1 writer
    alignas(kRingPad) std::atomic<RingSeq> head_{0};  // producer line
    RingSeq tail_cache_{0};
    std::atomic<RingSeq> full_hits_{0};
    alignas(kRingPad) std::atomic<RingSeq> tail_{0};  // consumer line
    RingSeq head_cache_{0};
    std::atomic<RingSeq> lapped_{0};
    alignas(kRingPad) alignas(Slots) Slots slots_{};  // the stricter of the two alignments
};
}  // namespace app::common
```
<!-- /IF -->

<!-- IF:lowlevel.language=c -->
## 2. C11 twin

Header-only, so ISR producers inline the push; `RING_DROP_NEWEST` (ISR-safe) and `RING_WAIT` only. Benchmark:
a C++ harness over a C translation unit that owns the ring (hosted), or timing marks around push and pop (MCU).

```c
/* libs/common/include/app/common/spsc_ring.h */
#pragma once /* MISRA repos: the #ifndef guard of standards/coding-style.md §4 instead */
#include <app/common/compiler.h> /* APP_NODISCARD, APP_MODULAR */
#include <stdalign.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#if defined(__x86_64__) || defined(__aarch64__) /* hosted: 64-bit monotonic sequences, padded lines */
#include <app/cacheline.h>
typedef uint64_t ring_seq_t;
_Static_assert(ATOMIC_LLONG_LOCK_FREE == 2, "hosted rings need lock-free 64-bit atomics");
#define RING_LINE alignas(APP_DESTRUCTIVE_SIZE)
#else /* MCU: 32-bit wrapping sequences; one core, nothing to pad against */
typedef uint32_t ring_seq_t;
#define RING_LINE
#endif
typedef enum { RING_DROP_OLDEST, RING_DROP_NEWEST, RING_WAIT } ring_full_policy_t;
typedef struct spsc_ring { /* members are private to the functions below */
    RING_LINE _Atomic ring_seq_t head; /* producer line */
    ring_seq_t tail_cache;
    _Atomic uint32_t overflows;
    RING_LINE _Atomic ring_seq_t tail; /* consumer line */
    ring_seq_t head_cache;
    RING_LINE unsigned char* slots; /* read-only */
    size_t item_size;
    ring_seq_t mask;
} spsc_ring_t;
#define SPSC_RING_DEFINE(name, type, capacity, policy) /* the ring and its slots, static storage */ \
    _Static_assert((capacity) >= 2u && ((capacity) & ((capacity) - 1u)) == 0u, "power of two");   \
    _Static_assert((policy) != RING_DROP_OLDEST, "C twin: RING_DROP_NEWEST or RING_WAIT");          \
    static type name##_slots[capacity];                                                             \
    static spsc_ring_t name = {.slots = (unsigned char*)name##_slots, .item_size = sizeof(type),    \
                               .mask = (capacity) - 1u}
/* Producer context only; false = full, counted in spsc_ring_overflows(). */
APP_NODISCARD APP_MODULAR static inline bool spsc_ring_push(spsc_ring_t* r, const void* item) {
    const ring_seq_t head = atomic_load_explicit(&r->head, memory_order_relaxed);
    if (head - r->tail_cache > r->mask) { /* looks full: reload the peer index */
        r->tail_cache = atomic_load_explicit(&r->tail, memory_order_acquire);
        if (head - r->tail_cache > r->mask) { /* full: one writer, so load + store, no RMW */
            const uint32_t n = atomic_load_explicit(&r->overflows, memory_order_relaxed);
            atomic_store_explicit(&r->overflows, n + 1u, memory_order_relaxed);
            return false;
        }
    }
    memcpy(r->slots + (size_t)(head & r->mask) * r->item_size, item, r->item_size);
    atomic_store_explicit(&r->head, head + 1u, memory_order_release); /* publish the slot */
    return true;
}
/* Consumer context only; false = empty. */
APP_NODISCARD APP_MODULAR static inline bool spsc_ring_pop(spsc_ring_t* r, void* out) {
    const ring_seq_t tail = atomic_load_explicit(&r->tail, memory_order_relaxed);
    if (tail == r->head_cache) { /* looks empty: reload the peer index */
        r->head_cache = atomic_load_explicit(&r->head, memory_order_acquire);
        if (tail == r->head_cache) { return false; }
    }
    memcpy(out, r->slots + (size_t)(tail & r->mask) * r->item_size, r->item_size);
    atomic_store_explicit(&r->tail, tail + 1u, memory_order_release); /* hand the slot back */
    return true;
}
static inline uint32_t spsc_ring_overflows(const spsc_ring_t* r) { /* any context; a metric */
    return atomic_load_explicit(&r->overflows, memory_order_relaxed);
}
```
<!-- /IF -->

## 3. Tests

Labels per [quality/testing.md](quality/testing.md): `unit` on every test, plus `stress` on the racing ones,
which the `tsan` preset runs; racing tests assert only after the join, so a failure never strands a thread.

<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/common/tests/spsc_ring_test.cpp
#include <app/common/spsc_ring.hpp>
#include <gtest/gtest.h>

#include <atomic>
#include <cstdint>
#include <memory>
#include <thread>

namespace {
using app::common::FullPolicy;
using app::common::SpscRing;

struct Seq {  // no default constructor, like an order only the risk chain can construct
    explicit Seq(std::uint64_t value) noexcept : n{value} {}
    std::uint64_t n;
};

template <FullPolicy P>
void RaceOneMillion() {  // every element arrives in order, or its loss is counted
    constexpr std::uint64_t kCount = 1'000'000;
    auto ring = std::make_unique<SpscRing<Seq, 16, P>>();  // small: forces full and lapped paths
    std::atomic<bool> done{false};
    std::uint64_t refused = 0;  // written by the producer, read after the join
    std::jthread producer([&] {
        for (std::uint64_t i = 0; i < kCount; ++i) { while (!ring->try_push(Seq{i})) { ++refused; } }
        done.store(true, std::memory_order_release);
    });
    std::uint64_t next = 0;
    std::uint64_t skipped = 0;
    std::uint64_t disorder = 0;
    for (bool finished = false; !finished;) {
        finished = done.load(std::memory_order_acquire);
        while (const auto got = ring->try_pop()) {
            disorder += got->n < next ? 1 : 0;
            skipped += got->n > next ? got->n - next : 0;
            next = got->n + 1;
        }
    }
    producer.join();
    EXPECT_EQ(disorder, 0U);
    EXPECT_EQ(next, kCount);                          // the newest element always arrives
    EXPECT_EQ(ring->overflows(), skipped + refused);  // skips (DropOldest) or refusals, never both
}
TEST(SpscRingTest, DeliversAllInOrderWhenWaitProducerRaces) { RaceOneMillion<FullPolicy::Wait>(); }
TEST(SpscRingTest, CountsRefusalsWhenDropNewestProducerRaces) { RaceOneMillion<FullPolicy::DropNewest>(); }
TEST(SpscRingTest, CountsSkipsWhenDropOldestProducerRaces) { RaceOneMillion<FullPolicy::DropOldest>(); }
}  // namespace
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
`libs/common/tests/test_spsc_ring.c` (Unity), rings from `SPSC_RING_DEFINE`:
`test_spsc_ring_rejects_and_counts_when_full` — 8 pushes fill an 8-slot `RING_DROP_NEWEST` ring, the 9th
returns false with `spsc_ring_overflows` = 1, 8 pops return 0..7; `test_spsc_ring_keeps_order_when_producer_races`
— a `pthread` producer pushes 0..999 999 into a 1024-slot `RING_WAIT` ring; the test counts disorder, joins.
<!-- /IF -->

<!-- IF:lowlevel.language=cpp -->
## 4. Benchmark

One iteration = one round trip (thread 0 pings, thread 1 echoes); `Args` = two isolated cores of one socket;
flags and gate: [quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md).

```cpp
// tests/bench/common/spsc_ring_bench.cpp
#include <app/common/spsc_ring.hpp>
#include <benchmark/benchmark.h>
#include <pthread.h>
#include <sched.h>

#include <cstdint>
#include <cstdlib>

using Ring = app::common::SpscRing<std::uint64_t, 4096, app::common::FullPolicy::Wait>;

static void BM_SpscRingRoundTrip(benchmark::State& state) {
    static Ring ping;  // static storage shared by both benchmark threads
    static Ring pong;
    const auto pop = [](Ring& ring) { for (;;) { if (const auto got = ring.try_pop()) { return *got; } } };
    const bool echo = state.thread_index() == 1;
    cpu_set_t cpu;
    CPU_ZERO(&cpu);
    CPU_SET(static_cast<unsigned>(state.range(echo ? 1U : 0U)), &cpu);
    if (pthread_setaffinity_np(pthread_self(), sizeof(cpu), &cpu) != 0) { std::abort(); }  // never unpinned
    std::uint64_t v = 0;
    for (auto _ : state) {  // both threads run the same iteration count
        if (echo) {
            v = pop(ping);
            while (!pong.try_push(std::uint64_t{v})) {}
        } else {
            while (!ping.try_push(v + 1)) {}
            v = pop(pong);
        }
        benchmark::DoNotOptimize(v);
    }
}
BENCHMARK(BM_SpscRingRoundTrip)->Args({2, 4})->Threads(2)->UseRealTime();
```
<!-- /IF -->

## Anti-patterns

- `std::atomic_thread_fence(` or `seq_cst` in the ring — TSan does not model fences; keep the pairs.
- A `DropOldest` slot holding a plain `T` copied with `=` or `memcpy` — a data race; keep the atomic words.
- `fetch_add(` / `atomic_fetch_add_explicit(` on `full_hits_`, `lapped_`, `overflows` — one writer: load + store.
- `std::array<T, N>` slots, `bool try_pop(T&)`, `try_push(const T&)` — byte cells, `try_push(T&&)`, `optional` pop.
- `ASSERT_` / `TEST_ASSERT` inside a racing loop — count mismatches, assert after the join.
- A ring as a stack variable (`SpscRing<…> r;` without `static` in a function) — static storage or init.

## Sources

- rigtorp/SPSCQueue — https://github.com/rigtorp/SPSCQueue · LMAX Disruptor technical paper — https://lmax-exchange.github.io/disruptor/disruptor.html · M. Thompson, Single Writer Principle — https://mechanical-sympathy.blogspot.com/2011/09/single-writer-principle.html
- cppreference, `std::memory_order` — https://en.cppreference.com/w/cpp/atomic/memory_order · Linux kernel, sequence counters — https://www.kernel.org/doc/html/latest/locking/seqlock.html
- Clang ThreadSanitizer — https://clang.llvm.org/docs/ThreadSanitizer.html · google/benchmark user guide — https://github.com/google/benchmark/blob/main/docs/user_guide.md · Unity — https://github.com/ThrowTheSwitch/Unity

See also: [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) ·
[standards/data-layout-and-cache.md](standards/data-layout-and-cache.md) · [quality/testing.md](quality/testing.md) ·
[quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md) ·
[quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)

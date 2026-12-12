# Data Layout and Cache

How data is arranged for the CPU cache: false-sharing padding, record-size and cache-line budgets, SoA and
hot/cold splits, struct packing, prefetch and `alignas`. NOT ring, memory-order or single-writer rules
([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)) and NOT allocation, pools or
huge pages ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)).

## Interference constants

| Target | Destructive size (padding) | Line size (record budget) | Basis |
|---|---|---|---|
| x86-64 | **128** | 64 | the adjacent-line prefetcher fetches 64-byte lines in pairs; folly and rigtorp pad to 128 |
| aarch64 (servers, edge Linux) | 64 | 64 | 64-byte lines |
| Cortex-M7/M55/M85, D-cache enabled | 32 — DMA buffers only | 32 | D-cache line |
| MCU without data cache | no padding | — | one core, no coherence traffic |
| any other target | `#error` until measured | — | `perf c2c` on that CPU |

- One header, `<app/common/cacheline.h>` (C) or `<app/common/cacheline.hpp>` (C++), spells the hosted
  values; MCU code uses only `APP_DCACHE_LINE` (32) from the board header.
- 128 vs 64: `std::hardware_destructive_interference_size` is 64 on x86-64 (libstdc++ since GCC 12, libc++
  since LLVM 19); the kit pads to 128 because paired lines still interfere under atomic traffic — re-measure
  with `perf c2c` per CPU generation and record the value in an ADR. The standard constant follows `-mtune`
  (GCC 12+ warns in headers: `-Winterference-size`), so it never sizes an ABI-visible type.

HARD RULE: cache padding and alignment use only `APP_DESTRUCTIVE_SIZE`, `APP_CACHE_LINE`, `APP_DCACHE_LINE`,
`app::kDestructiveInterference` or `app::kCacheLine`; a literal 32, 64 or 128 in `alignas(`, `_Alignas(` or
`aligned(` (SIMD aligns with a type operand: `alignas(__m256)`) and any use of
`std::hardware_destructive_interference_size` outside `<app/common/cacheline.*>` are forbidden.

## False sharing

- A cache line holds read-mostly data or data written by ONE thread: fields written by different threads —
  atomic indices, counters, flags, locks — never share a destructive-size line (ring and seqlock indices:
  [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)).
- Per-thread statistics live in one padded struct per thread, summed by a cold thread; an array of scalars
  indexed by thread or core id is forbidden.
- A padded type's size is a multiple of the destructive size (`static_assert`), so each array element owns
  its lines. Read-mostly data shared by threads stays dense and unpadded — padding it only costs L1 capacity.
- Acceptance: `perf c2c` shows zero local or remote HITM on hot lines (procedure:
  [quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)). Padding one contended
  counter took the cppreference demo from 550 ms to 89 ms.

HARD RULE: no destructive-size line holds fields written by two different threads.

<!-- IF:lowlevel.language=c -->
```c
/* libs/common/include/<pkg>/common/cacheline.h — the only file spelling hosted sizes */
#include <stdalign.h>
#include <stdatomic.h>
#include <stdint.h>
#if defined(__x86_64__)
#define APP_DESTRUCTIVE_SIZE 128 /* adjacent-line prefetch pairs 64-byte lines */
#elif defined(__aarch64__)
#define APP_DESTRUCTIVE_SIZE 64
#else
#error "measure with perf c2c, then add this target"
#endif
#define APP_CACHE_LINE 64

typedef struct app_thread_stats {                          /* one element per thread */
    alignas(APP_DESTRUCTIVE_SIZE) _Atomic uint64_t events; /* written by the owning thread only */
    _Atomic uint64_t drops;
} app_thread_stats_t;
_Static_assert(sizeof(app_thread_stats_t) % APP_DESTRUCTIVE_SIZE == 0, "one owner per line");
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/common/include/<pkg>/common/cacheline.hpp — the only file spelling hosted sizes
#include <atomic>
#include <cstddef>
#include <cstdint>
namespace app {
#if defined(__x86_64__)
inline constexpr std::size_t kDestructiveInterference = 128;  // adjacent-line prefetch pairs lines
#elif defined(__aarch64__)
inline constexpr std::size_t kDestructiveInterference = 64;
#else
#error "measure with perf c2c, then add this target"
#endif
inline constexpr std::size_t kCacheLine = 64;

struct alignas(kDestructiveInterference) ThreadStats {  // one element per thread
    std::atomic<std::uint64_t> events{0};                // written by the owning thread only
    std::atomic<std::uint64_t> drops{0};
};
static_assert(sizeof(ThreadStats) % kDestructiveInterference == 0);
}  // namespace app
```
<!-- /IF -->

## Record size and cache-line budgets

| Artifact | Budget | Enforced by |
|---|---|---|
| Ring slot, per-event record, per-order hot record | ≤ 1 line (64 B) | `static_assert(sizeof(T) <= kCacheLine)` beside the type |
| Seqlock-published snapshot (owner: concurrency doc) | ≤ 2 lines, pointer-free | `static_assert(sizeof(T) <= 2 * kCacheLine)` |
| Field one thread writes and others read | its own destructive-size line | `alignas(kDestructiveInterference)` |
| Per-thread statistics or sequence block | whole destructive-size lines | `static_assert(sizeof(T) % kDestructiveInterference == 0)` |
| Distinct lines touched per event on a hot path | the number in the path's design note | `L1-dcache-load-misses` before/after in the PR |

HARD RULE: on hosted targets every ring-slot, per-event and per-order record type carries
`static_assert(sizeof(T) <= kCacheLine)` (C: `_Static_assert(sizeof(T) <= APP_CACHE_LINE, "…")`), and in
C++ also `static_assert(std::is_trivially_copyable_v<T>)`.

- Denormalize: what the per-event path reads from reference or config data (price exponent, tick size,
  limits, routing) is copied into the hot record at load — one line per event, not a pointer chase per field.
- Keys: strings and pointers on the per-event path are replaced at load by dense `uint32_t` indices; links
  inside pooled structures are 32-bit slot indices (4 B), not pointers (8 B).
- Member order: descending alignment (8 → 4 → 2 → 1 bytes); flags share one bitmask. A PR that changes a hot
  type shows its `pahole -C <Type>` output (size, holes, cache lines).

## Access-pattern layouts

| Hot loop | Layout | Why |
|---|---|---|
| Scans many elements, reads 1–3 fields of each (level scans, risk sweeps, filters) | SoA — one contiguous array per field | every fetched byte is used; the loop vectorizes |
| Touches one element per event and reads most of its fields | AoS, element ≤ 1 line | at most one miss per event |
| Touches one element per event, reads few fields; the rest (names, audit, config) rarely | hot/cold split — hot array plus a parallel cold array, same index | the hot array stays cache-resident |
| Reads reference data shared by several threads | one immutable dense block, published once | no coherence traffic |

- Split hot from cold when the per-event path reads ≤ 50 % of `sizeof(T)` (kit heuristic); data-oriented
  rewrites of this kind report order-of-magnitude wins (Acton, CppCon 2014).
- `__builtin_prefetch(` is added only after a measured miss stall on that access (`L1-dcache-load-misses`,
  `perf c2c`), stays only if p99 improves, and carries `// prefetch: <benchmark id>`.
<!-- IF:lowlevel.profile=trading -->
- Owned elsewhere: instruction-side layout and cache warming —
  [standards/hot-path-discipline.md](standards/hot-path-discipline.md); order-book structure —
  [domain/market-data.md](domain/market-data.md); huge pages for hot arenas —
  [operations/linux-memory-and-power.md](operations/linux-memory-and-power.md).
<!-- /IF -->

HARD RULE: node-based containers — `std::map`, `std::set`, `std::unordered_map`, `std::list`, `std::deque`,
or C lists and trees with one allocation per node — never hold data the per-event path reads; use arrays
indexed by dense ids, sorted arrays or open-addressing tables sized at init (lookup 7–9 ns vs 14–24 ns for
`std::unordered_map`).

## Struct packing and external layouts

- A wire or flash format is its own struct with `static_assert(sizeof(T) == N)` for the format size `N` (C++
  adds `std::is_trivially_copyable_v<T>`); it is filled with `memcpy` or a generated codec, byte order is
  converted there, and a buffer is never cast to it
  ([standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md)).
- Bit-fields never model a wire or register layout — their allocation order is implementation-defined; use
  masks and shifts (CMSIS `*_Msk` / `*_Pos`).

HARD RULE: working (in-memory) types are never packed; `__attribute__((packed))` and `#pragma pack` appear
only on wire or flash layout structs, which are copied whole and never accessed through a pointer to a member.

<!-- IF:lowlevel.profile=embedded -->
## MCU data cache and DMA

- DMA buffers on Cortex-M7/M55/M85 with the D-cache enabled (`APP_DCACHE_LINE` alignment, whole-line
  sizes, the `.dma` section, clean/invalidate or MPU non-cacheable):
  [standards/memory-and-ownership.md](standards/memory-and-ownership.md); zero-copy ISR-to-task buffers:
  [examples/isr-to-task-pipeline.md](examples/isr-to-task-pipeline.md).
<!-- /IF -->

## Anti-patterns

- `alignas(64)`, `alignas(128)`, `__attribute__((aligned(32)))` — the named constant.
- `std::hardware_destructive_interference_size` in a header — `app::kDestructiveInterference`.
- `uint64_t counters[` indexed by thread or core id — one padded stats struct per thread.
- A ring-slot or per-event type without `static_assert(sizeof(` — add the budget assert.
- `std::map<`, `std::unordered_map<`, `std::list<`, `std::deque<` holding per-event data — dense arrays.
- `#pragma pack` / `__attribute__((packed))` on a working type; `&pkt->field` on a packed struct
  (`-Waddress-of-packed-member`) — natural layout plus a codec.
- `(const struct msg*)buf`, `reinterpret_cast<const Msg*>(buf)` — `memcpy` or a generated codec.
- A bit-field struct mirroring a register or wire format — masks and shifts.
- `__builtin_prefetch(` without `// prefetch:` — measure it or remove it.

## Sources

- cppreference, std::hardware_destructive_interference_size — https://en.cppreference.com/w/cpp/thread/hardware_destructive_interference_size
- GCC 12 changes (`-Winterference-size`) — https://gcc.gnu.org/gcc-12/changes.html · libc++ C++17 status — https://libcxx.llvm.org/Status/Cxx17.html
- folly, lang/Align.h (128-byte x86 padding) — https://github.com/facebook/folly/blob/main/folly/lang/Align.h · rigtorp/SPSCQueue — https://github.com/rigtorp/SPSCQueue
- Mike Acton, Data-Oriented Design and C++ (CppCon 2014) — https://www.youtube.com/watch?v=rX0ItVEVjHc · Carl Cook, When a Microsecond Is an Eternity (CppCon 2017) — https://www.youtube.com/watch?v=NH1Tta7purM
- David Gross, When Nanoseconds Matter (CppCon 2024) — https://cppcon.org/2024-keynote-david-gross/
- Joe Mario, C2C: False Sharing Detection in Linux Perf — https://joemario.github.io/blog/2016/09/01/c2c-blog/ · perf-c2c(1) — https://man7.org/linux/man-pages/man1/perf-c2c.1.html
- Microchip TB3195, Managing Cache Coherency on Cortex-M7 — https://ww1.microchip.com/downloads/en/DeviceDoc/Managing-Cache-Coherency-on-Cortex-M7-Based-MCUs-DS90003195A.pdf · CMSIS-Core D-cache functions — https://arm-software.github.io/CMSIS_6/latest/Core/group__Dcache__functions__m7.html

See also: [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) ·
[standards/memory-and-ownership.md](standards/memory-and-ownership.md) ·
[standards/time-and-clocks.md](standards/time-and-clocks.md) ·
[quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)

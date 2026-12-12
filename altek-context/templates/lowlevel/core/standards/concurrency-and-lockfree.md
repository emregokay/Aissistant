# Concurrency and Lock-Free Code

State shared between threads, tasks, ISRs and cores: single writer, rings, memory orders, seqlocks,
locks, reclamation and MCU atomics. A no-lock context is the per-event path of a trading hot thread, or
any ISR. Thread pinning, task priorities and ISR API rules live in the docs under "Profile specifics";
padding constants in [standards/data-layout-and-cache.md](standards/data-layout-and-cache.md).

## Single writer

HARD RULE: every mutable datum has exactly one writer (thread, task or ISR) for its lifetime; every
other context receives value copies through a bounded ring or reads a published snapshot.

- Evidence: 500 M increments take 300 ms on one thread, 5,700 ms with CAS and 118,000 ms on two threads
  with a lock (392×) — contention, not arithmetic, is the cost (Thompson, Single Writer Principle).
- Every type or global reached by more than one context carries a greppable ownership comment:
  `// shared: writer=<thread> readers=<threads> via=<ring|seqlock|atomic|mutex>`.
- Each thread or task has one role and owns that role's state; threads are joined (`std::jthread` or
  `join()`), `detach()` is forbidden (CP.26). `volatile` marks memory-mapped I/O only and never
  synchronizes (CP.8) — a flag shared between threads, or between an ISR and a task, is an atomic.

## Choosing the channel

| Topology | Structure | Evidence / rule |
|---|---|---|
| 1 producer → 1 consumer | bounded SPSC ring, padded indices, cached peer index | default; 133 ns round trip and 362,723 ops/ms (Ryzen 3900X) vs 222 ns for boost::lockfree::spsc |
| 1 → N (pipeline, fan-out) | Disruptor-style ring, one sequence per consumer | 52 ns mean over 3 stages vs 32,757 ns for a lock-based queue |
| N → 1 | N SPSC rings polled round-robin; an MPSC ticket ring otherwise | one writer per ring |
| N → M | bounded MPMC (ticket/turn) | only with a benchmark showing N × SPSC misses the budget |
| 1 writer, many readers, latest value | seqlock; cold data may use a `std::shared_ptr<const T>` swap | the writer never blocks |
| Read-mostly pointer structure | RCU/epoch or hazard pointers from a library | never hand-rolled |

## Rings

HARD RULE: ring capacities are powers of two indexed with `seq & (N - 1)`; slots are allocated at init
and never resized; every ring declares its full policy when it is constructed.

| Full policy | Used for | When full |
|---|---|---|
| `DropOldest` | market data, telemetry samples — the newest value wins | overwrite: the producer never reads the consumer index; each slot carries its sequence, and a lapped consumer adds the skipped entries to `overflows` and resynchronises |
| `DropNewest` | ISR producers (bytes, events) | `try_push` fails, `overflows` and an overrun flag are set; an ISR never waits |
| `Wait` | orders, commands, fills, acks, journal records — never dropped | producer back-pressure (spin); `overflows` counts full hits; alert on the first one |

- Capacity `N = next_pow2(peak_rate × max_consumer_stall × 2)`, with the calculation beside the
  constant; default sizes per stream are owned by the docs under "Profile specifics".
- Slots hold trivially copyable, fixed-size values — never `T*`, `std::unique_ptr` or `std::string`. C++
  slots are raw aligned storage: `T` is nothrow-move-constructible and needs no default constructor, so a
  type only one factory can build travels unchanged.
- `head` (producer-written) and `tail` (consumer-written) sit on separate padded cache lines; each side
  keeps a local copy of the peer index and reloads it only when the ring looks full or empty.
- Indices: 64-bit monotonic sequences masked on access on hosted targets, which assert lock-freedom
  (`std::atomic<std::uint64_t>::is_always_lock_free`; C: `_Atomic unsigned long long` indices with
  `ATOMIC_LLONG_LOCK_FREE == 2`); 32-bit wrapping indices with `N ≤ 2^31` on MCUs.
- The reference implementation, tests and benchmark are
  [examples/spsc-ring-buffer.md](examples/spsc-ring-buffer.md); a second implementation needs an ADR.

<!-- IF:lowlevel.language=cpp -->
```cpp
enum class FullPolicy : std::uint8_t { DropOldest, DropNewest, Wait };
template <typename T, std::size_t N, FullPolicy Policy>
  requires std::is_trivially_copyable_v<T> && std::is_nothrow_move_constructible_v<T> &&
           (std::has_single_bit(N))
class SpscRing {  // raw aligned slots: no default construction of T
 public:
  [[nodiscard]] bool try_push(T&& value) noexcept;         // producer only; DropOldest always succeeds
  [[nodiscard]] std::optional<T> try_pop() noexcept;       // consumer only; std::nullopt = empty
  [[nodiscard]] std::uint64_t overflows() const noexcept;  // exported as a metric
};
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
typedef enum { RING_DROP_OLDEST, RING_DROP_NEWEST, RING_WAIT } ring_full_policy_t;
typedef struct spsc_ring spsc_ring_t;                                /* static or init-only tier */
APP_NODISCARD bool spsc_ring_push(spsc_ring_t* r, const void* item); /* producer context only */
APP_NODISCARD bool spsc_ring_pop(spsc_ring_t* r, void* out);         /* consumer context only */
uint32_t spsc_ring_overflows(const spsc_ring_t* r);                  /* exported as a metric */
```
<!-- /IF -->

HARD RULE: no lock-free structure merges without a ThreadSanitizer stress test in the host build and a
model check (Relacy or equivalent) or litmus test of its memory orders.

## Memory orders

| Access | C++ `std::memory_order_*` / C11 `memory_order_*` | x86-64 cost |
|---|---|---|
| Own index, statistics counter | `relaxed` | plain `mov` |
| Peer-published index or pointer | `acquire` | plain `mov` (compiler barrier only) |
| Publish a slot, release a lock | `release` | plain `mov` |
| Read-modify-write that orders other data | `acq_rel` | `lock`-prefixed instruction |
| One total order across ≥ 3 threads | `seq_cst` plus a `// seq_cst: <reason>` comment | full fence (`xchg`/`mfence`) |
| Dependency ordering | `consume` is forbidden (deprecated in C++26) — use `acquire` | — |

HARD RULE: every atomic operation in lock-free code names its memory order; implicit `seq_cst` (`load()`,
`store(v)`, `++x`, `x = v` on an atomic) is forbidden there.

- `relaxed` only for counters and flags on which no other data depends. Fences
  (`std::atomic_thread_fence`, `atomic_thread_fence`) appear only inside the one reviewed implementation
  of a primitive (ring, seqlock, spinlock), never in application code.
<!-- IF:lowlevel.language=c -->
- C11 code uses `_Atomic` objects with `atomic_load_explicit` / `atomic_store_explicit` /
  `atomic_fetch_add_explicit`; spinlocks use `atomic_bool`, because C11 `atomic_flag` has no plain load.
<!-- /IF -->

## Snapshots and seqlocks

- A latest-value snapshot read in a no-lock context goes through a seqlock: the writer makes the sequence
  odd, writes, makes it even (release); a reader copies the payload, re-reads the sequence and retries
  while it was odd or changed, acting on its copy only after validation. The payload is trivially
  copyable, pointer-free and ≤ 2 cache lines; one reviewed implementation per repo.
- Cold code may publish immutable snapshots as `std::shared_ptr<const T>` — swapped under a mutex, or as
  `std::atomic<std::shared_ptr<const T>>` (C++20; typically not lock-free).

HARD RULE: no atomic reference counting in a no-lock context — `std::shared_ptr` and
`std::atomic<std::shared_ptr>` snapshots are cold-path only; hot readers use a seqlock or an SPSC value
hand-off and copy the snapshot into thread-local state once per cycle.

## Locks

HARD RULE: a no-lock context takes no lock — no `std::mutex`, `pthread_mutex_*`, spinlock, RTOS mutex
or semaphore take; it uses rings, seqlocks and ISR-safe notifications.

- Cold code locks through RAII only (`std::scoped_lock`, `std::lock_guard`; CP.20), takes several
  mutexes with one `std::scoped_lock` (CP.21), calls no callback, I/O or logger while holding a lock
  (CP.22) and always passes a predicate to `std::condition_variable::wait` (CP.42).
- Spinlocks only outside no-lock contexts and only where a benchmark beats `std::mutex`:
  test-and-test-and-set — `exchange(true, acquire)` to take, `store(false, release)` to give, spin on
  `load(relaxed)` with a pause hint (`_mm_pause()` on x86) per iteration; never spin on a
  read-modify-write (measured 442 vs 854 ns/op at 8 threads).

## Deferred reclamation

- Scheme by structure: latest-value snapshot → seqlock; read-mostly structure (routing, reference
  tables) → RCU/epoch; pointer-chasing lock-free structure → hazard pointers.
- `<hazard_pointer>` (P2530R3) and `<rcu>` (P2545) are in C++26, but no standard library ships them as
  of 2026-09 (GCC 16, Clang 23; a libc++ PR is open): use folly or libcds, pinned per
  [build/dependencies.md](build/dependencies.md). Hand-rolled reclamation is forbidden.
- A new lock-free pointer structure needs an ADR naming its reclamation scheme; the default answer is an
  SPSC ring of values (CP.100).

## Profile specifics

<!-- IF:lowlevel.profile=trading -->
- Pinned-thread table, ring-per-stage topology and ring sizes (tick and order-event defaults):
  [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md); tick conflation:
  [domain/market-data.md](domain/market-data.md); per-event bans:
  [standards/hot-path-discipline.md](standards/hot-path-discipline.md).
<!-- /IF -->
<!-- IF:lowlevel.profile=embedded -->
- ISR API rules, mutex vs semaphore, priority inheritance and critical-section limits:
  [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md); task catalog:
  [architecture/execution-model.md](architecture/execution-model.md); ISR-to-task ring:
  [examples/isr-to-task-pipeline.md](examples/isr-to-task-pipeline.md).

HARD RULE: on Armv6-M and Armv8-M Baseline (Cortex-M0, M0+, M1, M23) atomic read-modify-write
(`fetch_add`, `exchange`, `compare_exchange_*`, `atomic_fetch_*`) is forbidden — there is no LDREX/STREX
and no bare-metal libatomic; use a PRIMASK critical section of ≤ 20 cycles. 64-bit atomics are forbidden
on every Cortex-M; aligned loads and stores of ≤ 32 bits are single-copy atomic.
<!-- /IF -->

## Anti-patterns

- `% N` or `% capacity` on a ring index — `& (N - 1)` with a power-of-two `N`.
- `.load()`, `.store(v)`, `++x`, `x = v` on an atomic in lock-free code; `memory_order_seq_cst` in a ring
  or seqlock; `memory_order_consume` — explicit `relaxed`/`acquire`/`release`.
- `while (lock.exchange(true` / `while (atomic_flag_test_and_set(` — spin on a relaxed load first.
- `volatile bool` or `volatile int` shared between threads or with an ISR — `std::atomic` / `_Atomic`.
- `std::mutex`, `std::lock_guard`, `pthread_mutex_lock(`, `xSemaphoreTake(`, `k_mutex_lock(` in an ISR or
  on a trading hot thread — a ring, a seqlock or an ISR-safe notification.
- A mutex-guarded `std::queue`/`std::deque` between stages; slots of `T*`, `std::unique_ptr<T>` or
  `std::string` — an SPSC ring of fixed-size values.
- A `DropOldest` producer that advances the consumer index; `Wait` on a ring fed by an ISR — an
  overwrite ring with per-slot sequences; `DropNewest` plus the overrun flag.
- `std::shared_ptr` / `std::atomic<std::shared_ptr` dereferenced per event on a hot thread — a seqlock or
  an SPSC value copy. Hand-written hazard-pointer or epoch reclamation — folly or libcds.
- `.detach()` on a thread; `cv.wait(lock)` without a predicate — `std::jthread`/`join()`; a predicate.
<!-- IF:lowlevel.profile=embedded -->
- `fetch_add`, `compare_exchange`, `atomic_fetch_` built for `-mcpu=cortex-m0`, `cortex-m0plus` or
  `cortex-m23`; `std::atomic<std::uint64_t>` / `_Atomic uint64_t` on any Cortex-M — a PRIMASK section.
<!-- /IF -->

## Sources

- Martin Thompson, Single Writer Principle — https://mechanical-sympathy.blogspot.com/2011/09/single-writer-principle.html · LMAX Disruptor technical paper — https://lmax-exchange.github.io/disruptor/disruptor.html · Seastar, shared-nothing design — https://seastar.io/shared-nothing/
- rigtorp/SPSCQueue — https://github.com/rigtorp/SPSCQueue · rigtorp/Seqlock — https://github.com/rigtorp/Seqlock · Erik Rigtorp, Correctly implementing a spinlock in C++ — https://rigtorp.se/spinlock/
- Linux kernel, Sequence counters and sequential locks — https://www.kernel.org/doc/html/latest/locking/seqlock.html · cppreference, `std::memory_order` — https://en.cppreference.com/w/cpp/atomic/memory_order · cppreference, `std::atomic<std::shared_ptr>` — https://en.cppreference.com/w/cpp/memory/shared_ptr/atomic2
- P2530R3, Hazard Pointers for C++26 — https://www.open-std.org/jtc1/sc22/wg21/docs/papers/2023/p2530r3.pdf · P2545R1, Read-Copy Update (RCU) for C++26 — https://www.open-std.org/jtc1/sc22/wg21/docs/papers/2022/p2545r1.pdf · cppreference, C++26 compiler support — https://en.cppreference.com/w/cpp/compiler_support/26
- C++ Core Guidelines (CP.8, CP.20–CP.22, CP.26, CP.42, CP.100) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines · Arm GNU Embedded Q&A, atomic builtins on Cortex-M0 — https://answers.launchpad.net/gcc-arm-embedded/+question/616213

See also: [standards/data-layout-and-cache.md](standards/data-layout-and-cache.md) ·
[examples/spsc-ring-buffer.md](examples/spsc-ring-buffer.md) ·
[standards/memory-and-ownership.md](standards/memory-and-ownership.md) ·
[standards/functional-style.md](standards/functional-style.md)

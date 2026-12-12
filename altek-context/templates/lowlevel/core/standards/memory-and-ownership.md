# Memory and Ownership

Who owns every object and where its memory comes from: ownership vocabulary, allocation tiers, pools,
arenas, `std::pmr`, alignment and Linux process-memory calls. Buffer bounds live in
[standards/buffers-and-strings.md](standards/buffers-and-strings.md); cache-line padding in
[standards/data-layout-and-cache.md](standards/data-layout-and-cache.md).

## Ownership vocabulary

| Relationship | C++ | C |
|---|---|---|
| Sole owner | value member; `std::unique_ptr<T>` (custom deleter for pool slots and C handles) | `<mod>_create` / `<mod>_destroy`; the caller holds the handle |
| Owner of caller-provided storage | value member | `<mod>_init(<mod>_t*, const <mod>_config_t*)` / `<mod>_deinit` |
| Borrowed | `T&` or `gsl::not_null<T*>`; `T*` only when null is meaningful | `T*` with a precondition check |
| Borrowed sequence | `std::span<T>` | pointer + length |
| Pool slot | pool `Handle` (`std::unique_ptr` with a pool deleter) or a 32-bit index | 32-bit index or handle from the module pool |
| Shared (exception) | `std::shared_ptr<T>` in cold code, marked `// shared-ownership: <co-owners>`; snapshot publication: [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) | reference count inside the module, cold code only |

HARD RULE: raw pointers and references never own. In C++, `new`/`delete` appear only inside allocator
and pool implementation files (`cppcoreguidelines-owning-memory`, `cppcoreguidelines-no-malloc`); in C,
`malloc`/`free` appear only inside `<mod>_create`/`<mod>_destroy` bodies and allocator modules.

- RAII (R.1) releases every resource — heap block, pool slot, file descriptor, socket, `mmap` region,
  lock, RTOS object, DMA channel. A type owning one resource deletes copy and implements move (C.21);
  every other type declares no special members (rule of zero, C.20).
- Ownership transfer is visible in the signature — `std::unique_ptr<T>` by value (sink) or returned
  (factory) (F.26, I.11); an owning `T*` return is forbidden; `unique_ptr` over `shared_ptr` (R.21).
- A moved-from object is only assigned to or destroyed (`bugprone-use-after-move`).

HARD RULE: every successful `<mod>_create` is matched by exactly one `<mod>_destroy` on every path, and
memory is released by the module — and the allocator — that produced it.

- `<mod>_destroy(NULL)` is a no-op; an exhausted pool makes `<mod>_create` return `<MOD>_POOL_EXHAUSTED`
  without writing `*out`; the struct stays opaque
  ([standards/modular-design-c.md](standards/modular-design-c.md)).

<!-- IF:lowlevel.language=cpp -->
```cpp
template <typename T, std::size_t N>
class ObjectPool {                                    // storage inline, capacity fixed at compile time
 public:
  struct Deleter { ObjectPool* pool; void operator()(T* p) const noexcept { pool->release(p); } };
  using Handle = std::unique_ptr<T, Deleter>;
  template <typename... A> [[nodiscard]] Handle try_acquire(A&&... args) noexcept;  // empty if exhausted
  [[nodiscard]] std::uint64_t exhausted_count() const noexcept;                    // exported metric
 private:
  void release(T* p) noexcept;                        // reached only through Deleter
};
```
<!-- /IF -->

## Allocation tiers

| Tier | Mechanism | Memory obtained | After init, in a hot context |
|---|---|---|---|
| `static` | static storage, `constinit`, `std::array`, RTOS `*Static` objects, Zephyr `K_*_DEFINE` | link time | yes |
| `init-only` | `malloc`/`new`/`mmap` inside `init()`, released only at shutdown | boot | use only, no new blocks |
| `pool` | fixed-size blocks, O(1) acquire/release, capacity fixed at init | boot | yes |
| `arena` | bump allocation over preallocated storage, reset once per cycle | boot | yes |
| `general` | `malloc`/`new`, container growth, `std::string` | any time | no |

A hot context is the per-event path of a trading hot thread, any ISR, or an embedded control-loop tick.

HARD RULE: every module names its tier in its public header comment (`Allocation: pool`); code that runs
in a hot context after init obtains memory only from `static`, `pool` or `arena` storage.

<!-- IF:lowlevel.profile=embedded -->
- The MCU heap ban, `*CreateStatic` kernel objects, ETL containers, stack sizing and the linker-map
  budget are owned by [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- Per-event ban list and CI greps: [standards/hot-path-discipline.md](standards/hot-path-discipline.md).
<!-- /IF -->

## Pools

- Block size and count are named compile-time constants (`kOrderPoolSize`, `CODEC_MAX_INSTANCES`) with
  the worst case they cover in a comment ("max open orders per session × sessions").
- Exhaustion returns an empty `Handle` (C++) or a `<MOD>_POOL_EXHAUSTED` status (C); its counter is
  exported and one unit test per pool drains the pool and asserts the error.
- One pool, one owning thread; a pool shared with an ISR is the RTOS pool (`k_mem_slab_alloc(&slab,
  &block, K_NO_WAIT)`) or a lock-free free list that meets the concurrency rules. Index handles are
  range-checked against the capacity wherever they cross a module boundary.

HARD RULE: pool exhaustion and arena overflow never fall back to the general heap — a pool returns an
error; an arena overflow is a sizing bug routed to the fatal path of
[standards/error-handling.md](standards/error-handling.md).

## Arenas and `std::pmr`

- Per-message or per-tick scratch comes from an arena reset at one fixed point of the cycle (end of
  tick, end of message); nothing allocated from it is referenced after the reset.
<!-- IF:lowlevel.language=cpp -->
- `std::pmr::monotonic_buffer_resource` runs over preallocated storage with upstream
  `std::pmr::null_memory_resource()` (the default `new_delete_resource()` upstream is forbidden);
  `release()` is the per-cycle reset. A process without a `general` tier after init ends `init()` with
  `std::pmr::set_default_resource(std::pmr::null_memory_resource())`, so a stray pmr allocation fails fast.

```cpp
class TickScratch {                                   // one per hot thread, created in init()
 public:
  std::pmr::memory_resource* resource() noexcept { return &arena_; }
  void reset() noexcept { arena_.release(); }         // end of every tick
 private:
  alignas(std::max_align_t) std::byte storage_[64 * 1024];
  std::pmr::monotonic_buffer_resource arena_{storage_, sizeof storage_, std::pmr::null_memory_resource()};
};
```
<!-- /IF -->
<!-- IF:lowlevel.language=c -->
```c
typedef struct { uint8_t* base; size_t cap; size_t used; } arena_t; /* base: static or init-only */
void* arena_alloc(arena_t* a, size_t size, size_t align); /* NULL when full = fatal sizing error */
void arena_reset(arena_t* a);                             /* once per cycle */
```
<!-- /IF -->

## Alignment

- Every allocation honours `alignof(T)`; over-aligned types (above `alignof(std::max_align_t)`) come
  from C++17 aligned `new`, pool storage declared `alignas(T)`, or C11 `aligned_alloc(align, size)`
  with `size` rounded up to a multiple of `align`. `malloc`/`new` memory is never assumed cache-line
  aligned (padding constants: [standards/data-layout-and-cache.md](standards/data-layout-and-cache.md)).
- Untyped block pools align blocks to `alignof(max_align_t)`; Zephyr `k_mem_slab` block sizes are a
  multiple of the alignment and ≥ 4 B on 32-bit targets.
<!-- IF:lowlevel.profile=embedded -->

HARD RULE: on Cortex-M7/M55/M85 with the D-cache enabled, DMA buffers are aligned to `APP_DCACHE_LINE`
(32 B), sized in whole multiples of it and placed in a dedicated `.dma` section that holds nothing else;
TX calls `SCB_CleanDCache_by_Addr` before the DMA reads, RX calls `SCB_InvalidateDCache_by_Addr` after it
completes — or the whole DMA pool sits in an MPU non-cacheable region.

- `SCB_*DCache_by_Addr(addr, dsize)` needs a 32-byte-aligned `addr` and a `dsize` that is a multiple of
  32; invalidating a line shared with other data discards the CPU's writes to it — hence the section. The
  chosen policy is recorded in the memory record of
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).
<!-- /IF -->

<!-- IF:lowlevel.target in (embedded-linux, linux-server) -->
## Linux process memory

HARD RULE: a latency-critical process (trading engine, edge-Linux control loop) calls
`mlockall(MCL_CURRENT | MCL_FUTURE)` before it starts worker threads and prefaults every pool, arena,
ring and thread stack during init (write pass or `MAP_POPULATE`); a failed call aborts startup.

- After init, such a process never returns memory to the OS — no `munmap`, `madvise(MADV_FREE)`,
  `madvise(MADV_DONTNEED)` or `free` of large blocks (each can trigger TLB shootdowns on every core of
  the process); a large object that must die is destroyed on a cold thread.
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- Arenas, pools and rings of ≥ 2 MiB use `MAP_HUGETLB` pages from the hugetlbfs pool reserved at boot
  (1 GiB pages above 1 GiB); a failed huge-page mapping aborts startup — no silent 4 KiB fallback. Each
  arena is first touched by its pinned thread (NUMA-local). Host settings (`hugepages=`, THP,
  `RLIMIT_MEMLOCK`, `numactl`): [operations/linux-memory-and-power.md](operations/linux-memory-and-power.md).
<!-- /IF -->

## General allocator (cold code)

- One general-purpose allocator per binary (libc, mimalloc, jemalloc or tcmalloc), chosen by a p99
  measurement of the production workload and recorded in an ADR; microbenchmark throughput does not
  predict p99, and differences shrink to ≈ 3 % once hot memory is preallocated (secondary source).
- Memory crossing a library, plugin or FFI boundary is released by that library's `*_destroy`/`*_free`,
  never by the caller's `free`/`delete`.

## Anti-patterns

- `new T` / `delete p` in business code; a factory returning an owning `T*` — `std::make_unique`, a pool
  `Handle`, or (C) a `_create`/`_destroy` pair.
- `malloc(` outside `_create` bodies and allocator modules — pick a tier.
- `std::shared_ptr<` without a `// shared-ownership:` comment — `std::unique_ptr` or a value.
- An error path after `_create(` that returns without `_destroy(` — release on every path.
- A pool `acquire` that calls `malloc`/`new` when empty; a `monotonic_buffer_resource` without an
  upstream argument — return the exhaustion error; pass `null_memory_resource()`.
- `aligned_alloc(64, n)` with `n` not a multiple of 64 — round the size up.
- `mlockall(` whose result is ignored or that runs after worker threads start — check it, call it first.
- `munmap(` / `MADV_DONTNEED` / `MADV_FREE` in a latency-critical process after init — keep the memory.
- `free(` on memory returned by another library — call that library's release function.

## Sources

- C++ Core Guidelines (R.1, R.3, R.21, I.11, F.26, C.20, C.21) — https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines · Memfault Interrupt, Opaque Pointers and Objects in C — https://interrupt.memfault.com/blog/opaque-pointers
- Carl Cook, When a Microsecond Is an Eternity (CppCon 2017) — https://github.com/CppCon/CppCon2017/blob/master/Presentations/When%20a%20Microsecond%20Is%20an%20Eternity/When%20a%20Microsecond%20Is%20an%20Eternity%20-%20Carl%20Cook%20-%20CppCon%202017.pdf
- Erik Rigtorp, Latency implications of virtual memory — https://rigtorp.se/virtual-memory/ · mlock(2) / mlockall — https://man7.org/linux/man-pages/man2/mlock.2.html · mimalloc benchmarks (allocator p99 claims are secondary) — https://microsoft.github.io/mimalloc/bench.html
- Zephyr, Memory Slabs — https://docs.zephyrproject.org/latest/kernel/memory_management/slabs.html · FreeRTOS, Static vs dynamic memory allocation — https://www.freertos.org/Documentation/02-Kernel/02-Kernel-features/09-Memory-management/03-Static-vs-Dynamic-memory-allocation
- Microchip TB3195, Managing Cache Coherency on Cortex-M7 — https://ww1.microchip.com/downloads/en/DeviceDoc/Managing-Cache-Coherency-on-Cortex-M7-Based-MCUs-DS90003195A.pdf

See also: [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) ·
[standards/data-layout-and-cache.md](standards/data-layout-and-cache.md) ·
[standards/modular-design-c.md](standards/modular-design-c.md) ·
[examples/c-module-opaque-handle.md](examples/c-module-opaque-handle.md)

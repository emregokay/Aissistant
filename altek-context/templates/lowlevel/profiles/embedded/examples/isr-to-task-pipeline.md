# Example: ISR-to-task pipeline with a zero-copy buffer pool

UART bytes received by DMA into pool blocks, handed from the interrupt to a task through two SPSC rings of
block indices, processed in place and returned — with the capture stamp, the overrun path and two timing
marks. ISR rules: [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md); ring policy:
[standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md); the numbers are this stream's.

## 1. Design

| Element | This pipeline | Rule owner |
|---|---|---|
| Stream and sizing | UART RX at 1 Mbit/s (100 000 B/s) by DMA; a block ends at 256 B or at the receiver timeout. 100 000 B/s ÷ 256 B = 391 blocks/s × 10 ms longest consumer stall × 2 = 7.8 → 8 blocks; a block ring holds at most its pool's handles, so this line, not the 256-slot item default, sets both ring depths | [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md), [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) §6 |
| Pool and D-cache | 8 × 256 B = 2 KiB in `.dma`, aligned to `APP_DCACHE_LINE`, owned by the board and lent at create; on M7/M55/M85 the board invalidates a finished block before the hand-off, or the pool sits in an MPU non-cacheable region — the project's one policy | [standards/data-layout-and-cache.md](standards/data-layout-and-cache.md) |
| Rings and full policy | the reference ring twice — `full` (ISR → task: descriptors) and `free` (task → ISR: block indices), 8 slots each; slots hold indices, never pointers; one block is always armed, so ≤ 7 handles are queued and neither ring fills. `DropNewest` at the pool: with no free block the DMA refills the block just received, `overruns` + 1, and the next descriptor carries the gap flag | [examples/spsc-ring-buffer.md](examples/spsc-ring-buffer.md), [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) §6 |
| ISR | stamp first, acknowledge, hand off, re-arm, wake — WCET ≤ 10 µs, probe `probe_rx_isr`; both sources (DMA transfer complete, receiver timeout) share one NVIC priority and one board function, so each ring keeps one producer context | [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) §1 |
| Consumer and hand-off latency | a task woken once per block drains the ring completely, processes each block in place and releases it; ISR stamp → `take` ≤ 10 ms (the stall of the sizing line), probe `probe_rx_latency` | [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) §5, [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) §2 |

## 2. The pipeline component

<!-- IF:lowlevel.language=c -->
```c
/* libs/rx_pipe/include/app/rx_pipe/rx_pipe.h — Allocation: static; one instance per UART */
#pragma once
#include <app/common/compiler.h>     /* APP_NODISCARD */
#include <app/common/error_blocks.h> /* APP_BLOCK_RX_PIPE */
#include <app/ports/clock.h>         /* clock_port_t, app_mono_time_t */

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
enum { RX_PIPE_BLOCKS = 8, RX_PIPE_BLOCK_BYTES = 256 }; /* §1; the DMA fills block 0 (pool start) first */
typedef enum { RX_PIPE_OK = 0, RX_PIPE_BAD_CONFIG = APP_BLOCK_RX_PIPE + 1 } rx_pipe_status_t;
typedef struct { /* data: in the DMA pool, valid until rx_pipe_release(); stamp: ISR entry */
    const uint8_t* data; app_mono_time_t stamp; uint16_t len; uint8_t index; bool gap; /* gap: resync */
} rx_block_t;
typedef struct rx_pipe rx_pipe_t;
APP_NODISCARD rx_pipe_status_t rx_pipe_create(uint8_t* dma_pool, size_t pool_bytes, clock_port_t clock,
                                              rx_pipe_t** out); /* init: before the IRQ and the task */
/* ISR only: hands the filled block off and returns the block the DMA fills next */
uint8_t* rx_pipe_isr(rx_pipe_t* self, app_mono_time_t t0, uint16_t len, bool hw_lost);
APP_NODISCARD bool rx_pipe_take(rx_pipe_t* self, rx_block_t* out); /* consumer task only */
void rx_pipe_release(rx_pipe_t* self, const rx_block_t* blk);      /* consumer, once per take */
uint32_t rx_pipe_overruns(const rx_pipe_t* self);                  /* diagnostics, any context */

/* libs/rx_pipe/src/rx_pipe.c — rx_pipe_status_str() (one case per enumerator) is not repeated here */
#include <app/rx_pipe/rx_pipe.h>

#include <app/common/app_assert.h>
#include <app/common/probe.h>
#include <app/common/spsc_ring.h>

#include <stdatomic.h>
enum { ISR_BUDGET_NS = 10000, LATENCY_BUDGET_NS = 10000000 }; /* §1 budget rows */
typedef struct { app_mono_time_t stamp; uint16_t len; uint8_t index; bool gap; } rx_desc_t; /* no pointer */
SPSC_RING_DEFINE(s_full, rx_desc_t, RX_PIPE_BLOCKS, RING_DROP_NEWEST); /* ISR -> task: filled blocks */
SPSC_RING_DEFINE(s_free, uint8_t, RX_PIPE_BLOCKS, RING_DROP_NEWEST);   /* task -> ISR: free indices */
struct rx_pipe { /* one static instance: the rings above belong to it */
    uint8_t* pool;
    clock_port_t clock;
    uint8_t armed;             /* ISR only: the block the DMA is filling */
    bool gap;                  /* ISR only: data lost since the last hand-off */
    uint8_t lent;              /* consumer only: bit i set while block i is taken */
    _Atomic uint32_t overruns; /* written by the ISR alone: load + store, no read-modify-write */
    app_probe_t isr_probe;     /* probe_rx_isr: written by the ISR alone */
    app_probe_t latency_probe; /* probe_rx_latency: written by the consumer alone */
};
static struct rx_pipe s_pipe = {.isr_probe = APP_PROBE_INIT(ISR_BUDGET_NS),
                                .latency_probe = APP_PROBE_INIT(LATENCY_BUDGET_NS)};
static uint8_t* block(const rx_pipe_t* p, uint8_t i) { return p->pool + (size_t)i * RX_PIPE_BLOCK_BYTES; }
rx_pipe_status_t rx_pipe_create(uint8_t* dma_pool, size_t pool_bytes, clock_port_t clock, rx_pipe_t** out) {
    APP_ASSERT(clock.ops != NULL && s_pipe.pool == NULL); /* one instance, created once at boot */
    if (dma_pool == NULL || pool_bytes != (size_t)RX_PIPE_BLOCKS * RX_PIPE_BLOCK_BYTES) {
        return RX_PIPE_BAD_CONFIG;
    }
    for (uint8_t i = 1u; i < RX_PIPE_BLOCKS; ++i) { /* block 0 is armed first; no other context runs yet */
        const bool pushed = spsc_ring_push(&s_free, &i);
        APP_ASSERT(pushed);
    }
    s_pipe.pool = dma_pool;
    s_pipe.clock = clock;
    *out = &s_pipe;
    return RX_PIPE_OK;
}
uint8_t* rx_pipe_isr(rx_pipe_t* self, app_mono_time_t t0, uint16_t len, bool hw_lost) {
    uint8_t next = 0u;
    self->gap = self->gap || hw_lost; /* peripheral overrun or framing error */
    if (spsc_ring_pop(&s_free, &next)) {
        const rx_desc_t d = {.stamp = t0, .len = len, .index = self->armed, .gap = self->gap};
        const bool pushed = spsc_ring_push(&s_full, &d);
        APP_ASSERT(pushed); /* cannot fail: <= 7 handles are ever queued (§1) */
        self->armed = next;
        self->gap = false;
    } else { /* pool empty: DropNewest — the DMA refills the block just received */
        const uint32_t n = atomic_load_explicit(&self->overruns, memory_order_relaxed);
        atomic_store_explicit(&self->overruns, n + 1u, memory_order_relaxed);
        self->gap = true;
    }
    app_probe_record(&self->isr_probe, t0, self->clock.ops->mono_now(self->clock.ctx));
    return block(self, self->armed);
}
bool rx_pipe_take(rx_pipe_t* self, rx_block_t* out) {
    rx_desc_t d;
    if (!spsc_ring_pop(&s_full, &d)) { return false; }
    APP_ASSERT(d.index < RX_PIPE_BLOCKS); /* an index is range-checked where it leaves the ring */
    self->lent = (uint8_t)(self->lent | (1u << d.index));
    *out = (rx_block_t){.data = block(self, d.index), .stamp = d.stamp, .len = d.len,
                        .index = d.index, .gap = d.gap};
    app_probe_record(&self->latency_probe, d.stamp, self->clock.ops->mono_now(self->clock.ctx));
    return true;
}
void rx_pipe_release(rx_pipe_t* self, const rx_block_t* blk) {
    APP_ASSERT(blk->index < RX_PIPE_BLOCKS && (self->lent & (1u << blk->index)) != 0u); /* taken once */
    self->lent = (uint8_t)(self->lent & ~(1u << blk->index));
    const bool pushed = spsc_ring_push(&s_free, &blk->index);
    APP_ASSERT(pushed);
}
uint32_t rx_pipe_overruns(const rx_pipe_t* self) {
    return atomic_load_explicit(&self->overruns, memory_order_relaxed);
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/rx_pipe/include/app/rx_pipe/rx_pipe.hpp — Allocation: static; one instance per UART; header-only
#pragma once
#include <app/common/app_assert.h>
#include <app/common/probe.hpp>
#include <app/common/spsc_ring.hpp>
#include <app/ports/clock.hpp>

#include <atomic>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <span>
namespace app::rx_pipe {
inline constexpr std::size_t kBlocks = 8;       // §1 sizing; <= 8 for the lent_ mask
inline constexpr std::size_t kBlockBytes = 256; // a multiple of APP_DCACHE_LINE (the board asserts it)
struct Block { // data: in the DMA pool, valid until release(); stamp: ISR entry; gap: resynchronise
    std::span<const std::byte> data; MonoTime stamp; std::uint8_t index; bool gap;
};

class RxPipe {
    using enum std::memory_order;
  public:
    // init, before the IRQ and the consumer task; the DMA fills block 0 (the pool start) first
    RxPipe(std::span<std::byte, kBlocks * kBlockBytes> dma_pool, ports::Clock& clock) noexcept
        : pool_{dma_pool}, clock_{clock} {
        for (std::uint8_t i = 1; i < kBlocks; ++i) {
            const bool pushed = free_.try_push(i);
            APP_ASSERT(pushed);
        }
    }
    // ISR only: hands the filled block off and returns the block the DMA fills next
    [[nodiscard]] std::byte* on_isr(MonoTime t0, std::uint16_t len, bool hw_lost) noexcept {
        gap_ = gap_ || hw_lost; // peripheral overrun or framing error
        if (const std::optional<std::uint8_t> next = free_.try_pop()) {
            const bool pushed = full_.try_push(Desc{t0, len, armed_, gap_});
            APP_ASSERT(pushed); // cannot fail: <= 7 handles are ever queued (§1)
            armed_ = *next;
            gap_ = false;
        } else { // pool empty: DropNewest — the DMA refills the block just received
            overruns_.store(overruns_.load(relaxed) + 1, relaxed);
            gap_ = true;
        }
        isr_probe_.record(t0, clock_.mono_now());
        return block(armed_).data();
    }
    [[nodiscard]] bool try_take(Block& out) noexcept { // consumer task only
        const std::optional<Desc> d = full_.try_pop();
        if (!d) { return false; }
        APP_ASSERT(d->index < kBlocks); // an index is range-checked where it leaves the ring
        lent_ = static_cast<std::uint8_t>(lent_ | bit(d->index));
        out = Block{block(d->index).first(d->len), d->stamp, d->index, d->gap};
        latency_probe_.record(d->stamp, clock_.mono_now());
        return true;
    }
    void release(const Block& b) noexcept { // consumer task only, once per try_take()
        APP_ASSERT(b.index < kBlocks && (lent_ & bit(b.index)) != 0); // taken, not yet released
        lent_ = static_cast<std::uint8_t>(lent_ & ~bit(b.index));
        const bool pushed = free_.try_push(b.index);
        APP_ASSERT(pushed);
    }
    [[nodiscard]] std::uint32_t overruns() const noexcept { return overruns_.load(relaxed); } // any context
  private:
    struct Desc { MonoTime stamp; std::uint16_t len; std::uint8_t index; bool gap; }; // never a pointer
    static constexpr unsigned bit(std::size_t i) noexcept { return 1U << i; }
    [[nodiscard]] std::span<std::byte> block(std::size_t i) const noexcept {
        return pool_.subspan(i * kBlockBytes, kBlockBytes);
    }
    std::span<std::byte, kBlocks * kBlockBytes> pool_;
    ports::Clock& clock_;
    common::SpscRing<Desc, kBlocks, common::FullPolicy::DropNewest> full_;         // ISR -> task
    common::SpscRing<std::uint8_t, kBlocks, common::FullPolicy::DropNewest> free_; // task -> ISR
    std::uint8_t armed_{0};                  // ISR only: the block the DMA is filling
    bool gap_{false};                        // ISR only: data lost since the last hand-off
    std::uint8_t lent_{0};                   // consumer only: bit i set while block i is taken
    std::atomic<std::uint32_t> overruns_{0}; // written by the ISR alone: load + store
    Probe isr_probe_{.budget = std::chrono::microseconds{10}};     // probe_rx_isr
    Probe latency_probe_{.budget = std::chrono::milliseconds{10}}; // probe_rx_latency
};
} // namespace app::rx_pipe
```
<!-- /IF -->

## 3. Board and task glue

<!-- IF:lowlevel.language=c -->
```c
/* libs/board/src/board_uart_rx.c — both vectors (same NVIC priority) call board_uart_rx_irq() */
static uint8_t s_rx_pool[RX_PIPE_BLOCKS * RX_PIPE_BLOCK_BYTES]
    __attribute__((aligned(APP_DCACHE_LINE), section(".dma")));
_Static_assert(RX_PIPE_BLOCK_BYTES % APP_DCACHE_LINE == 0, "a block never shares a cache line");
static rx_pipe_t* s_pipe;    /* board_uart_rx_start(), at init: store the clock, rx_pipe_create(s_rx_pool, */
static clock_port_t s_clock; /* …, &s_pipe), arm block 0 (the pool start), then enable the IRQ */
static void board_uart_rx_irq(void) {
    const app_mono_time_t t0 = s_clock.ops->mono_now(s_clock.ctx); /* first statement: capture stamp */
    bool hw_lost = false;
    const uint16_t len = board_uart_rx_ack(&hw_lost); /* vendor LL: stop, count, clear, invalidate */
    board_uart_rx_arm(rx_pipe_isr(s_pipe, t0, len, hw_lost), RX_PIPE_BLOCK_BYTES);
    rx_task_wake_from_isr(); /* kernel table below */
}

/* libs/app/src/rx_task.c — executor glue: wait, drain completely, process in place, release, check in */
typedef struct { rx_pipe_t* pipe; frame_parser_t* parser; wdt_sup_t* sup; } rx_task_ctx_t;
static void rx_task(void* arg) {
    const rx_task_ctx_t* const c = arg;
    for (;;) {
        rx_task_wait(RX_WAIT_MS); /* 250 ms: the check-in runs even without traffic */
        rx_block_t blk;
        while (rx_pipe_take(c->pipe, &blk)) {
            frame_parser_feed(c->parser, blk.data, blk.len, blk.gap); /* in place */
            rx_pipe_release(c->pipe, &blk);
        }
        wdt_sup_checkin(c->sup, TASK_RX);
    }
}
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/board/src/board_uart_rx.cpp — both vectors (same NVIC priority) call board_uart_rx_irq()
namespace {
using app::rx_pipe::kBlockBytes;
using app::rx_pipe::kBlocks;
alignas(APP_DCACHE_LINE) [[gnu::section(".dma")]] std::array<std::byte, kBlocks * kBlockBytes> pool;
static_assert(kBlockBytes % APP_DCACHE_LINE == 0, "a block never shares a cache line");
app::rx_pipe::RxPipe pipe{pool, board::clock()}; // static object: built before main(), the IRQ still off
// board_uart_rx_start(), at init: arm block 0 (pool.data()), enable the IRQ, hand `pipe` to the task
void board_uart_rx_irq() noexcept {
    const app::MonoTime t0 = board::clock().mono_now(); // first statement: the capture stamp
    bool hw_lost = false;
    const std::uint16_t len = board_uart_rx_ack(hw_lost); // vendor LL: stop, count, clear, invalidate
    board_uart_rx_arm(pipe.on_isr(t0, len, hw_lost), kBlockBytes);
    rx_task_wake_from_isr(); // kernel table below
}
} // namespace

// libs/app/src/rx_task.cpp — executor glue: wait, drain completely, process in place, release, check in
[[noreturn]] void rx_task(app::rx_pipe::RxPipe& pipe, FrameParser& parser, wdt_sup_t* sup) {
    for (;;) {
        rx_task_wait(RX_WAIT_MS); // 250 ms: the check-in runs even without traffic
        for (app::rx_pipe::Block blk{}; pipe.try_take(blk);) {
            parser.feed(blk.data, blk.gap); // in place
            pipe.release(blk);
        }
        wdt_sup_checkin(sup, kTaskRx);
    }
}
```
<!-- /IF -->

| Kernel | `rx_task_wake_from_isr()` | `rx_task_wait(ms)` |
|---|---|---|
<!-- IF:lowlevel.rtos=freertos -->
| FreeRTOS | `BaseType_t woken = pdFALSE; vTaskNotifyGiveFromISR(rx_task_handle, &woken); portYIELD_FROM_ISR(woken);` | `ulTaskNotifyTake(pdTRUE, pdMS_TO_TICKS(ms))` |
<!-- /IF -->
<!-- IF:lowlevel.rtos=zephyr -->
| Zephyr | `k_sem_give(&rx_sem)` on a `K_SEM_DEFINE(rx_sem, 0, 1)` | `k_sem_take(&rx_sem, K_MSEC(ms))` |
<!-- /IF -->
<!-- IF:lowlevel.rtos=threadx -->
| ThreadX | `tx_semaphore_put(&rx_sem)` (unverified) | `tx_semaphore_get(&rx_sem, <ms in ticks>)` (unverified) |
<!-- /IF -->
<!-- IF:lowlevel.target=mcu-baremetal -->
| bare metal | `atomic_store_explicit(&rx_pending, true, memory_order_release)` | the main loop: when `rx_pending` is set, clear it, then drain — clearing first loses no wake-up |
<!-- /IF -->

## 4. Tests and timing marks

| Tier | Cases — names and doubles: [quality/testing.md](quality/testing.md) §2–3 |
|---|---|
| host `unit` · `libs/rx_pipe/tests/` | the test calls `rx_pipe_isr()` / `on_isr()` directly ([quality/testing-and-hil.md](quality/testing-and-hil.md) §2) with `fake_clock`: blocks come out in order with their stamp and length; the returned block is never the one handed off; 7 hand-offs without a release → the 8th returns the same block, `overruns` = 1 and the next block carries the gap flag; a release makes the block available again; a second release of one block trips `APP_ASSERT` (the test's assert hook); `probe_rx_latency` records take-time − stamp; a wrong pool size → bad config |
| host `stress` · the `tsan` preset | a producer thread plays the ISR and writes a sequence number into each block, a consumer thread takes, checks and releases — 10⁶ blocks, every number once and in order, gaps only where `overruns` rose ([quality/sanitizers-and-fuzzing.md](quality/sanitizers-and-fuzzing.md)) |
<!-- IF:lowlevel.hil -->
| HIL `timing` suite | 1 Mbit/s from the rig's UART peer for 60 s with the release image: `probe_rx_isr` max ≤ 10 µs, `probe_rx_latency` max ≤ 10 ms, overruns 0, every byte received once ([quality/testing-and-hil.md](quality/testing-and-hil.md) §5) |
<!-- /IF -->
| soak | the same stream for ≥ 24 h in the release soak ([quality/testing-and-hil.md](quality/testing-and-hil.md) §6); the probe maxima are the WCET of [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) §3, reported with {{TARGET_MCU}} in the Measurement block of [development/ai-rules.md](development/ai-rules.md) §6 by every PR that copies or changes the pipeline |

## Anti-patterns

- `xQueueSendFromISR(` per byte, or `memcpy(` of a DMA block into a task buffer — one index per block
  through the ring; the task processes the block in place, then releases it.
- A pointer in a ring slot (`uint8_t* block` in a descriptor) — the block index, range-checked on take.
- A capture stamp read after `rx_pipe_isr(` / `on_isr(`, or in the task — the first statement of the ISR.
- A block released twice, or never — one `release` per `take`; the `lent` mask asserts it.
- `SCB_InvalidateDCache_by_Addr(` on a buffer outside `.dma` or not line-aligned — the pool of §3.
- A pool or ring depth changed without the sizing line of §1 — recompute it, write it beside the constant.

## Sources

- Mastering the FreeRTOS Kernel, ch. 7 Interrupt Management — https://github.com/FreeRTOS/FreeRTOS-Kernel-Book/blob/main/ch07.md · Zephyr, Interrupts — https://docs.zephyrproject.org/latest/kernel/services/interrupts.html · Zephyr, Memory Slabs — https://docs.zephyrproject.org/latest/kernel/memory_management/slabs.html
- Microchip TB3195, Managing Cache Coherency on Cortex-M7 — https://ww1.microchip.com/downloads/en/DeviceDoc/Managing-Cache-Coherency-on-Cortex-M7-Based-MCUs-DS90003195A.pdf · CMSIS-Core D-cache functions — https://arm-software.github.io/CMSIS_6/latest/Core/group__Dcache__functions__m7.html
- rigtorp/SPSCQueue — https://github.com/rigtorp/SPSCQueue · Arm GNU Embedded Q&A, atomic builtins on Cortex-M0 — https://answers.launchpad.net/gcc-arm-embedded/+question/616213
- Arm, interrupt latency of the Cortex-M processors — https://developer.arm.com/community/arm-community-blogs/b/architectures-and-processors-blog/posts/beginner-guide-on-interrupt-latency-and-interrupt-latency-of-the-arm-cortex-m-processors

See also: [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) ·
[examples/spsc-ring-buffer.md](examples/spsc-ring-buffer.md) ·
[standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) ·
[examples/feature-example.md](examples/feature-example.md)

# RTOS and ISR Discipline

What may run in interrupt context on {{TARGET_MCU}} under {{RTOS_NAME}}: the ISR contract, interrupt
priorities, critical sections, mutex vs semaphore and deferred work. NOT shared-state and ring rules
([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)), NOT the task catalog
([architecture/execution-model.md](architecture/execution-model.md)), NOT time budgets
([standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md)).

<!-- IF:lowlevel.target=embedded-linux -->
On embedded Linux the kernel owns interrupts; real-time threads and PREEMPT_RT follow
[architecture/edge-linux.md](architecture/edge-linux.md). This doc governs the product's MCU co-processors.
<!-- /IF -->

## 1. The ISR contract

| ISR class | Body | Kernel calls | WCET |
|---|---|---|---|
| Event — UART, GPIO, DMA done, radio | stamp, record the cause, clear the source, hand off | ISR-safe only (table below) | ≤ 10 µs |
| Control step — a loop faster than the RTOS tick, or with a jitter limit below one tick | the event body plus one control-law step | one ISR-safe notification | its row in the budget table |
| Zero-latency (§2) | the hardware reaction only: latch, disable an output, count | none — it pends a kernel-aware software IRQ (`NVIC_SetPendingIRQ()`) | ≤ 10 µs |

HARD RULE: an event ISR stamps, records the cause, clears the source, hands the work off and returns;
parsing, protocol state, retries and anything that waits run in a task or a work item (§5).

HARD RULE: interrupt context never waits — no mutex take, no kernel call with a timeout other than
`K_NO_WAIT`/`TX_NO_WAIT`, no poll loop on a flag or a peripheral status bit.

| Kernel | In interrupt context |
|---|---|
| {{RTOS_NAME}} | <!-- IF:lowlevel.rtos=freertos -->only `…FromISR()` functions; those that can unblock a task take `&woken` (a `BaseType_t` set to `pdFALSE`) and the handler ends with `portYIELD_FROM_ISR(woken)`; ESP-IDF deltas (spinlock critical sections, per-core scheduler suspension, core pinning): [standards/platform-sdks.md](standards/platform-sdks.md)<!-- /IF --><!-- IF:lowlevel.rtos=zephyr -->only APIs documented isr-ok (`k_sem_give()`, `k_msgq_put(…, K_NO_WAIT)`, `k_work_submit()`); a function with task and ISR behaviour branches on `k_is_in_isr()`; latency-critical handlers are direct ISRs (`ISR_DIRECT_DECLARE` + `IRQ_DIRECT_CONNECT`)<!-- /IF --><!-- IF:lowlevel.rtos=threadx -->only services documented as callable from ISRs, always with `TX_NO_WAIT`; never `tx_mutex_get()` (ThreadX API facts not re-verified by the kit research — unverified)<!-- /IF --><!-- IF:lowlevel.target=mcu-baremetal -->no kernel: the ISR writes its ring or one atomic word and the main loop does the rest<!-- /IF --> |

- The 10 µs bound equals the critical-section bound (§3): a running ISR masks every lower priority for its
  whole run (kit heuristic). Each ISR has a probe and a budget row in
  [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md).
- Vector handlers keep their startup-file names
  ([standards/modular-design-c.md](standards/modular-design-c.md)), Zephyr handlers are named `<mod>_isr`,
  and a project function callable from an ISR ends in `_from_isr`; the greps under Anti-patterns key on them.
- Data leaves an ISR through its hand-off ring (§6) or one atomic word; above 1 item/ms it moves by DMA with
  one notification per block, or through the ring with one per batch — never one kernel queue send per item.
- The capture stamp is the ISR's first statement
  ([standards/time-and-clocks.md](standards/time-and-clocks.md)); ISR stack budgets:
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md); logging from interrupt
  context: [standards/logging-and-tracing.md](standards/logging-and-tracing.md).

## 2. Interrupt priorities

On Cortex-M a lower number is a higher priority; values assume 4 implemented bits (`__NVIC_PRIO_BITS` = 4).

| Tier | NVIC priority | May call | Masked by kernel critical sections |
|---|---|---|---|
| Zero-latency | 0–4 | nothing in the kernel | never |
| Kernel-aware | 5–14 | ISR-safe kernel calls (§1) | yes |
| Kernel | 15 (lowest) | — (PendSV, SysTick) | yes |

HARD RULE: every IRQ gets an explicit priority before it is enabled; the reset value 0 is the zero-latency
tier, where a single kernel call corrupts the scheduler.

- Within a tier the shorter deadline gets the higher priority (deadline-monotonic); task priorities follow the
  task catalog. Armv6-M and Armv8-M Baseline (Cortex-M0, M0+, M23) have no BASEPRI: every kernel critical
  section masks all interrupts, so the zero-latency tier does not exist there.
- The interrupt table sits beside the task catalog, one row per enabled IRQ:
  `IRQ | priority | tier | handler | hands off to | WCET budget (µs) | FPU`.
<!-- IF:lowlevel.rtos=freertos or lowlevel.target=mcu-baremetal -->
- `NVIC_SetPriorityGrouping(0)` runs before the first IRQ is enabled (Armv7-M, Armv8-M Mainline): every
  implemented bit is a preemption bit (STM32 HAL: `NVIC_PRIORITYGROUP_4`).
<!-- /IF -->
<!-- IF:lowlevel.rtos=freertos -->
- `vPortValidateInterruptPriority()` checks the grouping and each API-calling IRQ's tier once `configASSERT`
  is defined ([standards/error-handling.md](standards/error-handling.md)).

```c
/* FreeRTOSConfig.h — NVIC_SetPriority() takes the unshifted value, the kernel the shifted one */
#define configPRIO_BITS                               4    /* __NVIC_PRIO_BITS of {{TARGET_MCU}} */
#define configLIBRARY_LOWEST_INTERRUPT_PRIORITY       15   /* kernel tier: PendSV, SysTick */
#define configLIBRARY_MAX_SYSCALL_INTERRUPT_PRIORITY  5    /* 0-4 = zero-latency tier */
#define configKERNEL_INTERRUPT_PRIORITY \
    (configLIBRARY_LOWEST_INTERRUPT_PRIORITY << (8 - configPRIO_BITS))
#define configMAX_SYSCALL_INTERRUPT_PRIORITY \
    (configLIBRARY_MAX_SYSCALL_INTERRUPT_PRIORITY << (8 - configPRIO_BITS))   /* never 0 */
```
<!-- /IF -->
<!-- IF:lowlevel.rtos=zephyr -->
- `IRQ_CONNECT()` takes Zephyr's priority number, which the kernel offsets past its reserved levels; the
  table records that number. Zero-latency IRQs need `CONFIG_ZERO_LATENCY_IRQS=y` and `IRQ_ZERO_LATENCY` and
  are direct ISRs without `ISR_DIRECT_PM()`.
<!-- /IF -->

## 3. Critical sections

HARD RULE: a critical section masks interrupts for ≤ 10 µs, holds no loop over data and no call into another
module or the kernel, and ends by restoring the saved mask — never by an unconditional enable.

| Context | Enter … leave |
|---|---|
| Task or main loop | <!-- IF:lowlevel.rtos=freertos -->`taskENTER_CRITICAL()` … `taskEXIT_CRITICAL()`<!-- /IF --><!-- IF:lowlevel.rtos=zephyr -->`k_spinlock_key_t key = k_spin_lock(&lock);` … `k_spin_unlock(&lock, key);` — SMP-safe; `irq_lock()` stays in legacy code only<!-- /IF --><!-- IF:lowlevel.rtos=threadx -->`UINT old = tx_interrupt_control(TX_INT_DISABLE);` … `tx_interrupt_control(old);` (unverified)<!-- /IF --><!-- IF:lowlevel.target=mcu-baremetal -->`uint32_t s = __get_PRIMASK(); __disable_irq();` … `__set_PRIMASK(s);` — or the BASEPRI pair (`__get_BASEPRI()`, `__set_BASEPRI_MAX()`, `__set_BASEPRI()`) to leave the zero-latency tier unmasked<!-- /IF --> |
| ISR | <!-- IF:lowlevel.rtos=freertos -->`UBaseType_t s = taskENTER_CRITICAL_FROM_ISR();` … `taskEXIT_CRITICAL_FROM_ISR(s);` — never `taskENTER_CRITICAL()`<!-- /IF --><!-- IF:lowlevel.rtos=zephyr -->the same `k_spin_lock()` pair<!-- /IF --><!-- IF:lowlevel.rtos=threadx -->the same pair<!-- /IF --><!-- IF:lowlevel.target=mcu-baremetal -->the same save and restore<!-- /IF --> |

- A section updates words shared with an ISR; data that needs a loop, a buffer copy or a call belongs in a
  ring or one owning task. The ≤ 20-cycle PRIMASK section that replaces atomics on Cortex-M0/M0+/M23 is
  owned by [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md).
- The longest section is measured (probe or trace); it is the masking term of every IRQ's worst-case
  response ([standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md)).

## 4. Mutex, semaphore or notification

| Need | Primitive | Rule |
|---|---|---|
| Data shared by ≥ 2 tasks | mutex with priority inheritance: <!-- IF:lowlevel.rtos=freertos -->`xSemaphoreCreateMutexStatic()`<!-- /IF --><!-- IF:lowlevel.rtos=zephyr -->`K_MUTEX_DEFINE()`<!-- /IF --><!-- IF:lowlevel.rtos=threadx -->`tx_mutex_create(…, TX_INHERIT)` (unverified)<!-- /IF --> | tasks only; finite timeout; ≤ 1 held at a time |
| Data shared with an ISR | critical section (§3), hand-off ring or atomic word | never a mutex |
| Wake one task per event | <!-- IF:lowlevel.rtos=freertos -->task notification: `vTaskNotifyGiveFromISR()` → `ulTaskNotifyTake()`<!-- /IF --><!-- IF:lowlevel.rtos=zephyr -->`k_sem` with limit 1<!-- /IF --><!-- IF:lowlevel.rtos=threadx -->`tx_semaphore_put()` → `tx_semaphore_get()` (unverified)<!-- /IF --><!-- IF:lowlevel.target=mcu-baremetal -->an atomic flag polled by the main loop<!-- /IF --> | signalling only |
| Count bursts | counting semaphore, limit = capacity of the ring it announces | signalling only |
| Move data | hand-off ring (§6); a kernel message queue only below 1 item/ms | slot rules: concurrency-and-lockfree |

HARD RULE: data shared between tasks is guarded by a mutex; a binary or counting semaphore only signals — it
has no owner and no priority inheritance, so a medium-priority task can block the waiter without bound.

- Inheritance bounds priority inversion, it does not remove it: each mutex's longest hold is a blocking term
  ([standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md)). FreeRTOS and Zephyr
  implement inheritance only; a priority-ceiling design is an ADR.
- A task holds at most one RTOS mutex at a time (kit rule: nested holds chain inheritance and blocking terms).
- A mutex take has a finite timeout no longer than the caller's deadline; expiry returns the module's
  `<MOD>_LOCK_TIMEOUT` code ([standards/error-handling.md](standards/error-handling.md)), never a retry loop.

## 5. Deferred work

| Work handed off by an ISR | Runs in | Rule |
|---|---|---|
| Short, no deadline | <!-- IF:lowlevel.rtos=freertos -->`xTimerPendFunctionCallFromISR()` → the timer daemon at `configTIMER_TASK_PRIORITY`, queued behind timer commands<!-- /IF --><!-- IF:lowlevel.rtos=zephyr -->`k_work_submit()` → the system workqueue, lowest cooperative priority<!-- /IF --><!-- IF:lowlevel.rtos=threadx -->one shared low-priority worker thread<!-- /IF --><!-- IF:lowlevel.target=mcu-baremetal -->the main loop, which drains every ring once per pass<!-- /IF --> | never blocks<!-- IF:lowlevel.rtos=freertos -->; a `pdFAIL` (daemon queue of `configTIMER_QUEUE_LENGTH` full) is counted, never ignored<!-- /IF --><!-- IF:lowlevel.rtos=zephyr -->; no `k_sleep()`, `K_FOREVER` wait or blocking I/O on the system workqueue<!-- /IF --> |
| Has a deadline, or blocks | a dedicated task woken by a notification<!-- IF:lowlevel.rtos=zephyr -->, or a dedicated `k_work_q` on a `K_THREAD_STACK_DEFINE` stack<!-- /IF --> | its own row in the task catalog |
| Stream above 1 item/ms | DMA or the hand-off ring, one wake-up per block or batch | no per-item kernel call |

<!-- IF:lowlevel.rtos=zephyr -->
- A pending `k_work` item is not modified until it has run; `k_work_reschedule()` replaces a deadline,
  `k_work_schedule()` keeps the earlier one.
<!-- /IF -->
<!-- IF:lowlevel.target=mcu-baremetal -->
- The main loop sleeps without losing a wake-up — a pending IRQ still ends `__WFI()` under PRIMASK:
  `s = __get_PRIMASK(); __disable_irq(); if (!work_pending()) { __WFI(); } __set_PRIMASK(s);`
<!-- /IF -->

## 6. Hand-off rings (embedded defaults)

| Ring | Capacity | Full policy | Rule |
|---|---|---|---|
| ISR → task: bytes, events, samples | 256 slots | `DropNewest` + an `overflows` counter | one producer ISR per ring; the consumer drains it completely per wake-up |
| Deferred-log ring | sized by its owner | the logger's policy | [standards/logging-and-tracing.md](standards/logging-and-tracing.md) §1 |

- A ring above 256 slots carries its sizing calculation beside the constant; policy, formula and memory
  orders: [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md); reference pipeline:
  [examples/isr-to-task-pipeline.md](examples/isr-to-task-pipeline.md).

## Anti-patterns

- `xQueueSend(`, `xSemaphoreGive(`, `xTaskNotifyGive(`, `vTaskDelay(` in a `*_IRQHandler`; a `…FromISR(`
  call with `NULL` for `woken` or no `portYIELD_FROM_ISR(` — the `…FromISR()` form, `&woken`, a final yield.
- `k_sem_take(`, `k_mutex_lock(`, `k_sleep(`, `K_FOREVER` or `K_MSEC(` timeouts in an ISR — `K_NO_WAIT`;
  defer the rest.
- `NVIC_EnableIRQ(` or `irq_enable(` with no priority set for that IRQ; `configMAX_SYSCALL_INTERRUPT_PRIORITY`
  of 0; `configKERNEL_INTERRUPT_PRIORITY` other than the lowest.
- `__enable_irq();` closing a critical section; `taskENTER_CRITICAL()` inside an ISR — restore the saved
  mask; the `_FROM_ISR` pair.
- `xSemaphoreCreateBinary` with Take/Give around shared data — a mutex.
- A kernel call in a zero-latency handler — pend a kernel-aware software IRQ.
- `HAL_Delay(`, a blocking `HAL_UART_Receive(`, `while (!(… & …_FLAG))` or frame parsing in an ISR — hand
  off to a task.
- `k_sleep(` or blocking I/O in a `k_work` handler on the system workqueue — a dedicated `k_work_q`.

## Sources

- Mastering the FreeRTOS Kernel, ch. 7 Interrupt Management — https://github.com/FreeRTOS/FreeRTOS-Kernel-Book/blob/main/ch07.md · FreeRTOS, mutexes and priority inheritance — https://freertos.org/Real-time-embedded-RTOS-mutexes.html
- Zephyr, Interrupts — https://docs.zephyrproject.org/latest/kernel/services/interrupts.html · Zephyr, Workqueue threads — https://docs.zephyrproject.org/latest/kernel/services/threads/workqueue.html
- Arm, interrupt latency of the Cortex-M processors — https://developer.arm.com/community/arm-community-blogs/b/architectures-and-processors-blog/posts/beginner-guide-on-interrupt-latency-and-interrupt-latency-of-the-arm-cortex-m-processors
- Interrupt (Memfault), Cortex-M exception handling and the NVIC — https://interrupt.memfault.com/blog/arm-cortex-m-exceptions-and-nvic · Percepio, RTOS 101: semaphores, mutexes and priority inversion — https://percepio.com/rtos-101-semaphores-and-queues/
- ESP-IDF, FreeRTOS (IDF) — https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-reference/system/freertos_idf.html · Eclipse ThreadX releases — https://github.com/eclipse-threadx/threadx/releases · CMSIS 6 releases — https://github.com/ARM-software/CMSIS_6/releases

See also: [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) ·
[architecture/execution-model.md](architecture/execution-model.md) ·
[standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) ·
[standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) ·
[examples/isr-to-task-pipeline.md](examples/isr-to-task-pipeline.md)

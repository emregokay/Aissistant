# Execution Model

How the firmware of {{PROJECT_NAME}} runs its work: the executor chosen by schedulability (superloop,
cooperative scheduler, active objects, preemptive RTOS), the run-to-completion service contract, hierarchical
state machines and the task catalog. NOT here: ISR API rules and critical sections
([standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md)), budgets and WCET measurement
([standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md)), stack sizing
([standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md)).

## 1. Choosing the executor

| Executor | Choose when | Schedulability evidence | Forbidden in a job |
|---|---|---|---|
| Superloop or cooperative scheduler (tick-dispatched run-to-completion jobs) | ≤ 5 periodic jobs, no middleware stack | Σ WCET(all jobs) < shortest deadline | any blocking call, delay or busy-wait |
| Active objects + hierarchical state machines (QP QV/QK, or one RTOS thread per AO) | event-driven protocol, device or UI logic with many states | every run-to-completion (RTC) step within its catalog budget; queue depths computed (§4); preemptive AO kernels (QK, RTOS threads) also pass the rate-monotonic test | blocking, waiting, shared mutable data |
| Preemptive RTOS threads | the superloop inequality fails, a middleware stack (TCP/IP, BLE host, USB, file system) is present, or the MCU has ≥ 2 cores (FreeRTOS SMP V11, IDF-FreeRTOS, Zephyr SMP — deltas in [standards/platform-sdks.md](standards/platform-sdks.md)) | rate-monotonic test below | busy-wait; a wait without timeout |
| Certified kernel | an IEC 61508 or ISO 26262 claim | the RTOS evidence plus ThreadX 6.4.x certified-line or SafeRTOS artifacts | as for RTOS threads |
<!-- IF:lowlevel.target=embedded-linux -->
| Linux threads under systemd | the `embedded-linux` target | real-time rules and `cyclictest` acceptance in [architecture/edge-linux.md](architecture/edge-linux.md) | blocking I/O on the control-loop thread |
<!-- /IF -->

- Rate-monotonic test: priority by rate (shorter period → higher; deadline-monotonic when a deadline is
  shorter than its period); Σ WCETᵢ / Tᵢ over tasks and ISRs ≤ n(2^(1/n) − 1) — 69 % holds for any n — or
  a response-time analysis shows every deadline met, blocking by critical sections included.
- ISRs enter every test as the highest-priority jobs: WCET × maximum arrival rate.

HARD RULE: the executor is recorded in an ADR under `docs/adr/` with its schedulability evidence (the
inequality or the rate-monotonic numbers) computed from measured WCETs; an executor change edits only
`libs/app/` and the executor adapters, never a service.

## 2. Service contract: run to completion

The same service code runs under every executor: a service owns its state and exposes `start()` and
`dispatch()`; the executor owns threads, queues and timers. Services include no RTOS header
([architecture/firmware-architecture.md](architecture/firmware-architecture.md) §2).

<!-- IF:lowlevel.language=c -->
```c
/* libs/ports/include/<pkg>/ports/event_bus.h — the OS port services post through */
typedef struct {
    uint16_t sig;   /* signal; one enum per receiving service */
    uint16_t src;   /* sender component id */
    uint32_t arg;   /* scalar payload or pool-block handle, released by the receiver */
} app_event_t;      /* trivially copyable, <= 16 bytes, immutable once posted */
struct event_bus_ops {
    /* timing: nonblocking <= <measured> us; EVENT_BUS_FULL when the target queue is full */
    event_bus_status_t (*post)(void* ctx, uint16_t target, const app_event_t* e);
    event_bus_status_t (*arm)(void* ctx, uint16_t target, uint16_t sig, uint32_t delay_ms);
};
typedef struct { const struct event_bus_ops* ops; void* ctx; } event_bus_port_t;
/* libs/controller/include/<pkg>/controller/controller.h — a service */
typedef struct controller controller_t;
APP_NODISCARD controller_status_t controller_create(const controller_config_t* cfg, sensor_port_t sensor,
                                                    event_bus_port_t bus, controller_t** out);
void controller_start(controller_t* self);                           /* initial transition */
void controller_dispatch(controller_t* self, const app_event_t* e);  /* one run-to-completion step */
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/ports/include/<pkg>/ports/event_bus.hpp — the OS port services post through
namespace app::ports {
struct Event { std::uint16_t sig; std::uint16_t src; std::uint32_t arg; };
static_assert(std::is_trivially_copyable_v<Event> && sizeof(Event) <= 16);  // by value, immutable once posted
class EventBus {
public:
    // timing: nonblocking <= <measured> us; an Error when the target queue is full
    [[nodiscard]] virtual expected<void, Error> post(std::uint16_t target, const Event& e) noexcept = 0;
    [[nodiscard]] virtual expected<void, Error> arm(std::uint16_t target, std::uint16_t sig,
                                                    std::chrono::milliseconds delay) noexcept = 0;
protected:
    ~EventBus() = default;
};
}  // namespace app::ports
// libs/controller/include/<pkg>/controller/controller.hpp — a service
namespace app::controller {
enum class State : std::uint8_t { Idle, Sampling, Fault };
class Controller {
public:
    Controller(ports::Sensor& sensor, ports::EventBus& bus, const Config& cfg) noexcept;
    void start() noexcept;                          // initial transition
    void dispatch(const ports::Event& e) noexcept;  // one run-to-completion step
    [[nodiscard]] State state() const noexcept;     // asserted by transition tests
};
}  // namespace app::controller
```
<!-- /IF -->

- Executor glue — task bodies, AO registration, the superloop — lives in `libs/app/`. A `<kernel>_event_bus`
  adapter implements queues and time events with static kernel objects: FreeRTOS `xQueueCreateStatic` and
  `xTimerCreateStatic`, Zephyr `K_MSGQ_DEFINE` and `k_timer`, ThreadX `tx_queue_create` and
  `tx_timer_create`, bare metal SPSC rings and SysTick.
- One service instance is dispatched from exactly one executor context (task, AO or loop).
- A timeout is a time event armed through `arm()`. ISRs never call `post()`: they fill the driver's ISR ring
  and notify ([examples/isr-to-task-pipeline.md](examples/isr-to-task-pipeline.md)).

HARD RULE: under a superloop, cooperative scheduler or active objects a dispatch never blocks, waits or
busy-loops and calls only `nonblocking` and `async` port operations; under RTOS threads it may call
`blocking` ones, whose timeouts count in its budget. Every dispatch stays within its task-catalog budget;
longer work continues in a self-posted event.

## 3. Active objects and hierarchical state machines

| Rule | Value |
|---|---|
| Active object (AO) | one service instance + a private event queue + one executor context; unique priority; created at boot from the task catalog, never at run time |
| Communication | events through `event_bus` only: FIFO from other AOs, LIFO only for an AO's own continuation events; no direct call into another AO |
| Event payload | ≤ 16 bytes by value (kit heuristic); larger data as a pool-block handle the receiver releases in the same step or forwards ([standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md)) |
| When to use an HSM | a flat `switch` machine with > 8 states, or a transition repeated in ≥ 2 states, becomes a hierarchical state machine: nested states, entry/exit actions, initial transitions |
| Unhandled events | propagate to the top state, which counts them in `<svc>_unhandled` (reported in telemetry) and ignores them |
| Guards and actions | guards are pure functions of the event and the machine's data; actions post events, never call another AO |
<!-- IF:lowlevel.language=c -->
| C state storage | the current state is an `enum`; handlers sit in a `static const` table indexed by it (DP-01 in [standards/safety-standards-map.md](standards/safety-standards-map.md)); a framework that stores the state as a function pointer (QP) enters through a Deviation Record |
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
| C++ state storage | `enum class State` with a `switch` per state or a `constexpr` transition table; no per-state objects created on transition |
<!-- /IF -->
| QP | ≤ 64 AOs per application; QV is the cooperative kernel, QK the preemptive run-to-completion kernel |
| Tests | every transition has a host unit test: `start()`, `dispatch()` the event, assert `state()` and the posts recorded by `fake_event_bus` |

HARD RULE: active objects share no mutable data; they exchange only events, and an event is never modified
after `post()`.

## 4. Task catalog

Every task, thread, AO, ISR and software timer is one row here. Project rows are also entries of the
`static const` (C) or `constexpr` (C++) array in `libs/app/src/task_catalog.c` (`.cpp`), from which the
composition root creates them; kernel and middleware threads (timer service, system workqueue, TCP/IP
thread) are rows of kind `platform` with their configured priority and stack. Discovery replaces the
illustrative rows with the real ones.

| Name | Kind | Trigger | Deadline | Budget (WCET) | Priority | Core | Stack (B) | Queue | WDT |
|---|---|---|---|---|---|---|---|---|---|
| `ctrl` | task | {{CONTROL_LOOP_HZ}} Hz | next release | {{TICK_BUDGET_MS}} ms | highest task | 0 | measured | `<2ⁿ>` | yes |
| `<irq>` | isr | ≤ `<n>`/s | `<µs>` | `<µs>` | NVIC `<p>` | 0 | ISR stack | ring 256 | — |
| `<ao>` | ao | events | `<ms>` | `<µs>` per step | `<p>` | 0 | measured | `<2ⁿ>` | yes |
| `log` | task | log ring not empty | none | — | lowest + 1 | 0 | measured | log ring | no |
| `wdt_sup` | task | every 500 ms | 500 ms | `<µs>` | above every supervised task | 0 | measured | — | feeds the HW WDT |
| `storage` | task | `put()` queued | erase window | `<ms>` per erase | below deadline tasks | 0 | measured | `<2ⁿ>` | yes |

- Priority: rate-monotonic order (§1); deadline tasks and AOs have unique priorities; background work
  (logging, housekeeping) sits at the lowest priorities above idle.
- Budget is measured per activation or RTC step
  ([standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md)); stack is sized per
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md); a WDT `yes` row checks in
  with the task supervisor, and `yes <n> s` names a longer legitimate check-in gap
  ([standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md)).
- Queue depth is a power of two: ISR-to-task rings default to 256 slots; every other depth uses the capacity
  formula of [standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md), written beside
  the constant.
- A new task, AO, ISR or timer — or a change of its priority, period or budget — updates this table and the
  array in the same PR.
<!-- IF:lowlevel.target=embedded-linux -->
- On Linux, rows are threads: Priority is the `SCHED_FIFO` priority or the `nice` value; Core is the CPU
  affinity.
<!-- /IF -->

HARD RULE: tasks, threads and AOs are created only under `libs/app/`, from the catalog array —
`xTaskCreateStatic(`, `xTaskCreateRestrictedStatic(`, `k_thread_create(`, `K_THREAD_DEFINE(`,
`osThreadNew(`, `tx_thread_create(`, `QACTIVE_START(`, `pthread_create(` and `std::thread` appear in no
other project source, and every array entry has a row in this table.

## Anti-patterns

- `vTaskDelay(`, `k_sleep(`, `osDelay(`, `HAL_Delay(` in a service or AO — arm a time event with `arm()`.
- `while (!ready) {}` or a polling loop inside `dispatch()` — split the work into events.
- `xQueueReceive(`, `k_msgq_get(` inside a service — the executor waits; the service only dispatches.
- Two AOs writing one struct; an `extern` state variable read across tasks — post an event.
- A 12-case flat `switch (state)` with copied transitions — a hierarchical state machine (§3).
- `static void (*state)(const app_event_t*)` assigned at run time — `enum` + `static const` handler table.
- `xTaskCreateStatic(` in a driver or service; a task missing from the catalog — create it from the array.
- Equal priorities for deadline tasks with `configUSE_TIME_SLICING 1` — unique rate-monotonic priorities.
- An RTOS adopted with no failing inequality and no middleware stack — superloop or active objects.

## Sources

- Quantum Leaps, QP/C SRS: Active Objects — https://www.state-machine.com/qpc/srs-qp_ao.html
- Quantum Leaps, Active Object pattern — https://www.state-machine.com/active-object
- Nathan Jones, You Don't Need an RTOS (Part 1) — https://www.embeddedrelated.com/showarticle/1636.php
- Beningo, From bare metal to RTOS: scheduling techniques — https://www.embeddedrelated.com/showarticle/969.php
- Mastering the FreeRTOS Kernel, ch. 7 Interrupt Management — https://github.com/FreeRTOS/FreeRTOS-Kernel-Book/blob/main/ch07.md
- FreeRTOS Kernel 11.0.0 with SMP — https://www.freertos.org/Community/Blogs/2023/introducing-freertos-kernel-version-11-0-0-a-major-release-with-symmetric-multiprocessing-smp-support
- ThreadX Alliance, safety certifications — https://threadxalliance.org/subscription/safety-certifications
- LDRA, Worst-case execution time analysis — https://ldra.com/capabilities/wcet/

See also: [architecture/firmware-architecture.md](architecture/firmware-architecture.md) ·
[architecture/architecture.md](architecture/architecture.md) ·
[standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) ·
[standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) ·
[examples/isr-to-task-pipeline.md](examples/isr-to-task-pipeline.md)

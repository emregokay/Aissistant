# Timing and Latency Budgets

Every time-critical path of {{PROJECT_NAME}} has a deadline, a measured worst case and a jitter limit: the
budget table, WCET measurement on {{TARGET_MCU}}, drift-free periodic release and number formats on the MCU.
NOT clock sources or wrap arithmetic ([standards/time-and-clocks.md](standards/time-and-clocks.md)), NOT the
task catalog ([architecture/execution-model.md](architecture/execution-model.md)), NOT ISR rules
([standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md)).

## 1. Budget record

| Item | Value |
|---|---|
| Control loop | {{CONTROL_LOOP_HZ}} Hz — period 1000 / {{CONTROL_LOOP_HZ}} ms |
| Tick budget | {{TICK_BUDGET_MS}} ms per tick — the deadline from the tick's release to its actuation, ≤ one period |
| RTOS tick (RTOS targets) | 1000 Hz (`configTICK_RATE_HZ` / `CONFIG_SYS_CLOCK_TICKS_PER_SEC`); another rate needs a measurement recorded in an ADR |
| Core clock · FPU | `<n>` MHz · none / single / double precision (§6) |
| Probe clock | DWT `CYCCNT` (one core cycle) or a `<n>` ns timer (§3)<!-- IF:lowlevel.rtos=zephyr -->; the Zephyr adapter may wrap the timing API — `timing_init()`, `timing_start()`, `timing_counter_get()`, `timing_cycles_get()`, `timing_cycles_to_ns()` with `CONFIG_TIMING_FUNCTIONS=y`<!-- /IF --> |

## 2. The budget table

HARD RULE: every time-critical path — a control tick, an ISR, a sensor-to-publish or command-to-actuation
chain — has a row in the budget table and a probe (§3); a new or changed path without both does not merge.

| Path | Trigger → effect | Deadline (source) | HW + entry | ISR | Deferred | Blocking | Measured max | Jitter limit | Probe |
|---|---|---|---|---|---|---|---|---|---|
| control tick | timer IRQ → PWM update | {{TICK_BUDGET_MS}} ms (control design) | 12 cycles | ≤ 10 µs | control task | longest shared-mutex hold | `<n>` µs | < 10 % of the period | `probe_ctrl_tick` |
| sensor sample | data-ready IRQ → sample in the ring | `<n>` µs (sensor FIFO depth) | conversion + 12 cycles | ≤ 10 µs | — | — | `<n>` µs | — | `probe_sensor_isr` |
| command | UART frame end → actuator | `<n>` ms (protocol timeout) | 12 cycles | ≤ 10 µs | parser task | — | `<n>` ms | — | `probe_cmd` |

HARD RULE: the measured segment maxima and blocking terms of a path sum to ≤ 80 % of its deadline — a margin
of ≥ 20 %.

- Interrupt response = entry latency (12 cycles on Cortex-M3/M4, 15 on M0+, 16 on M0; tail-chaining 6; flash
  wait states add to each) + the longest masking section at or above its priority (≤ 10 µs) + the WCET of
  every ISR that can preempt it
  ([standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md)).
- Blocking term: the longest hold of each mutex the path's task shares with lower-priority tasks.
- CPU load — the non-idle share of the probe clock over the soak run — stays ≤ 80 % at the worst-case
  operating point (kit heuristic: the 20 % margin applied to the whole core).

## 3. Measuring WCET

HARD RULE: WCET is measured on the target with the release preset, the shipped clock tree, caches and flash
wait states — never estimated from source, taken from a debug build or carried over from a host benchmark.

<!-- IF:lowlevel.language=c -->
```c
/* libs/common/include/<pkg>/common/probe.h — Allocation: static; one writer per probe */
typedef struct {
    int64_t  budget_ns, max_ns, min_ns;  /* budget from the table; max is never reset in the field */
    uint32_t count, overruns;            /* overruns: samples with elapsed > budget_ns */
} app_probe_t;
#define APP_PROBE_INIT(budget_ns) { (budget_ns), 0, INT64_MAX, 0u, 0u }
/* O(1), ISR-safe; start and end are two mono_now() reads through the clock port */
void app_probe_record(app_probe_t* probe, app_mono_time_t start, app_mono_time_t end);
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// libs/common/include/<pkg>/common/probe.hpp — Allocation: static; one writer per probe
namespace app {
struct Probe {
    Nanos budget{}, max{}, min{Nanos::max()};            // budget from the table; max never reset
    std::uint32_t count{}, overruns{};                    // overruns: samples with elapsed > budget
    void record(MonoTime start, MonoTime end) noexcept;  // O(1), ISR-safe
};
}  // namespace app
```
<!-- /IF -->

- Probes take `start` and `end` from the clock port's `mono_now()` — only clock adapters read a clock
  ([standards/time-and-clocks.md](standards/time-and-clocks.md)); on the MCU `mono_clock` is a free-running
  timer that keeps counting in sleep; a probe that needs cycle resolution reads DWT `CYCCNT` inside the clock
  adapter (a timer on Cortex-M0/M0+), never directly; both reads are O(1) and ISR-safe.
- Probe resolution is ≤ 1/10 of the smallest budget it checks (kit heuristic): a 10 µs ISR budget needs
  ≤ 1 µs — the cycle counter, never the RTOS tick. Probes stay compiled in release builds; the device
  diagnostics copy a probe inside a critical section, because its 64-bit fields tear on a 32-bit core.
- WCET = the maximum over a ≥ 24 h soak run on the rig of
  [quality/testing-and-hil.md](quality/testing-and-hil.md) at the worst-case load: every IRQ source at its
  maximum rate, every background activity (radio, flash writes, logging) running. The report lists
  min/max/count/overruns per probe; one overrun fails the release.
- A product under a functional-safety standard adds static or hybrid WCET analysis (LDRA-class tools): a
  measured maximum is a lower bound of the worst case
  ([standards/safety-standards-map.md](standards/safety-standards-map.md)).
- Timelines come from trace tools ([standards/logging-and-tracing.md](standards/logging-and-tracing.md)); a
  PR that changes a budgeted path carries the measurement note of
  [development/ai-rules.md](development/ai-rules.md).

## 4. Jitter

HARD RULE: the jitter of a control loop — maximum minus minimum of its release-to-output time over the soak
run — stays below 10 % of the loop period (100 µs for a 1000 Hz loop).

- A loop faster than the RTOS tick, or with a jitter limit below one tick, is released by a hardware timer —
  its interrupt, or a timer that triggers the ADC or DMA directly — never by an RTOS delay; its step runs in
  a control-step ISR ([standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md)).
- A wait shorter than one tick uses a hardware timer or one-shot, never a busy loop.

## 5. Periodic release without drift

HARD RULE: a periodic task waits for an absolute release time — `xTaskDelayUntil()` or a periodic `k_timer` —
never for a relative delay (`vTaskDelay(`, `k_sleep(`, `k_msleep(`, `HAL_Delay(`), which drifts by the
execution time every period.

- A missed release is counted in the task's `overruns` and skipped — never caught up by back-to-back steps;
  the counter is part of the device diagnostics and one overrun in the soak run fails the release.

<!-- IF:lowlevel.rtos=freertos -->
```c
TickType_t last_wake = xTaskGetTickCount();          /* INCLUDE_xTaskDelayUntil 1 */
for (;;) {
    if (xTaskDelayUntil(&last_wake, CTRL_PERIOD_TICKS) == pdFALSE) {
        self->overruns++;                            /* the release already passed: skip, resync */
        last_wake = xTaskGetTickCount();
    }
    ctrl_step(self);
}
```

- `xTaskPeriodicDelay()`, which the FreeRTOS V11 history lists as returning the skipped periods
  (unverified), replaces this loop once the pinned kernel ships it.
<!-- /IF -->
<!-- IF:lowlevel.rtos=zephyr -->
```c
k_timer_start(&ctrl_timer, K_USEC(CTRL_PERIOD_US), K_USEC(CTRL_PERIOD_US));   /* K_TIMER_DEFINE */
for (;;) {
    uint32_t expiries = k_timer_status_sync(&ctrl_timer);   /* expiries since the last read */
    if (expiries > 1U) {
        self->overruns += expiries - 1U;                    /* skipped, never caught up */
    }
    ctrl_step(self);
}
```
<!-- /IF -->
<!-- IF:lowlevel.rtos=threadx -->
- ThreadX: a periodic `tx_timer` (reschedule ticks = the period) puts a semaphore the task waits on; a
  count above 1 is the missed-release count (unverified).
<!-- /IF -->
<!-- IF:lowlevel.target=mcu-baremetal -->
- Bare metal: a hardware-timer ISR sets an atomic release flag and counts a release that is still pending as
  missed; the main loop runs one step per release.
<!-- /IF -->

## 6. Fixed point or float

| Core | FPU | Control math | Rule |
|---|---|---|---|
| Cortex-M0, M0+, M23, M3 | none | Q15/Q31 fixed point | no `float` or `double` in an ISR, a control step or any path with a budget row |
| Cortex-M4F, M33 with FPU, M7 with a single-precision FPU | single precision | `float` | `f`-suffixed literals; `sinf`/`cosf`/`sqrtf`/`fabsf`; `double` is emulated in software and forbidden |
| Cortex-M7 with FPv5-D16 | double precision | `float`; `double` where a precision analysis needs it | the analysis is linked from the budget row |
| any core: bit-exact results across builds and replay, accumulated totals (energy, pulses) | — | integers, Q31 or scaled `int64_t` | never floating point |

HARD RULE: on a budgeted path (an ISR, a control step, any row of §2) floating point runs only on a hardware
FPU of that precision; `double` never runs on a single-precision FPU; nothing that must be bit-exact across
builds and replay, or that accumulates a total, is ever floating point.

- `-Wdouble-promotion` stays on (T0 tier of
  [build/warnings-and-hardening.md](build/warnings-and-hardening.md)).
- Fixed-point types name their format — CMSIS-DSP `q15_t`/`q31_t`, project types `<quantity>_q<n>_t` — and
  their arithmetic goes through CMSIS-DSP or one project fixed-point module that rounds and saturates; call
  sites never hand-write the scaling shifts. Overflow and saturation helpers, and money as `int64_t` fixed
  point: [standards/undefined-behaviour-and-integers.md](standards/undefined-behaviour-and-integers.md).
- Lazy FPU stacking stays on (the Cortex-M4F default): an exception taken over FPU code reserves an 18-word
  (72 B) larger frame and pushes the registers only if the handler uses the FPU. FPU users are flagged in the
  task catalog and the interrupt table; stack sizing:
  [standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).

## Anti-patterns

- `vTaskDelay(`, `k_msleep(`, `k_sleep(`, `HAL_Delay(` in a periodic loop — `xTaskDelayUntil()` or a periodic
  `k_timer`; `xTaskDelayUntil(` with its result ignored, `while (missed--) ctrl_step(` — count, skip, resync.
- `for (volatile uint32_t i = 0;` delay loops or a busy-wait on a timer register — a hardware timer.
- `double` variables, unsuffixed literals (`0.5` for `0.5f`), `sin(`, `sqrt(`, `pow(` on a single-precision
  core — `float` and the `f` functions; a `float` accumulator for energy, pulses or money — integers or Q31.
- A WCET quoted from a `-O0` build, a simulator or code reading — an on-target release measurement.
- A budget row without a probe, a probe without a row, a deadline without a named source.
- `configTICK_RATE_HZ` above 1000 without an ADR; a loop faster than the tick released by an RTOS delay.

## Sources

- LDRA, worst-case execution time analysis — https://ldra.com/capabilities/wcet/ · Arm, interrupt latency of the Cortex-M processors — https://developer.arm.com/community/arm-community-blogs/b/architectures-and-processors-blog/posts/beginner-guide-on-interrupt-latency-and-interrupt-latency-of-the-arm-cortex-m-processors
- Zephyr, Executing Time Functions — https://docs.zephyrproject.org/latest/kernel/timing_functions/index.html · Zephyr, Kernel Timing — https://docs.zephyrproject.org/latest/kernel/services/timing/clocks.html
- MCU on Eclipse, floating point operations on Cortex-M4F — https://mcuoneclipse.com/2019/03/29/be-aware-floating-point-operations-on-arm-cortex-m4f/ · Wadix, DWT cycle-counter profiling (unverified) — https://medium.com/embedworld/cycle-accurate-profiling-and-cpu-load-measurement-using-the-dwt-cycle-counter-527c057d331e
- FreeRTOS-Kernel History.txt — https://github.com/FreeRTOS/FreeRTOS-Kernel/blob/main/History.txt · Mastering the FreeRTOS Kernel, ch. 11 (tick, low power) — https://github.com/FreeRTOS/FreeRTOS-Kernel-Book/blob/main/ch11.md
- Nathan Jones, You Don't Need an RTOS — https://www.embeddedrelated.com/showarticle/1636.php · Interrupt, Cortex-M exception handling — https://interrupt.memfault.com/blog/arm-cortex-m-exceptions-and-nvic

See also: [standards/time-and-clocks.md](standards/time-and-clocks.md) ·
[architecture/execution-model.md](architecture/execution-model.md) ·
[standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) ·
[quality/testing-and-hil.md](quality/testing-and-hil.md) ·
[quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)

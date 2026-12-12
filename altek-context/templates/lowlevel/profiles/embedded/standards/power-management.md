# Power Management

How a battery-powered device spends energy: the power budget, idle and sleep states with their residency
rules, device runtime PM, DVFS and wake sources. Timestamps across sleep are owned by
[standards/time-and-clocks.md](standards/time-and-clocks.md), deadlines by
[standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md).

## 1. Power budget

`docs/power/power-budget.md` is the energy contract: one table per hardware variant of `{{TARGET_MCU}}`,
reviewed at every release.

| Column | Rule |
|---|---|
| State | every state the product enters — active, radio TX and RX, each sensor on, each sleep state, shipping mode |
| Current | measured on the target at nominal battery voltage; a datasheet typical value is never a budget entry |
| Duty | share of time in the state under the reference usage profile; the column sums to 100 % |
| Average | Σ current × duty |
| Life | capacity (mAh) ÷ average (mA) × 0.8 derating |

Worked example: 3 µA × 99.5 % + 5 mA × 0.4 % + 12 mA × 0.1 % ≈ 35 µA; 1000 mAh ÷ 0.035 mA × 0.8 ≈
22 900 h (2.6 years).

HARD RULE: a change that adds a state or changes a duty updates the budget in the same change; every
release runs a ≥ 24 h soak that measures average current, and a release whose measured average exceeds the
budgeted average does not ship.

## 2. Idle and sleep states

<!-- IF:lowlevel.target in (mcu-baremetal, mcu-rtos) -->
| Kernel | Tickless idle | Entering a state | Hooks |
|---|---|---|---|
<!-- /IF -->
<!-- IF:lowlevel.rtos=freertos -->
| FreeRTOS | `configUSE_TICKLESS_IDLE` 1 (port SysTick) or 2 (own `portSUPPRESS_TICKS_AND_SLEEP()` on an LPTIM or RTC — needed for stop modes that halt SysTick) | expected idle ≥ `configEXPECTED_IDLE_TIME_BEFORE_SLEEP` (≥ 2 ticks); the implementation picks the deepest state whose residency + exit latency fit | `configPRE_SLEEP_PROCESSING` / `configPOST_SLEEP_PROCESSING` gate clocks; `eTaskConfirmSleepModeStatus()` is called after the tick stops and `eAbortSleep` is honoured |
<!-- /IF -->
<!-- IF:lowlevel.rtos=zephyr -->
| Zephyr | `CONFIG_PM=y`, `CONFIG_TICKLESS_KERNEL=y` | the residency policy enters the deepest devicetree `power-states` entry whose `min-residency-us` + `exit-latency-us` ≤ time to the next event | `CONFIG_PM_DEVICE`; pinctrl `sleep` states |
<!-- /IF -->
<!-- IF:lowlevel.rtos=threadx -->
| ThreadX | the low-power utility with `TX_LOW_POWER_TICKLESS` (unverified — check the pinned release) | the deepest state whose residency + exit latency fit the next timer expiry | `tx_low_power_enter()` / `tx_low_power_exit()` (unverified) |
<!-- /IF -->
<!-- IF:lowlevel.target=mcu-baremetal -->
| Bare metal | — | IRQs masked, pending work checked, `__WFI()`, IRQs unmasked — a pending IRQ wakes `WFI` even while masked, so no wake-up is lost | the PM module's enter / exit functions |
<!-- /IF -->

- Every sleep state is a budget row with its measured minimum residency and exit latency (Zephyr: the
  devicetree values; other kernels and bare metal: the constants the sleep implementation reads).
- Calendar time comes from the RTC, never from a tick that tickless idle slips
  ([standards/time-and-clocks.md](standards/time-and-clocks.md)); sleeping past the hardware watchdog
  timeout follows [standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md).
- Code that cannot tolerate a deep state (DMA in flight, a radio window, a UART that needs its clock) holds
  `pm_policy_state_lock_get()` for exactly that span and calls `pm_policy_state_lock_put()` in the same
  function; without Zephyr a project `pm_lock_get()` / `pm_lock_put()` counter, read by the sleep
  implementation, does the same.
- A state that loses RAM (STM32 Standby, nRF System OFF) wakes through reset: boot classifies it as
  `APP_RESET_LOW_POWER_WAKE` and restores from retained RAM, backup registers or NVM.
<!-- IF:lowlevel.language=cpp -->
- C++ takes a PM lock only through a scope guard (`app::PmLockGuard`) whose destructor releases it.
<!-- /IF -->

HARD RULE: idle is tickless and event-driven — no task wakes to poll (`vTaskDelay(1)` / `k_msleep(1)` loops
around a flag check); wake-ups come from interrupts, time events with work to do, or kernel notifications.

HARD RULE: a deep state is entered only when the time to the next event covers its minimum residency plus
exit latency, and every PM lock is released in the function that took it.

## 3. Device runtime PM

- Every driver of a switchable peripheral implements suspend and resume — Zephyr
  `PM_DEVICE_ACTION_SUSPEND` / `PM_DEVICE_ACTION_RESUME`, other kernels a `suspend` / `resume` pair in the
  driver's ops table ([architecture/firmware-architecture.md](architecture/firmware-architecture.md)).
- A driver's init leaves the device suspended; users bracket each use with a reference-counted get and put
  (`pm_device_runtime_get()` / `pm_device_runtime_put()`, `pm_device_runtime_put_async()` when suspending
  is slow); the last put suspends it.
- Every pin has a defined sleep configuration (pinctrl `sleep` state or the board table) at the vendor's
  lowest-leakage setting; no input floats in sleep.

HARD RULE: services and application code never switch peripheral clocks or power rails
(`__HAL_RCC_*_CLK_ENABLE(`, regulator calls) — only a driver's suspend and resume do, reached through get
and put.

## 4. DVFS

HARD RULE: DVFS — Zephyr's CPU-frequency subsystem (since 4.3, 2025-11-17) or vendor clock scaling — stays
off until a latency impact table exists: every timed path of the timing budget measured at every enabled
operating point, each deadline met at the lowest one.

- Clock changes run only in the PM module, never in an ISR, and never while a peripheral whose clock
  derives from the changed one is active (UART baud rate, timer prescaler).
- DWT `CYCCNT` counts cycles of one clock setting only — convert per operating point
  ([standards/time-and-clocks.md](standards/time-and-clocks.md)).

## 5. Wake sources

The budget file lists every enabled wake source:

| Column | Rule |
|---|---|
| Source | peripheral and pin or event — RTC alarm, GPIO edge, radio, comparator, UART RX |
| Deepest state | the deepest state it can wake, per datasheet |
| Rate | expected wakes per hour; feeds the duty column |
| Handler | ISR that records the cause and notifies ([standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md)) |

- A wake with no listed source increments a `wake_unknown` counter that telemetry or the log reports.
- GPIO wake sources are debounced by hardware or a one-shot timer, never by a busy-wait in the ISR.
<!-- IF:lowlevel.connectivity -->
- Radio intervals (keep-alive, advertising, polling) are budget rows; protocol values:
  [standards/connectivity-protocols.md](standards/connectivity-protocols.md).
<!-- /IF -->
<!-- IF:lowlevel.ota -->
- The update health gate's battery threshold comes from this budget (energy of one download plus one
  image write): [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md).
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
- Linux: kernel runtime PM and cpufreq replace the RTOS mechanisms; the budget, soak and wake-source rules
  apply unchanged, and durations across suspend use `CLOCK_BOOTTIME`
  ([standards/time-and-clocks.md](standards/time-and-clocks.md)).
<!-- /IF -->

## Anti-patterns

- `vTaskDelay(1)`, `k_msleep(1)` or `HAL_Delay(` in a loop that polls a flag — block on a notification or
  event.
- `configUSE_TICKLESS_IDLE 0` or `CONFIG_PM=n` in a release configuration — tickless idle with PM states.
- `pm_policy_state_lock_get(` without `pm_policy_state_lock_put(` in the same function — scope the lock.
- `pm_device_runtime_get(` without a `put` on every return path, early returns included.
- `__HAL_RCC_*_CLK_ENABLE(` / `__HAL_RCC_*_CLK_DISABLE(` outside drivers — suspend and resume.
- `HAL_DBGMCU_EnableDBGStopMode(` or other `DBGMCU` low-power debug bits in a release image — the clocks
  keep running in stop mode.
- Budget rows copied from a datasheet "typ" column — measured values.
- DVFS enabled with no latency impact table, or a clock change inside an ISR.

## Sources

- FreeRTOS Kernel Book, ch. 11 Low Power Support — https://github.com/FreeRTOS/FreeRTOS-Kernel-Book/blob/main/ch11.md
- Zephyr System Power Management — https://docs.zephyrproject.org/latest/services/pm/system.html
- Zephyr Device Runtime Power Management — https://docs.zephyrproject.org/latest/services/pm/device_runtime.html
- Zephyr PM states API — https://docs.zephyrproject.org/latest/doxygen/html/group__subsys__pm__states.html
- Zephyr 4.3, what's new (CPU frequency scaling) — https://www.zephyrproject.org/zephyr-4-3-is-here-whats-new/

See also: [standards/time-and-clocks.md](standards/time-and-clocks.md) ·
[standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) ·
[standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) ·
[architecture/firmware-architecture.md](architecture/firmware-architecture.md) ·
[architecture/execution-model.md](architecture/execution-model.md) ·
[quality/testing-and-hil.md](quality/testing-and-hil.md)

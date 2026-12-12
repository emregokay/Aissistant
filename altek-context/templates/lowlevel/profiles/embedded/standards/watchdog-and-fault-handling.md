# Watchdog and Fault Handling

How firmware detects a hang or a crash, records why, resets and recovers: the watchdog chain, reset cause,
boot-loop counter and safe mode, fault handlers and coredumps. The assertion macros are owned by
[standards/error-handling.md](standards/error-handling.md), stack-overflow detection by
[standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md).

## 1. Watchdog chain

| Stage | Owner | Reference | Rule |
|---|---|---|---|
| Check-in | every task-catalog row with WDT `yes` ([architecture/execution-model.md](architecture/execution-model.md)) | at least once per supervisor period, or within the row's stated deadline | `wdt_sup_checkin()` after the cycle's critical work — never at the top of the loop |
| Supervisor | module `wdt_sup`, the only code that starts or feeds the hardware watchdog | period 500 ms | feeds only while every supervised task is within its deadline; a stale task → `app_fault_raise(APP_RESET_TASK_WATCHDOG, id)` |
| Hardware WDT | independent low-frequency clock (STM32 LSI, nRF LFCLK), started before driver init | timeout 2 s | last resort when the supervisor itself stalls; software never stops it |
| Window | windowed watchdog where the part has one (STM32 WWDG, IWDG `WINR`) | window 50–500 ms | a feed before the window opens resets — catches a runaway loop that keeps feeding; the supervisor then feeds mid-window (250 ms for 50–500 ms) |

- Timeouts nest: hardware timeout (2 s) > supervisor period (500 ms) > slowest supervised cycle.
- An active object or event-driven task arms a periodic time event (`arm()`, 250 ms — half the supervisor
  period) and checks in when it dispatches it — proof that its queue is served. A row whose legitimate gap
  is longer (a 60 s telemetry cycle) states its deadline in the WDT cell (`yes 60 s`) and the supervisor
  checks that task by age.
- The supervisor runs above every task it supervises, so a spinning task cannot starve it and the fault
  record names the stale task. It reaches the hardware through a `watchdog` port (`start()`, `feed()`), so
  its logic runs in host tests against `fake_watchdog`.
- A sleep state that can outlast the hardware timeout pauses the watchdog in that state (Zephyr
  `WDT_OPT_PAUSE_IN_SLEEP`, STM32 option bits `IWDG_STOP` / `IWDG_STDBY`) or wakes to feed before expiry.

HARD RULE: only `wdt_sup` starts and feeds the hardware watchdog — a feed from an ISR, a timer callback, the
idle hook or any other module proves only that interrupts run; every release image runs with it enabled.

<!-- IF:lowlevel.rtos=zephyr -->
- Zephyr: `wdt_sup` wraps `task_wdt` — `task_wdt_init()` takes the hardware watchdog device as fallback,
  each supervised thread owns a channel from `task_wdt_add(deadline_ms, cb, NULL)`, `wdt_sup_checkin()`
  calls `task_wdt_feed()`, and the callback calls `app_fault_raise(APP_RESET_TASK_WATCHDOG, channel)`.
<!-- /IF -->
<!-- IF:lowlevel.sdk=esp-idf -->
- ESP-IDF: only the supervisor task subscribes to the task watchdog (`esp_task_wdt_add(NULL)`) and calls
  `esp_task_wdt_reset()`; supervised tasks never subscribe themselves.
<!-- /IF -->
<!-- IF:lowlevel.target=mcu-baremetal -->
- Superloop: the loop is the supervisor — it feeds once per pass after every step returned; the pass time
  is budgeted in [standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md).
<!-- /IF -->
<!-- IF:lowlevel.target=embedded-linux -->
- Linux: systemd is the supervisor — PID 1 drives the hardware watchdog, every unit sends `WATCHDOG=1` from
  its main loop after work, and the bootloader's per-slot attempt counter guards against boot loops; unit
  contract and limits: [architecture/edge-linux.md](architecture/edge-linux.md). Sections 2–3 are MCU-only.
<!-- /IF -->

<!-- IF:lowlevel.target in (mcu-baremetal, mcu-rtos) -->
## 2. Reset cause, boot-loop counter, safe mode

- `app_fault_boot()` is the first call after clock init, before any driver init: it reads the hardware
  cause (STM32 `RCC_CSR` / `RCC_RSR`, nRF `RESETREAS`, Zephyr `hwinfo_get_reset_cause()`, ESP-IDF
  `esp_reset_reason()`), merges the software reason left in the fault record, then clears the hardware
  flags (`RMVF`, `hwinfo_clear_reset_cause()`) so the next boot reports only its own cause.
- The fault record sits in a `.noinit` (`NOLOAD`) section that startup code never zeroes (Zephyr
  `__noinit`) and is valid only when magic, layout version and CRC-32 match — after power-on it is garbage
  and is re-initialised. A part whose `.noinit` RAM does not survive a reset type (the fault-injection tests
  show it) writes the record to NVM instead: at most one write per abnormal boot.
- `NVIC_SystemReset(`, `sys_reboot(` and `esp_restart(` appear only in `fault.c`: faults reset through
  `app_fault_raise()`, planned reboots (update applied, service command) through `app_reboot()`.

| Reason (`app_reset_reason_t`) | Boot-loop counter | Reported once per boot |
|---|---|---|
| power-on, pin, planned reboot, low-power wake | cleared | reason |
| hardware watchdog, task watchdog, CPU fault, assert, stack overflow, unknown | + 1 | reason, PC, LR, task id, writer's build id; coredump when captured |
| brownout | unchanged; own counter | reason — a supply event, never a firmware fault |

HARD RULE: 3 consecutive abnormal resets without a good boot in between start safe mode; a good boot —
every supervised task checked in once and uptime reached `APP_GOOD_BOOT_MS` (default 60 000 ms, kit
heuristic) — clears the counter.

- Safe mode runs fault reporting, connectivity, the update path and the service console only; application
  tasks stay stopped and every actuator holds the safe state its driver documents. It ends with a newly
  confirmed image, a service command or a power-on reset.
<!-- /IF -->
<!-- IF:lowlevel.ota -->
- MCU images confirm only after the good-boot criterion above holds; confirm and revert:
  [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md).
<!-- /IF -->
<!-- IF:lowlevel.connectivity -->
- The reboot reason travels as one telemetry event per boot
  ([standards/device-management-and-fleet.md](standards/device-management-and-fleet.md)).
<!-- /IF -->

<!-- IF:lowlevel.target in (mcu-baremetal, mcu-rtos) -->
## 3. Fault handlers and coredumps

- Cortex-M: MemManage, BusFault and UsageFault are enabled (`SCB->SHCSR`) and divide-by-zero traps
  (`SCB->CCR` `DIV_0_TRP`), so each fault reports its own status instead of escalating to HardFault;
  Armv6-M and Armv8-M Baseline (M0, M0+, M23) have HardFault only.
- Where the vendor startup file owns the vectors (FreeRTOS, ThreadX, bare metal), `HardFault_Handler`,
  `MemManage_Handler`, `BusFault_Handler` and `UsageFault_Handler` replace the weak defaults with a naked
  shim that selects MSP or PSP from `EXC_RETURN` bit 2 and hands the stacked frame to one C function.
- The fault path stores reason, stacked PC and LR, `CFSR`, `HFSR`, `MMFAR` and `BFAR`, saves the coredump,
  runs the logger's panic flush ([standards/logging-and-tracing.md](standards/logging-and-tracing.md)),
  cleans the D-cache (`SCB_CleanDCache()` on M7/M55/M85) so the record reaches RAM, and resets; a dev
  build may `__BKPT()` first when a debugger is attached (`DHCSR.C_DEBUGEN`).
- `app_fault_raise()` runs from thread, ISR and exception context: no RTOS call, no allocation, no
  deferred logging, flash written by polling. `APP_ASSERT` ends in `app_fault_raise(APP_RESET_ASSERT, …)`
  (macro contract: [standards/error-handling.md](standards/error-handling.md)).

HARD RULE: a fault handler records and resets — it never returns, spins (`while (1)`, `for (;;)`, `b .`) or
resumes the faulting code.

| Coredump | Rule |
|---|---|
| Contents | fault record, core registers, the faulting stack, each task's control block and stack, the log ring, the build id |
| Never | key material or secure-storage buffers ([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md)) |
| Target | a dedicated flash partition sized for every captured region, or a `.noinit` RAM region copied to flash on the next boot |
| Watchdog | the fault path feeds once, through `wdt_sup_fault_feed()`, when the save starts; the measured save time stays below the hardware timeout — Memfault budgets ≈ 10 s for a flash save, so size the timeout for it or capture to RAM |
| After reboot | reported once, then erased; symbolised offline against the release's unstripped ELF ([quality/ci-pipeline.md](quality/ci-pipeline.md)) |

```c
/* libs/fault/include/<pkg>/fault/fault.h — C-compatible (extern "C" guard), used by C and C++ firmware;
   APP_NODISCARD / APP_NORETURN from <pkg>/common/compiler.h, watchdog_port_t from the ports library */
#include <stdint.h>
typedef enum {                          /* stored and reported: explicit values, never renumbered */
    APP_RESET_POWER_ON = 0, APP_RESET_PIN = 1, APP_RESET_PLANNED = 2, APP_RESET_LOW_POWER_WAKE = 3,
    APP_RESET_BROWNOUT = 4, APP_RESET_HW_WATCHDOG = 5, APP_RESET_TASK_WATCHDOG = 6, APP_RESET_CPU_FAULT = 7,
    APP_RESET_ASSERT = 8, APP_RESET_STACK_OVERFLOW = 9, APP_RESET_UNKNOWN = 10
} app_reset_reason_t;
typedef struct {                        /* .noinit; valid only when magic, version and crc32 match */
    uint32_t magic;                     /* APP_FAULT_MAGIC */
    uint16_t version;                   /* record layout version */
    uint8_t reason, boot_failures;      /* app_reset_reason_t; consecutive abnormal resets, 3 -> safe mode */
    uint32_t pc, lr, cfsr, hfsr, info;  /* stacked PC/LR, fault status; info: task id, channel, assert line */
    uint32_t build_id, uptime_ms;       /* build_id: first 4 bytes of the writing image's GNU build-id */
    uint32_t crc32;                     /* CRC-32 over every field above */
} app_fault_record_t;
APP_NODISCARD app_reset_reason_t app_fault_boot(void);                       /* first call after clocks */
APP_NORETURN void app_fault_raise(app_reset_reason_t reason, uint32_t info); /* record, dump, reset */
APP_NORETURN void app_reboot(app_reset_reason_t reason);                     /* planned: record, reset */
/* libs/fault/include/<pkg>/fault/wdt_sup.h — the only user of the watchdog port; APP_BLOCK_WDT_SUP = 3000 */
typedef enum { WDT_SUP_OK = 0, WDT_SUP_BAD_CONFIG = 3001, WDT_SUP_TABLE_FULL = 3002 } wdt_sup_status_t;
typedef struct { watchdog_port_t hw; uint32_t hw_timeout_ms, period_ms; } wdt_sup_config_t; /* 2000, 500 */
typedef struct wdt_sup wdt_sup_t;       /* opaque, static storage */
APP_NODISCARD wdt_sup_status_t wdt_sup_create(const wdt_sup_config_t* cfg, wdt_sup_t** out);
APP_NODISCARD wdt_sup_status_t wdt_sup_register(wdt_sup_t* s, uint8_t task_id, uint32_t deadline_ms);
void wdt_sup_checkin(wdt_sup_t* s, uint8_t task_id); /* after the cycle's critical work */
void wdt_sup_poll(wdt_sup_t* s);                     /* supervisor task body, every period_ms */
void wdt_sup_fault_feed(wdt_sup_t* s);               /* fault path only: one feed as the dump save starts */
void wdt_sup_init_feed(wdt_sup_t* s);   /* main() between init steps; asserts once the scheduler runs */
```
<!-- /IF -->
<!-- IF:lowlevel.rtos=zephyr -->
- Zephyr keeps its own vectors: `CONFIG_DEBUG_COREDUMP=y` (flash-partition backend) captures the dump
  before the kernel calls the project's `k_sys_fatal_error_handler()`, which replaces the default halt — it
  maps `K_ERR_CPU_EXCEPTION` (CPU fault), `K_ERR_STACK_CHK_FAIL` (stack overflow) and `K_ERR_KERNEL_OOPS` /
  `K_ERR_KERNEL_PANIC` (assert) to `app_reset_reason_t` and calls `app_fault_raise()`, which on Zephyr runs
  `LOG_PANIC()`, writes the record and calls `sys_reboot(SYS_REBOOT_COLD)`.
<!-- /IF -->
<!-- IF:lowlevel.rtos=freertos -->
- FreeRTOS: `vApplicationStackOverflowHook()` calls `app_fault_raise(APP_RESET_STACK_OVERFLOW, <task no>)`.
<!-- /IF -->
<!-- IF:lowlevel.sdk=esp-idf -->
- ESP-IDF: the panic handler (`CONFIG_ESP_SYSTEM_PANIC_PRINT_REBOOT`) with core dump to the `coredump`
  partition takes the Cortex-M handlers' role, and `esp_reset_reason()` feeds `app_fault_boot()`.
<!-- /IF -->

## 4. Verification

HARD RULE: every reason software can cause has a fault-injection command in the test build — stale task,
CPU fault, assert, stack overflow, three-boot loop — run on target hardware for every release (in the HIL
suite when the repo has one: [quality/testing-and-hil.md](quality/testing-and-hil.md)); each run checks the
reported reason, PC and task id, the safe-mode entry, and that the coredump symbolises.

## Anti-patterns

- `HAL_IWDG_Refresh(`, `wdt_feed(`, `task_wdt_feed(`, `esp_task_wdt_reset(` outside `wdt_sup.c`, or any
  feed in an `*_IRQHandler`, a timer callback or `vApplicationIdleHook` — `wdt_sup_checkin()`.
- `wdt_sup_checkin(` as the first statement of a task loop — check in after the critical work.
- An endless loop (`while (1)`, `for (;;)`, `b .`) in a `*Fault_Handler` or `configASSERT` — the fault path.
- Reading `RCC_CSR` without setting `RMVF` — the sticky flags reappear on every later boot.
- A fault record in `.bss` or zero-initialised — `.noinit` with magic and CRC-32.
- `NVIC_SystemReset(`, `sys_reboot(`, `esp_restart(` outside `fault.c` — `app_fault_raise()`,
  `app_reboot()`; on a D-cache part never without a preceding `SCB_CleanDCache()`.
- `printf(`, `LOG_INF(`, `xQueueSend(`, `k_malloc(` in a fault handler — record, panic flush, reset.
- A release configuration that never starts the hardware watchdog, or `CONFIG_TASK_WDT=n` on Zephyr.

## Sources

- Hubble, watchdog patterns for field reliability — https://hubble.com/community/guides/how-to-implement-watchdog-patterns-for-field-reliability/
- Memfault, watchdog instrumentation — https://docs.memfault.com/docs/mcu/watchdogs · coredump collection — https://docs.memfault.com/docs/mcu/coredumps
- Memfault SDK task_watchdog.h — https://github.com/memfault/memfault-firmware-sdk/blob/master/components/include/memfault/core/task_watchdog.h
- Interrupt, debugging a HardFault on Cortex-M — https://interrupt.memfault.com/blog/cortex-m-hardfault-debug · Cortex-M exceptions and the NVIC — https://interrupt.memfault.com/blog/arm-cortex-m-exceptions-and-nvic
- Zephyr fatal errors — https://docs.zephyrproject.org/latest/kernel/services/other/fatal.html · sd_notify(3) — https://man7.org/linux/man-pages/man3/sd_notify.3.html

See also: [standards/error-handling.md](standards/error-handling.md) ·
[standards/memory-and-stack-policy.md](standards/memory-and-stack-policy.md) ·
[architecture/execution-model.md](architecture/execution-model.md) ·
[standards/logging-and-tracing.md](standards/logging-and-tracing.md) ·
[quality/testing-and-hil.md](quality/testing-and-hil.md)

# Logging and Tracing

How the firmware of {{PROJECT_NAME}} emits log records and kernel traces: the deferred binary pipeline,
record content, levels and byte budgets, transports and trace hooks. NOT here: assertion macros and error
codes ([standards/error-handling.md](standards/error-handling.md)), fault capture and coredumps
([standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md)), clock sources
([standards/time-and-clocks.md](standards/time-and-clocks.md)).
<!-- IF:lowlevel.target=embedded-linux -->
Linux services on the device log to journald with structured fields and expose metrics and health per
[architecture/edge-linux.md](architecture/edge-linux.md); this doc governs the MCU firmware in the repo.
<!-- /IF -->

## 1. Pipeline: deferred and binary

| Stage | Runs in | Contract |
|---|---|---|
| Call site | task context | appends one binary record to the log ring; never formats text, never waits for a transport |
| Log ring | RAM inside the coredump region | 4 KiB, many producers / one consumer, full policy `DropOldest` with an `overflows` counter ([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)) |
| Backend | one log task at the lowest application priority | drains the ring to the transport (§4); after an overflow it emits `dropped=<n>` |
| Decoder | host: developer PC, CI, fleet backend | formats records with the dictionary of the exact build (§6) |

- Ring size = sustained rate × longest backend stall × 2 = 1 KiB/s × 2 s × 2 = 4 KiB (release budget of §3;
  kit heuristic: 2 s covers a flash-sector erase or a link reconnect). Changing either input recomputes it.
- The fault path is the only synchronous output: the fault handler flushes the ring once (`log_panic()` on
  Zephyr, `app_log_panic()` elsewhere) before the coredump is written; the ring also survives in the dump.

HARD RULE: release logging is deferred — `CONFIG_LOG_MODE_IMMEDIATE=y`, a blocking transport mode and any
`printf`-family call on the log path are forbidden outside the fault handler.

HARD RULE: an ISR never logs; it leaves a flag, counter or error code for the task that does its deferred
work ([standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md)), and that task logs.

## 2. API and record content

<!-- IF:lowlevel.rtos=zephyr -->
Zephyr code uses the native API — `LOG_MODULE_REGISTER(<component>, CONFIG_<COMPONENT>_LOG_LEVEL)` once
per source file, then `LOG_ERR`, `LOG_WRN`, `LOG_INF`, `LOG_DBG` — with dictionary output, whose build
writes `log_dictionary.json`.

| Release Kconfig | Value |
|---|---|
| `CONFIG_LOG_MODE_DEFERRED` · `CONFIG_LOG_MODE_OVERFLOW` · `CONFIG_LOG_PROCESS_THREAD` | `y` · `y` (drop oldest) · `y` |
| `CONFIG_LOG_BUFFER_SIZE` | `4096` |
| `CONFIG_LOG_MAX_LEVEL` · `CONFIG_LOG_DEFAULT_LEVEL` | `3` (DBG compiled out) · `3` |
<!-- /IF -->
<!-- IF:lowlevel.rtos in (freertos, threadx) or lowlevel.target=mcu-baremetal -->
FreeRTOS, ThreadX and bare-metal firmware logs only through `<pkg>/common/log.h`; a superloop drains the
ring in its idle slot instead of a log task.

```c
#define APP_LOG_MODULE(component)  /* once per source file: module id + level cap */
#define APP_LOG_ERR(fmt, ...)      /* first format argument: the <PREFIX>_<CAUSE> code */
#define APP_LOG_WRN(fmt, ...)      /* first format argument: the <PREFIX>_<CAUSE> code */
#define APP_LOG_INF(fmt, ...)
#define APP_LOG_DBG(fmt, ...)      /* expands to nothing unless APP_LOG_LEVEL >= 4 */
uint32_t app_log_dropped(void);    /* records lost since boot; exported in telemetry */
void app_log_panic(void);          /* fault handler only: synchronous flush of the ring */
```
<!-- /IF -->

- The module id is the component name. ERR and WRN records carry the component's numeric code as their
  first format argument ([standards/error-handling.md](standards/error-handling.md)); text never replaces it.
- Arguments travel raw — integers and `float` as bits, never formatted on the target. A `%s` argument is
  ≤ 32 bytes and copied into the record (Zephyr copies RAM strings itself; `log.h` copies and truncates);
  a pointer to a stack or DMA buffer is never stored.
- Timestamps are the low 32 bits of the monotonic clock in µs (wrap: 71.6 min; Zephyr registers the source
  with `log_set_timestamp_func()`). The backend emits a boot record (firmware version, GNU build-id, reset
  cause) after reset and every transport reconnect, and an anchor record (64-bit monotonic ns, UTC once
  synced) at boot, after each time sync and every 60 s (kit heuristic) so the decoder unwraps and prints UTC.
<!-- IF:lowlevel.language=cpp -->
- C++ firmware uses the same macros; `<iostream>`, `std::format` and `std::print` never appear in firmware
  sources (target-side formatting, heap use).
<!-- /IF -->

HARD RULE: no record carries key material, credentials, tokens, network keys or user payload bytes — log a
key id or a length instead; hex dumps are DBG-only and never of a security buffer.

## 3. Levels and budgets

| Level | Logs | Release build | Budget |
|---|---|---|---|
| ERR | a failure that needs action | compiled in | ≤ 1 record/s per call site |
| WRN | degraded or self-recovered: retry succeeded, fallback taken, limit hit | compiled in | ≤ 1 record/s per call site |
| INF | state changes only: boot, link up/down, mode change, OTA step, config applied | compiled in | ≤ 10 records/s for the whole device |
| DBG | developer detail | compiled out (level cap 3) | debug builds only |

- Release bytes: ≤ 1 KiB/s sustained on the log transport (kit heuristic). Debug builds stay ≤ 50 % of the
  transport throughput (kit heuristic): a 115 200 Bd UART carries ≈ 11 KB/s, so ≤ 5.5 KB/s.
- A call site that fires per sample, packet or retry is limited to 1 record/s and reports `suppressed=<n>`
  in its next record; periodic measurements are telemetry, never INF records.
- The release soak ([quality/testing-and-hil.md](quality/testing-and-hil.md)) records the log byte rate and
  ends with `dropped` = 0.
<!-- IF:lowlevel.connectivity -->
- ERR/WRN counters and `dropped` reach the fleet backend in the telemetry batches of
  [standards/device-management-and-fleet.md](standards/device-management-and-fleet.md).
<!-- /IF -->

## 4. Transports and RTT

| Transport | Throughput and cost | Use |
|---|---|---|
| SEGGER RTT | ≈ 3.5 MB/s, ≈ 1 µs per record; RAM 24 B + 24 B per channel, ROM ≈ 500 B; up (log) buffer 1 KiB, down buffer 16–32 B | bench, and field units with a probe attached |
| UART console, 115 200 Bd | ≈ 11 KB/s; the deferred backend absorbs the latency | field service console on a UART of its own |
| RAM snapshot | no runtime cost | post-mortem: the ring read from a coredump or by the debugger |

| RTT mode | Up buffer full | Allowed in |
|---|---|---|
| `SEGGER_RTT_MODE_NO_BLOCK_SKIP` | the whole record is dropped | release (default) |
| `SEGGER_RTT_MODE_NO_BLOCK_TRIM` | the part that fits is written | never — a cut binary record desynchronises the decoder |
| `SEGGER_RTT_MODE_BLOCK_IF_FIFO_FULL` | the caller waits for the host | debug builds with a probe attached; without one the caller stalls forever |

<!-- IF:lowlevel.secure_boot -->
- A production unit with a locked debug port has no RTT; its logs travel over the UART console or
  telemetry ([security/secure-boot-and-root-of-trust.md](security/secure-boot-and-root-of-trust.md)).
<!-- /IF -->

## 5. Kernel tracing

| Tool | Kernels | Capture |
|---|---|---|
| Percepio Tracealyzer 4.11 | FreeRTOS, Zephyr | RAM snapshot, or streaming over J-Link RTT, TCP, SD card, ITM |
| SEGGER SystemView | FreeRTOS, Zephyr | streaming over RTT |
| Zephyr CTF (`CONFIG_TRACING_CTF`) | Zephyr | UART, USB or RAM |
| Zephyr instrumentation subsystem | Zephyr ≥ 4.3 | scheduler and function timelines opened in Perfetto |

- Trace hooks compile only into the trace build: CMake preset `trace-<target>` inheriting `cross-<target>`
  ([build/cmake.md](build/cmake.md)); on Zephyr the Kconfig fragment `trace.conf` passed as `EXTRA_CONF_FILE`.
- Trace transport is RTT or a RAM snapshot; TCP and SD streaming are bench-only; never the product UART.
- Timing sign-off (WCET, jitter, CPU load) uses the release configuration and DWT stamps
  ([standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md)); a trace build
  perturbs timing, so its CPU-load delta against release is recorded with every trace.

HARD RULE: no trace recorder ships — the release configuration has `CONFIG_TRACING=n` (Zephyr) and no
FreeRTOS `trace*` hook macro defined, and CI fails a release image that links `SEGGER_SYSVIEW_*` or `xTrace*`.

## 6. Dictionaries and decoding

- The dictionary is a build output — Zephyr `log_dictionary.json`; for `log.h` the ELF itself (format
  strings resolve by address) — archived with the ELF of the same build (release artifact list:
  [quality/ci-pipeline.md](quality/ci-pipeline.md)). Trace files are decoded with the same ELF.
- The linker keeps `.note.gnu.build-id` (`-Wl,--build-id`); boot records and trace files name it.
<!-- IF:lowlevel.rust -->
- Rust firmware logs with defmt under these levels and budgets
  ([rust/rust-embedded.md](rust/rust-embedded.md)).
<!-- /IF -->

HARD RULE: a device log is decoded only with the dictionary whose build-id matches its boot record; the
decoder refuses a mismatch instead of printing guessed text.

## Anti-patterns

- `printf(`, `puts(`, `LOG_*(`, `APP_LOG_*(` in `*_IRQHandler`, `*_Handler`, `isr_*` bodies — flag; task logs.
- `CONFIG_LOG_MODE_IMMEDIATE=y` or `CONFIG_LOG_PROCESS_THREAD=n` in a release configuration — deferred mode.
- `SEGGER_RTT_MODE_BLOCK_IF_FIFO_FULL` or `SEGGER_RTT_MODE_NO_BLOCK_TRIM` in release code — `NO_BLOCK_SKIP`.
- `snprintf(` into a buffer that is then logged — pass the arguments to the log macro.
- An INF record inside a per-sample or per-packet loop — count, then log one summary per period.
- `%s` bound to a stack buffer; `LOG_HEXDUMP_*` of a key or payload buffer — copy ≤ 32 B, or log an id.
- `CONFIG_TRACING=y`, `SEGGER_SYSVIEW_Start(` or `xTraceEnable(` reachable in a release image — trace build.
- A field log decoded with the dictionary of `main` or of another release — match the build-id.
- Log or trace output on the UART that carries the product protocol — a dedicated UART, RTT or telemetry.

## Sources

- Zephyr Logging — https://docs.zephyrproject.org/latest/services/logging/index.html
- Zephyr dictionary-based logging sample — https://docs.zephyrproject.org/latest/samples/subsys/logging/dictionary/README.html
- Zephyr Tracing — https://docs.zephyrproject.org/latest/services/tracing/index.html
- Zephyr 4.3 release overview (instrumentation, Perfetto) — https://www.zephyrproject.org/zephyr-4-3-is-here-whats-new/
- SEGGER Knowledge Base: RTT — https://kb.segger.com/RTT
- Percepio Tracealyzer — https://percepio.com/tracealyzer/
- Mastering the FreeRTOS Kernel, ch. 7 Interrupt Management — https://github.com/FreeRTOS/FreeRTOS-Kernel-Book/blob/main/ch07.md
- Memfault: coredump collection — https://docs.memfault.com/docs/mcu/coredumps

See also: [standards/rtos-and-isr-discipline.md](standards/rtos-and-isr-discipline.md) ·
[standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) ·
[standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md) ·
[standards/time-and-clocks.md](standards/time-and-clocks.md) ·
[quality/testing-and-hil.md](quality/testing-and-hil.md)

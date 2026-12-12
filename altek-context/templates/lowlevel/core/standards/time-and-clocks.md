# Time and Clocks

Which clock every timestamp, duration and timeout comes from, how time values are typed and stamped, and how
clocks are synchronised. NOT latency budgets or the measurement procedure
([quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)) and NOT regulatory accuracy
tiers (profile docs linked in §Synchronisation).

## Two domains, one representation

| Domain | C type | C++ type | Origin | Used for | Never |
|---|---|---|---|---|---|
| Monotonic | `app_mono_time_t` | `app::MonoTime` | arbitrary; one host, one boot | durations, timeouts, latency, in-process ordering | persisted, sent to another host, shown as a date |
| Wall (UTC) | `app_wall_time_t` | `app::WallTime` | 1970-01-01T00:00:00Z | log, wire, audit and regulatory stamps; event time (§Deterministic code) | a timing subtraction outside deterministic code |

- Both are signed 64-bit nanoseconds: deltas may be negative; wall time overflows in 2262. Durations are
  `int64_t` named `*_ns` in C and `app::Nanos` (`std::chrono::duration<std::int64_t, std::nano>`) in C++.
- Wall time steps (sync corrections, manual set): order events by sequence number or monotonic stamp.
- Protocol encodings (SBE `uint64` ns since epoch, ns since midnight) convert at the codec, never in logic.
- Targets that use `time_t` assert `sizeof(time_t) == 8` (Y2038); 32-bit glibc Linux builds add
  `-D_TIME_BITS=64 -D_FILE_OFFSET_BITS=64` (glibc ≥ 2.34, unverified).

HARD RULE: time points are signed 64-bit nanoseconds typed by domain, durations are signed 64-bit
nanoseconds (`*_ns`, `app::Nanos`); `double` or `float` seconds, 32-bit time values and integers without a
unit suffix are forbidden in APIs and records.

HARD RULE: a duration, timeout or latency subtracts two stamps of one clock — `mono_now()` on one host and
boot, one NIC hardware clock (wire-to-wire), or, in deterministic code only, two event times; `CLOCK_REALTIME`
and other wall values never enter a timing subtraction.

## The clock port

Product code reads time through the `clock` port ([architecture/architecture.md](architecture/architecture.md)
§3). Adapters: `mono_clock` (production), `replay_clock` (journaled event time) and `fake_clock` (tests; the
test advances it explicitly).

<!-- IF:lowlevel.language=c -->
```c
/* <app/common/time.h> in libs/common/include/<pkg>/common/ — time values */
#include <stdint.h>
typedef struct { int64_t ns; } app_mono_time_t; /* monotonic: this host, this boot */
typedef struct { int64_t ns; } app_wall_time_t; /* UTC since 1970-01-01T00:00:00Z */

/* <app/ports/clock.h> in libs/ports/include/<pkg>/ports/ — the port, bound by the composition root */
typedef struct clock_ops {
    app_mono_time_t (*mono_now)(void* ctx);
    app_wall_time_t (*wall_now)(void* ctx);
} clock_ops_t;
typedef struct clock_port { const clock_ops_t* ops; void* ctx; } clock_port_t;
```
<!-- /IF -->
<!-- IF:lowlevel.language=cpp -->
```cpp
// <app/common/time.hpp> in libs/common/include/<pkg>/common/ — time values
#include <chrono>
#include <compare>
#include <cstdint>
namespace app {
using Nanos = std::chrono::duration<std::int64_t, std::nano>;
enum class Domain : std::uint8_t { mono, wall };
template <Domain D>
struct Time {  // Time<Domain::mono> - Time<Domain::wall> does not compile
    Nanos ns{};
    friend constexpr Nanos operator-(const Time& a, const Time& b) noexcept { return a.ns - b.ns; }
    friend constexpr Time operator+(const Time& t, Nanos d) noexcept { return Time{t.ns + d}; }
    friend constexpr auto operator<=>(const Time&, const Time&) = default;
};
using MonoTime = Time<Domain::mono>;
using WallTime = Time<Domain::wall>;
}  // namespace app
```

`app::ports::Clock` (`<app/ports/clock.hpp>`) declares `virtual app::MonoTime mono_now() noexcept = 0` and
`virtual app::WallTime wall_now() noexcept = 0` with a protected non-virtual destructor. A hot path takes
the adapter as a template argument constrained by its compile-time twin, the concept
`app::ports::MonoTimeSource`
([examples/cpp-static-polymorphism-and-expected.md](examples/cpp-static-polymorphism-and-expected.md);
binding rules: [standards/modular-design-cpp.md](standards/modular-design-cpp.md)).
<!-- /IF -->

HARD RULE: only clock adapters read a clock — `clock_gettime(`, `gettimeofday(`, `time(`,
`std::chrono::*_clock::now(`, `__rdtsc(`, `__rdtscp(`, `DWT->CYCCNT`, `k_cycle_get_` and `k_uptime_get`
appear in no other file.

## Clock sources per target

| Target | Monotonic source in `mono_clock` | Read cost | Wall source |
|---|---|---|---|
| `linux-server`, `embedded-linux` | `clock_gettime(CLOCK_MONOTONIC)` via the vDSO — default | ≈ 25 ns (a syscall ≈ 250 ns) | `CLOCK_REALTIME`, disciplined by the sync daemon |
| `linux-server`, opt-in for sub-100 ns deltas | `rdtscp` × a boot-calibrated factor | ≈ 10 ns (`rdtsc` ≈ 7 ns) | — |
| `embedded-linux` that suspends | `CLOCK_BOOTTIME` (counts suspended time) as the only monotonic source | verify with `perf trace` | `CLOCK_REALTIME` |
| `mcu-rtos`, `mcu-baremetal` | free-running 32-bit hardware timer that runs in every sleep state the firmware uses, extended to 64 bits in the adapter (O(1), ISR-safe) | one register read | RTC, set after sync |
| MCU execution time (WCET, ISR cost) | DWT `CYCCNT`: 32-bit, one count per core cycle | one register read | — |

- TSC gate: at boot `/proc/cpuinfo` lists `constant_tsc` and `nonstop_tsc` and `current_clocksource` (sysfs)
  reads `tsc`; the factor is calibrated against `CLOCK_MONOTONIC` at boot, re-checked hourly and republished
  through a seqlock ([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)). A failed
  gate keeps `CLOCK_MONOTONIC` and logs one startup line; TSC stamps are compared only within one host.
- `CLOCK_MONOTONIC_RAW` is not used: it is not NTP-frequency-corrected, so its deltas differ from
  `CLOCK_MONOTONIC` deltas by the oscillator error; before the generic vDSO of Linux 5.3 it was also a
  300–700 ns syscall.
- Verification: `perf trace -e clock_gettime,gettimeofday -p <pid>` over 60 s of production-like load shows
  0 syscalls; the output is attached to the release checklist.
- `CYCCNT` is enabled at boot (`DEMCR.TRCENA`, then `DWT_CTRL.CYCCNTENA`), wraps after 2³² / f_CPU (8.9 s at
  480 MHz) and counts core cycles — execution time within one clock setting only, never across sleep or a
  clock change. Cortex-M0/M0+ have no `CYCCNT`: use a timer.
- 32-bit counters: elapsed = `(uint32_t)(now - start)`, valid across one wrap; comparing absolute values
  (`now > deadline`) is forbidden. A 1 ms tick wraps after 49.7 days.
- Cycles to ns uses a precomputed multiply-shift or the RTOS helper: `cycles * 1000000000` overflows
  `int64_t` after 9.2 × 10⁹ cycles.
<!-- IF:lowlevel.rtos=freertos -->
- `xTaskGetTickCount()` only seeds `xTaskDelayUntil()`: the tick (1 ms at `configTICK_RATE_HZ` 1000) slips
  under tickless idle, so it is never a timestamp and calendar time comes from the RTC.
<!-- /IF -->

## Stamp at capture

HARD RULE: an event is stamped once, at capture, by the code that receives it — NIC hardware timestamp, first
statement of the ISR, or the statement after the receive call returns — and the stamp travels with the event;
later stages never re-stamp ingress time.

- Hosted ingress: hardware RX timestamps (`SO_TIMESTAMPING`) when the NIC provides them, else `mono_now()`
  before decode; a hardware stamp belongs to the NIC clock (PHC) and is subtracted only from stamps of that
  PHC. A record that needs several domains reads them all at the same capture point.
<!-- IF:lowlevel.profile=embedded -->
- MCU ingress: the ISR reads the timer before any other work and hands the stamp over with the sample
  ([examples/isr-to-task-pipeline.md](examples/isr-to-task-pipeline.md)); RTOS delay and timer calls that
  take a period are scheduling, not time reads
  ([standards/timing-and-latency-budgets.md](standards/timing-and-latency-budgets.md)).
<!-- /IF -->
<!-- IF:lowlevel.profile=trading -->
- Timestamp points and the per-order latency record:
  [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md); NIC
  timestamping: [operations/network-and-nic.md](operations/network-and-nic.md); `tsc=nowatchdog`:
  [operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md).
<!-- /IF -->

## Deterministic code

HARD RULE: deterministic code — the trading business core, control laws and state machines that must replay
bit-exactly — takes time only from the event it processes (`event.ts`) or an injected `clock` port; timers
reach it as events.

- Replay binds `replay_clock`, which returns journaled time: one journal replayed twice yields identical
  outputs, and a clock read inside deterministic code is a defect.
<!-- IF:lowlevel.profile=trading -->
- Event time is the wall stamp assigned where events are sequenced, forced non-decreasing
  (`max(previous, now)`) and journaled with the event; capture stamps stay for latency measurement
  (sequencer, journal, replay: [architecture/trading-architecture.md](architecture/trading-architecture.md)).
<!-- /IF -->

## Synchronisation

| Required accuracy to UTC | Mechanism | Typical accuracy |
|---|---|---|
| ≤ 100 µs down to sub-µs (EU HFT tier, industrial control) | PTP (IEEE 1588-2019) with hardware timestamping and PTP-aware switches: `ptp4l -H` + `phc2sys` | PTP hardware ≈ 3 µs; PTP software ≈ 30 µs |
| ≤ 1 ms (hosted services, non-HFT trading) | NTPv4 client (RFC 5905) | NTP software ≈ 30 µs, hardware ≈ 10 µs |
| ≥ 1 s (device logs, certificate validity) | NTPv4 with NTS (RFC 8915, NTS-KE on TCP 4460) on untrusted networks, or authenticated device-management time | — |

- SNTP (RFC 4330) is obsolete — clients implement RFC 5905 client mode; software NTP (≈ 30 µs typical,
  100 µs worst) leaves no margin for a 100 µs tier, which uses PTP with hardware timestamps.
- The sync daemon's offset is exported as a metric that alerts at the tier's accuracy limit.
- Wall time is untrusted from boot until the first successful sync: code that needs trusted wall time
  (certificate checks, regulatory stamps) checks the sync adapter's state first.
<!-- IF:lowlevel.profile=trading -->
- Which tier applies (RTS 25, CAT): [standards/numerics-and-time.md](standards/numerics-and-time.md) and
  [standards/regulatory-map.md](standards/regulatory-map.md); the start-of-day sync check:
  [operations/trading-operations.md](operations/trading-operations.md).
<!-- /IF -->
<!-- IF:lowlevel.profile=embedded -->
- Certificate validation while unsynchronised (the fallback time source):
  [security/device-identity-and-crypto.md](security/device-identity-and-crypto.md).
<!-- /IF -->

## Anti-patterns

- `CLOCK_REALTIME`, `system_clock::now()` or `time(NULL)` feeding a duration or timeout — the monotonic port.
- `CLOCK_MONOTONIC_RAW` — `mono_now()` on `CLOCK_MONOTONIC` or the gated TSC.
- `std::chrono::high_resolution_clock` — an implementation-defined alias; the `clock` port.
- `double` seconds, `float` ms, `uint32_t timeout` in an API — `int64_t` ns or `app::Nanos`.
- `if (now > deadline)` on 32-bit ticks — `(uint32_t)(now - start) >= period`.
- `* 1000000000` applied to a cycle count — a multiply-shift or the RTOS helper.
- Ingress stamped after decode or in the consumer thread — stamp at capture.
- A monotonic value in a file, journal or wire message — event time (wall) plus a sequence number.

## Sources

- man7, clock_gettime(2) — https://man7.org/linux/man-pages/man2/clock_gettime.2.html · Linux lib/vdso/gettimeofday.c — https://github.com/torvalds/linux/blob/master/lib/vdso/gettimeofday.c
- KernelNewbies, Linux 5.3 (generic vDSO) — https://kernelnewbies.org/Linux_5.3 · Linux kernel, Timekeeping Virtualization for x86 — https://www.kernel.org/doc/html/latest/virt/kvm/x86/timekeeping.html
- Bill Torpey, Measuring Latency in Linux (clock sources) — http://btorpey.github.io/blog/2014/02/18/clock-sources-in-linux/ · linuxptp, ptp4l — https://linuxptp.nwtime.org/documentation/ptp4l/
- IEEE 1588-2019 — https://standards.ieee.org/ieee/1588/11795/ · RFC 5905, NTPv4 — https://www.rfc-editor.org/info/rfc5905 · RFC 8915, Network Time Security — https://www.rfc-editor.org/info/rfc8915
- Red Hat, MiFID II RTS 25 and time synchronisation — https://www.redhat.com/en/blog/mifid-ii-rts-25-and-time-synchronisation-red-hat-enterprise-linux-and-red-hat-virtualization
- Zephyr, kernel timing — https://docs.zephyrproject.org/latest/kernel/services/timing/clocks.html · Aeron, replicated state machines — https://aeron.io/docs/cluster-quickstart/replicated-state-machines/

See also: [architecture/architecture.md](architecture/architecture.md) ·
[standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) ·
[quality/testing.md](quality/testing.md)

# Linux CPU Isolation

Kernel and scheduler settings that give each hot thread of {{PROJECT_NAME}} a core without scheduler tick,
device interrupts, kernel work or a competing task, and the checks that prove it. NOT here: which thread
runs on which core ([architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md)),
SMT, idle states and memory ([operations/linux-memory-and-power.md](operations/linux-memory-and-power.md)),
NIC queue settings ([operations/network-and-nic.md](operations/network-and-nic.md)).

## 1. Applicability

| Setting | `ultra` | `low` (default) | `standard` |
|---|---|---|---|
| Hot-core isolation (§2) | required | recommended | not used |
| IRQ, workqueue and kernel-thread moves (§3) | required | recommended | not used |
| `SCHED_FIFO` hot threads (§4) | required | recommended | not used |
| Kernel baseline and the PREEMPT_RT decision (§5) | required | required | required |

Tier words: [operations/trading-operations.md](operations/trading-operations.md) §1. §6 checks every row the
tier applies.

<!-- IF:lowlevel.latency_class=standard -->
A `standard` engine runs on the stock scheduler: §5 applies; §2–§4 describe the step to `low`.
<!-- /IF -->

## 2. Core roles and kernel command line

- Housekeeping cores (`<hk>`): CPU 0 plus at least one core per socket — the boot CPU cannot be
  `nohz_full`. They run IRQs, kernel threads, the logging backend, the metrics exporter, PTP daemons and
  every process that is not a hot thread.
- Hot cores (`<hot>`): one per hot thread of the core map in
  [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md).

| Parameter | Value | Effect |
|---|---|---|
| `isolcpus=` | `nohz,domain,managed_irq,<hot>` | tick off with one runnable task, RCU offload, out of scheduler load balancing (fixed until reboot), managed IRQs kept away |
| `nohz_full=` | `<hot>` | adaptive tick: it stops only while exactly one task is runnable |
| `rcu_nocbs=` + `rcu_nocb_poll` | `<hot>` | RCU callbacks run in `rcuo` kthreads that poll instead of being woken |
| `irqaffinity=` | `<hk>` | default affinity of every IRQ |
| `skew_tick=1` | — | offsets the per-CPU ticks; less lock-contention jitter |
| `tsc=nowatchdog` | — | no clocksource-watchdog interrupts; only where the invariant-TSC check of [standards/time-and-clocks.md](standards/time-and-clocks.md) passes |

Example — one socket, housekeeping 0–1, hot 2–7 (a single line on the real command line):

```text
isolcpus=nohz,domain,managed_irq,2-7 nohz_full=2-7 rcu_nocbs=2-7 rcu_nocb_poll
irqaffinity=0-1 skew_tick=1 tsc=nowatchdog
```

- The full command line is this table plus the table of
  [operations/linux-memory-and-power.md](operations/linux-memory-and-power.md) §8; `/proc/cmdline` is the
  truth — tuned and bootloader files are only inputs.
- RHEL-family hosts apply it with `tuned-adm profile cpu-partitioning` (or `realtime`) and
  `isolated_cores=<hot>` in `/etc/tuned/cpu-partitioning-variables.conf` (`realtime-variables.conf`);
  other distributions set the parameters in the bootloader configuration kept in `tools/host/`.
- The kernel documentation marks `isolcpus=` deprecated in favour of cpusets, and `domain` isolation cannot
  change until reboot; the kit keeps `isolcpus=` on dedicated hosts. A host whose hot cores must be
  reclaimable at runtime uses cpusets plus `nohz_full=` and records that in the host manifest.

HARD RULE: on `ultra` hosts — and on `low` hosts unless the host manifest records the deviation — every hot
thread runs alone on a core listed in `isolcpus=`, `nohz_full=` and `rcu_nocbs=`, and that list equals the
hot-core column of the thread map; a second runnable task on a hot core restarts its tick.

HARD RULE: CPU 0 and at least one core per socket are housekeeping cores — never isolated, never given a
hot thread.

## 3. Interrupts, workqueues and kernel threads

| Source of work | Setting |
|---|---|
| Device IRQs | every `/proc/irq/<n>/smp_affinity_list` = `<hk>`; `irqbalance` disabled, or run once as `irqbalance --oneshot` |
| NIC queues of hot flows | queue IRQ on a housekeeping core of the consumer's socket, or bypassed ([operations/network-and-nic.md](operations/network-and-nic.md) §4) |
| Unbound workqueues, residual tick work | `/sys/devices/virtual/workqueue/cpumask` = the `<hk>` mask |
| Movable kernel threads | `tuna --cpus=<hot> --isolate`, or `taskset -pc <hk>` for each child of `kthreadd` (`pgrep -P 2`); per-CPU kthreads that cannot move are listed in the host manifest |
| Jitter sysctls | `kernel.watchdog=0`, `kernel.nmi_watchdog=0`, `vm.stat_interval=120` |

- IRQ affinities, the workqueue mask, kthread moves and sysctls are runtime state: `tools/host/` applies
  them at every boot.

HARD RULE: no device IRQ, unbound workqueue or movable kernel thread has a hot core in its affinity mask.

## 4. Real-time scheduling

| Rule | Value |
|---|---|
| Hot threads | `SCHED_FIFO` priority 80–90, set by the thread itself during init together with its affinity ([architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md)) |
| Priority 99 | never — it belongs to kernel threads |
| Permission | the engine unit sets `LimitRTPRIO=90` (`RLIMIT_RTPRIO`, sched(7)); no `CAP_SYS_NICE`, no root |
| RT throttling | `kernel.sched_rt_runtime_us=-1` only on a dedicated host where every `SCHED_FIFO` thread sits on an isolated core; otherwise the default 950000 of 1000000 µs stays |
| Housekeeping threads | `SCHED_OTHER` |

HARD RULE: a busy-polling `SCHED_FIFO` thread runs only on an isolated core — on a housekeeping core it
starves the kernel threads and interrupt work that core exists for.

## 5. Kernel baseline and PREEMPT_RT

- Kernel: a longterm line ≥ 6.12, 6.18 preferred (6.18.54 and 6.12.111 current on 2026-09-25).
- `CONFIG_PREEMPT_RT` is mainline since 6.12 (2024-11-17) on x86-64, arm64 and riscv. It bounds wake-up
  latency at the cost of throughput and gains nothing for threads that busy-poll: default off.
- Enable it only when a latency-critical thread blocks (epoll or futex wake-ups) and the wire-to-wire p99.9
  on the `bench` host improves; the before/after numbers go into the change record
  ([standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md)).

## 6. Verification

`tools/host/verify_host.sh` runs these checks
([operations/trading-operations.md](operations/trading-operations.md) §1):

| Check | Command | Passes when |
|---|---|---|
| Command line | `cat /proc/cmdline` | every §2 parameter, with the core lists of the host manifest |
| Isolated sets | `cat /sys/devices/system/cpu/isolated /sys/devices/system/cpu/nohz_full` | both equal `<hot>` |
| Ticks (x86) | `perf stat -e irq_vectors:local_timer_entry -a -A --timeout 30000` | ≤ 30 per hot core in 30 s (kit threshold: at most the 1 Hz residual tick) |
| Context switches | `perf stat -e sched:sched_switch -a -A --timeout 30000`, engine running | 0 on every hot core |
| IRQ masks | `grep -H . /proc/irq/*/smp_affinity_list` | no hot core |
| Workqueues | `cat /sys/devices/virtual/workqueue/cpumask` | the `<hk>` mask |
| Hot threads | `chrt -p <tid>`; `taskset -pc <tid>` | `SCHED_FIFO` 80–90; exactly one hot core each |
| OS jitter | `hiccups` on each hot core with the engine stopped (invocation: [quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) §4) | max < {{LATENCY_BUDGET_US}} µs (kit threshold); p99, p99.9 and max recorded in the host manifest |

## Anti-patterns

- `isolcpus=2-7` without flags, or without matching `nohz_full=` and `rcu_nocbs=` — the §2 set.
- CPU 0 in `isolcpus=` or `nohz_full=`; a hot-core list that differs from the thread map.
- `chrt -f 99`, `SCHED_FIFO` priority 99 — 80–90.
- `kernel.sched_rt_runtime_us = -1` on a shared host or with a `SCHED_FIFO` thread on a housekeeping core.
- `systemctl enable irqbalance` on an isolated host — disabled, or `--oneshot` once.
- Two threads pinned to one hot core; one affinity mask spanning several hot cores — one core per hot thread.
- `CAP_SYS_NICE` or root granted for real-time priority — `LimitRTPRIO=90`.
- `CONFIG_PREEMPT_RT=y` on a busy-poll host without before/after p99.9 numbers — measure or turn it off.
- IRQ affinities or kthread moves typed by hand after boot — `tools/host/` applies them at every boot.

## Sources

- The kernel's command-line parameters — https://www.kernel.org/doc/html/latest/admin-guide/kernel-parameters.html · NO_HZ: Reducing Scheduling-Clock Ticks — https://docs.kernel.org/timers/no_hz.html
- Reducing OS jitter due to per-cpu kthreads — https://docs.kernel.org/admin-guide/kernel-per-CPU-kthreads.html · SMP IRQ affinity — https://docs.kernel.org/core-api/irq/irq-affinity.html
- Red Hat, RHEL 9 for Real Time: isolating CPUs using tuned-profiles-realtime — https://docs.redhat.com/en/documentation/red_hat_enterprise_linux_for_real_time/9/html/optimizing_rhel_9_for_real_time_for_low_latency_operation/assembly_isolating-cpus-using-tuned-profiles-realtime_optimizing-rhel9-for-real-time-for-low-latency-operation · Red Hat, isolcpus=, nohz_full= and rcu_nocbs= — https://access.redhat.com/articles/3720611
- sched(7) — https://man7.org/linux/man-pages/man7/sched.7.html · KernelNewbies, Linux 6.12 — https://kernelnewbies.org/Linux_6.12 · kernel.org releases — https://www.kernel.org/
- Erik Rigtorp, Low Latency Tuning Guide — https://rigtorp.se/low-latency-guide/ · rigtorp/hiccups — https://github.com/rigtorp/hiccups · AWS, tick-to-trade OS tuning reference — https://github.com/aws-samples/trading-latency-benchmark/blob/main/assets/blog/tick_to_trade_latency_part_2_os_tuning_reference.md

See also: [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md) ·
[operations/linux-memory-and-power.md](operations/linux-memory-and-power.md) ·
[operations/network-and-nic.md](operations/network-and-nic.md) ·
[operations/trading-operations.md](operations/trading-operations.md) ·
[quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md) ·
[standards/hot-path-discipline.md](standards/hot-path-discipline.md)

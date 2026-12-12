# Linux Memory and Power

Host settings that keep page faults, swapping, compaction, remote-memory access, idle-state exits and
frequency changes away from the hot threads of {{PROJECT_NAME}}: huge pages, NUMA placement, swap, C-states,
P-states and turbo, SMT, CPU vulnerability mitigations, and the checks that prove them. NOT here: the
process's own `mlockall`, prefault and huge-page mappings
([standards/memory-and-ownership.md](standards/memory-and-ownership.md)), isolation and scheduling
([operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md)).

## 1. Applicability

| Setting | `ultra` | `low` (default) | `standard` |
|---|---|---|---|
| THP off, huge-page pools (§2) | required | required | required |
| Swap off, KSM off, locked-memory limit (§4) | required | required | required |
| NUMA binding (§3) | required | required | recommended |
| Idle-state cap, `performance` governor (§5) | required | required | recommended |
| SMT off (§6) | required | recommended | not used |
| Mitigations on unless signed off (§7) | required | required | required |

Tier words: [operations/trading-operations.md](operations/trading-operations.md) §1 (kit tiering).

## 2. Huge pages

| Setting | Value |
|---|---|
| Transparent huge pages, x86 | `transparent_hugepage=never` on the command line; `enabled` and `defrag` read `[never]` |
| Transparent huge pages, arm64 | `madvise` allowed with `defrag` = `never` and `khugepaged/defrag` = `0`; never `always` |
| Explicit pools | 1 GiB pages reserved at boot (`hugepagesz=1G hugepages=<n>`), 2 MiB pools where an arena needs them, on the engine's NUMA node |
| Pool size | the sum of the engine's huge-page arenas, pools and rings, listed in the host manifest — a short pool aborts startup, with no 4 KiB fallback ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)) |

- THP `always` adds compaction stalls to page faults and `khugepaged` collapse work to running mappings;
  pages reserved in hugetlbfs pools are never compacted.

HARD RULE: THP is never `always`; x86 trading hosts boot with `transparent_hugepage=never` and back the
engine's arenas with hugetlbfs pools reserved at boot.

## 3. NUMA placement

- The engine runs on the node that hosts its trading NIC: node = `/sys/class/net/<if>/device/numa_node`;
  launch with `numactl --cpunodebind=<N> --membind=<N>`.
- `kernel.numa_balancing=0`: automatic NUMA balancing takes hinting page faults and migrates pages while
  the engine runs.
- Arenas are first touched by their pinned thread
  ([standards/memory-and-ownership.md](standards/memory-and-ownership.md)).

HARD RULE: on `ultra` and `low` hosts the engine process is bound with `--cpunodebind` and `--membind` to
the NUMA node of its trading NIC, and automatic NUMA balancing is off.

## 4. Swap and locked memory

| Setting | Value |
|---|---|
| Swap | `swapoff -a`, no swap entry in `/etc/fstab`, `vm.swappiness=0` |
| Same-page merging | `/sys/kernel/mm/ksm/run` = `0` |
| Locked memory | the engine unit sets `LimitMEMLOCK=infinity` (`RLIMIT_MEMLOCK`, mlock(2)), so the process's `mlockall` succeeds without `CAP_IPC_LOCK` or root |

HARD RULE: trading hosts run without swap and with KSM off.

## 5. Idle states, frequency and turbo

| Idle option | Setting | Trade-off |
|---|---|---|
| Poll | `idle=poll` | no idle-exit latency; 100 % power, no MWAIT; dedicated hosts only |
| C1 cap | `intel_idle.max_cstate=1`, or `intel_idle.max_cstate=0 processor.max_cstate=1` (acpi_idle capped at C1) | C1 exits only |
| PM QoS | a housekeeping process holds `/dev/cpu_dma_latency` open with the allowed exit latency in µs (0 = poll) | set at runtime, no reboot; released when the file closes |

- Deep idle states cost 10–200 µs per exit and a P-state change 10–50 µs (AWS reference, secondary). C6 and
  package C-states are off in BIOS; each host picks one idle option by running `hiccups` with each
  candidate, and the choice and numbers go into the host manifest.
- Governor `performance` on every core: `cpupower frequency-set -g performance`.
- Turbo trades determinism for peak speed: decide per host from `hiccups` and wire-to-wire p99.9 with turbo
  on and off, and record `/sys/devices/system/cpu/intel_pstate/no_turbo` in the host manifest.
- BIOS: maximum-performance energy profile, fans at maximum; BIOS version and profile in the manifest.
- Parameter and sysfs names above are Intel's; a host on another CPU family records its equivalents.

HARD RULE: on `ultra` and `low` hosts every core runs the `performance` governor and no hot core enters an
idle state deeper than C1; the idle option and the turbo setting are chosen by measurement and recorded in
the host manifest.

## 6. SMT

- SMT is off in BIOS or with `nosmt` (`nosmt=force` also blocks re-enabling through sysfs): a sibling
  hardware thread shares the hot thread's core caches and execution units.
- A `low` host that keeps SMT isolates both siblings of every hot core and leaves the second one idle
  (kit rule); the host manifest records it.

## 7. CPU vulnerability mitigations

- Mitigations stay on. `mitigations=off` is allowed only on a single-tenant host that runs no untrusted
  code, with a security sign-off (owner, date) and the measured gain (5–10 % class reported) recorded in
  its manifest entry.

HARD RULE: `mitigations=off` appears only on a host whose manifest entry carries the single-tenant
statement, the security sign-off and the measured gain.

## 8. Command line and verification

| Parameter | Section |
|---|---|
| `transparent_hugepage=never` | §2 |
| `hugepagesz=1G hugepages=<n>` | §2 |
| `idle=poll`, or `intel_idle.max_cstate=…` / `processor.max_cstate=1` | §5 |
| `nosmt` or `nosmt=force` | §6 |
| `mitigations=off` | §7, with the sign-off only |

`tools/host/verify_host.sh` runs these checks
([operations/trading-operations.md](operations/trading-operations.md) §1):

| Check | Command | Passes when |
|---|---|---|
| THP | `cat /sys/kernel/mm/transparent_hugepage/enabled /sys/kernel/mm/transparent_hugepage/defrag` | `[never]` on x86 |
| Pools | `grep -i huge /proc/meminfo`; `cat /sys/devices/system/node/node<N>/hugepages/hugepages-1048576kB/free_hugepages` | size and node match the host manifest |
| Swap, KSM | `swapon --show`; `sysctl -n vm.swappiness`; `cat /sys/kernel/mm/ksm/run` | empty; `0`; `0` |
| NUMA | `sysctl -n kernel.numa_balancing`; `numastat -p <pid>` | `0`; no engine memory outside node `<N>` |
| Locked memory | `prlimit --pid <pid> --memlock` | unlimited |
| Page faults | `perf stat -e page-faults -t <tid> --timeout 60000` for each hot thread after warm-up | 0 |
| Frequency | `cpupower frequency-info`; `cat /sys/devices/system/cpu/intel_pstate/no_turbo` | `performance`; the manifest value |
| Idle states | `cpupower idle-info` | no state deeper than C1 enabled |
| SMT | `cat /sys/devices/system/cpu/smt/active` | `0`, unless the manifest records the §6 `low` exception |
| Mitigations | `grep . /sys/devices/system/cpu/vulnerabilities/*` | matches the manifest decision |
| TLB baseline | `perf stat -e dTLB-load-misses,iTLB-load-misses -a --timeout 10000` | recorded in the manifest as the baseline for the next change |

## Anti-patterns

- `transparent_hugepage=always`, or `echo always > …/transparent_hugepage/enabled` in `tools/host/`.
- A swap line in `/etc/fstab`; `vm.swappiness` left at its default 60 — no swap.
- `numactl --interleave=all` for the engine; the engine on node 1 while its NIC sits on node 0.
- `kernel.numa_balancing = 1` on a trading host.
- `scaling_governor` = `powersave` or `schedutil`; `no_turbo` flipped without a measurement.
- `CAP_IPC_LOCK` or root granted so that `mlockall` works — `LimitMEMLOCK=infinity`.
- `mitigations=off` in a shared tuned profile, or on a host without the §7 sign-off.
- `idle=poll` on a shared host — dedicated hosts only.

## Sources

- Transparent Hugepage Support — https://docs.kernel.org/admin-guide/mm/transhuge.html · The kernel's command-line parameters — https://www.kernel.org/doc/html/latest/admin-guide/kernel-parameters.html · intel_idle CPU idle time management driver — https://docs.kernel.org/admin-guide/pm/intel_idle.html
- numactl(8) — https://man7.org/linux/man-pages/man8/numactl.8.html · mlock(2) / mlockall — https://man7.org/linux/man-pages/man2/mlock.2.html
- Erik Rigtorp, Low Latency Tuning Guide — https://rigtorp.se/low-latency-guide/ · Erik Rigtorp, Latency implications of virtual memory — https://rigtorp.se/virtual-memory/ · Nelson Elhage, Disable Transparent Hugepages — https://blog.nelhage.com/post/transparent-hugepages/
- Jeremy Eder, processor.max_cstate, intel_idle.max_cstate and /dev/cpu_dma_latency — https://jeremyeder.com/2012/11/14/processor-max_cstate-intel_idle-max_cstate-and-devcpu_dma_latency/ · AWS, tick-to-trade OS tuning reference — https://github.com/aws-samples/trading-latency-benchmark/blob/main/assets/blog/tick_to_trade_latency_part_2_os_tuning_reference.md

See also: [standards/memory-and-ownership.md](standards/memory-and-ownership.md) ·
[operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md) ·
[operations/trading-operations.md](operations/trading-operations.md) ·
[standards/data-layout-and-cache.md](standards/data-layout-and-cache.md) ·
[quality/benchmarking-and-profiling.md](quality/benchmarking-and-profiling.md)

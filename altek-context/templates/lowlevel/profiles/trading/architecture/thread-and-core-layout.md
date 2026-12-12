# Thread and Core Layout

Which thread of the trading engine runs where: the thread catalog, the rings between stages, when a thread
busy-polls or blocks, and how the layout maps onto host isolation. NOT here: ring mechanics
([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)), kernel and host settings
([operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md)), per-event code bans
([standards/hot-path-discipline.md](standards/hot-path-discipline.md)).

## 1. Thread per core

- Shared-nothing: each thread has one role, owns that role's state and talks to other threads only through
  the rings of §3. The fewest hand-offs win — every hop moves at least one cache line between cores (LMAX
  hand-off floor < 50 ns) — so a new stage on the tick-to-trade path needs a measured reason.
- `hot` threads carry the tick-to-trade path (`md_*`, `seq`, `engine`, `gw_*`); `cold` threads do the rest
  on housekeeping cores; `library` threads (logging backend, bypass or transport drivers) are catalog rows
  too, pinned to a housekeeping core through the library's own affinity option.
- Threads start once, during init, from the catalog array in `libs/app/src/thread_layout.cpp` (`.c` in C
  repositories); no thread is created, joined or re-pinned while trading.

| Start step | Call | Rule |
|---|---|---|
| 1 · pin | `pthread_setaffinity_np` to the configured core | failure is a boot failure |
| 2 · name | `pthread_setname_np` with the catalog name | ≤ 15 characters (16 bytes with the NUL) |
| 3 · policy | `sched_setscheduler(SCHED_FIFO)` for hot threads: required at `ultra`, recommended at `low` | priority band: [operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md) |
| 4 · first touch | write every page of the thread's arenas and of the ring slots it consumes | after pinning, so pages land on the core's NUMA node |
| 5 · ready | report to the start barrier | the composition root enables order egress once every row is ready |

HARD RULE: threads are created only by `libs/app/src/thread_layout.cpp` (`.c`) from its catalog array
during init — `std::thread`, `std::jthread` and `pthread_create(` appear in no other file — and every array
entry is a row of §2.

## 2. Thread catalog

Rows are illustrative — discovery replaces them; core numbers come from the validated configuration.

| Thread | Class | Count | Owns (single writer) | Reads | Writes |
|---|---|---|---|---|---|
| `md_<feed>` | hot | 1 per feed; its A and B lines are arbitrated in the same thread | feed sequence and gap state, A/B arbitration | NIC or bypass queues | `md.<feed>`, `md.<feed>.paper` |
| `seq` | hot | 1 | sequence numbers, event time, the input journal | `md.*`, `venue.*`, `ctl` | journal, `seq` |
| `engine` | hot | 1 | books, strategy state, positions, risk counters, the order table | `seq` | `orders.*`, `out` |
| `gw_<venue>` | hot | 1 per venue, all its sessions | session sequence numbers, message store, send lease | `orders.<venue>`, the kill latch | `venue.<venue>` |
| `repl` | hot at `ultra`, else cold | 1 when a follower exists | replication position | journal segments | the follower link |
| `out` | cold | 1 | the output journal | `out` | output journal |
| `ctl` | cold | 1 | operator sessions, the kill latch | admin endpoint | `ctl`, the kill latch |
| `hk` | cold | 1 | segment pre-touch, `fdatasync` per tier, metrics export | journal state | — |
| `log` | library | 1 per process, on a housekeeping core — never an isolated one | the logging backend: formatting and sinks ([standards/low-latency-logging.md](standards/low-latency-logging.md)) | one ring per hot thread | log files |

- The engine thread runs book, strategy, risk chain and OMS back to back — no thread hop between the tick
  and the egress ring.
- `gw_paper` (the `paper_gateway`) consumes `md.<feed>.paper`, the same decoded events, for its fill and
  queue models ([standards/simulation-and-replay.md](standards/simulation-and-replay.md)).
- The kill latch ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)) is the only cross-thread datum
  outside the rings: one atomic tagged `// shared: writer=ctl readers=gw_* via=atomic`.
- An idle hot thread runs the cache-warming pass of
  [standards/hot-path-discipline.md](standards/hot-path-discipline.md); the pass never sends.

## 3. Rings

| Ring | Producer → consumer | Slots | Full policy | Carries |
|---|---|---|---|---|
| `md.<feed>` | `md_<feed>` → `seq` | 65 536 | `DropOldest` | decoded book and trade events; a lap is a feed gap — the book goes invalid and recovers ([domain/market-data.md](domain/market-data.md)) |
| `md.<feed>.paper` | `md_<feed>` → `gw_paper` | 65 536 | `DropOldest` | the same events; a lap invalidates the paper book, which resynchronises like a feed gap |
| `venue.<venue>` | `gw_<venue>` → `seq` | 4 096 | `Wait` | acks, fills, rejects, session events |
| `ctl` | `ctl` → `seq` | 4 096 | `Wait` | operator orders and commands, limit changes |
| `seq` | `seq` → `engine` | 65 536 | `Wait` | journaled records — dropping one breaks replay |
| `orders.<venue>` | `engine` (the risk chain) → `gw_<venue>` | 4 096 | `Wait`; the OMS checks free slots and resubmits a refused cancel ([domain/pre-trade-risk.md](domain/pre-trade-risk.md) §3) | new, cancel and replace requests |
| `out` | `engine` → `out` | 4 096 | `Wait` | order events, risk decisions, latency records |

- Defaults: every market-data consumer gets its own 65 536-slot `DropOldest` ring; order-event rings hold
  4 096 slots with `Wait`. Sizes follow `next_pow2(peak_rate × max_consumer_stall × 2)`
  ([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)); `seq`: 1 M records/s ×
  25 ms × 2 = 50 000 → 65 536. A changed size carries its calculation beside the constant.
- Rings are constructed only in the catalog file; a new ring or consumer updates this table in the same PR.

HARD RULE: threads share mutable data only through the rings of this table and the atomics named in §2.

HARD RULE: no cycle of rings can block: the engine ⇄ gateway loop is cut by the OMS, which checks for a free
slot in `orders.<venue>` before it records an order (`OMS_EGRESS_FULL`,
[domain/order-lifecycle.md](domain/order-lifecycle.md)), so the engine never spins on a gateway.

## 4. Busy-poll or block

| Class | `ultra` | `low` | `standard` |
|---|---|---|---|
| hot | busy-poll rings and sockets (or the bypass API) on an isolated core, `SCHED_FIFO` | busy-poll on a dedicated core; isolation and `SCHED_FIFO` recommended | may block with a timeout (`epoll_wait`, futex); producers may wake consumers |
| cold, library | poll on a timer (≤ 1 ms, kit default) or block on I/O, on housekeeping cores | same | same |

- A woken thread pays 5–15 µs of interrupt delivery plus 10–200 µs of C-state exit (secondary source) —
  more than the whole `ultra` budget; the tier is declared in
  [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md).
- Kernel-bypass receive and send (`lowlevel.kernel_bypass`) are polled inside the owning `md_*` or `gw_*`
  loop; tier choice: [operations/network-and-nic.md](operations/network-and-nic.md).

HARD RULE: at `ultra` and `low` a hot thread never blocks, sleeps, yields or wakes another thread — no
`sleep_for(`, `usleep(`, `nanosleep(`, `sched_yield(`, condition-variable or futex wait, `eventfd_write(`,
or `epoll_wait(` / `poll(` / `select(` with a non-zero timeout; its cold consumers poll on their timer.

## 5. Mapping onto the host

| Layout element | Host mechanism | Owner |
|---|---|---|
| each hot thread's core | `isolcpus=nohz,domain,managed_irq,<hot>`, `nohz_full=<hot>`, `rcu_nocbs=<hot>` | [operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md) |
| cold and library threads, IRQs, kernel threads | housekeeping cores — CPU 0 plus ≥ 1 core per socket; `irqaffinity=`, workqueue cpumask | [operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md) |
| NIC queues of `md_*` and `gw_*` | steering with the IRQ on an adjacent housekeeping core, or kernel bypass | [operations/network-and-nic.md](operations/network-and-nic.md) |
| NUMA | hot threads, their rings and arenas, and the NIC on one node | [operations/linux-memory-and-power.md](operations/linux-memory-and-power.md) |
| SMT | the sibling of every hot core runs nothing (`nosmt`) | [operations/linux-memory-and-power.md](operations/linux-memory-and-power.md) |

- One runnable thread per isolated core: a second runnable task restarts that core's scheduler tick (NO_HZ).
- Boot check before threads start: every hot core is listed in `/sys/devices/system/cpu/isolated` and
  `/sys/devices/system/cpu/nohz_full`, sits on the NIC's node (`/sys/class/net/<if>/device/numa_node`), and
  `/sys/devices/system/cpu/smt/active` reads `0`; at `ultra` a miss exits ≠ 0, at `low` it logs one warning.

HARD RULE: at `ultra` and `low` each hot thread is pinned alone to a dedicated core, isolated at `ultra` —
never two hot threads on one core, never a hot thread on a housekeeping core or beside a running SMT sibling.

## 6. Changing the layout

- A new thread, ring, consumer or role move updates §2, §3 and the catalog array in one PR; a hop added to
  the tick-to-trade path carries before/after p99 and p99.9 on the same pinning.
- `standard` repositories keep the same threads and rings without isolation and never demand `isolcpus` or
  `SCHED_FIFO`.
<!-- IF:lowlevel.latency_class=standard -->
- gRPC ingress and publisher threads (trading-architecture §4) are cold rows on housekeeping cores; they
  reach the engine only through the `ctl` ring and read its output only from the journals.
<!-- /IF -->

## Anti-patterns

- `std::thread(` / `pthread_create(` outside `libs/app/src/thread_layout.*`; a library thread without a row.
- `sleep_for(`, `usleep(`, `sched_yield(`, `cv.wait(` in `md_*`, `seq`, `engine` or `gw_*` loops.
- `eventfd_write(` or a futex wake from a hot thread to a cold consumer — the consumer polls.
- Two hot threads in one affinity mask; a hot thread on CPU 0 or on a core missing from `isolcpus`.
- A ring built inside a component; a 10 000-slot ring — power of two, built in the catalog file.
- `md.*` rings with `Wait`; `venue.*`, `seq`, `orders.*` or `out` rings with a drop policy.
- The engine spinning on a full `orders.<venue>` ring — the OMS checks capacity first.
- Arenas touched before the thread pins itself; `SCHED_FIFO` priority 99 for an application thread.

## Sources

- Seastar, Shared-nothing design — https://seastar.io/shared-nothing/ · LMAX Disruptor technical paper — https://lmax-exchange.github.io/disruptor/disruptor.html
- rigtorp/SPSCQueue — https://github.com/rigtorp/SPSCQueue · E. Rigtorp, Low latency tuning guide — https://rigtorp.se/low-latency-guide/
- C. Cook, When a Microsecond Is an Eternity (CppCon 2017) — https://github.com/CppCon/CppCon2017/blob/master/Presentations/When%20a%20Microsecond%20Is%20an%20Eternity/When%20a%20Microsecond%20Is%20an%20Eternity%20-%20Carl%20Cook%20-%20CppCon%202017.pdf · D. Gross, When Nanoseconds Matter (CppCon 2024) — https://cppcon.org/2024-keynote-david-gross/
- Linux, NO_HZ — https://docs.kernel.org/timers/no_hz.html · kernel command-line parameters — https://www.kernel.org/doc/html/latest/admin-guide/kernel-parameters.html · sched(7) — https://man7.org/linux/man-pages/man7/sched.7.html
- AWS, tick-to-trade OS tuning reference — https://github.com/aws-samples/trading-latency-benchmark/blob/main/assets/blog/tick_to_trade_latency_part_2_os_tuning_reference.md

See also: [architecture/trading-architecture.md](architecture/trading-architecture.md) ·
[standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md) ·
[operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md) ·
[operations/linux-memory-and-power.md](operations/linux-memory-and-power.md) ·
[examples/spsc-ring-buffer.md](examples/spsc-ring-buffer.md)

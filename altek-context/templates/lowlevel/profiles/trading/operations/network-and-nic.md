# Network and NIC

Socket options, busy polling, NIC queues and steering, UDP multicast ingress, hardware timestamps, and the
kernel-bypass and FPGA tiers of the order and market-data paths of {{PROJECT_NAME}} ({{FEED_PROTOCOL}} in,
{{ORDER_PROTOCOL}} out). NOT here: sessions and codecs
([standards/protocols-and-sessions.md](standards/protocols-and-sessions.md)), book gap handling
([domain/market-data.md](domain/market-data.md)), clock-sync mechanisms
([standards/time-and-clocks.md](standards/time-and-clocks.md)).

## 1. Applicability

| Setting | `ultra` | `low` (default) | `standard` |
|---|---|---|---|
| Socket options (§2), multicast ingress (§5) | required | required | required |
| Busy polling (§3) | required (kernel or bypass stack) | required | not used |
| Coalescing off, flow steering (§4) | required | required | recommended |
| PTP-disciplined hardware timestamps (§6) | required | recommended; required once the HFT message-rate test of [standards/numerics-and-time.md](standards/numerics-and-time.md) is met | once that test is met |
| Kernel bypass (§7) | required | when ingress exceeds 1 M packets/s, bursts included, or a p99 budget is < 10 µs | not a default |

Tier words: [operations/trading-operations.md](operations/trading-operations.md) §1.

## 2. Socket options

| Option | Sockets | Rule |
|---|---|---|
| `TCP_NODELAY` | every order and TCP feed socket | `1`, set before the first send |
| `TCP_QUICKACK` | same | `1`; not permanent (tcp(7)) — kernel-stack receive paths re-arm it after each `recv` |
| `SO_RCVBUF` | feed and order sockets | feed sockets 8 MiB (§5), TCP sockets sized from the venue's recorded peak burst; set before `bind()`/`connect()`; the kernel doubles the value and caps it at `net.core.rmem_max` |
| `SO_BUSY_POLL` | none | the default comes from `net.core.busy_read` (§3); raising it per socket needs `CAP_NET_ADMIN`, which the engine unit never gets |
| `SO_INCOMING_NAPI_ID` | epoll-polled sockets | read once to group sockets by NIC queue (§3) |
| `SO_TIMESTAMPING` | order and feed sockets | hardware receive and transmit stamps (§6) |
| `SO_RXQ_OVFL` | UDP feed sockets | on (§5) |

- Except for the `TCP_QUICKACK` re-arm, the gateway applies options once per socket in its connect path,
  never per message.
- `net.ipv4.tcp_low_latency` has been ignored since Linux 4.14 — it is never set.

HARD RULE: every order and TCP feed socket sets `TCP_NODELAY` before its first send.

## 3. Busy polling on the kernel stack

- `net.core.busy_read=50` and `net.core.busy_poll=50` (µs) when a thread polls a few sockets; `100` when it
  polls hundreds.
- One epoll instance polls sockets of one NIC queue (same `SO_INCOMING_NAPI_ID`); on kernels ≥ 6.9 each
  epoll instance sets its busy-poll parameters with `EPIOCSPARAMS`, and io_uring rings register NAPI busy
  polling (LWN measured 37 → 30 µs round trip).
- Which threads busy-poll and which block:
  [architecture/thread-and-core-layout.md](architecture/thread-and-core-layout.md).

## 4. NIC queues, coalescing and steering

| Setting | Command | Applies to |
|---|---|---|
| Interrupt coalescing off | `ethtool -C <if> adaptive-rx off rx-usecs 0 tx-usecs 0` | trading NICs |
| Offloads off | `ethtool -K <if> gro off lro off tso off gso off` | trading NICs |
| RX ring | `ethtool -G <if> rx 4096` | feed NICs |
| Flow steering | `ethtool -N <if> flow-type udp4 dst-ip <group> dst-port <port> action <queue>`; TCP flows by a `tcp4` rule | one queue per feed group and per hot flow |
| Queue IRQ | `/proc/irq/<n>/smp_affinity_list` = a housekeeping core on the consumer's socket ([operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md) §3) | every steered queue |
| RFS fallback | `net.core.rps_sock_flow_entries=65536` | NICs without n-tuple steering |

- `ethtool` settings are runtime state: `tools/host/` re-applies them at every boot and driver reload.

## 5. Multicast feed ingress

| Knob | Value |
|---|---|
| `SO_RCVBUF` per feed socket | 8 MiB (the kernel doubles it) |
| `net.core.rmem_max` | ≥ 67108864 (64 MiB) |
| `net.ipv4.udp_mem` | `262144 327680 393216` (pages) |
| `net.core.netdev_max_backlog` | ≥ 2000 (default 1000) |
| Receive call | `recvmmsg(fd, msgs, vlen ≤ 64, MSG_WAITFORONE \| MSG_DONTWAIT, NULL)` from the busy-polling thread — no timeout |
| Drop evidence | the `SO_RXQ_OVFL` counter per batch; `Udp: InErrors` and `RcvbufErrors` in `/proc/net/snmp`; column 2 of `/proc/net/softnet_stat` |

- Any drop — a non-zero `SO_RXQ_OVFL` delta or growth of the other counters — marks the book degraded
  ([domain/market-data.md](domain/market-data.md)) and opens the `feed-degraded.md` incident
  ([operations/trading-operations.md](operations/trading-operations.md) §6).
- Switches: IGMP snooping on, with a snooping querier on the feed VLAN; feed groups are static members on
  trading ports, so a lost membership report cannot expire a group after 250 s; fast-leave is off on
  shared ports.

HARD RULE: every feed socket enables `SO_RXQ_OVFL` and every drop counter of this section is monitored —
unobserved packet loss is a defect.

HARD RULE: the A and B feeds of one channel never share a NIC.

## 6. Hardware timestamps and PTP

- `ethtool -T <if>` on a trading NIC lists hardware transmit and receive timestamping and a PTP hardware
  clock (PHC) index; a NIC without them is not used at `ultra`.
- Sockets request hardware stamps with `SO_TIMESTAMPING` (bypass stacks: their API equivalent); the stamps
  are capture points of
  [standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md).
- The PHC that stamps trading packets is disciplined by the PTP row of
  [standards/time-and-clocks.md](standards/time-and-clocks.md) — directly by `ptp4l` or through
  `phc2sys` — with both daemons on housekeeping cores; the required tier:
  [standards/numerics-and-time.md](standards/numerics-and-time.md).

## 7. Kernel-bypass tiers

| Tier | Stack | Integration | Position |
|---|---|---|---|
| 0 | kernel stack + busy polling (§2–§3) | sysctls, socket options | interrupt path 5–15 µs (AWS, secondary) |
| 1 | epoll `EPIOCSPARAMS`, io_uring NAPI busy polling | kernel ≥ 6.9 | 37 → 30 µs round trip (LWN) |
| 2 | Onload (AMD Solarflare; kernels 6.1–7.0 in 2026) or XLIO 3.80.x (NVIDIA ConnectX, BlueField) | `LD_PRELOAD`, no code change | µs class |
| 3 | TCPDirect, ef_vi | the vendor API inside the gateway | sub-µs NIC → application |
| 4 | DPDK 25.11 LTS (maintained to 2028-11) | poll-mode driver owns the NIC | lowest software latency |
| 4b | AF_XDP zero-copy | XDP program + UMEM; needs driver support | behind DPDK in 2024–2026 studies; the kernel keeps the NIC |
| 5 | FPGA / SmartNIC | HDL or HLS | tens to hundreds of ns (§8) |

- Move one tier at a time; each step carries wire-to-wire before/after numbers.
- DPDK only on a NIC dedicated to the engine; AF_XDP where the kernel must keep using the NIC.
- Bypass hosts carry management and control traffic (SSH, metrics scrapes, deploys) on a separate NIC that
  runs the kernel-stack settings of §2–§4.
- The host manifest records NIC model, firmware, driver and bypass-stack version; changing any of them is a
  deployment with a change record ([operations/trading-operations.md](operations/trading-operations.md) §5).
<!-- IF:lowlevel.kernel_bypass=onload -->
- Onload feed stacks set `EF_RXQ_SIZE=4096` and `EF_MAX_PACKETS=98304`; Onload's `oflow_drop` counter joins
  the §5 drop evidence.
<!-- /IF -->
<!-- IF:lowlevel.kernel_bypass=dpdk -->
- Production runs a DPDK LTS branch (every X.11, maintained 3 years; 25.11 now); a non-LTS release such as
  26.07 stays on the `bench` host.
<!-- /IF -->
<!-- IF:lowlevel.kernel_bypass=af_xdp -->
- AF_XDP sockets bind with `XDP_ZEROCOPY` and `XDP_USE_NEED_WAKEUP`; without zero-copy support the gateway
  exits at startup — copy mode is a deployment error, never a runtime fallback.
<!-- /IF -->

<!-- IF:lowlevel.latency_class=ultra -->
HARD RULE: an `ultra` engine receives market data and sends orders through a kernel-bypass stack of tier
≥ 2, on NICs whose hardware timestamps are PTP-disciplined.
<!-- /IF -->

## 8. FPGA and SmartNIC boundary

- Offload only fixed functions: feed decode, book build, the pre-trade limit check and order encode.
- Strategy state and the OMS state machine stay in software until the hardware path replays from the
  journal and is auditable like the software path.
- An order the card sends passes an on-card limit check built from the same limit configuration as
  [domain/pre-trade-risk.md](domain/pre-trade-risk.md) and is reported back into the journal (kit rule).
- Reference points: vendor FPGA paths < 350 ns raw trigger and < 2.0 µs UBBO, against a software floor of
  about 2.5 µs wire-to-wire.

## 9. Verification

`tools/host/verify_host.sh` runs these checks
([operations/trading-operations.md](operations/trading-operations.md) §1):

| Check | Command | Passes when |
|---|---|---|
| Sysctls | `sysctl net.core.busy_read net.core.busy_poll net.core.rmem_max net.ipv4.udp_mem net.core.netdev_max_backlog` | the §3 and §5 values |
| Coalescing | `ethtool -c <if>` | adaptive RX off, `rx-usecs 0`, `tx-usecs 0` |
| Offloads | `ethtool -k <if>` | GRO, LRO, TSO and GSO off |
| Rings, steering | `ethtool -g <if>`; `ethtool -n <if>` | RX 4096 on feed NICs; one rule per feed group and hot flow |
| Timestamps | `ethtool -T <if>` | hardware transmit and receive, PHC index present |
| Drops | `/proc/net/snmp` (`InErrors`, `RcvbufErrors`); `/proc/net/softnet_stat` column 2 | no growth over 60 s of live traffic |
| Versions | `ethtool -i <if>`; the bypass stack's version | driver, firmware and stack equal the host manifest |

## Anti-patterns

- `net.ipv4.tcp_low_latency` in any sysctl file — a no-op since 4.14; `busy_read` and `busy_poll`.
- `recvfrom(` per datagram on a feed thread; `recvmmsg(` with a non-NULL timeout — batch, no timeout.
- A feed socket without `SO_RXQ_OVFL`; `net.core.rmem_max` left at the distribution default.
- A and B feeds on one NIC or one queue.
- `adaptive-rx on` or a non-zero `rx-usecs` on a hot queue.
- `setsockopt(fd, SOL_SOCKET, SO_BUSY_POLL, …)` with `CAP_NET_ADMIN` granted to the engine — the sysctl.
- `XDP_COPY`, or an AF_XDP bind without `XDP_ZEROCOPY` — a deployment error.
- SSH, metrics scrapes or deploys over a bypass data NIC — the management NIC.
- A NIC firmware, driver or bypass-stack update without a change record.

## Sources

- socket(7) — https://man7.org/linux/man-pages/man7/socket.7.html · tcp(7) — https://man7.org/linux/man-pages/man7/tcp.7.html · recvmmsg(2) — https://man7.org/linux/man-pages/man2/recvmmsg.2.html
- Linux, /proc/sys/net (busy_poll, busy_read) — https://docs.kernel.org/admin-guide/sysctl/net.html · Scaling in the Linux Networking Stack — https://docs.kernel.org/networking/scaling.html · AF_XDP — https://docs.kernel.org/networking/af_xdp.html
- LWN, per-epoll-context busy poll — https://lwn.net/Articles/959462/ · LWN, io_uring NAPI busy polling — https://lwn.net/Articles/961189/ · Eric Dumazet, Busy Polling: Past, Present, Future — https://netdevconf.info/2.1/papers/BusyPollingNextGen.pdf
- OnixS, lost multicast feed packets troubleshooting — https://help.onixs.biz/migration/kb/lost-multicast-packets-troubleshooting-guide · Arista EOS, IGMP and IGMP snooping — https://www.arista.com/en/um-eos/eos-igmp-and-igmp-snooping
- OpenOnload — https://github.com/Xilinx-CNS/onload · NVIDIA XLIO — https://github.com/Mellanox/libxlio · DPDK stable releases and LTS — https://doc.dpdk.org/guides/contributing/stable.html · Databento, kernel bypass — https://databento.com/microstructure/kernel-bypass
- Understanding delays in AF_XDP-based applications — https://arxiv.org/abs/2402.10513 · linuxptp ptp4l — https://linuxptp.nwtime.org/documentation/ptp4l/ · Exegy, ultra-low-latency infrastructure — https://www.exegy.com/ultra-low-latency-infrastructure/ · AWS, tick-to-trade OS tuning reference — https://github.com/aws-samples/trading-latency-benchmark/blob/main/assets/blog/tick_to_trade_latency_part_2_os_tuning_reference.md

See also: [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) ·
[domain/market-data.md](domain/market-data.md) ·
[standards/latency-budget-and-measurement.md](standards/latency-budget-and-measurement.md) ·
[operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md) ·
[operations/trading-operations.md](operations/trading-operations.md) ·
[standards/time-and-clocks.md](standards/time-and-clocks.md)

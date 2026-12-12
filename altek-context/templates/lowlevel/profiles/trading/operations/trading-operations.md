# Trading Operations

How {{PROJECT_NAME}} runs in production: artifacts, start and end of day, reconciliation, boot-time
configuration checks, deployment and change control, incidents, recovery, supervision and observability.
NOT here: the kill switch and limit overrides ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)), host
tuning (§1), the runbook format ([development/documentation.md](development/documentation.md) §5), the
control → regulation matrix and retention ([standards/regulatory-map.md](standards/regulatory-map.md)).

## 1. Operating artifacts

| Artifact | Path | Contract |
|---|---|---|
| Runbooks | `docs/runbooks/<procedure>.md` | one per procedure named in §2 and §6; format: [development/documentation.md](development/documentation.md) §5 |
| Change records | `docs/changes/<YYYY-MM-DD>-<version>.md` | one per production deployment (§5) |
| Host manifest | `docs/ops/host-manifest.md` | one section per production and `bench` host: CPU model, BIOS version and profile, kernel version, `/proc/cmdline`, NIC model, firmware and driver, bypass-stack version, and every decision and measurement the host docs name |
| Host provisioning | `tools/host/` | tuned profile, `sysctl.d` fragment, systemd units, NIC settings — applied at every boot, never by hand |
| Host check | `tools/host/verify_host.sh` | runs the verification tables of [operations/linux-cpu-isolation.md](operations/linux-cpu-isolation.md), [operations/linux-memory-and-power.md](operations/linux-memory-and-power.md) and [operations/network-and-nic.md](operations/network-and-nic.md); exit ≠ 0 on any deviation |

Tier words in the host docs follow `lowlevel.latency_class`: **required** — `verify_host.sh` fails without
it; **recommended** — required unless the host manifest records the deviation with before/after `hiccups`
and wire-to-wire p99.9 numbers; **not used** — left at the distribution default.

HARD RULE: `tools/host/verify_host.sh` passes on a host before its first production session, after every
host change and at every start of day; a host that fails it does not trade.

## 2. Start and end of day

Start of day (`start-of-day.md`): the gates run in order; a failed gate stops the sequence and pages.

| # | Gate | Passes when |
|---|---|---|
| 1 | Host | `verify_host.sh` exits 0 |
| 2 | Clock | the sync offset is inside the tier of [standards/numerics-and-time.md](standards/numerics-and-time.md), checked every trading day before the open |
| 3 | Reference data | instruments, tick and lot tables and the venue calendar carry today's trading date |
| 4 | Configuration | the §4 checks passed (the process exits otherwise) |
| 5 | Sessions | every venue is logged on; sequence reset or continuation and cancel-on-disconnect follow the venue's row in [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md) |
| 6 | Positions | engine positions equal the clearing or broker statement for every account |
| 7 | Enable | an operator enables order entry per venue; the command is journaled with the operator id |

HARD RULE: order entry opens only through gate 7 after gates 1–6 pass; a restarted engine never
re-enables order entry by itself, and a promoted follower resumes the journaled enable state only after
reconciliation finds zero breaks.

End of day (`end-of-day.md`):

| # | Step | Done when |
|---|---|---|
| 1 | Stop strategies, cancel the remaining day orders | 0 working day orders (venue expiry reports count) |
| 2 | Snapshot engine state | snapshot and journal position stored ([architecture/trading-architecture.md](architecture/trading-architecture.md)) |
| 3 | Reconcile fills and positions against drop copy, venue and clearing reports | every break is an incident (§6) |
| 4 | Archive the journal and the clock-sync log; export the daily order records | formats and retention: [standards/regulatory-map.md](standards/regulatory-map.md) |
| 5 | Log out every session | sequence stores saved |

## 3. Reconciliation and the drop copy

| Source | Role | Cadence |
|---|---|---|
| OMS journal | the only input to order state, risk gating and the kill decision | continuous |
| Drop-copy session | independent copy of orders, cancels and fills — comparison and alerts | continuous where the venue offers one |
| Venue, broker and clearing reports | fill and position confirmation | start and end of day; in real time where the counterparty provides real-time data (RTS 6 Art. 17(3)) |

- The drop copy is its own session — own logon, sequence store and throttle from the venue's row in
  [standards/protocols-and-sessions.md](standards/protocols-and-sessions.md). It lags and can lose
  messages: a drop-copy gap raises an alert and never pauses the order path.
- Match keys: fills by venue `ExecID` — a resend with `PossDupFlag(43)=Y` is deduplicated by `ExecID`,
  never applied or discarded on the flag alone; orders by client order id and venue order id; positions per
  account and instrument; prices and quantities as fixed-point integers
  ([standards/numerics-and-time.md](standards/numerics-and-time.md)).
- A venue that does not replicate rejects on its drop copy is reconciled from the order-entry session log.
- A break is any difference in order state, quantity or price; it opens `reconciliation-break.md`.

HARD RULE: the drop copy never drives order state, risk gating or a kill decision — it feeds reconciliation
and alerts only.

HARD RULE: a reconciliation break blocks new orders on the affected account until the break is resolved
and the resolution is journaled.

## 4. Configuration at boot

Boot order and exit-on-invalid: [architecture/architecture.md](architecture/architecture.md) §4. Each
trading check below exits ≠ 0 before any thread starts and names the failing key.

| Check | Fails when |
|---|---|
| Risk limits | a limit of the catalog in [domain/pre-trade-risk.md](domain/pre-trade-risk.md) is missing, uses `0` for "disabled", or holds a sentinel (`INT64_MAX`, `unlimited`) |
| Venue rows | a configured venue lacks its capability row — cancel-on-disconnect mode, throttles, kill semantics |
| Credentials | a named env var or secret file is absent or empty ([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) §7) |
| Reference data | the file's trading date is not today, or an instrument lacks tick size, lot size or price exponent |
| Schema | a key the schema does not define, or a value outside its declared range |

- The effective configuration, secrets redacted, and its SHA-256 are journaled at boot, so replay and audit
  run with the same values (kit rule).
- Configuration is immutable while order entry is open: a changed file applies at the next start of day;
  intraday limit changes use the override procedure of [domain/pre-trade-risk.md](domain/pre-trade-risk.md).

## 5. Deployment and change control

| Gate | Rule | Basis |
|---|---|---|
| Change record | `docs/changes/…`: when, changed by, approved by (never the author; a designated senior approver for material changes), what (commits, configuration diff), evidence links | RTS 6 Art. 5(7); FINRA 15-09 |
| Test environment | every test runs in an environment separated from production, against the paper or simulator adapter ([standards/simulation-and-replay.md](standards/simulation-and-replay.md)) | RTS 6 |
| Conformance | the venue conformance test passed before a venue's first use and before each material update | RTS 6 Art. 6 |
| Replay | the release replays the reference journal with identical outputs ([standards/simulation-and-replay.md](standards/simulation-and-replay.md)) | kit rule |
| Stress | messaging and trade volume at 2× the highest 6-month peak | RTS 6 Art. 10; ESMA 2026 |
| Controlled start | a new or materially changed algorithm first runs with reduced limits on instruments, order value and count, positions and venues; widening them takes a new change record | RTS 6 Art. 8; FINRA pilot deployment |
| Artifact | the signed artifact CI produced ([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)) on a host that passes `verify_host.sh` | — |
| Window | between end of day and the next start of day | kit rule |
| Rollback | the previous artifact and configuration stay deployable; rollback = redeploy + full start of day (`rollback.md`) | kit rule |
| Retest | a change to a limit threshold, the kill-switch logic or an alert trigger is retested before use | ESMA 2026 |
| Venue notices | conformance windows, outage and SCI event notices open a change or incident record | Reg SCI status: [standards/regulatory-map.md](standards/regulatory-map.md) |

HARD RULE: nothing reaches production without a change record whose evidence links the conformance,
replay and stress results, and nothing is deployed while order entry is open.

- Old and new versions are switched, never overlapped: two processes able to send on one venue session are
  a split brain (send lease: [architecture/trading-architecture.md](architecture/trading-architecture.md)).

## 6. Incidents and recovery

| Incident | Detected by | First action | Runbook |
|---|---|---|---|
| Venue session lost | `<svc>_session_up{venue}` = 0 | open orders at that venue enter the unknown state of [domain/order-lifecycle.md](domain/order-lifecycle.md); new orders to it are blocked; reconcile by order-status request and drop copy, then gate 7 | `venue-session-loss.md` |
| Engine abort or watchdog kill | systemd exit status | venue cancel-on-disconnect or the kill switch of [domain/pre-trade-risk.md](domain/pre-trade-risk.md) clears working orders; the restart rebuilds state from the journal and waits at gate 7 | `engine-restart.md` |
| Failover to the standby | promotion event | the promoted follower holds open orders in the unknown state and reconciles before any new order (a fault-tolerant failover need not trigger venue cancel-on-disconnect); RTO counts connect + logon + restatement + reconciliation | `engine-failover.md` |
| Reconciliation break | reconciliation job | account blocked (§3) | `reconciliation-break.md` |
| Feed gap or packet drops | book quality flag ([domain/market-data.md](domain/market-data.md)), drop counters ([operations/network-and-nic.md](operations/network-and-nic.md)) | as market-data.md prescribes | `feed-degraded.md` |
| Clock outside its tier | sync-offset alert ([standards/time-and-clocks.md](standards/time-and-clocks.md)) | page; journal the start and end of the window for the timestamp evidence | `clock-out-of-tier.md` |
| Host drift | `verify_host.sh`, host metrics | page; repair or fail over — the host passes no start of day until fixed | `host-drift.md` |
| Credential leak or security breach | secret scanning, alerts | revoke and rotate ([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) §7); report per [standards/regulatory-map.md](standards/regulatory-map.md) | `security-incident.md` |
| Engine and standby both down | both health checks | venue kill switches and the broker desk manage outstanding orders | `business-continuity.md` |
| Limit breach, kill switch | risk alerts | [domain/pre-trade-risk.md](domain/pre-trade-risk.md) | its kill-switch and override runbooks |

HARD RULE: after a venue session loss or a failover, every open order at that venue stays in the unknown
state and new orders to the venue stay blocked until reconciliation completes.

Recovery objectives by `lowlevel.latency_class`; RPO counts durable records — orders and fills past the
durable position return through venue reconciliation. Replication and the send lease:
[architecture/trading-architecture.md](architecture/trading-architecture.md) §2, §6.

| Class | Posture | RPO | RTO |
|---|---|---|---|
| `ultra` | hot-warm follower on the replicated journal; heartbeat 200 ms, failure detection ≤ 1 s | 0 | ≤ 2 s + reconciliation |
| `low` | warm standby fed by journal shipping — synchronous for the durable position record, never on the order path | 0 | promotion ≤ 5 s + reconciliation |
| `standard` | restart from the journal on the same or a spare host | last synced batch | minutes, measured in every drill |

## 7. Supervision and observability

The engine unit `tools/host/systemd/<pkg>-engine.service` — keys owned here; `LimitMEMLOCK=` and
`LimitRTPRIO=` come from the host docs:

```ini
[Unit]
# at most 3 starts in 300 s, then down and paging: a restart loop is a logon storm at the venues
StartLimitIntervalSec=300
StartLimitBurst=3
[Service]
# READY=1 once the boot order and the §4 checks complete; WATCHDOG=1 every 5 s from housekeeping
Type=notify
WatchdogSec=10s
# a restart replays the journal, reconciles and waits at gate 7 of §2
Restart=on-failure
NoNewPrivileges=yes
# no capabilities; a bypass stack that needs one names it here with its reason
CapabilityBoundingSet=
```

| Signal | Contract |
|---|---|
| Metrics | Prometheus text on a loopback port (prometheus-cpp 1.3.0, 2024-11-03) or OTLP push (opentelemetry-cpp 1.29.0, 2026-09-13) from an exporter thread on a housekeeping core; series `process_start_time_seconds`, `<svc>_events_total{type}`, `<svc>_queue_depth`, `<svc>_dropped_total`, `<svc>_latency_seconds` (≤ 12 explicit buckets), plus `<svc>_session_up{venue}`, `<svc>_orders_open{venue}`, `<svc>_kill_active`, `<svc>_recon_breaks`; ≤ 100 label values per series |
| Hot threads | bump single-writer counters the exporter reads ([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)); no metric call, span or health check runs on a hot core |
| Health | `STATUS=` on every session, kill and enable change; `WATCHDOG=1` only while every hot thread's heartbeat advanced since the last ping, otherwise `WATCHDOG=trigger`; `/healthz` (alive) and `/readyz` (`READY=1` sent) on the metrics port |
| Logs | frontends, line format and correlation ids: [standards/low-latency-logging.md](standards/low-latency-logging.md); log files are shipped by an agent confined to housekeeping cores |
| Probes | USDT (`sys/sdt.h`) at ready, reload, session change, ring drop and reconnect — one NOP while detached; read with bpftrace |
| Alerts | each names its runbook; the real-time alerts listed in [standards/regulatory-map.md](standards/regulatory-map.md) fire within its 5 s limit |

## Anti-patterns

- `Restart=always`, `Restart=` without `StartLimitBurst=`, `WATCHDOG=1` from a timer thread — the §7 unit.
- `enable_trading = true`, or any automatic enable, in configuration or boot code — gate 7 only.
- A drop-copy handler that calls into the OMS or risk (`oms.apply(`, `risk.update(`) — reconcile and alert.
- `max_order_value = INT64_MAX`, `limit = 0  # disabled`, `unlimited` — every limit explicit (§4).
- `reload_config(` while order entry is open — the change waits for the next start of day.
- A deployment during trading hours; old and new engines logged on to one venue session together.
- `{order_id=` or `{client_order_id=` as a metric label — ids belong in logs; ≤ 100 values per label.
- A metrics exporter, health endpoint or log shipper pinned to a hot core — housekeeping cores only.

## Sources

- Commission Delegated Regulation (EU) 2017/589 (RTS 6) — https://eur-lex.europa.eu/eli/reg_del/2017/589/oj/eng · ESMA, Supervisory Briefing on Algorithmic Trading in the EU (2026-02) — https://www.esma.europa.eu/sites/default/files/2026-02/ESMA74-1505669079-10311_Supervisory_Briefing_on_Algorithmic_Trading_in_the_EU.pdf
- FINRA Regulatory Notice 15-09 — https://www.finra.org/rules-guidance/notices/15-09 · FINRA Rule 4590 — https://www.finra.org/rules-guidance/rulebooks/finra-rules/4590 · 17 CFR 242.1000 (Reg SCI definitions) — https://www.law.cornell.edu/cfr/text/17/242.1000
- Submillisecond glossary, Drop copy — https://www.submillisecond.com/glossary/protocols/drop-copy · OnixS, Inside the FIX session layer — https://www.onixs.biz/insights/inside-the-fix-session-layer · Aeron `ConsensusModule` defaults — https://github.com/aeron-io/aeron/blob/master/aeron-cluster/src/main/java/io/aeron/cluster/ConsensusModule.java · Martin Fowler, The LMAX Architecture — https://martinfowler.com/articles/lmax.html
- sd_notify(3) — https://man7.org/linux/man-pages/man3/sd_notify.3.html · prometheus-cpp — https://github.com/jupp0r/prometheus-cpp · opentelemetry-cpp — https://github.com/open-telemetry/opentelemetry-cpp · libbpf USDT support — https://github.com/libbpf/libbpf/blob/master/src/usdt.c

See also: [domain/pre-trade-risk.md](domain/pre-trade-risk.md) ·
[domain/order-lifecycle.md](domain/order-lifecycle.md) ·
[standards/regulatory-map.md](standards/regulatory-map.md) ·
[architecture/trading-architecture.md](architecture/trading-architecture.md)

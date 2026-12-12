# Monitoring and outcomes: one vocabulary, three-state evaluation

> Template note (delete on generation): backend tree only. Emitted when `modules.ops.monitor` is true. The screen's half is [domain/measured-state.md](domain/measured-state.md); this is the half that computes what it shows.

The monitor turns what agents and the jobs role measure into the one vocabulary every screen, alert, job and audit row uses. It keeps a short window of raw measurements; long-term series live in an external metrics stack and are read through its API.

## The vocabulary

[standards/status-vocabulary.md](standards/status-vocabulary.md) owns the DTO rule. An ops platform splits its `outcome` in two, because what happened to a reading and what a screen shows for it are different questions. Declared once in `#constants/outcomes`, exported to the panel and the agent through the contracts; no module declares a private copy.

| Enum | Values | Meaning |
|---|---|---|
| `Outcome` | `ok` · `timeout` · `cancelled` · `bad_output` · `forbidden` · `auth_error` · `agent_unreachable` · `identity_mismatch` | what happened to one measurement or job |
| `Severity` | `ok` · `warn` · `crit` · `unknown` · `muted` | what a screen shows for it |
| `JobState` | `pending` · `running` · `succeeded` · `failed` · `cancelled` · `timed_out` | the lifecycle of an agent job or a scheduled run |

```ts
export interface Evaluation { outcome: Outcome; severity: Severity; value: number | null; measuredAt: Date; }
```

HARD RULE: no health function returns a boolean. Every evaluator returns an `Evaluation`.

## Evaluation rules

- `timeout` reads `unknown`, never `ok` and never `crit`. A lasting outage alarms through `l1_agent`, below.
- A non-`ok` outcome or a null value is `unknown`. A failed measurement stores `value: null`, never 0.
- An empty daemon list is `unknown`, not "0 processes": a process manager's daemon is per user, and asking as the wrong user returns a valid empty list.
- `systemctl is-active` prints `inactive` for a unit that was never installed, so the activity field cannot say whether it exists. `is-enabled` tells them apart; `query-failed` also covers a timeout, so it stays `unknown`. One fleet read half its hosts `crit` for an nginx nobody installed, and a row that is always red hides the real outage.
- A crash loop reads healthy when caught online: `8/8 online` stood over 8 879 restarts. Keep the raw restart counter and a flapping count, and filter by no state, since a looping process spends most of its life `launching`. A process's age comes from the host's own clock; with no clock, no reading.
- `crit` says a service is broken, not that the host is unreachable: `ok`, `warn` and `crit` were all reached. A connection badge reads `Outcome`, and "never measured" differs from "measured, none reachable".
- Every verdict a screen paints has a rule behind it: a host row was red while the alert list stayed empty, because the layer marked `crit` and no rule existed.
- A metric with no rule is informational: `ok`, never alarmed, named with its unit and format from one constant. Only an unknown metric keeps its raw name.
- A measured layer holding a failed reading among ok ones is `unknown`; an alarm still outranks it.
- An aggregate containing any `unknown` is `unknown`.

## Layer chain

| Layer | Measured by | Reads `unknown` or not measured when |
|---|---|---|
| `l0_network` | the jobs role, from outside ([domain/external-vantage.md](domain/external-vantage.md)) | no fresh reading |
| `l1_agent` | the jobs role: missed 60 s rounds since the last accepted poll, written each minute as `agent.unreachable_rounds`, `warn` at 2, `crit` at 3 | no poll: everything above is skipped |
| `l2_system` | agent probes: disk, memory, load, `boot_id` | probe output missing or truncated |
| `l3_service` | agent: unit and process states | the daemon cannot be reached from the runner's uid |
| `l4_app` | agent: the service's health contract on loopback | contract shape unknown, or no answer |
| `l5_dependency` | agent: what the app reports (database, cache, upstreams) | the app reports nothing |
| `l6_tls` | the jobs role, from outside: handshake and expiry | handshake impossible |
| `security` | findings, outside the chain | not chained |

- A layer whose read failed marks every layer above it `skipped`, and `blocked_at` names the first such layer: the one-line answer to "why is this host grey".
- A layer this build cannot measure is `not_measured`, and skips nothing.
- `l0_network` and `l6_tls` are never `failed`, only `not_measured` with a reason. A failed layer breaks the chain and makes the host `unknown`: a dead server, measured `crit` at `l0` with its handshake impossible, would read grey, and a jobs role that stopped polling would grey every host whose agent answers.

## Measurements

`measurements`: `server_id`, `service_id?`, `layer`, `metric` (dotted), `unit`, `value` (nullable numeric), `outcome`, `severity`, `vantage` = `agent` \| `worker`, `measured_at`, `received_at`, `job_id?`, `data_class`. Raw only; the retention job prunes it at 7 days, and terminal agent jobs at 90.

- A consumer of `measurement.ingested` grades each row once, enforced by a trigger, and keeps the last value per host × metric in `metric_states`.
- A value older than 120 s reads `unknown` (`FRESH_FOR_SECONDS`); the outside layers read fresh for 600 s, two of their rounds.
- `CONFIDENTIAL` by default. One masker runs at ingest and again before realtime, notifications and any AI summary ([security/data-classification.md](security/data-classification.md)).
- No time-series store and no log store of its own. A metrics stack is read through its API, by remote write only: never a pull listener on a host, which would be an inbound port ([logging/observability.md](logging/observability.md)).

## Thresholds

`monitor.<rule>` in runtime config: `{ warn, crit, clearMargin, forSeconds, enabled }`; direction, unit and layer are facts in the code. A starter set is disk, inode, memory, swap, load, cpu, `tls_days_left` (lower is worse), restarts per hour, `unreachable_rounds`, daemon down, flapping, units down.

A count rule's `clearMargin` is 0.25. With 0 it never closes at 0.

## Alert engine

The rules (for-duration, hysteresis, cooldown, learning, mute, one unresolved alert per host × metric) are [domain/measured-state.md](domain/measured-state.md) §Alerts. What the engine stores:

| Table | Columns | Notes |
|---|---|---|
| `alerts` | `server_id`, `metric`, `rule`, `layer`, `severity` (`warn` \| `crit`), `state` (`open` \| `acknowledged` \| `resolved`), `value`, `threshold`, `condition_since`, `opened_at`, acknowledged, resolved, `reason`, `learning`, `stale_since`, `version` | one unresolved row per host × metric |
| `alert_deliveries` | `alert_id`, `event` (`fired` \| `escalated` \| `resolved`), `recipients`, `sent_at`, `suppressed_reason` (`learning` \| `muted` \| `cooldown` \| `no_audience`) | append-only; a suppression is a row too |
| `metric_states` | last value, `muted_until`, `muted_by`, `mute_reason` | the mute lives here, per host × metric |

- `monitor.evaluate`, every minute under the scheduler's claim, is the only producer of `alert.fire` and `alert.resolve` ([jobs/scheduler.md](jobs/scheduler.md)). The engine itself writes no audit row; the operator's routes do.
- Learning counts from the host's first evaluation, per vantage: an agent enrolled later neither inherits the outside rules' finished window nor sends them back into it.
- A learning report answers what would have fired: every rule beside its thresholds in force, its learning alerts by last level, their hosts, each host's window (`learning`, `finished`, `off`).
- Delivery goes through the outbox: inbox ([infrastructure/notifications.md](infrastructure/notifications.md)), e-mail. A recovery is announced only when its opening was; easing is not announced.
- Operator routes: `GET /alerts`, `GET /alerts/:id` with deliveries, `POST /alerts/:id/acknowledge` with `version`, `/mute` (`until` ≤ 30 days, a reason), `/unmute`. All audited.

## The independent view

A host's data is its claim. The jobs role measures what a compromised host cannot hide and compares it with a baseline, which is never the host's own earlier claim alone:

| Signal | Source | Baseline |
|---|---|---|
| Handshake, chain, expiry; DNS of every registered name | [domain/external-vantage.md](domain/external-vantage.md) | `domain_certificates`, `dns_records.expected_server_id` |
| Server status, firewall rules, snapshot age | the provider's read-only API ([integrations/hetzner-cloud.md](integrations/hetzner-cloud.md)) | declared `firewall_rules` |
| Listening-port difference, TCP and UDP | agent report, compared by the jobs role | `port_allocations` plus an allow-list |
| `boot_id` change, unknown fingerprint | gateway and jobs role | last known values |

## The API's side

- A host without an agent answers `unknown` with a reason, unless the outside view read it.
- The host ladder (`GET /servers/:id/measurements`) answers layers, metrics, value, outcome, severity, `measuredAt`, `ageSeconds`, freshness, `mutedUntil`, `blockedAt`, with label, unit and format from the server.
- A UI kit whose status type has no `unknown` is adapted one way: `unknown` never maps to `ok` or to a 0 uptime.

## Fixtures

Rules ported from an older tool are pinned by golden fixtures GENERATED from that tool's pure functions on synthetic inputs, never hand-written: every rule's severity and hysteresis at the edges, the chain verdicts, the worst-of order, a set of alerting scenarios. The port reproduces every case, and each deliberate difference is one fixture row with its reason. A legacy value maps through a fixture, never an `if`.

## Anti-patterns

- `return true`, `isHealthy(): boolean` in a probe or a service; a DTO field `healthy`, `up` or `ok: boolean`.
- `value: 0` for a failed probe; `uptime: "0"` for an unmeasured host.
- `severity === "ok" ? green : red`: there are more than two states.
- A private `enum Outcome` inside a module, or a string literal outside `#constants/outcomes`.
- A mute that pauses the probe.
- A chain whose outside layers can be `failed`.

See also: [domain/measured-state.md](domain/measured-state.md) · [domain/agent-protocol.md](domain/agent-protocol.md) · [domain/registry.md](domain/registry.md) · [jobs/background-jobs.md](jobs/background-jobs.md)

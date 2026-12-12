# External vantage: the outside's view of every host

> Template note (delete on generation): backend tree only. Emitted when `modules.ops.vantage` is true. How the wall behaves on screen is [domain/measured-state.md](domain/measured-state.md) §The wall; this is what it reads.

What the jobs role sees from outside, read-only, every five minutes: DNS, TLS and `GET /` against the inventory's real addresses. It needs no agent, so it can be the first measurement of a real host and, until an agent lands, the only one.

## The gate

`EXTERNAL_PROBES_ENABLED`, default false, jobs role only. Off, the scheduler installs no cron and a manual trigger ends `failed` / `forbidden`; the prober is never asked and nothing is read.

HARD RULE: it stays off everywhere but the production jobs role. Development and demo databases hold fictional names under the real domain, and a real wildcard DNS resolves those to real servers.

The first round against real hosts is a person's approval, not a deploy side effect.

## What is probed

A pure planner works per tenant from the registry's exported service, never its tables:

- Every alive certificate's name, lower-cased and deduplicated, with its environment's host. A name on an environment with no server, a customer's own host, is still probed.
- Every host's own public address, whether or not it has names: a TCP connect to 443, IPv4 first. A dead name says the site is down; only the address says the host is. A refused connection is `ok`: the host's own kernel answered, with nothing on the port.
- The target of an address probe is written `<alias>:443`. An address is never written to a row, a log or a screen.
- Never port 22: a fail2ban on the fleet bans a connection that never authenticates.
- `RETIRED` hosts are out. `PENDING` and `QUARANTINED` are in: those states close the agent's path, not the outside's.

HARD RULE: never a forbidden target, through any door. A name is out when it leads to one in any way the inventory knows: a certificate on its environment, alive or deleted; its hostname; its alias inside the name. A twin of that name on a free host never brings it back.

- A forbidden host's addresses go to the prober as `refusedAddresses`, because a name on no server, or on a free one, may still resolve there.
- A forbidden row with no public address leaves that guard blind: that tenant's slice probes nothing, and the run ends `failed` / `forbidden` until the seed holds the address.
- A plan's exclusions are counted in the run's metrics. They are not contact attempts ([domain/registry.md](domain/registry.md) §Forbidden targets versus quarantine).

## One probe

The port is `ExternalProber`, whose interface has no method, path, header or body. No test reaches the real one with a real name: suites inject a fake, and its own steps are unit-tested against servers on the loopback.

1. Resolve A and AAAA, one try. If ANY address is a forbidden host's or is not public (loopback, private, CGNAT, link-local, multicast, unspecified, reserved, or an IPv6 form carrying one of those), stop: `forbidden`, nothing connected. This is what catches a real wildcard pointing at a private address.
2. TLS handshake with SNI to the address already checked, IPv4 first, never the name again: a second lookup could lead elsewhere. Certificate rejection is off so that an expired certificate is measured instead of refused; the verdict is read. Not verified: `bad_output`, no GET. An expired certificate keeps its negative days left; any other unverified one reads null, since it may not be this name's.
3. `GET /` on the same socket: a fixed `User-Agent`, no credential, redirects not followed (a 3xx is an answer), the body discarded unread.

5 s per step, 10 s in all, at most 5 at a time. Past 90 s no new probe starts: a mass outage is exactly when every target takes its full ten seconds, and a run killed at its deadline would write nothing. What was measured is written, and the run ends `failed` / `bad_output` with `targetsNotReached`.

| What happened | `outcome` | Stored |
|---|---|---|
| Any status below 500 | `ok` | `status_code`, `latency_ms`, `tls_days_left` |
| A step's time ran out | `timeout` | `reason` |
| A name refused, NXDOMAIN, TLS failure | `bad_output` | `reason`, an expired certificate's days |
| HTTP 500 and above | `bad_output` | `reason`, `status_code`, `tls_days_left` |
| A private or forbidden address | `forbidden` | `reason`: never connected |

Reasons are the code's own sentences, never a remote host's text. A failed probe stores no latency, never 0. A failing target is a finding, not a failed run.

## A blind worker is not a dead estate

Not one answer in a whole round, from at least three targets, is far more likely this role's own network than every host at once: nothing is written, the run ends `failed` / `bad_output`, and the readings go stale and grey on their own. A wall of false red is worse than a grey one. Below three targets, nothing answering can still be the few hosts a tenant has, and it reads as it is.

## Into the pipeline

`external_probe_results` holds one row per probe, append-only, 30 days. Per host, one batch of `vantage: worker` measurements per run, graded at once with the last value kept:

| Metric | Layer | Value | Graded |
|---|---|---|---|
| `ext.host_unreachable` | `l0_network` | 1 when its own address did not answer, 0 when it did, null when refused by the guard | 1 is `crit`, 300 s to confirm |
| `ext.failed_targets` | `l0_network` | its names not `ok`; `reason` names each | 1 and up `warn`, 3 and up `crit`, 600 s to confirm |
| `ext.latency_ms` | `l0_network` | the slowest answer, null when none answered | informational |
| `tls.days_left` | `l6_tls` | the smallest | the TLS rule |

- A name failing is a site's problem and warns; a host not answering is the host's and is `crit`. One dead name of a host that still answers must not read as the host being down.
- An alert on either rule names the failure: the reading's `reason` after the engine's sentence.
- The agent contract refuses `ext.*` and `tls.*`: both live on the same host × metric row as the outside's, and a host that could report them could overwrite what the outside saw of it.
- A verified handshake refreshes the certificate's expiry and issuer. `version` moves only when one of them changed, so an operator's open form does not go stale every five minutes. No audit row: the run is the record.

## The wall's read

`GET /monitor/wall` (LOW), refreshed every 30 s: a handful of bounded queries and none per host, its builder pure.

- `servers[]`, worst first, a forbidden host last and marked with no measurement at all, retired ones absent: identity, `severity`, a one-line `reason` (why grey, or what is wrong), `blockedAt`.
- `availability.last24h` and `.last7d`: `{ percent, samples, since }` from the probes of the host's own address; a host with no address to ask reads its names'. No samples: `percent` null, never 0, never 100. A floor, not a round-up, so 100 means every sample answered. A `forbidden` row is no sample, and a dead name does not lower it.
- `usage`: cpu, memory, disk, each `{ value, unit, measuredAt }` from a fresh reading or null, with its reason.
- `openAlerts`, `worstAlert` (`crit` before a newer `warn`), `lastIncident` with why it closed, `lastBootChangedAt`, `lastCheckedAt`.
- `failingTargets[]` with `since`: the first failure after the target's last `ok`. `totals`: servers by severity, forbidden apart, targets checked and failing. `measuredAt`.

## Anti-patterns

- A second lookup between the check and the connect; a path, a method or a header reaching the port.
- A 0 for a failed probe; a `percent` with no samples; a field `healthy`, `up` or `ok: boolean`.
- An address in `target`, a `reason` or a log line.
- `EXTERNAL_PROBES_ENABLED=true` on a database of fictional names.
- Probing port 22, or following a redirect.

See also: [domain/monitoring-and-outcomes.md](domain/monitoring-and-outcomes.md) · [domain/registry.md](domain/registry.md) · [jobs/background-jobs.md](jobs/background-jobs.md) · [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md)

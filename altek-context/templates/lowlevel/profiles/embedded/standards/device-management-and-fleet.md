# Device management and fleet

How the {{PROJECT_NAME}} fleet is run, from the device's side of the contract: inventory, jobs and staged
campaigns, telemetry flow and backpressure, desired and reported state, fleet time, certificate rotation
and LwM2M management objects. NOT per-protocol wire rules
([standards/connectivity-protocols.md](standards/connectivity-protocols.md)) nor identity and crypto
mechanics ([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md)).
<!-- IF:lowlevel.ota -->
Device-side update: [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md).
<!-- /IF -->

## 1. Inventory

HARD RULE: on every connect, before any job is offered, the device reports `device_id`, hardware revision,
the version of every updatable component (application, bootloader, radio or network core, secure-element
applet), the security counter, the last reset reason and the last update result.

- The fleet service offers a payload only when hardware revision and component versions match the
  release's compatibility list; cohorts and tags are fleet-side attributes, never compiled into firmware.
- Reset reasons and coredumps are captured per
  [standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) and uploaded
  on the next connect as `alert` records (§3); crash and boot-loop counts feed the rollout gates (§2).
- Security updates continue until the published support-period end
  ([security/security-standards.md](security/security-standards.md)); fix deadlines:
  [security/vulnerability-response.md](security/vulnerability-response.md).

## 2. Jobs and staged campaigns

Every fleet change — firmware, certificate, configuration — is a job; each device execution moves
`QUEUED → IN_PROGRESS → SUCCEEDED | FAILED | REJECTED | TIMED_OUT | CANCELED`.

| Parameter | Value |
|---|---|
| Canary cohort | ≤ 1 % of the fleet or 50 devices, soaked ≥ 24 h |
| Stages after the canary | 5 % → 25 % → 50 % → 100 %; a stage advances only after ≥ 100 completed executions with every gate clear |
| Notification rate | exponential: 50 devices/min, ×2 after every 1 000 devices notified or succeeded |
| Abort | FAILED + REJECTED + TIMED_OUT ≥ 5 % of ≥ 100 completed executions → queued executions cancelled, alert raised |
| Stage health gate | crash rate and boot-loop (safe-mode) entries in the stage ≤ the previous release's on the same cohort |
| Auto-rollback | on abort, `rollback_release` (the last good code under a higher version) is offered to every device running the aborted release |
| In-progress timeout | 3 × p95 download time, within 1 min – 7 days |
| Retries | ≤ 3 per device for FAILED and TIMED_OUT (platform ceiling 10); REJECTED and CANCELED never |
| Maintenance window | actuating devices: cron-defined, ≤ 23 h 50 min |

HARD RULE: a firmware campaign starts only from a rollout config that names a canary cohort, the abort
threshold and a `rollback_release`; a one-step rollout to 100 % is forbidden.

HARD RULE: devices report REJECTED — never FAILED — for an incompatible or not-newer image, and the fleet
never retries a REJECTED execution.

HARD RULE: at most one firmware deployment is active per cohort.

- The rollout config is committed with the release and carries `cohorts`, `stages_pct`, `abort_pct`,
  `abort_min_executions`, `in_progress_timeout_s`, `max_retries`, `maintenance_window`, `rollback_release`
  and `must_pass_through`.
- A release that migrates persistent data (settings schema, partition layout) is `must_pass_through`:
  devices below it receive it before any later release.
- Deltas go only to devices whose installed image matches the delta base; the rest get the full image.
- A rollback ships the old code under a new, higher version (downgrade by upgrading) — never a lower one.
- Every payload carries a schema version; the backend parses every schema still present in the fleet.
<!-- IF:lowlevel.ota -->
- Reference implementation: [examples/ota-state-machine.md](examples/ota-state-machine.md).
<!-- /IF -->

## 3. Telemetry flow and backpressure

| Class (`uplink` port) | Examples | On-device policy | Loss |
|---|---|---|---|
| `alert` | faults, reset reasons, coredump notices, tamper, security and audit events | persisted NVM ring sized for the longest offline period; when full, new records are refused and a persisted `lost` counter rises | never evicted; `lost` is the first record sent on reconnect |
| `reply` | command results | persisted until the cloud acknowledges | never evicted |
| `state` | applied configuration, mode | latest value wins (coalesced) | superseded values only |
| `telemetry` | samples, metrics | RAM ring, `DropOldest`, exported `overflows` counter | oldest first |

HARD RULE: the device evicts only `telemetry` to make room; `alert` and `reply` records are persisted and
never dropped for other data, and every loss in any class increments an exported counter.

- Sample on change or on an interval ≥ 1 s; batch samples into payloads ≤ 1 KB.
- Store-and-forward keeps each record's original timestamp and replays ≤ 10 messages/s (the stored-message
  rate of AWS IoT Core) and ≤ 100 publishes/s per connection.
- Offline capacity per class = `next_pow2(rate × longest offline period × 2)`
  ([standards/concurrency-and-lockfree.md](standards/concurrency-and-lockfree.md)); NVM records follow
  [standards/storage-and-nvm.md](standards/storage-and-nvm.md).
- A full broker window never blocks the producing task: records wait in their class's ring.
- QoS, retain and expiry per class live in the protocol doc; logs are not telemetry
  ([standards/logging-and-tracing.md](standards/logging-and-tracing.md)).

## 4. Desired and reported state

- Each device has a `desired` document, written only by the fleet service, and a `reported` document,
  written only by the device; both carry a monotonically increasing `version`.
- The device validates the whole desired document before applying any field; a rejected document is
  reported with its code and the previous configuration stays active — never a partial apply.
- A `version` ≤ the applied one is a no-op; applied version and configuration are one atomic NVM record.
<!-- IF:lowlevel.connectivity.mqtt -->
- MQTT: `desired` is the retained `config` channel and `reported` the retained `state` channel
  ([examples/mqtt-topic-contract.md](examples/mqtt-topic-contract.md)).
<!-- /IF -->

## 5. Fleet time

- Sync source and accuracy tier: [standards/time-and-clocks.md](standards/time-and-clocks.md).
- Devices sync at every cold boot and re-sync at least every 24 h; telemetry reports the sync state and
  the last offset.
- Records stamped before the first sync carry an `unsynced` flag with monotonic uptime and boot count, and
  the backend re-bases them; certificate checks before the first sync follow the identity doc.

## 6. Certificate rotation

HARD RULE: operational certificates rotate as a staged job (§2): renewal starts at 2/3 of the
certificate's validity, and the previous certificate stays usable until the first successful mTLS session
with the new one.

- Enrolment protocol (EST, EST-coaps), validity periods and key storage:
  [security/device-identity-and-crypto.md](security/device-identity-and-crypto.md).
- A failed renewal is an `alert` record and is retried under the job retry rule.

<!-- IF:lowlevel.connectivity.lwm2m -->
## 7. LwM2M management objects

| Object | Implemented |
|---|---|
| /0 Security, /1 Server | always |
| /2 Access Control | with ≥ 2 LwM2M servers |
| /3 Device | always — its firmware version, reboot and error-code resources feed §1 |
| /5 Firmware Update | products with OTA |

| /5 resource | ID | Values |
|---|---|---|
| Package / Package URI | 0 / 1 | push (opaque bytes) / pull URI |
| Update | 2 | execute — starts step 5 of the device update flow |
| State | 3 | 0 Idle, 1 Downloading, 2 Downloaded, 3 Updating |
| Update Result | 5 | 0 Initial … 11 Deferred; the device's code mapping is owned by the update doc |
| Protocol support / Delivery method | 8 / 9 | CoAP, CoAPS, HTTP, HTTPS, CoAP/TCP, CoAP/TLS / pull, push, both |
<!-- /IF -->

## Anti-patterns

- A campaign without `rollback_release` or abort threshold, or straight to 100 % — canary, stages, abort.
- An incompatible image reported FAILED and retried up to the retry cap — REJECTED.
- `if (device_id ==` or cohort lists compiled into firmware — fleet-side cohorts and tags.
- Alerts or command results in a `DropOldest` ring — the class table in §3.
- A publish per sample or an interval < 1 s — batches ≤ 1 KB, on change or every ≥ 1 s.
- Store-and-forward replay at full link speed — ≤ 10 messages/s.
- A lower version pushed as a rollback — downgrade by upgrading.
- Rotating every certificate at once, or deleting the old one before the first mTLS success — a staged job.
- Applying a desired document field by field — validate all fields, then apply atomically.

## Sources

- AWS IoT Jobs configurations (rollout, abort, timeout, retry) — https://docs.aws.amazon.com/iot/latest/developerguide/jobs-configurations-details.html
- Azure Device Update deployments (automatic rollback) — https://learn.microsoft.com/en-us/azure/iot-hub-device-update/device-update-deployments
- Memfault OTA releases, cohorts, staged rollout — https://docs.memfault.com/docs/platform/ota · OTA checklist — https://memfault.com/blog/ota-update-checklist-for-embedded-devices/
- Golioth OTA deployments and cohorts — https://docs.golioth.io/device-management/ota/
- EMQX MQTT client best practices — https://docs.emqx.com/en/cloud/latest/best_practices/client_development.html · AWS IoT Core quotas — https://docs.aws.amazon.com/general/latest/gr/iot-core.html
- RFC 7030 EST — https://www.rfc-editor.org/info/rfc7030 · FoundriesFactory certificate rotation — https://docs.foundries.io/latest/reference-manual/security/cert-rotation.html
- RFC 5905 NTPv4 — https://www.rfc-editor.org/info/rfc5905 · RFC 8915 NTS — https://www.rfc-editor.org/info/rfc8915
- OMA LwM2M Object 5 — https://raw.githubusercontent.com/OpenMobileAlliance/lwm2m-registry/prod/5.xml · RFC 9019 — https://www.rfc-editor.org/rfc/rfc9019.html

See also: [standards/connectivity-protocols.md](standards/connectivity-protocols.md) ·
[security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) ·
[standards/storage-and-nvm.md](standards/storage-and-nvm.md) ·
[standards/time-and-clocks.md](standards/time-and-clocks.md)

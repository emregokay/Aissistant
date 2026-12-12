# Dead-man pings (Healthchecks)

> Template note (delete on generation): emitted when `integrations.healthchecks` is true. No project has shipped this client yet: the ping API facts were checked against the provider's docs on 2026-11-04, and the client rules are a design written for the first one.

Every scheduled job run tells a Healthchecks instance that it started, succeeded or failed. The point is the silence: when a job does not run, cannot write its finding or cannot send its alarm, nothing inside this backend can be trusted to notice. Healthchecks notices the missing ping and alerts through its own channels, which do not pass through this backend.

HARD RULE: the instance never runs on the host that runs this backend. A dead-man switch on the same box dies with it.

## Auth & config keys

| Key | Layer | Note |
|---|---|---|
| `HEALTHCHECKS_BASE_URL` | `.env`, the role that runs jobs | the ping base with the project's ping key: `https://hc-ping.com/<ping-key>`, or `<SITE_ROOT>/ping/<ping-key>` on a self-hosted instance. A credential: never logged |
| `integrations.healthchecks.enabled` | runtime config | kill switch, default `true`; switching it off is audited and shows a banner on the jobs screen |
| check slug | derived | the job key with `.` replaced by `-` (`db.backup` → `db-backup`): a slug takes only `a-z`, `0-9`, `-` and `_` |

The role that runs jobs refuses to boot without `HEALTHCHECKS_BASE_URL`, in every environment. In development it holds the example file's placeholder: pings fail harmlessly, and the kill switch silences them.

An operator creates each check in Healthchecks with its period and grace. `create=1` stays unused: it would turn a typo into a new check nobody watches.

## Client location

`src/infra/healthchecks/healthchecks.client.ts` (`#infra/healthchecks`), on the [outbound client](integrations/outbound-client.md) with the 5 000 ms ping timeout and no retry: a lost success ping becomes a Healthchecks alert, which is the safe direction.

| Call | URL | When |
|---|---|---|
| `start(slug)` | `<base>/<slug>/start` | the scheduler claimed the run |
| `success(slug)` | `<base>/<slug>` | the run succeeded |
| `fail(slug, summary)` | `<base>/<slug>/fail`, POST, body ≤ 1 KB through the masker | the run failed, timed out or was cancelled |

Use the slug form. The UUID form answers `200 OK (not found)` when no check matches, so a wrong id reads as success; the slug form answers `404`.

| Answer | Meaning | Effect |
|---|---|---|
| `200` | received | none |
| `404` | no check has this slug | `HEALTHCHECKS_UNKNOWN_SLUG`, once per boot |
| `409` | two checks share this slug, and the ping was ignored | `HEALTHCHECKS_AMBIGUOUS_SLUG`, once per boot |
| `429` | more than 5 pings a minute to one check | outcome `timeout`; see §Rate limits & budget |

The scheduler's wrapper makes these calls around every handler ([jobs/scheduler.md](jobs/scheduler.md)); a job file never pings by itself. A ping never blocks or alters a run: any outcome but `ok` is logged as `HEALTHCHECKS_PING_FAILED { slug, outcome }`, and the run's own outcome stands.

## Mandatory pingers

| Job | Period | Grace | Why |
|---|---|---|---|
| `db.backup` | 24 h | 2 h | a missing backup is only visible from outside the host ([operations/backups.md](operations/backups.md)) |
<!-- IF:auth.admin_surface -->
| `audit.chain-verify` | 24 h | 1 h | "did not run", "finding not written" and "alarm not sent" are each a failure ([security/audit-chain.md](security/audit-chain.md)) |
<!-- /IF -->

A fence test, run with the production worker's values and a fake client, asserts that each key is registered and that the wrapper pings for it. Renaming a key fails the test until this table and the check are renamed with it. Every other job pings too; its check is optional.

HARD RULE: a check's grace is longer than its job's `timeoutSec`. With start pings, grace is also the longest allowed gap between start and success, so a shorter grace alerts on a healthy run.

## What a missing ping means

Healthchecks alerts on its own channels, set up there. Read it in this order:

1. The process that runs jobs is down or restarting: its unit status, then its `/health`.
2. The scheduler did not claim the tick: a run within its lease blocks the claim; the jobs screen shows `running` with an old start ([jobs/scheduler.md](jobs/scheduler.md) §Claim and lease).
3. The job ran and failed: a `/fail` ping arrived, and the run record holds the outcome and the first error line.
4. The job ran, and the ping could not leave the host: `HEALTHCHECKS_PING_FAILED` in its log; check the egress rule.

A person acknowledges an alert with a note on the run record, or on the jobs screen when no run exists. An alert is never silenced by disabling the check.

## Rate limits & budget

Pinging one check more than 5 times a minute can trigger the hosted service's rate limit (checked 2026-11-04). A run is at most two pings, so a job firing at most twice a minute is safe; a job on a shorter cycle skips the start ping and pings success only.

The hosted service stores the first 100 kB of a ping body, a self-hosted one 10 000 bytes by default (`PING_BODY_LIMIT`). The 1 KB ceiling above sits under both.

## Sync / background jobs

None of its own: the scheduler's wrapper is the only caller. [jobs/background-jobs.md](jobs/background-jobs.md) says which keys have a check.

## Failure modes

| Condition | Effect |
|---|---|
| Healthchecks unreachable | pings fail, jobs run unchanged, Healthchecks alerts after grace: expected behaviour, not a backend incident |
| Kill switch off | no pings; Healthchecks alerts for every check, and the banner says why |
| Wrong base URL or ping key | every ping `404`; `HEALTHCHECKS_UNKNOWN_SLUG` on the first run; fix the env file and restart the role |

## Admin endpoints

`GET {{API_BASE}}{{ADMIN_PREFIX}}/integrations` shows the client's breaker state. The jobs screen shows the last run per job; the backend stores no per-job ping outcome. Periods are edited in Healthchecks, not in the panel.

## Anti-patterns

- A job handler calling the client directly.
- Retrying a success ping in a loop, or failing a run because its ping failed.
- A grace shorter than the job's `timeoutSec`.
- Routing Healthchecks' alert channel through this backend's outbox or realtime.
- A slug that is not the job key with dots replaced; `create=1` on the ping URL.
- The UUID ping form, whose `200` hides a wrong id.

See also: [integrations/README.md](integrations/README.md) · [jobs/scheduler.md](jobs/scheduler.md) · [jobs/background-jobs.md](jobs/background-jobs.md) · [operations/backups.md](operations/backups.md)

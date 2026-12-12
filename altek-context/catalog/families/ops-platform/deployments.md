# Deployments: pipeline specs, gates, records

> Template note (delete on generation): backend tree only. Emitted when `modules.ops.deploy` is true. The records have shipped: specs imported from files, a read model, the reads, the failure-streak alarm. Triggering from the platform has not, and is not specified here.

CI builds and tests; a host pulls the commit with its own read-only deploy key ([operations/ci-cd.md](operations/ci-cd.md)); the platform records and reports. It never ships code, never runs `git` against a host and never grows a pipeline engine of its own. Build order: records first, read-only, on screens. Triggering is a later gated class, one environment at a time.

## Data model

| Table | Key columns | Notes |
|---|---|---|
| `pipeline_specs` | `project_id`, `service_id`, `server_id`, `name`, `environment`, `source` (≤ 64 KiB), `sha256`, `steps[]`, `gates[]`, `backup_gate`, `runtime_max_sec`, `typed_confirm`, `repo_dir`, `version`, `os_user` | one row per VERSION, never changed (trigger); a CHECK holds that the digest is the text's and each step a catalog id naming a flat file under the deploy root; the sha256 is pinned on every run |
| `deployments` | `project_id`, `environment_id`, `server_id`, `service_id`, `pipeline_spec_id`, `spec_sha256`, `sha`, `previous_sha`, `typed_confirm_text`, `backup_file_ref`, `agent_job_id`, `operator_id`, `reason`, `outcome`, `state`, `exit_source` (`exit_file` \| `runner` \| `agent` \| `imported`), `rollback_of`, `started_at`, `finished_at` | one row per attempt, refused attempts included; append-only once terminal; a trigger keeps the target consistent and makes a rollback deploy the undone attempt's `previous_sha` |
| `gate_results` | `deployment_id`, `gate`, `status` = `pass` \| `fail` \| `unknown`, `reason`, `measured_at`, `vantage` | one per gate; `unknown` without a `reason` is rejected at the schema |

Until triggering lands, `deployments` and `gate_results` have no writer: no grant, proven by a refused statement ([database/roles-and-probes.md](database/roles-and-probes.md)). A read model with no writer is a legitimate state: the screens say "no deployment recorded yet", never a zero.

## Spec validation

`name` `^[a-z0-9][a-z0-9_-]{0,63}$`; at most 32 steps; at most 16 args per step, each `^[A-Za-z0-9._/:=-]{1,200}$`; `backup_gate` is hours in 0.25 … 720 or the literal `off`, never `0`, which reads two ways; `runtime_max_sec` 30 … 21600; `environment` one of the registry's kinds.

HARD RULE: a pipeline spec contains no command text. Every step is a deploy catalog entry naming a flat file under the deploy `SCRIPT_ROOT` ([domain/scripts-and-command-policy.md](domain/scripts-and-command-policy.md)); any other kind, any shell character, any path outside the root fails validation.

HARD RULE: `deployments.sha` matches `^[0-9a-f]{40}$`. A branch name, a tag or a short SHA is `VALIDATION_ERROR`, because a short ref can resolve to another commit on the host.

## Gates

Gates are three-valued, `pass` · `fail` · `unknown(reason)`, measured on the host by one probe job that runs the gates script once and returns one JSON between completeness markers.

- A truncated output makes every gate `unknown` with reason `truncated`: a cut session leaves half a JSON, and its missing fields would read as measured.
- The host's text is data. An unrecognised status word becomes `unknown`, never an optimistic default.
- The script measures and never decides: the same reading can block production and only warn in development, and that policy lives in one place.

| Gate | Measures | `fail` when |
|---|---|---|
| `prereq_gate` | deploy script and toolchain present | script missing: the run does not start |
| `identity_gate` | host name and alias match the target | mismatch, outcome `identity_mismatch` |
| `git_gate` | state of the release checkout | dirty tree or wrong remote |
| `disk_gate` | free space, 2 GiB by default | less |
| `backup_gate` | age of the newest verified backup, within `backup_gate` hours | older, or none |
| `service_gate` | the service manager reports a known state | unknown manager |
| `audit_gate` | `npm audit --omit=dev` on runtime dependencies, out of band (10–60 s) | a critical or high finding |
| `environment_gate` | the host's environment equals the spec's | differs |
| `build_gate`, `migration_gate` | declared; no probe measures them yet | never: always `unknown` `not_measured` until a probe does, never omitted |

`unknown` blocks in production and passes with a visible warning in development and demo; `fail` blocks everywhere. A requested gate that was not measured is reported `unknown`, never omitted.

## Importing specs

One script reads spec files and validates them as the older tool that wrote them did, where one exists, with its rules ported and pinned by its verdicts on synthetic files: same verdict, code and field.

- A regular file of at most 64 KiB, never a link, strict UTF-8.
- The platform may refuse more than the older tool: a file named otherwise than its spec, a forbidden host in the spec's name, a credential shape in the text, the command policy over each step's catalog id, path and arguments, a host the registry lacks or flags forbidden.
- The project is given or derived; two candidates are `AMBIGUOUS_PROJECT`, never a guess.
- Each step is the CURRENT deploy catalog entry naming its file: none is `UNKNOWN_CATALOG_ENTRY`, retired is `CATALOG_RETIRED`. A catalog entry is never invented to make a spec fit.
- The files of one run are one unit, with ONE audit row; `--dry-run` rolls back. The newest version's text again is unchanged; any other text, a return to an older one included, is the next version.

## Rollback, as a record

A rollback is a deployment whose `rollback_of` points at the attempt being undone and whose `sha` is that attempt's `previous_sha`. It runs the same gates and the same approvals; the backup gate is verified first and never skipped. Database migrations are not rolled back: schema changes are forward-only ([database/migrations.md](database/migrations.md)). The phrase "one click undo" is forbidden in source and copy, by lint.

## The failure streak

Three consecutive failed runs alarm, per project × environment × service, from a pure function over the records: `failed` and `timed_out` count, a success ends the series, a cancelled attempt is neither. Before any record the home row reads "not measured", never 0.

## Reads

Under `deploy.deployment.read`:

- `GET /deployments`: offset pages; `projectId`, `environment`, `state`, `outcome`, `from`, `to`, and `q` as a project or a commit prefix of at least 7 hex.
- `GET /deployments/:id`: the gate table with every requested gate, the unmeasured ones `unknown`; `specSha256` and whether it is current; the timeline; the rollbacks.
- `GET /deployments/specs`: the newest version per spec with its last run, null when it never ran; `GET /deployments/specs/:id`: its steps with each catalog entry's status, the masked source, every version.

A SHA renders short and is stored full. A pipeline's reading comes from [integrations/gitlab.md](integrations/gitlab.md) when that integration is on: a green pipeline means the build exists, and nothing more.

## Anti-patterns

- `git pull`, `git fetch` or `ssh` from any backend process or CI job toward a host.
- `gates.passed: boolean`; `backup_gate: 0`; a gate left out of the table because it was not measured.
- `sha.slice(0, 7)` anywhere but display; `ref: "main"` in a request body.
- A deploy started by a cron, a timer or a webhook: every deployment is an approved step by a named operator.
- `rollback_of` pointing at a row of another service.
- A writer added to `deployments` before the gates, the approvals and the host's own checks exist.

See also: [domain/agent-protocol.md](domain/agent-protocol.md) · [domain/scripts-and-command-policy.md](domain/scripts-and-command-policy.md) · [operations/backups.md](operations/backups.md) · [security/internal-controls.md](security/internal-controls.md)

# Repository layout

Where each file goes, on the workstation and on a host. What exists today is [PROJECT_MAP.md](PROJECT_MAP.md); this doc is the placement rule. A new tree is a decision: the scanner only protects the trees it names.

## In the repository

| Tree | Holds | Scanner | Rule |
|---|---|---|---|
| `scripts/probe/` | Catalog probes, flat | Full read-only scan, comments included | No subdirectory; a directory groups by kind, a name prefix groups within it |
<!-- IF:agent.gateway -->
| `agent/` | The poll loop, its parts, the metric map | Argv and forbidden-target checks | Calls `curl` from one function, `jq` for every JSON read or write |
| `contracts/` | The backend's JSON Schemas and fixtures, copied unchanged | Fixture and schema tests | Never edited here: [protocol/poll-loop.md](protocol/poll-loop.md) §The contract files |
<!-- /IF -->
<!-- IF:agent.gateway or agent.manifest or agent.systemd -->
| `runner/` | Verification, starting a job, the finish hook | Argv and forbidden-target checks | May write, in the exit directory only |
<!-- /IF -->
<!-- IF:agent.systemd -->
| `units/` | `.service`, `.timer`, `tmpfiles.d` files | `systemd-analyze verify` where available | One unit per round |
<!-- /IF -->
<!-- IF:agent.manifest -->
| `catalog/` | `entries.json`, `VERSION` | Schema tests | The source of the manifest; `path` and `sha256` are computed, never typed |
| `tools/` | Build and sign scripts for the operator's workstation | Argv checks | Never copied to a host |
| `dist/` | The built manifest and its signature | Git-ignored | The bytes that were signed; nothing re-encodes them |
<!-- /IF -->
| `tests/` | The scanner, the behaviour harness, contract tests | — | Python and pytest, on CI and the workstation only |
| `ai-context/` | This rulebook | — | Changes in the same task as the code |

A shell file outside these trees fails the suite: a script nobody scans is a script nobody has shown to be read-only.

File names in `scripts/probe/` begin with a lower-case letter or a digit and use `a-z 0-9 . _ -`, because the envelope's `scriptPath` pattern admits nothing else. Keep the `.sh` suffix.

## On a host

| Path | Owner and mode | Holds | Who may change it |
|---|---|---|---|
| `/srv/{{AGENT_NAME}}/scripts/<kind>/` | root, `0755`, files `0755` | The catalog | A delivery, verified against the manifest |
<!-- IF:agent.manifest -->
| `/srv/{{AGENT_NAME}}/manifest/` | root, `0755` | `manifest.json`, `manifest.json.sig` | A delivery |
<!-- /IF -->
<!-- IF:agent.gateway or agent.manifest or agent.systemd -->
| `/srv/{{AGENT_NAME}}/runner/`, `/agent/` | root, `0755` | The code that runs | A delivery |
<!-- /IF -->
<!-- IF:agent.gateway or agent.manifest -->
| `/etc/{{AGENT_NAME}}/` | root, `0755`, files `0644` | The trust set: host alias, gateway pin, public keys | Out of band only |
<!-- /IF -->
<!-- IF:agent.gateway -->
| `/var/lib/{{AGENT_NAME}}/` | `{{AGENT_USER}}`, `0700` | The private key, the certificate, seen job ids, the spool | The agent loop |
<!-- /IF -->
<!-- IF:agent.systemd -->
<!-- IF:agent.runner=root-owned -->
| `/run/{{AGENT_NAME}}/` | root, group `{{AGENT_USER}}`, `0750` | Output files and `exit/` | The service manager and the finish hook |
<!-- /IF -->
<!-- IF:agent.runner=rootless -->
| `/run/{{AGENT_NAME}}/` | `{{AGENT_USER}}`, `0700` | Output files and `exit/` | The user's service manager and the finish hook |
<!-- /IF -->
<!-- /IF -->

<!-- IF:agent.gateway or agent.manifest -->
HARD RULE: no job, probe or loop writes under `/etc/{{AGENT_NAME}}/`. The trust set changes out of band, or a compromised backend could replace what the host verifies with.
<!-- /IF -->

<!-- IF:agent.systemd -->
The `/run` directory is empty after a reboot, so `tmpfiles.d` creates it and ages its files out: [operations/systemd-units.md](operations/systemd-units.md). Its mode is what protects the output: the service manager opens a `StandardOutput=append:` file with mode `0644` whichever user the unit runs as (measured, systemd 257).
<!-- /IF -->

Installing this layout on a real host is not specified here: [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Out of scope.

## Anti-patterns

- A helper file sourced by a probe: the probe stops being one verifiable file.
- A subdirectory under `scripts/probe/`, or a capital first letter in a probe's name.
- A secret, a real host name or an address in the repository: the alias and the pin arrive with the host's own package.
- `contracts/` edited by hand: it is a copy, and the schema's owner is the backend.

See also: [architecture/pull-model.md](architecture/pull-model.md) · [development/safety-scanner.md](development/safety-scanner.md) · [catalog/script-catalog.md](catalog/script-catalog.md)

# Pull model

{{PROJECT_NAME}} runs on the hosts it measures and opens every connection itself. Nothing connects to a host: no inbound port, no SSH key on a backend, no listener for a scraper. What a reader measures from outside stays independent of this repository.

HARD RULE: the host measures and never decides. A probe prints what it read. Thresholds, severities, job states and outcomes are decided by the reader, in one place: one reading can need another verdict per environment, and text a host wrote cannot be where a verdict comes from.

## Parts

| Part | Job | Runs as | Tree | Network | Writes |
|---|---|---|---|---|---|
| Probe | Reads one thing, prints it, exits 0 | `{{AGENT_USER}}`, in a hardened unit | `scripts/probe/` | none | none: the scanner and the unit both refuse it |
<!-- IF:agent.runner=rootless -->
| Runner | Verifies one catalog entry and starts it | `{{AGENT_USER}}`, in its own user manager | `runner/` | none | the exit directory |
<!-- /IF -->
<!-- IF:agent.runner=root-owned -->
| Runner | Verifies one catalog entry and starts it | root, a small root-owned file the agent user may call by one sudoers line, pinned by digest | `runner/` | none | the exit directory |
<!-- /IF -->
<!-- IF:agent.gateway -->
| Agent loop | Polls, verifies envelopes, posts results and measurements | `{{AGENT_USER}}` | `agent/` | outbound to the gateway only | its own state directory |
<!-- /IF -->
<!-- IF:agent.systemd -->
| Finish hook | Writes how a unit ended | as the runner, by `ExecStopPost` | `runner/` | none | one exit file |
| Timers | Run the fixed rounds | the service manager | `units/` | none | none |
<!-- /IF -->

## How a probe runs

| Way | Started by | Reports through | Use |
|---|---|---|---|
<!-- IF:agent.systemd -->
| Fixed round | A timer on the host | Its output, mapped to measurements where a client exists | Cheap readings on a cadence: [operations/systemd-units.md](operations/systemd-units.md) |
<!-- /IF -->
<!-- IF:agent.gateway -->
| Job | An envelope the agent pulled | One result per job | A catalog entry someone asked for now |
<!-- /IF -->
<!-- IF:not agent.gateway -->
| Asked by a tool | An operator's tool, over its own session, the script's body streamed as one file | Stdout, read by that tool | No agent loop on the host yet |
<!-- /IF -->

Every way runs the same file from the same catalog. No command text arrives from anywhere.

## Measure here, decide there

| Stays on the host | Stays with the reader |
|---|---|
| Bytes, counts, states, ages, what could not be read and why | Whether 90 % is a problem, which environment blocks on what |
<!-- IF:agent.systemd -->
| The exit file: how a unit ended | The job's state and outcome |
<!-- /IF -->
| A rate computed from two numbers it just read | A threshold; a severity; a pass or a fail |
| Refusing an envelope it cannot verify | Whether that refusal alarms anyone |

A value the reader needs raw travels raw. A percentage printed for convenience never replaces the bytes it came from.

## No `package.json`

HARD RULE: this repository has no `package.json`, no `node_modules` and no package manager of any language that runs code at install time on a host.

An npm `postinstall` running in a tree beside root scripts is one poisoned package away from root on every host. What a host needs is Bash, the coreutils and the short tool list of [PROJECT_MAP.md](PROJECT_MAP.md). Test dependencies exist on the CI runner and the operator's workstation only and never ship.

## What the runner verifies

<!-- IF:agent.manifest -->
Before every run, in this order: the manifest's signature over its exact bytes, the entry for this path, the file's sha256 against the entry, each `k=v` argument against the entry's parameters. Any failure refuses the run and reports `refused`. Producer's side: [catalog/manifest-signing.md](catalog/manifest-signing.md).
<!-- /IF -->
<!-- IF:not agent.manifest -->
This repository has no signed manifest yet: the runner checks that the path is under the catalog root, flat and well named, and validates each argument. Anything that came from outside the catalog root is refused.
<!-- /IF -->

A `kind` other than `probe` is refused on the host with no further reading. Nothing in this rulebook specifies a write: [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Out of scope.

## The honest limit

Everything here is the host's claim. A compromised host can print a clean report, and a rootkit changes what `ps` and `ls` answer. The reader compares what the host says with what it measures from outside. The threat table is [security/threat-model.md](security/threat-model.md).

## Anti-patterns

- A probe that prints `pass`, `fail`, `healthy` or `ok_to_deploy`.
- `ssh`, `scp` or `nc` in any tree, or a listener on any port.
- A `package.json`, a `requirements.txt` read on a host, or a `curl | sh` in an install step.
- A job that carries shell text, or a loop that builds a command line from what the gateway sent.

See also: [architecture/repository-layout.md](architecture/repository-layout.md) · [standards/output-contract.md](standards/output-contract.md) · [security/threat-model.md](security/threat-model.md)

# Project Map ({{PROJECT_NAME}})

> Repo root: `{{REPO_ROOT}}` · agent `{{AGENT_NAME}}` · run user `{{AGENT_USER}}` · Bash. This file records what EXISTS; placement rules: [architecture/repository-layout.md](architecture/repository-layout.md). A new probe, tree, tool or key updates this file in the same change ([development/ai-rules.md](development/ai-rules.md)).

## Repository tree

<!-- fill from discovery: real names only; delete absent rows, add project-specific ones; flag empty or legacy stubs -->

```text
{{REPO_ROOT}}/
├── scripts/
│   └── probe/                # catalog probes, flat, READ-ONLY, one file per entry
<!-- IF:agent.gateway -->
├── agent/                    # loop.sh, round.sh, lib.sh, metrics.tsv
├── contracts/                # *.schema.json, fixtures/, SOURCE: copied from the backend, never edited
<!-- /IF -->
├── runner/                   # verification, run-job.sh, finish-hook.sh
<!-- IF:agent.systemd -->
├── units/                    # *.service, *.timer, *.tmpfiles
<!-- /IF -->
<!-- IF:agent.manifest -->
├── catalog/                  # entries.json, VERSION
├── tools/                    # build-manifest.sh, sign-manifest.sh: the operator's workstation only
├── dist/                     # manifest.json, manifest.json.sig; git-ignored
<!-- /IF -->
├── tests/                    # test_script_safety.py, test_probe_behaviour.py, test_contract.py, requirements.txt
└── ai-context/               # this rulebook
```

There is no `package.json`, no lockfile and no `node_modules` at any depth.

## Repository record

<!-- fill from discovery or the interview: one value per row, read from the named file; `none` for an absent item -->

| Item | Value | Read from · rule owner |
|---|---|---|
| Agent name · run user | `{{AGENT_NAME}}` · `{{AGENT_USER}}` | [architecture/repository-layout.md](architecture/repository-layout.md) |
<!-- IF:agent.runner=rootless -->
| Runner model | `rootless`: probes run under the run user; a field needing root reads `unavailable` | [architecture/pull-model.md](architecture/pull-model.md) |
<!-- /IF -->
<!-- IF:agent.runner=root-owned -->
| Runner model | `root-owned`: a small root-owned runner for a signed, fixed list; probes still run under the run user | [security/threat-model.md](security/threat-model.md) |
<!-- /IF -->
<!-- IF:agent.gateway -->
| Contract's source | `{{CONTRACTS_SOURCE}}`, at the commit in `contracts/SOURCE` | [protocol/poll-loop.md](protocol/poll-loop.md) §The contract files |
| Agent version | … (a constant in `agent/lib.sh`) | [protocol/poll-loop.md](protocol/poll-loop.md) |
<!-- /IF -->
<!-- IF:agent.manifest -->
| Manifest version | … (`catalog/VERSION`) | [catalog/manifest-signing.md](catalog/manifest-signing.md) |
<!-- /IF -->
| Output schema versions | … per probe, below | [standards/output-contract.md](standards/output-contract.md) |
| Test tools | pytest …, `jsonschema` …, shellcheck … (`tests/requirements.txt`, CI image) | [operations/ci.md](operations/ci.md) |

## Probes

<!-- fill from discovery: one row per file in scripts/probe/; counted, never guessed -->

| File | Catalog key | Measures | Cadence or on demand | Parameters | Schema |
|---|---|---|---|---|---|
| `system-fast.sh` | `probe.system_fast` | Uptime, memory, disk, unit states | 60 s | `units` | 1 |

## What a host must have

| Tool | Needed by | Measured on | Floor |
|---|---|---|---|
| Bash | Everything | 5.2 in a container, 3.2 on the test side | 4.4 `(unverified)` |
| `timeout`, `df`, `stat`, `date`, `find` (GNU) | Probes; a missing one is a reported state | Debian 13 | — |
| `awk` | Probes | `mawk` 1.3.4 | POSIX awk |
<!-- IF:agent.gateway -->
| `curl` | The agent tree; the loop refuses to start without it | 8.21 with OpenSSL | `--pinnedpubkey sha256//`: 7.44 `(unverified)` |
| `jq` | The agent tree; the loop refuses to start without it | 1.7 | `--rawfile`: 1.6 `(unverified)` |
<!-- /IF -->
<!-- IF:agent.manifest or agent.gateway -->
| OpenSSL | Verifying signatures; a host below the floor refuses to run a job | 3.5.7 | 3.0: `pkeyutl -rawin`; 1.1.1 has none (measured) |
<!-- /IF -->
<!-- IF:agent.systemd -->
| systemd | Transient units, timers | 257 | `StandardOutput=append:` 240 `(unverified)` |
<!-- /IF -->

## Keys the reader depends on

<!-- fill from discovery: the output keys a parser or metric map reads, per probe; a test holds this list -->

| Probe | Keys | Reader |
|---|---|---|
| `system-fast.sh` | `disk.max_used_pct`, `memory.used_pct`, `uptime.seconds`, `service` | … |

<!-- IF:agent.systemd -->
## Timers

<!-- fill from units/: one row per timer -->

| Timer | Every | Runs | Unit file |
|---|---|---|---|
| `{{AGENT_NAME}}-fast.timer` | 60 s | `system-fast.sh` | `units/{{AGENT_NAME}}-fast.service` |
<!-- /IF -->

## Local files nobody commits

| File | Holds |
|---|---|
| `tests/forbidden-targets.local` | Names and addresses this repository must never mention, one per line |
| An operator's signing key | Never inside this tree at all |

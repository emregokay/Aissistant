# {{PROJECT_NAME}} — Host agent AI Context

{{ONE_LINE_DESCRIPTION}} · Bash · no `package.json` · agent `{{AGENT_NAME}}`, user `{{AGENT_USER}}`.
Read in order before coding. This rulebook covers the read path: nothing in it writes to a host.

> Template note (delete on generation): false-condition entries are pruned, the list renumbered.

1. [PROJECT_MAP.md](PROJECT_MAP.md) — real tree, probes, tool floors, the contract's source
2. [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) — what has run where, what is out of scope, sync triggers
### Architecture
3. [architecture/pull-model.md](architecture/pull-model.md) — outbound only, parts, measure here and decide there, no package manager
4. [architecture/repository-layout.md](architecture/repository-layout.md) — trees, what each may do, the layout on a host
5. [architecture/exit-truth.md](architecture/exit-truth.md) — `systemd-run`, the finish hook, the exit file, markers as claims *(conditional: agent.systemd)*
### Script standards
6. [standards/script-standard.md](standards/script-standard.md) — head, ceilings, repeated helpers, one script per cadence, exit code
7. [standards/output-contract.md](standards/output-contract.md) — markers, key=value or one JSON, `NA` and never 0, truncated means unknown
8. [standards/parameters.md](standards/parameters.md) — `key=value`, the value rule, a leading dash, a rejected argument measures nothing
9. [standards/probe-traps.md](standards/probe-traps.md) — how each tool has lied: disk, memory, process manager, units, journal, ports, scans
10. [standards/shell-traps.md](standards/shell-traps.md) — fallbacks that corrupt, hidden exit codes, forged rows
11. [standards/coding-style.md](standards/coding-style.md) — names, layout, comments, shellcheck
### Probe families
12. [probes/deploy-gates.md](probes/deploy-gates.md) — one call, one object, three values, identity and repository *(conditional: agent.deploy_gates)*
13. [probes/database-probes.md](probes/database-probes.md) — a password never on argv, session limits, a denied row stays *(conditional: agent.db_probes)*
14. [probes/security-probes.md](probes/security-probes.md) — indicators, sshd semantics, the evidence package, the honest limit *(conditional: agent.security_probes)*
### Catalog
15. [catalog/script-catalog.md](catalog/script-catalog.md) — one entry per script, what a producer must pass *(conditional: agent.manifest)*
16. [catalog/manifest-signing.md](catalog/manifest-signing.md) — exact bytes, an offline key, verified before every run *(conditional: agent.manifest)*
### Gateway contract
17. [protocol/enrollment-client.md](protocol/enrollment-client.md) — key on the host, the SPKI pin, the pinned client *(conditional: agent.gateway)*
18. [protocol/poll-loop.md](protocol/poll-loop.md) — the contract files, the loop, verifying an envelope, failures, restart *(conditional: agent.gateway)*
19. [protocol/results-and-measurements.md](protocol/results-and-measurements.md) — result fields, the metric map, `null` readings, the spool *(conditional: agent.gateway)*
### Security
20. [security/threat-model.md](security/threat-model.md) — three signatures, who is hostile, where each defence stops
21. [security/masking.md](security/masking.md) — what is never collected, the host's masker and its fixture
### Operations
22. [operations/systemd-units.md](operations/systemd-units.md) — hardened round, timer, cadences, runtime directory *(conditional: agent.systemd)*
23. [operations/ci.md](operations/ci.md) — shellcheck, the suite, never a deploy, never a key
### Development
24. [development/ai-rules.md](development/ai-rules.md) — agent contract: what to read, when to stop and ask, what to check
25. [development/feature-checklist.md](development/feature-checklist.md) — definition of done
26. [development/testing.md](development/testing.md) — the sham environment, what every probe's tests cover
27. [development/safety-scanner.md](development/safety-scanner.md) — what is refused, comments included, and how the detector proves itself
### Examples
28. [examples/probe-skeleton.md](examples/probe-skeleton.md) — a complete probe and its output
29. [examples/probe-test-harness.md](examples/probe-test-harness.md) — stub commands, a sample `/proc`, the behaviour tests
30. [examples/safety-scanner.md](examples/safety-scanner.md) — the scanner as a test file
31. [examples/finish-hook.md](examples/finish-hook.md) — the hook, starting a job, reading its end *(conditional: agent.systemd)*
32. [examples/manifest-build-and-sign.md](examples/manifest-build-and-sign.md) — entries, build, sign, verify *(conditional: agent.manifest)*
33. [examples/poll-step.md](examples/poll-step.md) — the pinned client, the envelope check, contract tests *(conditional: agent.gateway)*

## Rules (summary)

- **Pull:** every connection is outbound; no port, no listener, no SSH key on a backend ([architecture/pull-model.md](architecture/pull-model.md)).
- **Measure, never decide:** no verdict in any output; thresholds and outcomes are the reader's ([architecture/pull-model.md](architecture/pull-model.md)).
- **Read-only:** a catalog probe writes nothing, not even a temp file; the scanner refuses it, comments included ([development/safety-scanner.md](development/safety-scanner.md)).
- **Script head:** `set -euo pipefail`, `set -f`, `LC_ALL=C`, a `READ-ONLY` banner, a `timeout` on every external call, helpers repeated in each file ([standards/script-standard.md](standards/script-standard.md)).
- **Output:** `result=begin` to `result=end`; `NA` or `unknown` with a reason, never 0; truncated means unknown ([standards/output-contract.md](standards/output-contract.md)).
- **Never collected:** argv, environments, log lines, file contents, keys, dumps ([security/masking.md](security/masking.md)).
- **Parameters:** `key=value`; a rejected argument measures nothing; a leading `-` is rejected ([standards/parameters.md](standards/parameters.md)).
- **Exit truth:** the exit file decides; a marker is a claim ([architecture/exit-truth.md](architecture/exit-truth.md)) *(conditional: agent.systemd)*
- **Signatures:** a manifest is signed over its exact bytes with an offline key and verified before every run ([catalog/manifest-signing.md](catalog/manifest-signing.md)) *(conditional: agent.manifest)*
- **Contract:** the JSON Schemas are the contract; only `probe` runs, and only after every check passes ([protocol/poll-loop.md](protocol/poll-loop.md)) *(conditional: agent.gateway)*

## Task routing (read-what-when)

Rows reference file paths, never list numbers: safe across renumbering.

| Task | Read first |
|---|---|
| First task in this repo | [PROJECT_MAP.md](PROJECT_MAP.md) → [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) → [architecture/pull-model.md](architecture/pull-model.md) → [development/ai-rules.md](development/ai-rules.md) |
| New probe or reading | [standards/script-standard.md](standards/script-standard.md) → [standards/probe-traps.md](standards/probe-traps.md) → [examples/probe-skeleton.md](examples/probe-skeleton.md) → [examples/probe-test-harness.md](examples/probe-test-harness.md) → [development/feature-checklist.md](development/feature-checklist.md) |
| A probe reports something false | [standards/probe-traps.md](standards/probe-traps.md) → [standards/shell-traps.md](standards/shell-traps.md) → [development/testing.md](development/testing.md) §Regression tests carry their failure |
| Output key or schema change | [standards/output-contract.md](standards/output-contract.md) → the reader's change in the same commit |
| New parameter | [standards/parameters.md](standards/parameters.md) → [catalog/script-catalog.md](catalog/script-catalog.md) *(conditional: agent.manifest)* |
| Catalog or manifest change *(conditional: agent.manifest)* | [catalog/script-catalog.md](catalog/script-catalog.md) → [catalog/manifest-signing.md](catalog/manifest-signing.md) → [examples/manifest-build-and-sign.md](examples/manifest-build-and-sign.md) |
| Gateway client or contract change *(conditional: agent.gateway)* | [protocol/poll-loop.md](protocol/poll-loop.md) → [protocol/enrollment-client.md](protocol/enrollment-client.md) → [protocol/results-and-measurements.md](protocol/results-and-measurements.md) → [examples/poll-step.md](examples/poll-step.md) |
| How a job ended, a new round or unit *(conditional: agent.systemd)* | [architecture/exit-truth.md](architecture/exit-truth.md) → [operations/systemd-units.md](operations/systemd-units.md) → [examples/finish-hook.md](examples/finish-hook.md) |
| Identity, permission or trust change | [security/threat-model.md](security/threat-model.md) → [architecture/repository-layout.md](architecture/repository-layout.md) → [protocol/enrollment-client.md](protocol/enrollment-client.md) *(conditional: agent.gateway)* |
| Secret or masking change | [security/masking.md](security/masking.md) → [standards/probe-traps.md](standards/probe-traps.md) §Processes |
| Style, lint or scanner change | [standards/coding-style.md](standards/coding-style.md) → [development/safety-scanner.md](development/safety-scanner.md) → [operations/ci.md](operations/ci.md) |
| A write to a host, or installing on one | Stop: [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Out of scope, then ask the owner |

Generated with altek-context v{{KIT_VERSION}} on {{GENERATED_DATE}}

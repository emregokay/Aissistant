# MANIFEST — agent template

Single source of file mapping and conditionality (format: META_RULES §9). Assembly = flat copy into `ai-context/` ([../../ORCHESTRATOR.md](../../ORCHESTRATOR.md) §Assembly); there are no profiles. Rows are in generated INDEX reading order; heading rows mark INDEX groups. `Condition` uses [../../DISCOVERY.md](../../DISCOVERY.md) keys; `always` = unconditional. A conditional doc with a false condition is skipped entirely and leaves no INDEX gap.

| Generated path | Template source | Profile | Condition |
|---|---|---|---|
| **— Meta —** | | | |
| INDEX.md | INDEX.md | — | always |
| PROJECT_MAP.md | PROJECT_MAP.md | — | always |
| MAINTENANCE_NOTES.md | MAINTENANCE_NOTES.md | — | always |
| **— Architecture —** | | | |
| architecture/pull-model.md | architecture/pull-model.md | — | always |
| architecture/repository-layout.md | architecture/repository-layout.md | — | always |
| architecture/exit-truth.md | architecture/exit-truth.md | — | agent.systemd |
| **— Script standards —** | | | |
| standards/script-standard.md | standards/script-standard.md | — | always |
| standards/output-contract.md | standards/output-contract.md | — | always |
| standards/parameters.md | standards/parameters.md | — | always |
| standards/probe-traps.md | standards/probe-traps.md | — | always |
| standards/shell-traps.md | standards/shell-traps.md | — | always |
| standards/coding-style.md | standards/coding-style.md | — | always |
| **— Probe families —** | | | |
| probes/deploy-gates.md | probes/deploy-gates.md | — | agent.deploy_gates |
| probes/database-probes.md | probes/database-probes.md | — | agent.db_probes |
| probes/security-probes.md | probes/security-probes.md | — | agent.security_probes |
| **— Catalog —** | | | |
| catalog/script-catalog.md | catalog/script-catalog.md | — | agent.manifest |
| catalog/manifest-signing.md | catalog/manifest-signing.md | — | agent.manifest |
| **— Gateway contract —** | | | |
| protocol/enrollment-client.md | protocol/enrollment-client.md | — | agent.gateway |
| protocol/poll-loop.md | protocol/poll-loop.md | — | agent.gateway |
| protocol/results-and-measurements.md | protocol/results-and-measurements.md | — | agent.gateway |
| **— Security —** | | | |
| security/threat-model.md | security/threat-model.md | — | always |
| security/masking.md | security/masking.md | — | always |
| **— Operations —** | | | |
| operations/systemd-units.md | operations/systemd-units.md | — | agent.systemd |
| operations/ci.md | operations/ci.md | — | always |
| **— Development —** | | | |
| development/ai-rules.md | development/ai-rules.md | — | always |
| development/feature-checklist.md | development/feature-checklist.md | — | always |
| development/testing.md | development/testing.md | — | always |
| development/safety-scanner.md | development/safety-scanner.md | — | always |
| **— Examples —** | | | |
| examples/probe-skeleton.md | examples/probe-skeleton.md | — | always |
| examples/probe-test-harness.md | examples/probe-test-harness.md | — | always |
| examples/safety-scanner.md | examples/safety-scanner.md | — | always |
| examples/finish-hook.md | examples/finish-hook.md | — | agent.systemd |
| examples/manifest-build-and-sign.md | examples/manifest-build-and-sign.md | — | agent.manifest |
| examples/poll-step.md | examples/poll-step.md | — | agent.gateway |

## Notes

- `README.md` and this file are kit documentation, never emitted.
- No overlay applies to this tree. The `ops-platform` family's `domain/agent-protocol.md` and `domain/scripts-and-command-policy.md` are the backend's half and go to the backend's tree: a generated doc here names them in a code span and restates nothing they own. In `context.stamp.json`, `family`, `lane` and `look` are absent.
- Block conditions inside docs use `agent.runner`, `agent.gateway`, `agent.manifest`, `agent.systemd`, `agent.deploy_gates`, `agent.db_probes`, `agent.security_probes` and `ops.ci`.
- A link to a pruned doc becomes a code span at assembly ([../../ORCHESTRATOR.md](../../ORCHESTRATOR.md) §Assembly), so an always-emitted doc may link a conditional one.

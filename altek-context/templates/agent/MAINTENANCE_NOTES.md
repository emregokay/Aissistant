# Maintenance notes

How this context stays true to the code: what has actually run and where, what is out of scope, which change triggers which doc, and which drift is known.

HARD RULE: code changed → the affected `ai-context/` doc changes in the same task. "Docs later" is forbidden; `CLAUDE.md` / `AGENTS.md` carry this rule into every session.

## Proven, and how far

Evidence here is exact about where something ran. A container is not a host, and a stand-in is not a gateway. A row moves only when this repository has run it.

| Part | Evidence this rulebook starts from | This repository on a real host |
|---|---|---|
| Probes: script standard, output contract, traps | Probes of this shape ran on live hosts from an earlier tool, and the traps are what those hosts showed | — |
| The scanner, the stub harness | Ran against these rules' example probe | — |
<!-- IF:agent.deploy_gates -->
| The deploy-gates probe | Ran on live hosts from an earlier tool | — |
<!-- /IF -->
<!-- IF:agent.db_probes -->
| The database probe | Ran on live hosts from an earlier tool | — |
<!-- /IF -->
<!-- IF:agent.security_probes -->
| The security probes | Ran on live hosts from an earlier tool | — |
<!-- /IF -->
<!-- IF:agent.systemd -->
| The exit file, the hook, hardened units, timers | Measured on systemd 257 in a container, every ending | — |
<!-- /IF -->
<!-- IF:agent.manifest -->
| Manifest build, sign, verify | Ran in a container; validated against the schema | — |
| Each parameter regex under both engines | A rule; not run | — |
<!-- /IF -->
<!-- IF:agent.gateway -->
| Enrollment client, poll, envelope check, result | Ran in a container against a stand-in gateway; bodies validated against the schemas | — |
| Measurement mapping, the spool, restart recovery | Design only | — |
| The masker | Ran in a container on its fixture | — |
<!-- /IF -->
<!-- IF:agent.runner=rootless -->
| A runner under a user's own manager | The unit shape measured in a container, started from a hardened system unit; the verification before it is a design | — |
<!-- /IF -->
<!-- IF:agent.runner=root-owned -->
| The root-owned runner | The unit shape measured in a container; the runner program and its sudoers line are a design | — |
<!-- /IF -->

## Out of scope

Not specified by this rulebook. Agents MUST NOT design these on their own or assume they exist. Each needs the owner's decision first.

| Item | Why not here | Comes when |
|---|---|---|
| The runner's write path: a host write flag, an operator's signature, a policy floor | Nothing has proven them, and a write on a live host is the one mistake this design exists to prevent | A real host has run the read path, and a design has been proven on one |
| Installing on a real host: packages, order, approval, a first run | Each round against a real host is the owner's call | The owner asks |
| Go, or any compiled agent | A rewrite needs a proven behaviour to compare against, and a Bash agent has not yet run on a host | The read path has run and a measured reason exists |

`writeFlags` in a poll is `{}`, and a job of another `kind` is refused on the host.

## Sync triggers

| Change in code | Update in the same task |
|---|---|
| New top-level folder or tree | [PROJECT_MAP.md](PROJECT_MAP.md), [architecture/repository-layout.md](architecture/repository-layout.md), the scanner's tree list |
| New probe, key or parameter | [PROJECT_MAP.md](PROJECT_MAP.md) probes and keys; the catalog entry |
| An output key's meaning changed | `schema` raised, with its reader, in one commit |
| A probe lied on a host | [standards/probe-traps.md](standards/probe-traps.md) row, plus a regression test |
| A tool on a host's required list | [PROJECT_MAP.md](PROJECT_MAP.md) §What a host must have |
<!-- IF:agent.gateway -->
| `contracts/` refreshed | `contracts/SOURCE`; the suite; the client in the same commit if a test fails |
| New metric | `agent/metrics.tsv` and the backend's rule, together |
<!-- /IF -->
<!-- IF:agent.systemd -->
| New round or a changed cadence | `units/`, [PROJECT_MAP.md](PROJECT_MAP.md) §Timers, [operations/systemd-units.md](operations/systemd-units.md) |
| A host's systemd major version changed | Re-measure the table of [architecture/exit-truth.md](architecture/exit-truth.md) |
<!-- /IF -->
| New scanner pattern | A caught sample, in [development/safety-scanner.md](development/safety-scanner.md) if it is a new group |

<!-- GENERATOR: add project-specific rows. -->

The backend's half (routes, the ceremony's server side, how a manifest is imported, what an outcome means) lives in that repository, in `domain/agent-protocol.md` and `domain/scripts-and-command-policy.md`. A change there that moves a schema reaches here as a refreshed `contracts/`.

## Template docs not generated (reason, and when to add them)

<!-- GENERATOR: one row per MANIFEST row skipped by a false condition or by decision. -->

| Template row | Reason | Add when |
|---|---|---|
| `probes/database-probes.md` | `agent.db_probes` is false | A probe reads a database |

## Planned but absent

Decided "later" in the interview. Nothing below exists today. When one lands, generate its docs per the MANIFEST row and add them to [INDEX.md](INDEX.md) (renumber, no gaps).

<!-- GENERATOR: fill from the interview's "later" answers. -->

| Module | Status | What exists today | Docs to generate when it lands |
|---|---|---|---|
| … | later | … | … |

## Open drift (known defects — fix, never copy)

IDs are stable and never reused; a fixed item moves to the "resolved" line with its commit.

| ID | Defect | Owning doc |
|---|---|---|
| — | none open | — |

## History and doc hygiene

A live doc holds the current rule and state, never a dated "as built" narration. A slice's record, or the transcript of a first host run, goes to `history/<slice>.md`, outside the reading order and never a source of rules.

## Generator version

The INDEX footer and `context.stamp.json` record the kit version and the date that generated this tree. To upgrade, apply the kit changelog entries newer than that version doc by doc (non-destructively) and bump both. Never regenerate over hand-maintained content.

## Agent checklist (end of any structural task)

- [ ] Folder structure, probes, tools or units changed? → [PROJECT_MAP.md](PROJECT_MAP.md).
- [ ] Output or contract changed? → owning doc, the reader, `schema`.
- [ ] Something ran on a real host for the first time? → §Proven, and read its output line by line.
- [ ] New rule worth enforcing? → owning doc → [development/ai-rules.md](development/ai-rules.md) → [development/feature-checklist.md](development/feature-checklist.md) → INDEX Rules summary (top 10 only) → `CLAUDE.md` and `AGENTS.md` together.
- [ ] INDEX still valid (numbering, routing table, Rules summary)?

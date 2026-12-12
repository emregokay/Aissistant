# Host agent template (kit documentation — never emitted)

Template tree the orchestrator uses to generate a project-specific `ai-context/` rulebook for a **host-side pull agent** repository, in **Bash**: read-only probes in a signed catalog, the exit truth of a job, and the client of a gateway's contract. This README documents the kit; it is never copied into a generated repo.

## What stands behind it

The kit's porting gate ([../../SYNC.md](../../SYNC.md)) asks for a failure, a measurement or a shipped result behind every rule. So each part of this tree says how far it has been proven, and a generated repo starts with that table in `MAINTENANCE_NOTES.md`.

| Part | Evidence |
|---|---|
| Script standard, output contract, probe and shell traps, parameters, masking's never-collect list, the safety scanner, the stub harness | Sixteen probes of a desktop operations console, sent to live servers, with the failures those servers showed |
| Deploy-gates, database and security probe docs | The same console's probes |
| Exit file table, hook rules, unit hardening, timers, `tmpfiles.d` | Measured on 2026-11-04 on systemd 257 (Debian 13), in a local container with systemd as PID 1. The measurement corrected the source: a hook reading `$SYSTEMD_UNIT` writes nothing, `%N` is not expanded in a transient property, `+` is needed once a job has `User=` or a sandbox, `RemainAfterExit=yes` withholds the exit file on success, and a collected unit reads `Result=success` |
| Manifest build, signing, verification | Run in the same container on OpenSSL 3.5.7, output validated against the platform's exported schema |
| Enrollment client, poll step, envelope check, result body | Run in the same container against a stand-in gateway, bodies validated against the exported schemas. **No real gateway, no real host.** Marked in each doc |
| Measurement mapping, spool, restart recovery, parameter regexes under both engines, the runner program that verifies before it starts a unit | A design written against the contract. Marked as not run |

Examples are generated from files that were actually run. `shellcheck` was not available when they were written, so the first CI run is their first lint.

## Out of scope

Not in this template, and stated in the generated `MAINTENANCE_NOTES.md`, so nobody assumes it:

- **The runner's write path:** the host write flag, the operator's signature, the policy floor.
- **Installing on a real host.**
- **Go**, or any compiled agent.

All three wait for a real host-side runner to have run. The backend's half of the contract is already in the catalog, and this tree restates nothing it owns: [../../catalog/families/ops-platform/agent-protocol.md](../../catalog/families/ops-platform/agent-protocol.md), [../../catalog/families/ops-platform/scripts-and-command-policy.md](../../catalog/families/ops-platform/scripts-and-command-policy.md). The wire shapes are the backend's exported JSON Schemas, which a generated repo copies into `contracts/`.

## What the tree covers

- **Meta:** `INDEX.md`, `PROJECT_MAP.md`, `MAINTENANCE_NOTES.md`.
- **Architecture:** the pull model, the repository and host layout, exit truth.
- **Standards:** the script standard, the output contract, parameters, probe traps, shell traps, coding style.
- **Probe families:** deploy gates, database probes, security probes, each by condition.
- **Catalog:** the script catalog and manifest signing, as a producer sees them.
- **Protocol:** enrollment client, poll loop, results and measurements.
- **Security:** threat model, masking.
- **Operations:** systemd units, CI.
- **Development:** agent rules, feature checklist, testing, the safety scanner.
- **Examples:** a probe, the harness, the scanner, the hook, the manifest, one poll step.

## Mechanics

- **Assembly:** a flat copy per [MANIFEST.md](MANIFEST.md); no profiles, no overlays. [INDEX.md](INDEX.md) and [PROJECT_MAP.md](PROJECT_MAP.md) are the generated-INDEX and fill-in map templates.
- **Conditions:** file-level `agent.gateway`, `agent.manifest`, `agent.systemd`, `agent.deploy_gates`, `agent.db_probes`, `agent.security_probes`; block-level adds `agent.runner` (`rootless` | `root-owned`) and `ops.ci`. Keys: [../../DISCOVERY.md](../../DISCOVERY.md); tokens: [../../PLACEHOLDERS.md](../../PLACEHOLDERS.md).
- **Interview:** [../../ORCHESTRATOR.md](../../ORCHESTRATOR.md) §Agent interview.

## Examples policy

Examples are copyable reference implementations, never a second home for a rule: agents copy a block and rename, and every value is owned by a standards doc. The code in `examples/` is what ran; change it by running it again.

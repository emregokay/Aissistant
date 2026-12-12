# Feature checklist (definition of done)

The boxes that make one change to {{PROJECT_NAME}} done. How to work: [development/ai-rules.md](development/ai-rules.md). Each box links the doc that owns its rule. A box marked *(if applicable)* is skipped only when it does not apply, and the change says so.

## A probe

- [ ] **One file:** nothing sourced, flat in `scripts/probe/`, a lower-case first character ([architecture/repository-layout.md](architecture/repository-layout.md)).
- [ ] **Head:** `READ-ONLY`, `set -euo pipefail`, `set -f`, `LC_ALL=C`, `LANG=C`, `SCHEMA_VERSION`, `SCRIPT_ID` ([standards/script-standard.md](standards/script-standard.md)).
- [ ] **Ceilings:** every external call under `limited` or `timeout`, with no call when `timeout` is absent.
- [ ] **Markers:** `result=begin` first, `result=end` last, `exit 0`, on every path, including a rejected argument ([standards/output-contract.md](standards/output-contract.md)).
- [ ] **Head keys:** `schema`, `script`, `collected_at_epoch`, `host.name`, `host.timeout_wrapper`.
- [ ] **Unmeasured:** every section prints `.status`, and `.reason` when not `ok`; no `0` for what was not read; a real zero has its comment.
- [ ] **Lists:** a ceiling, a count past it, a `truncated` key.
- [ ] **Parameters:** `key=value`, unknown refused, the value rule, `--` before a value ([standards/parameters.md](standards/parameters.md)).
- [ ] **Not collected:** no argv, environment, log line, or content of a file ([security/masking.md](security/masking.md)).
- [ ] **Values:** free text through `san`, in every parser branch; fallbacks captured before they are filled ([standards/shell-traps.md](standards/shell-traps.md)).
- [ ] **Traps:** each tool checked against [standards/probe-traps.md](standards/probe-traps.md).
- [ ] **Cadence:** the reading is in one round only; its cost fits that round.

## Tests

- [ ] **Scanner:** the file passes, comments included; a real false positive was reworded, or added to the quiet list with a reason ([development/safety-scanner.md](development/safety-scanner.md)).
- [ ] **Behaviour:** healthy, bare machine, no `timeout`, one tool failing, empty answer, truncated, rejected argument, hostile name ([development/testing.md](development/testing.md)).
- [ ] **Stubs** answer like the real tool, exit codes included.
- [ ] **A trap found on a host** has a regression test whose docstring says what it showed *(if applicable)*.
- [ ] **shellcheck** is clean; each suppression has its reason on the line above ([operations/ci.md](operations/ci.md)).

<!-- IF:agent.manifest -->
## Catalog

- [ ] **Entry:** key, kind `probe`, `privilege`, `writes: false`, `runtimeMaxSec` covering the sum of its ceilings, every parameter declared ([catalog/script-catalog.md](catalog/script-catalog.md)).
- [ ] **Regex** in the subset both engines read alike ([standards/parameters.md](standards/parameters.md)).
- [ ] **Manifest** is rebuilt at a higher version and validates; signing is the operator's step, named in the change ([catalog/manifest-signing.md](catalog/manifest-signing.md)).
<!-- /IF -->

<!-- IF:agent.gateway -->
## Client

- [ ] **Contract:** the `contracts/` copy is current, its source in `contracts/SOURCE`, and every body validates ([protocol/poll-loop.md](protocol/poll-loop.md)).
- [ ] **Envelope:** a new check adds a tampered case; nothing runs before all checks pass.
- [ ] **Failure paths:** `403`, exit 90, a timeout, a restart with a pending job, `409` after a retry.
- [ ] **Metric map:** a new key has its row and the backend has its rule; `null` and `reason` for a failed reading ([protocol/results-and-measurements.md](protocol/results-and-measurements.md)).
<!-- /IF -->

<!-- IF:agent.systemd -->
## Exit and units

- [ ] **Exit file:** every ending in the table is handled; run in a container with systemd when the shape changed ([architecture/exit-truth.md](architecture/exit-truth.md)).
- [ ] **Units:** the hardening stays; `systemd-analyze verify` passes; a new round has its cadence and timer ([operations/systemd-units.md](operations/systemd-units.md)).
<!-- /IF -->

## Docs and truth

- [ ] [PROJECT_MAP.md](PROJECT_MAP.md) lists the new file, key or tool.
- [ ] A changed output key raises `schema`, with its reader in the same change.
- [ ] A new rule went through the owning doc, [development/ai-rules.md](development/ai-rules.md) and this file.
- [ ] A claim of having run on a host is in [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Proven, and only then.
- [ ] No host name, address, customer, person or secret anywhere in the diff, in a comment or a fixture.

# MAINTENANCE — keeping generated context in sync

Core principle: **code changed → context changes if affected, in the same task turn.**
"Docs later" debt is forbidden; the generated `CLAUDE.md`/`AGENTS.md` digest carries
this rule into every repo. There is no automatic update — these triggers are the
mechanism.

The generated `MAINTENANCE_NOTES.md` (backend, frontend and agent templates) is the per-repo copy of
the triggers below, extended with project-specific rows, the template docs deliberately not
generated, the modules planned but absent and the open drift list.

## Triggers

### Always review

- New top-level folder or important new file → `PROJECT_MAP.md` tree.
- PROJECT_MAP tree drifted from reality → fix in the same turn.

### Medium update (edit the owning doc)

- New endpoint, query param, or envelope field → API/response/pagination standards.
- New model/enum/migration convention → database docs; catalog counts re-counted.
- New component, widget, layout pattern, or design token → component-system /
  widget-catalog / design-tokens (frontend).
- New permission, rate-limit tier, job, queue, WS channel, integration → the owning
  security/jobs/queues/infrastructure/integrations doc.
- New env key or config registry entry → configuration doc + `.env.example`.
- **unity:** new package / asmdef / scene / netcode or UI-system change → `PROJECT_MAP.md`
  asmdef map, `standards/assemblies.md`, `architecture/scene-flow.md`, the multiplayer
  or `standards/ui.md` owner; new SO catalog type → `standards/scriptable-object-data.md`.
- **dotnet:** new hosted service / options type / channel / endpoint / gRPC method →
  `standards/hosting-and-lifecycle.md`, `standards/configuration-and-options.md`,
  `standards/concurrency-and-channels.md` (engine), `standards/endpoints-and-validation.md`
  + `standards/openapi.md` (service), `standards/grpc.md`; new `Result` code → the
  owning domain doc's code catalog.
- **lowlevel:** new peripheral driver / task / ISR / protocol / venue adapter / risk
  rule / latency budget change → `architecture/firmware-architecture.md` or
  `architecture/trading-architecture.md`, the owning standards doc, and the budget
  table (`standards/timing-and-latency-budgets.md` or
  `standards/latency-budget-and-measurement.md`); new toolchain or flag →
  `build/*.md` + `examples/tooling-configs.md`.

- **mobile:** new feature module / route / DTO / provider or cubit / `App*` widget / storage key /
  permission / analytics event / flavor → `PROJECT_MAP.md`, `architecture/navigation-and-deep-links.md`,
  `standards/models-and-serialization.md`, `architecture/state-management.md`,
  `standards/component-system.md`, `standards/local-storage-and-offline.md`,
  `standards/platform-integration.md`, `standards/analytics-and-consent.md`,
  `operations/build-flavors-and-environments.md`; new plugin or Flutter upgrade →
  `PROJECT_MAP.md` stack table + `operations/platform-config.md`.

- **agent:** new probe, output key, parameter, round or required tool → `PROJECT_MAP.md`,
  `standards/output-contract.md` (`schema` raised with its reader), `catalog/script-catalog.md`,
  `operations/systemd-units.md`; a probe that lied on a host → `standards/probe-traps.md` + a regression
  test; `contracts/` refreshed → the client, in the same commit; a first run on a real host →
  `MAINTENANCE_NOTES.md` §Proven.

### Major update

- Layer or architecture refactor → architecture docs + INDEX reorder/renumber.
- A doc becomes obsolete → delete it AND its INDEX row (renumber; no gaps), and
  update the task-routing table.
- Design-style change (frontend) → regenerate `standards/design-language.md` from the
  new style spec; update the CLAUDE.md visual-language line.
- A "later" module from the interview lands (queues, uploads, realtime…) → generate
  its conditional doc(s) per the template MANIFEST row.
- The project's family, lane or look changes → its overlay docs and `context.stamp.json`.

## Propagation

Every rule change follows META_RULES §6: normative doc → ai-rules → feature-checklist
→ INDEX Rules summary (top-10 only) → CLAUDE.md/AGENTS.md digest (top-10 only).
CLAUDE.md and AGENTS.md are always updated together (byte-identical).

## Monorepo

Each package maintains its own `ai-context/`; the root router `CLAUDE.md` only changes
when packages are added/removed. Cross-package contract changes (API envelope, DTO
shapes) update BOTH packages' docs in the same turn; in a polyglot repo they update the one root
`ai-context/contracts.md`, which the package docs link ([ORCHESTRATOR.md](ORCHESTRATOR.md) §Fullstack).

## Kit edits

- Code in a core module doc or a lane example changed: `tool/lab/run-backend.sh` or `tool/lab/run-frontend.sh` before it ships. A new code path gets a check there in the same change.

After any change under `templates/`, `catalog/` or to a root file, run `tool/selfcheck.sh` and `tool/assemble.py --self-test` ([VALIDATION.md](VALIDATION.md)
§Kit self-checks) and fix every FAIL before committing. A rule of the backend goes in the Nest docs: the Express variant is frozen.

## Project to kit

What a project learned moves up through [SYNC.md](SYNC.md): `tool/harvest.sh` lists each project with the docs changed since its last harvest.
Harvest before generating a new project, after a design audit or a slice that taught something, and when a new family or lane appears.

## Kit upgrades

Generated repos record their kit version in the INDEX footer and `ai-context/context.stamp.json`. To upgrade a repo to a
newer kit: read [CHANGELOG.md](CHANGELOG.md) entries since that version, apply the
relevant deltas doc-by-doc (non-destructively), and bump both. A repo without a stamp gets one at its first upgrade.

## Agent checklist (end of any structural task)

- [ ] Did folder structure or entry points change? → PROJECT_MAP.
- [ ] Did a contract change (API shape, DTO, token, permission, channel)? → owning doc.
- [ ] New rule worth enforcing? → propagation chain (META_RULES §6).
- [ ] INDEX still valid (numbering, routing table, Rules summary)?

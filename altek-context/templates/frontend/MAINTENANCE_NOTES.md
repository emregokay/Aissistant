# Maintenance notes

How this context stays true to the code: which change triggers which doc, which template
docs were deliberately not generated, which modules are planned but absent, and which drift
is known. Product decisions behind them live in the repo's decision log.

HARD RULE: code changed → the affected `ai-context/` doc changes in the same task. "Docs
later" is forbidden; `CLAUDE.md` / `AGENTS.md` carry this rule into every session.

## Sync triggers

| Change in code | Update in the same task |
|---|---|
| New top-level folder, entry file, script or env variable | [PROJECT_MAP.md](PROJECT_MAP.md) (+ `.env.example`) |
| New screen or route | the nav config + [standards/routing-and-navigation.md](standards/routing-and-navigation.md) route table |
<!-- IF:auth.enabled -->
| New permission key or role (backend catalog) | regenerate API types, the nav config, [standards/auth-and-security.md](standards/auth-and-security.md) |
<!-- /IF -->
| Backend route, DTO or error code change | regenerate API types + [standards/types-dtos-and-codegen.md](standards/types-dtos-and-codegen.md) + the owning feature `api.ts` |
| New component, widget or layout pattern | [standards/component-system.md](standards/component-system.md) / [standards/widget-catalog.md](standards/widget-catalog.md) |
| New token or style-pack slot value | [standards/design-tokens.md](standards/design-tokens.md) / [standards/design-language.md](standards/design-language.md) |
<!-- IF:frontend.ui_kit -->
| UI kit version bump | [PROJECT_MAP.md](PROJECT_MAP.md) stack row, [standards/design-language.md](standards/design-language.md) values, regenerated surface file, then a cold dev-server start ([standards/ui-kit-consumption.md](standards/ui-kit-consumption.md)) |
<!-- /IF -->
<!-- IF:i18n.multi -->
| New locale or message namespace | [standards/i18n.md](standards/i18n.md) |
<!-- /IF -->

<!-- GENERATOR: add project-specific rows (mirrored registries, label modules, lead enums). -->

Cross-package contracts — envelope, error codes, permission keys, session cookie, CSRF
header, field limits — change in the backend's docs AND here in the same task.

## Template docs not generated (reason, and when to add them)

<!-- GENERATOR: one row per MANIFEST row skipped by a false condition or by decision. -->

| Template row | Reason | Add when |
|---|---|---|
| `standards/realtime.md` | `modules.realtime` is false — screens poll | a live channel lands |

## Planned but absent

<!-- GENERATOR: fill from the interview's "later" answers. -->

| Module | Status | Frontend impact when it lands |
|---|---|---|
| … | later | … |

## Open decisions

A question the owner left open. Until it is answered the "Until then" column is the rule; the answer moves the row out and changes the owning doc in the same task.

<!-- GENERATOR: one row per question the interview left open; with none, keep the "none open" row. -->

| ID | Question | Until then | Owning doc |
|---|---|---|---|
| — | none open | — | — |

## Open drift (known defects — fix, never copy)

IDs are stable and never reused; a fixed item moves to the "resolved" line with its commit.

| ID | Defect | Owning doc |
|---|---|---|
| — | none open | — |

## Accepted, not drift (never precedent)

A lazy chunk over the 100KB budget on purpose, paid for only by the screen that loads it
([standards/performance-budgets.md](standards/performance-budgets.md)). Chunk = its `dist/.vite/manifest.json` key
(a lazy entry's source path) — the same key as its `accepted` entry in `.size-limit.js`.

<!-- GENERATOR: fill from discovery — one row per lazy chunk over budget on purpose; with none, keep the "none accepted" row. -->

| Chunk | Size gz | Loads when | Decision |
|---|---|---|---|
| — | — | — | none accepted |

## History and doc hygiene

A live doc holds the current rule and state, never a dated "as built" narration or a walk's findings: dated narration made live docs contradict each other. A slice's record goes to `history/<slice>.md`, outside the reading order and never a source of rules; a deviation is written into the owning doc's rule. `npm run check:ai-context` fails on an unresolved token or IF marker, an INDEX row without its file or a file without its row, a broken link, or a doc over its cap (200 lines; INDEX 200; PROJECT_MAP 180; examples 320).

## Generator version

The INDEX footer and `context.stamp.json` record the kit version and the date that generated this tree. To upgrade,
apply the kit changelog entries newer than that version doc by doc (non-destructively) and
bump both. Never regenerate over hand-maintained content.

## Agent checklist (end of any structural task)

- [ ] Folder structure, entry points, scripts or env changed? → [PROJECT_MAP.md](PROJECT_MAP.md).
- [ ] Contract changed (route, DTO, field limit, permission, error code)? → owning doc + regenerated types.
- [ ] A "later" module landed or a template row was skipped? → the tables above.
- [ ] New rule worth enforcing? → owning doc → [development/dev-workflow.md](development/dev-workflow.md) PR gate →
      INDEX Rules summary (top 10 only) → `CLAUDE.md` and `AGENTS.md` together.
- [ ] INDEX still valid (numbering, routing table, Rules summary)?

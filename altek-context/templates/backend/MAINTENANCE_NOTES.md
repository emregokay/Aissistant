# Maintenance notes

How this context stays true to the code: which change triggers which doc, which template
docs were deliberately not generated, which modules are planned but absent, and which drift
is known. Product decisions behind them live in the repo's decision log.

HARD RULE: code changed → the affected `ai-context/` doc changes in the same task. "Docs
later" is forbidden; `CLAUDE.md` / `AGENTS.md` carry this rule into every session.

## Sync triggers

| Change in code | Update in the same task |
|---|---|
| New top-level folder, module folder or entry file | [PROJECT_MAP.md](PROJECT_MAP.md) tree + domain map |
| New route, query param, DTO field or envelope field | owning standard doc + OpenAPI export; consuming frontends regenerate their types |
| New model, enum or migration | [database/orm-models.md](database/orm-models.md) (re-count) + the migration list in [database/migrations.md](database/migrations.md) |
| New permission key or role change | [security/rbac.md](security/rbac.md) + seed + the frontend's navigation guard |
| New rate-limit budget | [security/rate-limit.md](security/rate-limit.md) budget table |
| New error code | [standards/error-handling.md](standards/error-handling.md) vocabulary table |
| New env key or runtime config key | [standards/configuration-and-env.md](standards/configuration-and-env.md) + `.env.example` |
<!-- IF:modules.jobs -->
| New scheduled job or outbox topic | [jobs/background-jobs.md](jobs/background-jobs.md) + [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) |
<!-- /IF -->
<!-- IF:modules.integrations -->
| New outbound integration | new `integrations/<name>.md` + catalog row in [integrations/README.md](integrations/README.md) |
<!-- /IF -->
<!-- IF:auth.admin_surface -->
| New audit action | [security/audit-and-reauth.md](security/audit-and-reauth.md) action catalog |
<!-- /IF -->
<!-- IF:modules.ops -->
| New host, agent or catalog contract | the owning `domain/*.md` doc, the exported contracts and their golden fixtures |
<!-- /IF -->
| New script or backup setting | [operations/scripts.md](operations/scripts.md) / [operations/backups.md](operations/backups.md) |
| Seed data or bootstrap change | [operations/scripts.md](operations/scripts.md) §Seed |

<!-- GENERATOR: add project-specific rows (domain registries, cache tags, market rules). -->

Cross-package contracts — envelope, DTOs, error codes, permission keys, session cookie,
CSRF header — change in BOTH this package's docs and the consuming package's `ai-context/`
in the same task.

## Template docs not generated (reason, and when to add them)

<!-- GENERATOR: one row per MANIFEST row skipped by a false condition or by decision. -->

| Template row | Reason | Add when |
|---|---|---|
| `queues/workers.md` | `modules.queues` is false — outbox + cron posture | a measured queue trigger fires |

## Planned but absent modules

Decided "later" in the interview or the decision log. Nothing below exists in code today;
agents MUST NOT assume it does. When one lands, generate its docs per the MANIFEST row and
add them to [INDEX.md](INDEX.md) (renumber, no gaps).

<!-- GENERATOR: fill from the interview's "later" answers. -->

| Module | Status | What exists today | Docs to generate when it lands |
|---|---|---|---|
| … | later | … | … |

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

## History and doc hygiene

A live doc holds the current rule and state, never a dated "as built" narration, measurement or walk: dated narration made live docs contradict each other. A slice's record goes to `history/<slice>.md`, outside the reading order and never a source of rules; a deviation is written into the owning doc's rule. `npm run check:ai-context` fails on an unresolved token or IF marker, an INDEX row without its file or a file without its row, a broken link, or a doc over its cap (200 lines; INDEX 200; PROJECT_MAP 180; examples 320).

## Generator version

The INDEX footer and `context.stamp.json` record the kit version and the date that generated this tree. To upgrade,
apply the kit changelog entries newer than that version doc by doc (non-destructively) and
bump both. Never regenerate over hand-maintained content.

## Agent checklist (end of any structural task)

- [ ] Folder structure, entry points, scripts or env changed? → [PROJECT_MAP.md](PROJECT_MAP.md).
- [ ] Contract changed (route, DTO, error code, permission, topic)? → owning doc + OpenAPI export.
- [ ] A "later" module landed or a template row was skipped? → the tables above.
- [ ] New rule worth enforcing? → owning doc → [development/ai-rules.md](development/ai-rules.md) →
      [development/feature-checklist.md](development/feature-checklist.md) → INDEX Rules summary (top 10 only) →
      `CLAUDE.md` and `AGENTS.md` together.
- [ ] INDEX still valid (numbering, routing table, Rules summary)?

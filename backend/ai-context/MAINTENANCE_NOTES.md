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
| New permission key or role change | `security/rbac.md` + seed + the frontend's navigation guard |
| New rate-limit budget | [security/rate-limit.md](security/rate-limit.md) budget table |
| New error code | [standards/error-handling.md](standards/error-handling.md) vocabulary table |
| New env key or runtime config key | [standards/configuration-and-env.md](standards/configuration-and-env.md) + `.env.example` |
| New script or backup setting | [operations/scripts.md](operations/scripts.md) / [operations/backups.md](operations/backups.md) |
| Seed data or bootstrap change | [operations/scripts.md](operations/scripts.md) §Seed |

| New syncable entity | `ai-context/contracts.md` sync table + the `sync` module + mobile `standards/local-storage-and-offline.md` |
| New category, status or enum value | `ai-context/contracts.md` enum table + both packages, same task |

Cross-package contracts — envelope, DTOs, error codes, permission keys, session cookie,
CSRF header — change in BOTH this package's docs and the consuming package's `ai-context/`
in the same task.

## Template docs not generated (reason, and when to add them)

| Template row | Reason | Add when |
|---|---|---|
| `architecture/express-mapping.md` | `backend.framework=express` is false | this tree moves framework |
| `architecture/process-roles.md` | `backend.multi_process` is false | the module lands |
| `architecture/multi-tenancy.md` | `modules.multi_tenancy` is false | the module lands |
| `architecture/module-manifest.md` | `backend.module_manifest` is false | the module lands |
| `architecture/extensibility.md` | `backend.module_manifest` is false | the module lands |
| `standards/i18n-api.md` | `i18n.multi` is false | the module lands |
| `backend/identity-and-context.md` | `backend.device_identity` is false | the module lands |
| `patterns/resource-pattern.md` | `backend.generic_crud` is false | the module lands |
| `patterns/approval-chain.md` | `backend.approvals` is false | the module lands |
| `patterns/public-lead-intake.md` | `frontend.lead_capture` is false | the module lands |
| `patterns/section-registry.md` | `frontend.cms` is false | the module lands |
| `patterns/feed-ingestion.md` | `backend.domain_pipeline` is false | the module lands |
| `database/period-close-and-integrity.md` | `backend.ledgers` is false | the module lands |
| `security/rbac.md` | `auth.rbac` is false | the module lands |
| `security/scoped-role-assignments.md` | `auth.scoped_roles` is false | the module lands |
| `security/step-up.md` | `auth.step_up_levels` is false | the module lands |
| `security/audit-and-reauth.md` | `auth.admin_surface` is false | the module lands |
| `security/audit-chain.md` | `auth.admin_surface` is false | the module lands |
| `security/internal-controls.md` | `auth.admin_surface` is false | the module lands |
| `security/data-classification.md` | `modules.data_classification or modules.secrets_ref` is false | the module lands |
| `security/consent-gates.md` | `modules.consent` is false | the module lands |
| `infrastructure/realtime.md` | `modules.realtime=ws` is false | the module lands |
| `infrastructure/file-storage.md` | `modules.uploads` is false | the module lands |
| `infrastructure/attachments.md` | `modules.uploads` is false | the module lands |
| `infrastructure/email.md` | `modules.email` is false | the module lands |
| `infrastructure/push.md` | `modules.push` is false | the module lands |
| `infrastructure/notifications.md` | `modules.notifications` is false | the module lands |
| `jobs/scheduler.md` | `modules.jobs` is false | the module lands |
| `jobs/background-jobs.md` | `modules.jobs` is false | the module lands |
| `queues/architecture.md` | `modules.jobs or modules.queues` is false | the module lands |
| `queues/workers.md` | `modules.queues` is false | the module lands |
| `integrations/README.md` | `any integrations.*` is false | the module lands |
| `integrations/outbound-client.md` | `modules.integrations or modules.payments` is false | the module lands |
| `integrations/webhooks-inbound.md` | `integrations.webhooks_inbound` is false | the module lands |
| `integrations/webhooks-outbound.md` | `integrations.webhooks_outbound` is false | the module lands |
| `integrations/payments.md` | `modules.payments` is false | the module lands |
| `integrations/site-revalidation.md` | `integrations.site_revalidation` is false | the module lands |
| `integrations/gitlab.md` | `integrations.gitlab` is false | the module lands |
| `integrations/hetzner-cloud.md` | `integrations.hetzner` is false | the module lands |
| `integrations/healthchecks.md` | `integrations.healthchecks` is false | the module lands |
| `integrations/llm-calls.md` | `integrations.llm` is false | the module lands |
| `integrations/engine-bridge.md` | `backend.engine_bridge` is false | the module lands |

## Planned but absent modules

Decided "later" in the interview or the decision log. Nothing below exists in code today;
agents MUST NOT assume it does. When one lands, generate its docs per the MANIFEST row and
add them to [INDEX.md](INDEX.md) (renumber, no gaps).

| Module | Status | What exists today | Docs to generate when it lands |
|---|---|---|---|
| Push notifications | later | nothing | `infrastructure/push.md` |
| Scheduled jobs (reminders, weekly rollover) | later | nothing | `jobs/scheduler.md` |
| File uploads (meal photos) | later | nothing | `infrastructure/file-storage.md`, `infrastructure/attachments.md` |
| Language-model calls (meal photo → protein estimate) | later | nothing | `integrations/llm-calls.md` |

## Open decisions

A question the owner left open. Until it is answered the "Until then" column is the rule; the answer moves the row out and changes the owning doc in the same task.

| ID | Question | Until then | Owning doc |
|---|---|---|---|
| D2 | Deploy target (host, domain) | local only (Docker PostgreSQL + Redis) | `environments/prod.md` |
| D3 | Deep-link domain | deep links off; `planlayici.example.com` is a placeholder | mobile `operations/build-flavors-and-environments.md` |

## Open drift (known defects — fix, never copy)

IDs are stable and never reused; a fixed item moves to the "resolved" line with its commit.

| ID | Defect | Owning doc |
|---|---|---|
| DR1 | `RateLimitGuard` runs only the address-keyed `base`, `auth` and `login` budgets: no per-user stage, no other tier | [security/rate-limit.md](security/rate-limit.md) |
| DR2 | `AuditInterceptor` is a no-op stand-in: no audit records yet | `security/audit-chain.md` (not generated; audit chain is off) |
| DR4 | Outbox has a writer only, no relay | [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) |
| DR5 | Soft-deleted syncable rows are never purged: the retention sweep needs the scheduler (planned) | [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md) |
| DR6 | `UserSettings` exists (seeded with the sheet's targets) but `PATCH /me/settings` is not built; the mobile app cannot read or change targets yet | root `ai-context/contracts.md` |

Resolved: DR3 (2026-12-12, commit pending) — `IdentityStub` replaced by the `identity` module: `SessionService`, `AuthorizationService` and `SecurityEventsService` bind the three ports ([security/auth.md](security/auth.md)).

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

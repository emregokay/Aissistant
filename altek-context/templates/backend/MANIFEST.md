# MANIFEST — backend template

Single source of file mapping and conditionality (format: META_RULES §9). Rows are in
generated INDEX reading order; heading rows mark INDEX groups. `Condition` uses the
key vocabulary from [../../DISCOVERY.md](../../DISCOVERY.md); `always` = unconditional.
Conditional docs with a false condition are skipped entirely and never leave INDEX gaps.

| Generated path | Template source | Profile | Condition |
|---|---|---|---|
| **— Meta —** | | | |
| INDEX.md | INDEX.md | — | always |
| PROJECT_MAP.md | PROJECT_MAP.md | — | not backend.framework=express |
| PROJECT_MAP.md | express/PROJECT_MAP.md | — | backend.framework=express |
| MAINTENANCE_NOTES.md | MAINTENANCE_NOTES.md | — | always |
| **— Architecture —** | | | |
| architecture/architecture.md | architecture/architecture.md | — | not backend.framework=express |
| architecture/architecture.md | express/architecture/architecture.md | — | backend.framework=express |
| architecture/nestjs-mapping.md | architecture/nestjs-mapping.md | — | not backend.framework=express |
| architecture/express-mapping.md | architecture/express-mapping.md | — | backend.framework=express |
| architecture/request-flow.md | architecture/request-flow.md | — | not backend.framework=express |
| architecture/request-flow.md | express/architecture/request-flow.md | — | backend.framework=express |
| architecture/folder-structure.md | architecture/folder-structure.md | — | not backend.framework=express |
| architecture/folder-structure.md | express/architecture/folder-structure.md | — | backend.framework=express |
| architecture/dependency-injection-and-singletons.md | architecture/dependency-injection-and-singletons.md | — | not backend.framework=express |
| architecture/dependency-injection-and-singletons.md | express/architecture/dependency-injection-and-singletons.md | — | backend.framework=express |
| architecture/domain-events-and-outbox.md | architecture/domain-events-and-outbox.md | — | always |
| architecture/process-roles.md | architecture/process-roles.md | — | backend.multi_process |
| architecture/multi-tenancy.md | architecture/multi-tenancy.md | — | modules.multi_tenancy |
| architecture/module-manifest.md | architecture/module-manifest.md | — | backend.module_manifest |
| architecture/extensibility.md | architecture/extensibility.md | — | backend.module_manifest |
| **— Standards —** | | | |
| standards/api-standards.md | standards/api-standards.md | — | always |
| standards/response-format.md | standards/response-format.md | — | always |
| standards/error-handling.md | standards/error-handling.md | — | always |
| standards/validation.md | standards/validation.md | — | always |
| standards/pagination.md | standards/pagination.md | — | always |
| standards/list-query-contract.md | standards/list-query-contract.md | — | always |
| standards/openapi.md | standards/openapi.md | — | not backend.framework=express |
| standards/openapi.md | express/standards/openapi.md | — | backend.framework=express |
| standards/idempotency.md | standards/idempotency.md | — | always |
| standards/configuration-and-env.md | standards/configuration-and-env.md | — | always |
| standards/status-vocabulary.md | standards/status-vocabulary.md | — | always |
| standards/external-clients.md | standards/external-clients.md | — | backend.external_clients |
| standards/i18n-api.md | standards/i18n-api.md | — | i18n.multi |
| **— Backend layers —** | | | |
| backend/routing-and-validation.md | backend/routing-and-validation.md | — | not backend.framework=express |
| backend/routing-and-validation.md | express/backend/routing-and-validation.md | — | backend.framework=express |
| backend/controllers.md | backend/controllers.md | — | not backend.framework=express |
| backend/controllers.md | express/backend/controllers.md | — | backend.framework=express |
| backend/services.md | backend/services.md | — | always |
| backend/repositories.md | backend/repositories.md | — | always |
| backend/mappers.md | backend/mappers.md | — | always |
| backend/middlewares.md | backend/middlewares.md | — | not backend.framework=express |
| backend/middlewares.md | express/backend/middlewares.md | — | backend.framework=express |
| backend/identity-and-context.md | backend/identity-and-context.md | — | backend.device_identity |
| **— Patterns —** | | | |
| patterns/resource-pattern.md | patterns/resource-pattern.md | — | backend.generic_crud |
| patterns/state-machines.md | patterns/state-machines.md | — | always |
| patterns/approval-chain.md | patterns/approval-chain.md | — | backend.approvals |
| patterns/public-lead-intake.md | patterns/public-lead-intake.md | — | frontend.lead_capture |
| patterns/section-registry.md | patterns/section-registry.md | — | frontend.cms |
| patterns/feed-ingestion.md | patterns/feed-ingestion.md | — | backend.domain_pipeline |
| **— Database —** | | | |
| database/data-access.md | database/data-access.md | — | always |
| database/orm-models.md | database/orm-models.md | — | always |
| database/transactions.md | database/transactions.md | — | always |
| database/migrations.md | database/migrations.md | — | always |
| database/indexing-and-performance.md | database/indexing-and-performance.md | — | always |
| database/soft-delete-and-retention.md | database/soft-delete-and-retention.md | — | always |
| database/roles-and-probes.md | database/roles-and-probes.md | — | always |
| database/period-close-and-integrity.md | database/period-close-and-integrity.md | — | backend.ledgers |
| **— Security —** | | | |
| security/auth.md | security/auth.md | — | auth.enabled |
| security/session-variants.md | security/session-variants.md | — | auth.enabled |
| security/csrf.md | security/csrf.md | — | auth.transport in (cookie, dual) |
| security/rbac.md | security/rbac.md | — | auth.rbac |
| security/scoped-role-assignments.md | security/scoped-role-assignments.md | — | auth.scoped_roles |
| security/step-up.md | security/step-up.md | — | auth.step_up_levels |
| security/rate-limit.md | security/rate-limit.md | — | always |
| security/http-security.md | security/http-security.md | — | always |
| security/account-flows.md | security/account-flows.md | — | auth.enabled |
| security/session-and-device-tracking.md | security/session-and-device-tracking.md | — | auth.enabled |
| security/audit-and-reauth.md | security/audit-and-reauth.md | — | auth.admin_surface |
| security/audit-chain.md | security/audit-chain.md | — | auth.admin_surface |
| security/internal-controls.md | security/internal-controls.md | — | auth.admin_surface |
| security/secrets-management.md | security/secrets-management.md | — | always |
| security/data-classification.md | security/data-classification.md | — | modules.data_classification or modules.secrets_ref |
| security/consent-gates.md | security/consent-gates.md | — | modules.consent |
| **— Observability —** | | | |
| logging/logger.md | logging/logger.md | — | always |
| logging/performance.md | logging/performance.md | — | always |
| logging/observability.md | logging/observability.md | — | always |
| **— Infrastructure —** | | | |
| infrastructure/cache.md | infrastructure/cache.md | — | always |
| infrastructure/realtime.md | infrastructure/realtime.md | — | modules.realtime=ws |
| infrastructure/realtime.md | infrastructure/realtime-sse.md | — | modules.realtime=sse |
| infrastructure/file-storage.md | infrastructure/file-storage.md | — | modules.uploads |
| infrastructure/attachments.md | infrastructure/attachments.md | — | modules.uploads |
| infrastructure/email.md | infrastructure/email.md | — | modules.email |
| infrastructure/push.md | infrastructure/push.md | — | modules.push |
| infrastructure/notifications.md | infrastructure/notifications.md | — | modules.notifications |
| **— Jobs & queues —** | | | |
| jobs/scheduler.md | jobs/scheduler.md | — | modules.jobs |
| jobs/background-jobs.md | jobs/background-jobs.md | — | modules.jobs |
| queues/architecture.md | queues/architecture.md | — | modules.jobs or modules.queues |
| queues/workers.md | queues/workers.md | — | modules.queues |
| **— Integrations —** | | | |
| integrations/README.md | integrations/README.md | — | any integrations.* |
| integrations/outbound-client.md | integrations/outbound-client.md | — | modules.integrations or modules.payments |
| integrations/webhooks-inbound.md | integrations/webhooks-inbound.md | — | integrations.webhooks_inbound |
| integrations/webhooks-outbound.md | integrations/webhooks-outbound.md | — | integrations.webhooks_outbound |
| integrations/payments.md | integrations/payments.md | — | modules.payments |
| integrations/site-revalidation.md | integrations/site-revalidation.md | — | integrations.site_revalidation |
| integrations/gitlab.md | integrations/gitlab.md | — | integrations.gitlab |
| integrations/hetzner-cloud.md | integrations/hetzner-cloud.md | — | integrations.hetzner |
| integrations/healthchecks.md | integrations/healthchecks.md | — | integrations.healthchecks |
| integrations/llm-calls.md | integrations/llm-calls.md | — | integrations.llm |
| integrations/engine-bridge.md | integrations/engine-bridge.md | — | backend.engine_bridge |
| integrations/&lt;provider&gt;.md | (skeleton in integrations/README.md) | — | one per integrations.&lt;provider&gt; |
| **— Environments & operations —** | | | |
| environments/dev.md | environments/dev.md | — | always |
| environments/prod.md | environments/prod.md | — | always |
| operations/docker.md | operations/docker.md | — | always |
| operations/ci-cd.md | operations/ci-cd.md | — | not ops.ci=gitlab |
| operations/ci-cd.md | operations/ci-cd-gitlab.md | — | ops.ci=gitlab |
| operations/health-and-shutdown.md | operations/health-and-shutdown.md | — | always |
| operations/scripts.md | operations/scripts.md | — | always |
| operations/backups.md | operations/backups.md | — | always |
| operations/security-operations.md | operations/security-operations.md | — | always |
| **— Development —** | | | |
| development/coding-style.md | development/coding-style.md | — | always |
| development/clean-code-and-structure.md | development/clean-code-and-structure.md | — | always |
| development/testing.md | development/testing.md | — | always |
| development/fence-tests.md | development/fence-tests.md | — | always |
| development/parallel-rounds.md | development/parallel-rounds.md | — | always |
| development/ai-rules.md | development/ai-rules.md | — | always |
| development/feature-checklist.md | development/feature-checklist.md | — | always |
| **— Examples —** | | | |
| examples/README.md | examples/README.md | — | always |
| examples/feature-example.md | examples/feature-example.md | — | not backend.framework=express |
| examples/feature-example.md | express/examples/feature-example.md | — | backend.framework=express |
| examples/core-modules/*.md | examples/core-modules/*.md | — | not backend.framework=express (README + 11 implementations) |
| examples/core-modules/*.md | examples/core-modules-express/*.md | — | backend.framework=express (README + 8 implementations) |

Notes:

- `architecture/architecture-styles.md` (template-only, with its twin `express/architecture/architecture-styles.md`) is read at init; the generated
  `architecture/architecture.md` records the chosen style and keeps only that style's
  mapping section. The styles file itself is NOT emitted.
- **NestJS on Fastify is the base.** `express/` and `examples/core-modules-express/` hold the Express variant, frozen at kit 3.7.0: new rules land in the Nest docs only. A doc without an Express twin gets the deltas of `architecture/express-mapping.md` while generating. Express is for an existing Express repo; a new project is Nest.
- Renames vs kit v1: `backend/routing-validation-and-joi.md` → `backend/routing-and-validation.md`.
  Deleted in v2 (absorbed): `environments/configs.md` → `standards/configuration-and-env.md`;
  `standards/formatters-and-normalization.md` → `standards/validation.md`;
  `infrastructure/jobs-and-queues.md` (router) → INDEX links jobs/queues directly.
- `templates/backend/README.md` is kit documentation — never emitted.
- `infrastructure/realtime.md`, `operations/ci-cd.md`, `examples/core-modules/*.md` and the ten docs of the Express variant each have two sources; one condition holds at generation. The Express set names three core-module files differently (`auth-and-csrf-middlewares.md`, `validate-middleware.md`, `idempotency-middleware.md`), so link to that set through its README.
- Family and lane overlays add rows beyond this table: `catalog/README.md` in the kit.

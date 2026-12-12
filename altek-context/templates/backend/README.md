# Backend template (kit documentation — never emitted)

Template tree consumed by the orchestrator to generate a project-specific `ai-context/`
rulebook for a new **TypeScript backend**. This README documents the kit itself; it is
never copied into a generated repo.

## Baseline stack

TypeScript strict · Node 26 LTS · NestJS 12 on Fastify 5 · Prisma on PostgreSQL 18 · Redis 7 · Zod v4 ·
Vitest + `app.inject()` + Testcontainers · argon2id (bcrypt documented as alternative) ·
pino (Winston alternative) · BullMQ for durable queues · OpenTelemetry + Sentry ·
Docker-first deploy (PM2-on-VM documented as alternative). Dev runs the SWC register, never `tsx`
([architecture/nestjs-mapping.md](architecture/nestjs-mapping.md)); prod runs compiled `dist/`.

Express 5 is a variant for existing Express repos, frozen at kit 3.7.0: `backend.framework=express` swaps in
`express/`, `examples/core-modules-express/` and [architecture/express-mapping.md](architecture/express-mapping.md).

## What the tree covers

- **Meta:** `INDEX.md` (ordered reading list, rules summary, task routing) and
  `PROJECT_MAP.md` (fill-in repo skeleton: layout, aliases, entry points, domain map).
- **Architecture / standards / layers / database:** request flow, response envelope,
  errors, Zod validation, pagination, OpenAPI, idempotency, thin controllers, services,
  repositories, mappers, transactions, migrations.
- **Security / observability / infrastructure / operations:** dual-transport auth, CSRF,
  RBAC, rate limits, logging, cache, realtime, jobs, queues, Docker, CI, health.
- **Development discipline + examples:** coding style, testing, AI rules, feature
  checklist, one end-to-end feature walkthrough.
- **Operations and maintenance:** backups, security operations runbook, and
  `MAINTENANCE_NOTES.md` — the per-repo sync-trigger list with the docs deliberately not
  generated and the modules planned but absent.

## Mechanics

- **Conditionality** is file-level in [MANIFEST.md](MANIFEST.md) — the single source of
  file mapping and inclusion conditions. Block-level conditionality inside otherwise
  unconditional files uses `<!-- IF:key --> … <!-- /IF -->` markers.
- **Placeholders** are UPPER_SNAKE `{{…}}` tokens registered in
  [../../PLACEHOLDERS.md](../../PLACEHOLDERS.md); generation is done only when no raw
  token or IF marker survives in the output.
- **Architecture style** is selected at init from `architecture/architecture-styles.md`
  (template-only, never emitted); the generated `architecture/architecture.md` records
  the chosen style and keeps only that style's mapping section.
- **`examples/core-modules/`** are canonical reference implementations on NestJS + Fastify (errors/response,
  validate, db client + tx, config, logger, cache, auth + CSRF, idempotency, route contract and entry). Both session models
  live in one file behind `auth.session_model`. Generation copies them: agents adapt names, they do not
  invent alternate implementations.
- **Two sources, one path:** `infrastructure/realtime.md` (WebSocket or SSE), `operations/ci-cd.md`
  (GitHub Actions or GitLab), and the Express variant's docs and core modules.

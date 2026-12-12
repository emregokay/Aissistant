# CI/CD

GitHub Actions pipeline: every push runs the full gate chain; `main` additionally builds
and deploys the release image. The image is built once and promoted — never rebuilt per
environment (`docker.md`).

## Pipeline stages

| # | Stage | Command | Gate |
|---|-------|---------|------|
| 1 | install | `npm ci` (cache keyed on `package-lock.json` via `actions/setup-node`) | lockfile in sync |
| 2 | lint | `npm run lint` | zero errors |
| 3 | typecheck | `npx tsc --noEmit` | strict mode clean |
| 4 | unit tests | `npm run test:unit` · `npm run check:update-defaults` | coverage thresholds (`../development/testing.md`); no update schema fills an absent key ([standards/validation.md](standards/validation.md)) |
| 5 | integration tests | `npm run test:integration` | real Postgres/Redis via Testcontainers or service containers |
| 6 | openapi check | `npm run openapi:gen && git diff --exit-code openapi/openapi.json` | committed spec matches code; route and response coverage pass (steps 3–4 of [standards/openapi.md](standards/openapi.md)) |
| 7 | audit | `npm audit --omit=dev --audit-level=high` + `osv-scanner` | no high/critical vulns |
| 8 | build image | `docker build -t "$REGISTRY/$APP:$GIT_SHA" .` | image builds |
| 9 | push | push SHA tag to registry | `main` only |

HARD RULE: every stage is a required status check in branch protection — a red gate
blocks merge, no admin bypass, no direct pushes to `main`.

Integration tests use the same Testcontainers global setup as local runs; when the runner
provides service containers instead, point `DATABASE_URL`/`REDIS_URL` at them — the test
code stays identical.

## Workflow conventions

```yaml
name: ci
on:
  pull_request:
  push:
    branches: [main]
concurrency:
  group: ci-PER_BRANCH        # build the group from the workflow name + git ref
  cancel-in-progress: true    # superseded pushes stop immediately
permissions:
  contents: read
```

- Build the `concurrency.group` from the workflow name and git ref using the Actions
  expression syntax so each branch has one live run.
- HARD RULE: third-party actions are pinned to full commit SHAs
  (`uses: actions/checkout@<40-char-sha> # v4`), never floating tags.
- Secrets come from repository/environment secrets; never appear in workflow files or
  logs. `GITHUB_TOKEN` gets least-privilege `permissions`.

## Deploy sequencing (main)

```bash
# 1. Migrate — one-shot job from the SAME release image, BEFORE any rollout
docker run --rm --env-file "$PROD_ENV" "$REGISTRY/$APP:$GIT_SHA" npx prisma migrate deploy
# 2. Rollout — replace containers one at a time; traffic gated on GET /ready == 200
# 3. Verify — smoke check /ready + error-rate dashboards
```

- `prisma migrate deploy` is idempotent and lock-guarded — safe if re-run, but it runs as
  a single one-shot job, never inside app-container boot (replicas would race).
- Readiness-gated rollout: an instance that never reaches `/ready` is discarded and the
  rollout aborts (`health-and-shutdown.md`).
- **Rollback = redeploy the previous SHA tag.** No image rebuild, no migration revert.
- HARD RULE: migrations stay backward-compatible for one release (expand/contract —
  `../database/migrations.md`) so the previous image runs on the new schema.

## Branch protection summary

| Setting | Value |
|---------|-------|
| Required checks | all pipeline stages (1–7 minimum) |
| Direct pushes to `main` | forbidden |
| Force pushes / deletions | forbidden |
| Stale review dismissal | on |

## Anti-patterns

- Running migrations at container boot instead of the one-shot job.
- Rolling back by reverting a migration in prod — roll the image back instead.
- `npm install` in CI (use `npm ci`).
- Unpinned `@v4`-style tags on third-party actions.
- Skipping the openapi diff gate ("we'll regenerate later") — the spec is code.
- Deploying an image built from a dirty working tree — tag must equal a pushed commit SHA.

See also: [operations/docker.md](operations/docker.md), [operations/health-and-shutdown.md](operations/health-and-shutdown.md),
[database/migrations.md](database/migrations.md), [development/testing.md](development/testing.md),
[standards/openapi.md](standards/openapi.md), [environments/prod.md](environments/prod.md).

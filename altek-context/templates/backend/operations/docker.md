# Docker

Image conventions and the local compose stack. The image is the release artifact: built
once by CI (`ci-cd.md`), tagged with the git SHA, promoted unchanged through environments.

## Multi-stage Dockerfile

| Stage | Base | Job |
|-------|------|-----|
| `deps` | `node:{{NODE_VERSION}}-slim` | `npm ci` from the lockfile (cache-friendly layer) |
| `build` | from `deps` | `prisma generate` + `tsc` → `dist/` |
| `prod-deps` | from `deps` | `npm prune --omit=dev` + `prisma generate` |
| `runtime` | `node:{{NODE_VERSION}}-slim` | `dist/` + prod `node_modules` only, non-root |

```dockerfile
# syntax=docker/dockerfile:1
FROM node:{{NODE_VERSION}}-slim AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci

FROM deps AS build
COPY . .
RUN npx prisma generate && npm run build            # tsc → dist/

FROM deps AS prod-deps
RUN npm prune --omit=dev && npx prisma generate

FROM node:{{NODE_VERSION}}-slim AS runtime
ENV NODE_ENV=production
WORKDIR /app
COPY --from=prod-deps /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY --from=build /app/prisma ./prisma
COPY package.json ./
USER node
EXPOSE {{HTTP_PORT}}
HEALTHCHECK --interval=30s --timeout=3s --start-period=15s --retries=3 \
  CMD ["node","-e","fetch(`http://127.0.0.1:${process.env.PORT ?? {{HTTP_PORT}}}/health`).then(r=>process.exit(r.ok?0:1),()=>process.exit(1))"]
CMD ["node","dist/server.js"]
```

Rules baked into that file — keep them when editing:

- HARD RULE: exec-form `CMD ["node","dist/server.js"]` — shell form makes `sh` PID 1 and
  swallows SIGTERM, breaking graceful shutdown (`health-and-shutdown.md`).
- HARD RULE: `USER node` — the runtime stage never runs as root.
- HARD RULE: no secrets in any layer — no `COPY .env*`, no secret `ARG`/`ENV`. Runtime
  secrets arrive from the orchestrator/env file at `docker run` time only.
- `HEALTHCHECK` hits `/health` (liveness, dependency-free — `health-and-shutdown.md`); every role's env
  file sets `PORT`, so the one image probes each role's listener.
- Hardened alternative: `gcr.io/distroless/nodejs22-debian12` as the runtime base — no
  shell, smaller CVE surface; drop `HEALTHCHECK` and use orchestrator probes instead.
- Image tag = git SHA. `latest` is never deployed; rollback = previous SHA (`ci-cd.md`).

## .dockerignore

```
node_modules
dist
coverage
.git
.github
.env
.env.*
*.log
tests
compose.dev.yml
Dockerfile
.dockerignore
```

`.env` exclusion is a security control, not tidiness — verify it exists before adding any
`COPY . .` step.

## compose.dev.yml — local dependencies

Dev runs the API on the host (`../environments/dev.md`); compose provides
the dependencies. Fixed dev credentials are fine locally — never reuse them elsewhere.

```yaml
services:
  postgres:
    image: postgres:18-alpine
    environment: { POSTGRES_USER: postgres, POSTGRES_PASSWORD: postgres, POSTGRES_DB: {{DATABASE}} }
    ports: ["5432:5432"]
    volumes: [pgdata:/var/lib/postgresql]   # 18+: the parent folder, never .../data
    healthcheck: { test: ["CMD-SHELL", "pg_isready -U postgres"], interval: 5s, timeout: 3s, retries: 10 }
  redis:
    image: redis:7-alpine
    ports: ["6379:6379"]
  mailpit:
    image: axllent/mailpit
    ports: ["1025:1025", "8025:8025"]    # SMTP / web UI
volumes:
  pgdata:
```

From PostgreSQL 18 the image keeps its data in `/var/lib/postgresql/18/docker` and mounts the parent folder. Its entrypoint
refuses to start while anything is mounted at the old `/var/lib/postgresql/data`, even an empty volume, and refuses a
volume a 16 image wrote: dump and restore that data, or drop a dev volume and re-seed.

Optional app-in-container variant (matches the host workflow, useful for onboarding):

```yaml
  api:
    build: { context: ., target: deps }
    command: node --watch --conditions=development --import @swc-node/register/esm-register src/main.ts
    env_file: .env
    ports: ["{{HTTP_PORT}}:{{HTTP_PORT}}"]
    volumes: [".:/app", "/app/node_modules"]
    depends_on: { postgres: { condition: service_healthy } }
```

## One role per container

Same image, different env file — never separate images per role; `PROCESS_ROLE` selects it
(`../architecture/process-roles.md`):

| Container | `PROCESS_ROLE` | `PORT` | `stop_grace_period` |
|-----------|----------------|--------|---------------------|
| api | `api` | {{HTTP_PORT}} | 20s |
<!-- IF:backend.multi_process -->
| worker | `worker` | {{HTTP_PORT}} + 2, loopback probes only | `FORCE_EXIT_MS` + 5 s (e.g. 60s) |
<!-- /IF -->
<!-- IF:modules.realtime=ws -->
| ws | `ws` | {{WS_PORT}} | 20s |
<!-- /IF -->

Grace and `FORCE_EXIT_MS` per role: [operations/health-and-shutdown.md](operations/health-and-shutdown.md)
§Force-exit timer and grace period — per role.

## Anti-patterns

- `npm install` instead of `npm ci` in the image — non-reproducible builds.
- `COPY . .` before `npm ci` — busts the dependency cache layer on every source change.
- Shell-form `CMD node dist/server.js` — no signal delivery.
- Running `tsx`/`ts-node` in the runtime stage — prod executes compiled `dist/` only.
- Baking `.env` or `DATABASE_URL` into the image.
- Deploying `latest` or mutating a published tag.

See also: [operations/ci-cd.md](operations/ci-cd.md), [operations/health-and-shutdown.md](operations/health-and-shutdown.md),
<!-- IF:backend.multi_process -->
[architecture/process-roles.md](architecture/process-roles.md),
<!-- /IF -->
[environments/dev.md](environments/dev.md), [environments/prod.md](environments/prod.md).

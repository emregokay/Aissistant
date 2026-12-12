# Logging

One structured logger module (`#core/logging`). Winston is the default backing library;
pino is a documented alternative — both sit behind the same facade, so swapping libraries
must not touch a single call site. No raw `console.*` in app code. The only exceptions are
the env parser `src/config/env.ts` (it fails with `ENV_INVALID` before the logger exists,
[standards/configuration-and-env.md](standards/configuration-and-env.md)) and `src/instrument.ts`.

## Logger API

```ts
import { logger } from "#core/logging/index.js";

logger.info("ORDER_CREATED", { orderId }, ctx);
logger.warn("SLOW_OP", { op: "SERVICE:orders.list", durationMs: 812 }, ctx);
logger.error("OP_FAILED", { error: err.message }, ctx);
logger.debug("CACHE_MISS", { key }, ctx);
```

Signature: `info(tag: string, meta?: object, ctx?: RequestContext)` (same for warn/error/debug).

- First argument is an UPPER_SNAKE **event tag** — greppable, never an interpolated sentence. Structured detail goes in `meta`.
- `ctx` is the `RequestContext` (`#core/context`): `requestId`, `userId` (from `user.id`), `ip` are attached automatically. Every line also carries `service`, `version` (`GIT_SHA`), `environment` (`NODE_ENV`) and the process tags (`role`, which is `env.PROCESS_ROLE`, and `pid`; `bootId` where process boot identity is used). `userId` is the id only, never a name or e-mail. Call sites never type these.
- Code with no HTTP request (jobs, queue consumers) passes `systemContext(source, runId)` as `ctx`, never `undefined`, so the run's source and id land on the line in `requestId` ([backend/services.md](backend/services.md) › Services outside a request).
- When OpenTelemetry is active, every line is enriched with the active `traceId`/`spanId` — logs cross-link to traces with zero call-site code (`logging/observability.md`).

## Category child loggers

```ts
const authLog = logger.category("auth");
authLog.warn("LOGIN_FAIL_PASSWORD", { userId }, ctx);
```

- Categories come from a **known-categories set**: `http`, `db`, `cache`, `auth`, `security`, `jobs`, `cron`, `mail`, plus project-specific ones (e.g. `{{DOMAIN_A}}`). Unknown category → one-time warning, line logged without a category. Register new categories in the set.
- Categories can be muted per profile or at runtime — muting suppresses **info/debug only; warn/error always write in every category.**

## Transports

| Mode | Transport | Notes |
|---|---|---|
| Container (default deploy) | **JSON lines to stdout** | one JSON object per line; the platform (Docker/K8s) collects and ships them; no log files inside the container |
| PM2-on-VM (alternative) | Winston daily-rotate-file | `app.log` (uncategorized info/warn), `error.log` (all errors), one file pair per category; JSON lines, zipped archive, size/retention limits from runtime config |
| Dev | colored compact console | `key=value` meta; also the fallback if a file transport fails to load |

HARD RULE: containerized prod logs JSON to stdout only — rotating files belong to the PM2/VM mode.

## LOG_PROFILE presets

Boot env `LOG_PROFILE` selects a behavior preset (unknown value → `prod`):

| Setting | dev | stage | prod |
|---|---|---|---|
| level | debug | debug | info |
| active categories | all | all | restricted (noisy ones muted at info/debug) |
| per-category files (PM2 mode) | off | on | on |
| request done-line (2xx) | on | on | off |
| slow-op threshold (ms) | 1500 | 800 | 600 |
| pretty console output | on | off | off |

Precedence: **runtime config override > LOG_PROFILE preset > individual env vars**.

## Redaction

Any meta key containing a sensitive substring (case-insensitive) is replaced with `***REDACTED***`, recursively through nested objects/arrays: `password`, `token`, `secret`, `private_key`, `accesstoken`, `refreshtoken`, `authorization`, `cookie`, `set-cookie`, `csrf`, `session`, `apikey`, `client_secret`, plus project-specific keys (reauth tokens, session keys). Unserializable meta becomes `***UNSERIALIZABLE***`. This list (`REDACT_KEYS`) has a second consumer: Sentry's `beforeSend` scrub (`logging/observability.md`) — one list, never forked.

An error's message and stack pass the value patterns too, after they are formatted to text. A filter that masked only the message let a stack trace write a connection string to disk, and a parser library logged a whole `CREATE ROLE … PASSWORD` statement it could not parse.

## Request logger

- Assigns/echoes `x-request-id` on every request (this is the `requestId` in `RequestContext`).

HARD RULE: request and error lines carry `path` (the URL without its query string,
`request.url.split("?", 1)[0]`). Never log `request.url`, `request.query` or a request body.
A list search `q` ([standards/list-query-contract.md](standards/list-query-contract.md))
matches names, e-mails and phones. Redaction matches keys, not text inside a value. Logs
outlive an erasure request.

- The `onResponse` hook's behaviour is profile-driven:

| Case | Log | Condition |
|---|---|---|
| 5xx | `HTTP_5XX` error | always |
| 4xx | `HTTP_4XX` — warn for 401/403/429, debug for other 4xx | always; the level matrix belongs to [standards/error-handling.md](standards/error-handling.md) |
| slow request | `HTTP_SLOW` warn | `durationMs >= SLOW_REQUEST_MS`, every profile |
| 2xx happy path | `HTTP_DONE` info | dev/stage only (`requestDone=true`); prod is silent |

<!-- IF:backend.runtime_db_config -->
## Runtime hot reload

Logging config (level, active categories, retention, rotate sizes, profile flags) is runtime-tunable via `applyLoggerConfig({...})` — no restart. Pair with the config registry (`standards/configuration-and-env.md`): admin PATCH → publish over Redis to all processes → each applies locally; a periodic DB re-sync covers bus outages. A time-boxed "live debug" override (force debug + all categories until a deadline, then self-revert) is a useful incident tool.
<!-- /IF -->

<!-- IF:modules.realtime -->
## Optional: admin live log tail

Each log line can additionally be pushed to a bounded ring buffer and published over WebSocket for an admin "live logs" page. Stamp lines with `{ pid, bootId, seq }` for cross-process dedup. Transport details in `infrastructure/realtime.md`.
<!-- /IF -->

## Rules

1. Services log with `ctx`; mappers never log; controllers log minimally — the request logger already covers the HTTP line.
2. Never log PII, passwords, tokens, or Authorization headers — redaction is a backstop, not the primary control.
3. `logger.error` is reserved for the global error handler and genuine failures — 4xx/5xx level matrix in `standards/error-handling.md`.
4. Event tags are stable identifiers: renaming one breaks dashboards and alerts built on it.

## Anti-patterns

- ``logger.info(`user ${email} did X`)``: an interpolated sentence instead of tag + meta.
- An entity, a request body or a JSON blob as `meta`. Use ids and counts only.
- `url: request.url`, `query` or `body` in `meta`. Log `path` only.
- `console.` outside the two documented files.
- A service that logs an error it also throws ([standards/error-handling.md](standards/error-handling.md) rule 4).
- A new sensitive schema field added without its `REDACT_KEYS` entry in the same task.
- `winston.createLogger(` / `pino(` outside `src/core/logging/`. Use one facade, imported everywhere.

See also: [logging/performance.md](logging/performance.md) (timeAsync, slow-op thresholds),
[logging/observability.md](logging/observability.md) (OTel, metrics, Sentry),
[standards/error-handling.md](standards/error-handling.md),
[standards/configuration-and-env.md](standards/configuration-and-env.md),
<!-- IF:backend.multi_process -->
[architecture/process-roles.md](architecture/process-roles.md) (process tags, `bootId`),
<!-- /IF -->
[examples/core-modules/logger-and-time-async.md](examples/core-modules/logger-and-time-async.md).

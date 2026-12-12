# Observability — OpenTelemetry, metrics, Sentry

Three pillars, one wiring file: traces (OpenTelemetry), metrics (RED per route,
Prometheus), errors (Sentry). Logs already cross-link to traces via `traceId`/`spanId`
enrichment in the logger (`logging/logger.md`).

## Boot order — the patch-before-import rule

HARD RULE: `src/instrument.ts` is loaded via `node --import` BEFORE `{{ENTRY_FILE}}`. Never `import "./instrument.js"` from app code — auto-instrumentation patches `http`/`fastify`/`pg` at module-load time; anything imported before the patch is invisible to tracing.

```jsonc
// package.json
{
  "scripts": {
    "dev": "node --watch --conditions=development --import @swc-node/register/esm-register --import ./src/instrument.ts src/main.ts",
    "start": "node --import ./dist/instrument.js dist/main.js"
  }
}
```

## src/instrument.ts

```ts
import * as Sentry from "@sentry/node";
import { NodeSDK } from "@opentelemetry/sdk-node";
import { getNodeAutoInstrumentations } from "@opentelemetry/auto-instrumentations-node";
import { resourceFromAttributes } from "@opentelemetry/resources";
import { PrismaInstrumentation } from "@prisma/instrumentation";
import { scrubSentryEvent } from "./core/logging/redact.js";

Sentry.init({
  dsn: process.env.SENTRY_DSN,
  environment: process.env.NODE_ENV,
  release: process.env.GIT_SHA,          // injected by CI at build time
  beforeSend: scrubSentryEvent,          // reuses the logger redaction key list
});

const sdk = new NodeSDK({
  resource: resourceFromAttributes({
    "service.name": "{{PROJECT_SLUG}}-backend",                 // the logger's `service`: one service, one role per process
    "deployment.environment": process.env.NODE_ENV ?? "development",
    "process.role": process.env.PROCESS_ROLE,                  // no default: env.ts refuses a process without one
  }),
  instrumentations: [
    getNodeAutoInstrumentations({
      "@opentelemetry/instrumentation-fs": { enabled: false }, // pure noise
    }),
    new PrismaInstrumentation(),
  ],
});
sdk.start();
```

- Auto-instrumentations cover `http`, `fastify`, `pg`, `ioredis`; Prisma spans come from `@prisma/instrumentation` in the same array — every request, query, and cache call traced with zero app-code changes.
- `instrument.ts` reads `process.env` directly — it runs before `#config/env` exists. This is the ONE documented exception to the single-env-reader rule (`standards/configuration-and-env.md`).
- Flush on shutdown: `await sdk.shutdown()` and `await Sentry.close(2000)` inside the graceful-shutdown sequence (`operations/health-and-shutdown.md`).

## Sampling

| Env | Value |
|---|---|
| `OTEL_EXPORTER_OTLP_ENDPOINT` | collector URL — endpoint only, never a vendor key in code |
| `OTEL_TRACES_SAMPLER` | `parentbased_traceidratio` |
| `OTEL_TRACES_SAMPLER_ARG` | `1.0` in dev · `0.1` prod starting point |

Parent-based means a trace sampled upstream stays sampled end-to-end. Raise the prod ratio during incidents via env + restart; prefer collector-side tail sampling when the platform offers it.

## Metrics — RED per route

`GET /metrics` serves Prometheus text format and is **network-restricted**: internal port or scrape-IP allowlist — NEVER reachable through the public API port.

| Metric | Type | Labels |
|---|---|---|
| `http_request_duration_seconds` | histogram | `method`, `route`, `status_code` |
| `http_requests_total` | counter | `method`, `route`, `status_code` |
| domain counters — e.g. `{{RESOURCE}}_created_total`, `jobs_failed_total`, `auth_refresh_reused_total` | counter | minimal, bounded |
| `outbox_oldest_pending_age_seconds` | gauge | — (relay lag, read from the outbox table at scrape time; defined in [architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)) |

HARD RULE: the `route` label is the route TEMPLATE (`{{API_BASE}}{{API_VERSION_PREFIX}}/{{RESOURCES}}/:id`), never the raw URL path — raw paths explode label cardinality and leak ids into the metrics store.

```ts
// the onResponse hook: observe after routing has resolved
httpRequestDuration.observe(
  { method: request.method, route: request.routeOptions.url ?? "unmatched", status_code: reply.statusCode },
  durationSeconds,
);
```

- `timeAsync` gives per-op logs; the histogram gives aggregate p50/p95/p99 — both, not either (`logging/performance.md`).
- Every label set must be bounded and enumerable — no user ids, emails, or raw querystrings.

## Sentry rules

| Rule | Detail |
|---|---|
| Init location | `src/instrument.ts` ONLY — a second `Sentry.init` anywhere is a defect |
| Capture point | the global error handler calls `Sentry.captureException(err)` ONLY when `!err.isOperational` — operational `AppError` 4xxs are business as usual, not incidents |
| Release | `release = GIT_SHA` — enables regression-by-release views and sourcemap matching |
| PII scrub | `beforeSend` applies the logger redaction key list (`logging/logger.md`) — single list, two consumers, never forked |
| Trace linkage | events carry the active OTel trace id — one click from a Sentry error to its distributed trace |

## Alert starter set

| Alert | Signal | Starting threshold |
|---|---|---|
| 5xx rate | `http_requests_total{status_code=~"5.."}` / total | > 2% for 5 min |
| p95 latency | `histogram_quantile(0.95, http_request_duration_seconds)` | > 800 ms for 10 min |
| job failure streak | `jobs_failed_total` delta per job name | ≥ 3 consecutive failures (`jobs/background-jobs.md`) |
| refresh-reuse spike | `auth_refresh_reused_total` (`REFRESH_TOKEN_REUSED`, `security/auth.md`) | > 5 in 10 min |
| outbox lag | `outbox_oldest_pending_age_seconds` (`OUTBOX_STALLED`, `architecture/domain-events-and-outbox.md`) | > 600 s |

- Outbox lag is the only signal that covers every way a relay stops delivering without erroring (lock never acquired, scheduler off, relay tick hung): no 5xx, no failed `JobRun`. Dead letters alert from the relay itself ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)).

Tune thresholds after two weeks of baseline traffic; an alert that never fires and one that always fires are both defects.

## Anti-patterns

- Importing `instrument.ts` from `server.ts` — patches land too late; spans silently missing.
- `Sentry.captureException` calls inside services or controllers — the global handler is the single capture point.
- `request.url` as a metric label value.
- `/metrics` reachable from the public internet.
- Setting prod sampling to `1.0` "temporarily" and never reverting.

See also: [logging/logger.md](logging/logger.md), [logging/performance.md](logging/performance.md),
[standards/error-handling.md](standards/error-handling.md),
[architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md),
<!-- IF:backend.multi_process -->
[architecture/process-roles.md](architecture/process-roles.md),
<!-- /IF -->
<!-- IF:auth.enabled -->
[security/auth.md](security/auth.md),
<!-- /IF -->
[standards/status-vocabulary.md](standards/status-vocabulary.md), [operations/health-and-shutdown.md](operations/health-and-shutdown.md).

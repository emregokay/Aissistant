# Core module: logger + timeAsync — `#core/logging`

Canonical reference implementation. Copy to `src/core/logging/` and adapt category names
to the domain — never re-design ([examples/core-modules/README.md](examples/core-modules/README.md)). Normative logging policy lives
in [`logging/logger.md`](logging/logger.md); slow-op thresholds in
[`logging/performance.md`](logging/performance.md).

## `src/core/logging/logger.ts`

```ts
import winston from "winston";
import { trace } from "@opentelemetry/api";
import { env } from "#config/env.js";
import type { RequestContext } from "#core/context/index.js";

// THE shared redaction key list — request logger and error handler import this too.
// Extend the list; never bypass the walker.
export const REDACT_KEYS = [
  "password", "newPassword", "currentPassword", "token", "accessToken",
  "refreshToken", "authorization", "cookie", "set-cookie", "secret",
  "apiKey", "clientSecret", "otp", "csrfToken", "cardNumber",
] as const;
const REDACT_SET = new Set<string>(REDACT_KEYS.map((k) => k.toLowerCase()));
const MAX_DEPTH = 6;

/** Depth-capped, cycle-safe walk; key match is case-insensitive. Never throws. */
export function redact(value: unknown, depth = 0, seen = new WeakSet<object>()): unknown {
  if (depth > MAX_DEPTH || value === null || typeof value !== "object") return value;
  if (seen.has(value)) return "[Circular]";
  seen.add(value);
  if (Array.isArray(value)) return value.map((v) => redact(v, depth + 1, seen));
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(value)) {
    out[k] = REDACT_SET.has(k.toLowerCase()) ? "[REDACTED]" : redact(v, depth + 1, seen);
  }
  return out;
}

const root = winston.createLogger({
  level: env.LOG_LEVEL,
  format: env.NODE_ENV === "production"
    ? winston.format.combine(winston.format.timestamp(), winston.format.json())
    : winston.format.combine(winston.format.timestamp({ format: "HH:mm:ss" }),
        winston.format.colorize(), winston.format.simple()),
  transports: [new winston.transports.Console()],
});

type Meta = Record<string, unknown>;

/** Every entry: redacted meta + requestId/userId from ctx + active OTel traceId. */
function enrich(meta: Meta = {}, ctx?: RequestContext): Meta {
  const traceId = trace.getActiveSpan()?.spanContext().traceId;
  return {
    ...(redact(meta) as Meta),
    ...(ctx && { requestId: ctx.requestId, userId: ctx.user?.id }),
    ...(traceId && { traceId }),
  };
}

export interface Logger {
  debug(tag: string, meta?: Meta, ctx?: RequestContext): void;
  info(tag: string, meta?: Meta, ctx?: RequestContext): void;
  warn(tag: string, meta?: Meta, ctx?: RequestContext): void;
  error(tag: string, meta?: Meta, ctx?: RequestContext): void;
  child(category: string): Logger;
}

function facade(w: winston.Logger): Logger {
  return {
    debug: (tag, meta, ctx) => w.debug(tag, enrich(meta, ctx)),
    info: (tag, meta, ctx) => w.info(tag, enrich(meta, ctx)),
    warn: (tag, meta, ctx) => w.warn(tag, enrich(meta, ctx)),
    error: (tag, meta, ctx) => w.error(tag, enrich(meta, ctx)),
    child: (category) => facade(w.child({ category })),
  };
}

export const logger = facade(root);
// Category children — created ONCE at module scope, one per subsystem:
export const authLogger = logger.child("auth");
export const jobsLogger = logger.child("jobs");
```

## `src/core/logging/time-async.ts`

```ts
import { env } from "#config/env.js";
import { logger } from "./logger.js";
import type { RequestContext } from "#core/context/index.js";

const DEFAULT_SLOW_MS = 500;

/**
 * Wraps every service method (op = "SERVICE:domain.method" — LAYER:domain.method).
 *  - dev:  logs OP_TIMED at debug for EVERY call (visibility while building);
 *  - prod: logs SLOW_OP at warn ONLY when duration >= slowMs (signal, not noise);
 *  - failure: logs OP_FAILED at error with duration, then RETHROWS — observability
 *    only, error semantics unchanged.
 */
export async function timeAsync<T>(
  op: string,
  fn: () => Promise<T>,
  meta?: Record<string, unknown>,
  ctx?: RequestContext,
  slowMs: number = DEFAULT_SLOW_MS,
): Promise<T> {
  const start = performance.now();
  try {
    const result = await fn();
    const durationMs = Math.round(performance.now() - start);
    if (durationMs >= slowMs) logger.warn("SLOW_OP", { op, durationMs, slowMs, ...meta }, ctx);
    else if (env.NODE_ENV !== "production") logger.debug("OP_TIMED", { op, durationMs, ...meta }, ctx);
    return result;
  } catch (error) {
    const durationMs = Math.round(performance.now() - start);
    const message = error instanceof Error ? error.message : String(error);
    logger.error("OP_FAILED", { op, durationMs, error: message, ...meta }, ctx);
    throw error;
  }
}
```

## Usage

```ts
logger.info("USER_REGISTERED", { userId }, ctx);        // UPPER_SNAKE event tags only
authLogger.warn("REFRESH_TOKEN_REUSED", { sessionId }, ctx);
await timeAsync("SERVICE:comments.create", () => doWork(), { slug }, ctx);
```

## Rules

- HARD RULE: no `console.*` outside this module — everything goes through the facade.
- HARD RULE: `timeAsync` rethrows — it never swallows errors or alters return values.
- Event tags are UPPER_SNAKE constants (`PAYMENT_FAILED`), never sentences.
- All meta passes through `redact()`; new sensitive keys go into `REDACT_KEYS`.
- Documented alternative (pino): keep this exact facade surface; swap the winston
  internals for `pino({ redact: [...] })` child loggers — call sites must not change.

See also: [logging/logger.md](logging/logger.md) ·
[logging/performance.md](logging/performance.md) ·
[logging/observability.md](logging/observability.md) ·
[examples/feature-example.md](examples/feature-example.md)

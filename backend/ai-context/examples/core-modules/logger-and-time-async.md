# Core module — the masker, request context, pino facade and `timeAsync`

Canonical for: `#core/security/redact` (the ONE masker), `#core/context/request-context`
(`RequestContext` in AsyncLocalStorage, `requireContext()`, the `onRequest` hook) and
`#core/logging/logger` (the pino facade, category children, `timeAsync`). Policy is normative in
[../../logging/logger.md](../../logging/logger.md) and [../../logging/performance.md](../../logging/performance.md),
the context shape in [../../backend/controllers.md](../../backend/controllers.md); this is the code.

## `src/core/security/redact.ts` — the one masker

```ts
// Logs, error `details`, audit before/after, SSE frames and notification bodies all
// pass through here. There is no second implementation anywhere in the repository.
export const LOG_LINE_MAX_BYTES = 8192;
const MASK = "[REDACTED]";
const MAX_DEPTH = 8;

// Key match, case-insensitive, by word: camelCase, snake_case and kebab-case keys are split; a word,
// or two adjacent words joined, must be listed. pendingToken, x-csrf-token, apiKey, recoveryCodes
// match; a count such as inputTokens does not. Catalog: security/secrets-management.md.
const SENSITIVE_WORDS = new Set([
  "password", "passwords", "passwd", "secret", "secrets", "token", "authorization", "cookie", "csrf",
  "assertion", "dpop", "otp", "apikey", "privatekey", "recoverycode", "recoverycodes",
]);
export function isSensitiveKey(key: string): boolean {
  const words = key.replace(/([a-z0-9])([A-Z])/gu, "$1 $2").toLowerCase().split(/[\s_.-]+/u);
  return words.some((w, i) => SENSITIVE_WORDS.has(w) || SENSITIVE_WORDS.has(w + (words[i + 1] ?? "")));
}

// Value patterns. Linear-time only: no nested unbounded quantifier, no backreference, the `u` flag —
// the benchmark times a 1 MiB adversarial line under 50 ms (logging/performance.md).
export const REDACT_PATTERNS: readonly RegExp[] = [
  /\b(?:__Host|__Secure)-[a-z]+=[^;\s]+/gu,                                           // auth cookie values
  /\bBearer\s+[A-Za-z0-9._~+/=-]{16,}/gu,                                             // bearer credentials
  /\bDPoP\s+[A-Za-z0-9._~+/=-]{16,}/giu,                                              // a DPoP-bound access token
  /\beyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/gu,                          // any compact JWS / JWT
  /\bpdk_[A-Za-z0-9_-]{32,}/gu,                                                      // the development API key (DEV_API_KEY)
  /\bglpat-[A-Za-z0-9_-]{20,}/gu,                                                     // GitLab tokens; add one row per key format you mint or hold
  /-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----/gu,     // PEM private keys
  /\b(?:postgres(?:ql)?|redis|amqp|mysql):\/\/[^\s"']+/giu,                           // connection strings
  /\b(?:password|passwd|secret|token|api[_-]?key)\s*[=:]\s*[^\s,;"']{4,}/giu,         // key=value in shell lines
  /\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/giu,                                     // e-mail addresses
  /\b(?:\d{1,3}\.){3}\d{1,3}\b/gu,                                                    // IPv4
  /\b(?:[0-9a-f]{1,4}:){7}[0-9a-f]{1,4}\b|\b(?:[0-9a-f]{1,4}:){1,6}:[0-9a-f]{0,4}/giu, // IPv6, full or with ::
];

/** Masks one string. Cap first, mask second: the 8 KiB cap bounds the regex cost. */
export function redactText(text: string): string {
  const bytes = Buffer.byteLength(text);
  let out = bytes > LOG_LINE_MAX_BYTES
    ? `${Buffer.from(text).subarray(0, LOG_LINE_MAX_BYTES).toString()}…[TRUNCATED]`
    : text;
  for (const pattern of REDACT_PATTERNS) out = out.replace(pattern, MASK);
  return out;
}

/** Depth-capped, cycle-safe walk; every string goes through redactText. Never throws — a masker
 *  that throws is a masker that gets bypassed. */
export function redact(value: unknown, depth = 0, seen = new WeakSet<object>()): unknown {
  if (typeof value === "string") return redactText(value);
  if (typeof value === "bigint") return value.toString();                         // `seq` survives JSON
  if (typeof value === "function" || typeof value === "symbol") return "[UNSERIALIZABLE]";
  if (value === null || typeof value !== "object") return value;
  if (depth >= MAX_DEPTH) return "[DEPTH]";
  if (seen.has(value)) return "[Circular]";
  seen.add(value);
  if (value instanceof Date) return value;
  if (Buffer.isBuffer(value)) return `[Buffer ${value.length} bytes]`;           // bytes are never logged
  if (value instanceof Error) {                                                   // the stack repeats the message
    return { name: value.name, message: redactText(value.message), stack: value.stack && redactText(value.stack) };
  }
  if (Array.isArray(value)) return value.map((v) => redact(v, depth + 1, seen));
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(value)) out[k] = isSensitiveKey(k) ? MASK : redact(v, depth + 1, seen);
  return out;
}
```

A stream writer buffers to a line boundary before calling `redactText`, so a secret split across
two chunks is still caught. Golden fixtures live in
`tests/fixtures/redact.json` (nested values, chunk-boundary split, cap marker, ReDoS timing).

HARD RULE: a new sensitive field whose name matches no listed word is added to `SENSITIVE_WORDS` in the same change that introduces it.

## `src/core/context/request-context.ts` — `RequestContext` in AsyncLocalStorage

```ts
import { AsyncLocalStorage } from "node:async_hooks";
import { randomUUID } from "node:crypto";
import type { PermKey } from "#constants/permissions.js";
import { Errors } from "#core/errors/index.js";

export interface Actor {
  id: string;                                // users.id | service_accounts.id | "job:<key>"
  // The audit column actor_type stores the lower-case form (user | service_account | system);
  // for a SYSTEM actor the audit actor column is null and ctx.jobId fills job_id (security/audit-and-reauth.md).
  type: "USER" | "SERVICE_ACCOUNT" | "SYSTEM";
  displayName: string;
  permissions: ReadonlySet<PermKey>;         // filled by PermissionGuard, per request
}

export interface RequestContext {
  requestId: string;
  ip: string;                                // after TRUSTED_PROXY_HOPS; never written to a log line
  userAgent?: string;                        // truncated to 512 chars
  platform: "WEB" | "SYSTEM";                // the surface; a client header picks the carrier, not this
  tenantId?: string;                         // AuthGuard or perTenant, never a header; absent without multi-tenancy
  actor?: Actor;                             // absent on @Public routes
  client?: { platform?: string };            // X-App-Platform: picks the transport (security/auth.md)
  session?: { id: string; authVia: "cookie" | "bearer"; reauthStampAt?: Date | null };   // AuthGuard
  requiredPermission?: PermKey;              // PermissionGuard: the access row and the DENIED audit row read it
  auditAction?: string;                      // @Audit
  jobId?: string;                            // job_runs.id, set by the scheduler runner (log binding)
}

const storage = new AsyncLocalStorage<RequestContext>();

export const runWithContext = <T>(context: RequestContext, fn: () => T): T => storage.run(context, fn);
/** Undefined outside a request or job (boot, tests without a context). Never throws. */
export const getContext = (): RequestContext | undefined => storage.getStore();
/** Guards, @Ctx() and services: a missing context is a wiring defect, answered 500. */
export function requireContext(): RequestContext {
  const context = storage.getStore();
  if (!context) throw Errors.internal();
  return context;
}

/** Jobs and outbox handlers: perTenant runs one slice per ACTIVE tenant (architecture/multi-tenancy.md). */
export function systemContext(jobKey: string, tenantId?: string, jobId?: string): RequestContext {
  return {
    requestId: randomUUID(), ip: "127.0.0.1", platform: "SYSTEM", tenantId, jobId,
    actor: { type: "SYSTEM", id: `job:${jobKey}`, displayName: jobKey, permissions: new Set() },
  };
}
```

## `src/core/context/request-context.hook.ts`

```ts
import { randomUUID } from "node:crypto";
import type { FastifyInstance } from "fastify";
import { runWithContext } from "./request-context.js";

const REQUEST_ID = /^[A-Za-z0-9._-]{8,64}$/u;

/** First hook of every request. Fastify's trustProxy (TRUSTED_PROXY_HOPS) already resolved the
 *  client IP behind nginx. A well-formed incoming id is adopted, otherwise one is minted; it is
 *  echoed as X-Request-Id either way. */
export function registerRequestContextHook(app: FastifyInstance): void {
  app.addHook("onRequest", (request, reply, done) => {
    const incoming = request.headers["x-request-id"];
    const requestId = typeof incoming === "string" && REQUEST_ID.test(incoming) ? incoming : randomUUID();
    void reply.header("X-Request-Id", requestId);
    // run(), not enterWith(): every later hook, guard, interceptor and handler continues inside done().
    runWithContext({ requestId, ip: request.ip, userAgent: request.headers["user-agent"]?.slice(0, 512), platform: "WEB",
      client: { platform: typeof request.headers["x-app-platform"] === "string" ? request.headers["x-app-platform"] : undefined } }, done);
  });
}
```

`AuthGuard` sets `session`, `actor` and the tenant ([auth-and-csrf-guards.md](auth-and-csrf-guards.md)).
No property on the Fastify request carries request state.

## `src/core/logging/logger.ts` — pino facade and `timeAsync`

```ts
import pino from "pino";
import { env } from "#config/env.js";
import { RELEASE_SHA } from "#config/release.js";              // the build's git SHA, as /health reports it
import { getContext } from "#core/context/request-context.js";
import { LOG_LINE_MAX_BYTES, redact } from "#core/security/redact.js";
import { SLOW_EXTERNAL_MS, SLOW_HANDLER_MS, SLOW_QUERY_MS, SLOW_REQUEST_MS, SLOW_SERVICE_MS } from "./thresholds.js";

type Category = "http" | "db" | "cache" | "auth" | "security" | "jobs" | "outbox" | "mail";
type Meta = Record<string, unknown>;
const pretty = env.NODE_ENV === "development" && process.stdout.isTTY;

const root = pino({
  level: env.NODE_ENV === "test" ? "silent" : env.LOG_LEVEL,
  base: { service: "planlayici-backend", role: env.PROCESS_ROLE, version: RELEASE_SHA, environment: env.NODE_ENV,
    pid: process.pid },                                         // no hostname
  timestamp: pino.stdTimeFunctions.isoTime,
  // No `redact` option: the one masker runs on meta before pino sees it.
  ...(pretty ? { transport: { target: "pino-pretty", options: { translateTime: "HH:MM:ss", ignore: "pid,service,version,environment" } } } : {}),
});

let truncatedLines = 0;
/** Read by the /metrics exporter as log_lines_truncated_total. */
export const truncatedLineCount = (): number => truncatedLines;

/** Masked meta + the ALS bindings (requestId, jobId). Never throws, never awaits. */
function line(meta: Meta = {}): Meta {
  const ctx = getContext();
  const bindings = { requestId: ctx?.requestId, jobId: ctx?.jobId };
  try {
    const masked = redact(meta) as Meta;
    const bytes = Buffer.byteLength(JSON.stringify(masked));
    if (bytes <= LOG_LINE_MAX_BYTES) return { ...masked, ...bindings };
    truncatedLines += 1;                                        // never cut mid-JSON: replace the meta
    return { truncated: true, bytes, keys: Object.keys(meta), ...bindings };
  } catch {
    return { meta: "[UNSERIALIZABLE]", ...bindings };
  }
}

export interface Logger {
  trace(event: string, meta?: Meta): void;
  debug(event: string, meta?: Meta): void;
  info(event: string, meta?: Meta): void;
  warn(event: string, meta?: Meta): void;
  error(event: string, meta?: Meta): void;
  child(category: Category): Logger;        // typed set — an unknown category does not compile
}

function facade(p: pino.Logger): Logger {
  const at = (level: pino.Level) => (event: string, meta?: Meta) => p[level](line(meta), event);
  return { trace: at("trace"), debug: at("debug"), info: at("info"), warn: at("warn"), error: at("error"),
    child: (category) => facade(p.child({ category })) };
}

export const logger = facade(root);
// Category children — created ONCE at module scope, one per subsystem.
export const authLogger = logger.child("auth");
export const securityLogger = logger.child("security");
export const cacheLogger = logger.child("cache");
export const jobsLogger = logger.child("jobs");
export const outboxLogger = logger.child("outbox");
```

```ts
// src/core/logging/logger.ts (continued) — op classes and threshold values: logging/performance.md
const SLOW_BY_PREFIX: Record<string, number> = {
  HTTP: SLOW_REQUEST_MS, SERVICE: SLOW_SERVICE_MS, REPO: SLOW_QUERY_MS, OUTBOX: SLOW_HANDLER_MS, EXT: SLOW_EXTERNAL_MS,
};
// JOB:<key> has no constant: the scheduler runner passes slowMs = 50 % of the job's timeoutSec.
const thresholdFor = (op: string): number => SLOW_BY_PREFIX[op.slice(0, op.indexOf(":"))] ?? SLOW_SERVICE_MS;

/**
 * Wraps a unit of work. `op` is "LAYER:domain.method": "SERVICE:orders.create".
 *  - always: SLOW_OP at warn when duration >= the threshold;
 *  - NODE_ENV=development: OP_TIMED at debug for every call;
 *  - failure: OP_FAILED at error with the Error object, then RETHROWS.
 */
export async function timeAsync<T>(op: string, fn: () => Promise<T>, meta: Meta = {},
                                   slowMs: number = thresholdFor(op)): Promise<T> {
  const start = performance.now();
  try {
    const result = await fn();
    const durationMs = Math.round(performance.now() - start);
    if (durationMs >= slowMs) logger.warn("SLOW_OP", { op, durationMs, slowMs, ...meta });
    else if (env.NODE_ENV === "development") logger.debug("OP_TIMED", { op, durationMs, ...meta });
    return result;
  } catch (error) {
    logger.error("OP_FAILED", { op, durationMs: Math.round(performance.now() - start), error, ...meta });
    throw error;   // HARD RULE: observability only — never swallows, never transforms
  }
}
```

`src/core/logging/index.ts` re-exports `logger`, the children and `timeAsync`. In `main.ts` the
adapter gets `new FastifyAdapter({ logger: false, … })` — Fastify's own lines would bypass the
masker — and Nest's logger is bridged into the facade with `app.useLogger` at `warn`/`error`.
There is no per-request log line: access is a table written by an `onResponse` hook
([../../backend/middlewares.md](../../backend/middlewares.md)).

## `src/core/logging/thresholds.ts`

Numbers only, and it imports nothing. The logger and the query-logging extension both read it; a logger that took a constant from the extension crashed at boot any process that loaded `#db` first.

```ts
export const SLOW_REQUEST_MS = 800; export const SLOW_SERVICE_MS = 500; export const SLOW_QUERY_MS = 200;
export const SLOW_HANDLER_MS = 1_000; export const SLOW_EXTERNAL_MS = 2_000;
```

## Usage

```ts
logger.info("ORDER_CREATED", { orderId });                                 // ids, never payloads
logger.error("JOB_FAILED", { jobKey, error });                             // the Error object, never { message }
await timeAsync("SERVICE:orders.create", () => this.doCreate(input, ctx), { orderId });
```

## Rules

- HARD RULE: no `console.*` outside `src/config/env.ts` (the boot failure) — everything goes through the facade.
- Event tags are UPPER_SNAKE constants from the catalog in [../../logging/logger.md](../../logging/logger.md)
  (`OUTBOX_DEAD`, `SLOW_OP`), never sentences, always English; a new tag adds a catalog row in the same change.
- Log ids and counts, never entities: no request bodies, no DTO dumps, no Prisma `args`.
- Do not log an error that is thrown — the exception filter logs it once ([errors-and-response.md](errors-and-response.md)).
- The masker runs before anything reaches a browser or an outbound payload.

## Anti-patterns (greppable)

- `console.log(` / `console.error(` outside `src/config/env.ts`.
- A second `pino(` call; `redact:` in the pino options; a pino instance handed to `FastifyAdapter`; `request.log.` in a handler.
- `new AsyncLocalStorage` outside `src/core/context/`; `enterWith(`; `request.context =`.
- `JSON.stringify(input)`, `{ body: request.body }` or `{ message: err.message }` inside a log meta.
- A pattern with a nested quantifier (`(a+)+`) added to `REDACT_PATTERNS`; a second key list next to a service.

See also: [../../logging/logger.md](../../logging/logger.md) ·
[../../logging/performance.md](../../logging/performance.md) ·
[../../logging/observability.md](../../logging/observability.md) ·
[../../security/secrets-management.md](../../security/secrets-management.md) ·
[../../backend/controllers.md](../../backend/controllers.md) · [../feature-example.md](../feature-example.md)

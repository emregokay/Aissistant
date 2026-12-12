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

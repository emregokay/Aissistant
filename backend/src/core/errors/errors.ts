import { AppError, ERROR_MESSAGE, ERROR_STATUS, type ErrorCode } from "./app-error.js";

export type Dependency = "postgres" | "redis" | "mail" | "storage";   // one per outbound dependency

const make = (code: ErrorCode, details?: unknown, headers?: Record<string, string>) =>
  new AppError(ERROR_STATUS[code], code, ERROR_MESSAGE[code], details, headers);
const retryAfter = (seconds: number) => ({ "Retry-After": String(Math.max(1, Math.ceil(seconds))) });

// Services, guards, interceptors and pipes throw only through this factory (standards/error-handling.md).
export const Errors = {
  badRequest: (details?: unknown) => make("BAD_REQUEST", details),
  validation: (details: { formErrors: string[]; fieldErrors: Record<string, string[]> }) => make("VALIDATION_ERROR", details),   // from flattenIssues()
  unauthorized: (code: ErrorCode = "UNAUTHORIZED") => make(code),
  forbidden: (code: ErrorCode = "FORBIDDEN", details?: unknown) => make(code, details),
  notFound: (entity?: string) => make("NOT_FOUND", entity ? { entity } : undefined),
  conflict: (code: ErrorCode = "CONFLICT", details?: unknown) => make(code, details),
  unprocessable: (code: ErrorCode = "UNPROCESSABLE", details?: unknown) => make(code, details),
  // `from` / `to` reach dev, test and the log only: DETAILS_EXPOSED_IN_PROD does not list them.
  invalidTransition: (from: string, to: string) => make("INVALID_STATE_TRANSITION", { from, to }),
  tooMany: (retryAfterSeconds: number, code: ErrorCode = "RATE_LIMITED") => make(code, { retryAfterSeconds }, retryAfter(retryAfterSeconds)),
  internal: () => new AppError(500, "INTERNAL_ERROR", ERROR_MESSAGE.INTERNAL_ERROR, undefined, undefined, false),
  serviceUnavailable: (dependency?: Dependency) => make("SERVICE_UNAVAILABLE", dependency ? { dependency } : undefined),
  // Domain factories: a client branches on these (standards/error-handling.md §Semantic codes).
  duplicate: (fields: readonly string[]) => make("DUPLICATE_KEY", { fields }),
  staleVersion: (currentVersion: number) => make("STALE_VERSION", { currentVersion }),
  inUse: (count?: number) => make("IN_USE", count === undefined ? undefined : { count }),
  idempotencyKeyRequired: () => make("IDEMPOTENCY_KEY_REQUIRED", { header: "Idempotency-Key", minLength: 8, maxLength: 128 }),
  idempotencyKeyInFlight: (retryAfterSeconds: number) => make("IDEMPOTENCY_KEY_IN_FLIGHT", { retryAfterSeconds }, retryAfter(retryAfterSeconds)),
  idempotencyKeyPayloadMismatch: () => make("IDEMPOTENCY_KEY_PAYLOAD_MISMATCH"),
  writesDisabled: (lock: string) => make("WRITES_DISABLED", { lock }),
  // A reason typed by hand: a field error the form renders in place.
  reasonTooShort: (min: number) => make("VALIDATION_ERROR", { formErrors: [], fieldErrors: { reason: [`En az ${min} karakter.`] } }),
} as const;

/** Lifecycle moves are data (`<domain>.transitions.ts`); a move outside the table is 422 (backend/services.md). */
export function assertTransition<S extends string>(table: Readonly<Record<S, readonly S[]>>, from: S, to: S): void {
  if (!table[from]?.includes(to)) throw Errors.invalidTransition(from, to);
}

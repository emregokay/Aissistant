# Core Module: Errors and Response Helpers

Full reference implementation of `#core/errors`, the global error handler, and
`#core/http/response`. The normative rules live in
[standards/error-handling.md](standards/error-handling.md) and
[standards/response-format.md](standards/response-format.md) — this file is
the code they describe. Copy it as the starting point; extend the code union, never fork it.

## `src/core/errors/index.ts`

```ts
// Semantic codes — clients branch on these, never on `message`.
// Extend this union in the same commit that adds a row to the catalog in
// standards/error-handling.md.
export type SemanticErrorCode =
  | "TOKEN_EXPIRED" | "TOKEN_INVALID" | "TOKEN_MISSING"
  | "SESSION_REVOKED" | "REFRESH_TOKEN_STALE" | "REFRESH_TOKEN_REUSED"
  | "CSRF_TOKEN_INVALID"
  | "STALE_VERSION"
  | "IDEMPOTENCY_KEY_REQUIRED" | "IDEMPOTENCY_KEY_IN_FLIGHT" | "IDEMPOTENCY_KEY_PAYLOAD_MISMATCH"
  | "INVALID_STATE_TRANSITION";

export type ErrorCode =
  | "BAD_REQUEST" | "VALIDATION_ERROR" | "UNAUTHORIZED" | "FORBIDDEN" | "NOT_FOUND"
  | "CONFLICT" | "UNPROCESSABLE" | "RATE_LIMITED" | "INTERNAL_ERROR" | "SERVICE_UNAVAILABLE"
  | SemanticErrorCode;

export class AppError extends Error {
  constructor(
    readonly statusCode: number,
    readonly errorCode: ErrorCode,
    message: string,
    readonly isOperational: boolean = true,
    readonly details?: unknown,
  ) {
    super(message);
    this.name = "AppError";
    Error.captureStackTrace?.(this, AppError);
  }
}

// HARD RULE: services and middlewares throw ONLY via Errors.* — never `new Error("...")`.
export const Errors = {
  badRequest: (message: string, details?: unknown) =>
    new AppError(400, "BAD_REQUEST", message, true, details),
  validation: (details: unknown) =>                       // takes flattenIssues output
    new AppError(400, "VALIDATION_ERROR", "Validation failed", true, details),
  unauthorized: (code: ErrorCode = "UNAUTHORIZED") =>
    new AppError(401, code, "Unauthorized"),
  forbidden: (code: ErrorCode = "FORBIDDEN") =>
    new AppError(403, code, "Forbidden"),
  notFound: (entity?: string) =>
    new AppError(404, "NOT_FOUND", `${entity ?? "Resource"} not found`),
  conflict: (code: ErrorCode = "CONFLICT") =>
    new AppError(409, code, "Conflict"),
  unprocessable: (code: ErrorCode = "UNPROCESSABLE", details?: unknown) =>
    new AppError(422, code, "Unprocessable request", true, details),
  invalidTransition: (from: string, to: string) =>          // details stay out of production
    new AppError(422, "INVALID_STATE_TRANSITION", "Invalid state transition", true, { from, to }),
  tooMany: () =>
    new AppError(429, "RATE_LIMITED", "Too many requests"),
  internal: () =>
    new AppError(500, "INTERNAL_ERROR", "Internal Server Error", false),
  serviceUnavailable: (message = "Service temporarily unavailable") =>
    new AppError(503, "SERVICE_UNAVAILABLE", message),
} as const;

// Lifecycle guard — `table` is the entity's `<domain>.transitions.ts` map (backend/services.md pattern 5).
export function assertTransition<S extends string>(
  table: Readonly<Record<S, readonly S[]>>, from: S, to: S,
): void {
  if (!table[from].includes(to)) throw Errors.invalidTransition(from, to);
}
```

## `src/core/middleware/error-handler.ts`

Express 5 auto-forwards rejected promises here — controllers have no try/catch.

```ts
import type { NextFunction, Request, Response } from "express";
import * as Sentry from "@sentry/node";
import { ZodError } from "zod";
import { flattenIssues } from "#validations/issues.js";
import { isProd } from "#config/env.js";
import { AppError, Errors, type ErrorCode } from "#core/errors/index.js";
import { logger } from "#core/logging/index.js";

// Codes whose `details` are returned even in production because the client builds a
// flow from them. Each entry must be documented in standards/error-handling.md.
const DETAILS_EXPOSED_IN_PROD: ReadonlySet<ErrorCode> = new Set([]);

export function notFoundHandler(_req: Request, _res: Response, next: NextFunction): void {
  next(Errors.notFound("Route"));
}

export function errorHandler(
  err: unknown, req: Request, res: Response, _next: NextFunction,
): void {
  const appError =
    err instanceof AppError ? err
    // Zod errors that escaped validate() (e.g. a safeParse forgotten in a service)
    : err instanceof ZodError ? Errors.validation(flattenIssues(err))
    : new AppError(500, "INTERNAL_ERROR",
        err instanceof Error ? err.message : String(err), false);

  logByStatus(appError, err, req);

  // HARD RULE: Sentry fires only for non-operational errors — operational errors
  // are product behavior, not incidents (logging/observability.md).
  if (!appError.isOperational) {
    Sentry.captureException(err, { extra: { requestId: req.context?.requestId } });
  }

  const is5xx = appError.statusCode >= 500;
  const body = {
    error: {
      code: appError.errorCode,
      // 500 masking: real message goes to the log only
      message: is5xx && isProd ? "Internal Server Error" : appError.message,
      ...(shouldExposeDetails(appError) ? { details: appError.details } : {}),
    },
  };
  res.status(appError.statusCode).json(body);
}

function shouldExposeDetails(e: AppError): boolean {
  if (e.details === undefined) return false;
  return !isProd || DETAILS_EXPOSED_IN_PROD.has(e.errorCode);
}

function logByStatus(e: AppError, raw: unknown, req: Request): void {
  const meta = {
    method: req.method, path: req.originalUrl.split("?")[0], // never the query string (logging/logger.md)
    status: e.statusCode, errorCode: e.errorCode,
    userId: req.context?.user?.id,       // distinguishes app 403s from edge/WAF 403s
  };
  if (e.statusCode >= 500) {
    logger.error("UNHANDLED_ERROR",
      { ...meta, message: e.message, stack: raw instanceof Error ? raw.stack : undefined },
      req.context);
  } else if (e.statusCode === 401 || e.statusCode === 403 || e.statusCode === 429) {
    logger.warn("CLIENT_ERROR", meta, req.context);   // security-analysis signal
  } else {
    logger.debug("CLIENT_ERROR", meta, req.context);  // expected 4xx, kept out of noise
  }
}
```

Request correlation: the `X-Request-Id` response header is set by the
`requestContext` middleware ([backend/middlewares.md](backend/middlewares.md)) —
never echoed in the error body.
<!-- IF:backend.device_identity -->
See [backend/identity-and-context.md](backend/identity-and-context.md).
<!-- /IF -->

## `src/core/http/response.ts`

```ts
import type { Response } from "express";

export interface PaginationMeta {
  page: number; limit: number; total: number;
  totalPages: number; hasNext: boolean; hasPrev: boolean;
}
export interface Paginated<T> { data: T[]; meta: { pagination: PaginationMeta } }

export function success<T>(res: Response, data: T, meta?: Record<string, unknown>): Response {
  // never send `meta: {}` — omit it entirely when empty
  return res.status(200).json(meta && Object.keys(meta).length > 0 ? { data, meta } : { data });
}

export function created<T>(res: Response, data: T): Response {
  return res.status(201).json({ data });
}

export function noContent(res: Response): Response {
  return res.status(204).end();          // 204 = no body, not `{}`
}

export function paginated<T>(
  res: Response,
  input: { data: T[]; page: number; limit: number; total: number },
): Response {
  const { data, page, limit, total } = input;
  const totalPages = Math.ceil(total / limit);   // last three fields are DERIVED here
  const body: Paginated<T> = {
    data,                                        // data IS the array — never data.rows
    meta: { pagination: { page, limit, total, totalPages, hasNext: page < totalPages, hasPrev: page > 1 } },
  };
  return res.status(200).json(body);
}
```

HARD RULE: adding a new top-level envelope field is a breaking change — extend `meta`.

### `res.locals` typing (dev contract check)

The dev-mode contract check ([standards/response-format.md](standards/response-format.md))
stashes the route's registered response schema on `res.locals`. Type it once via
declaration merging — same mechanism as `req.validated`:

```ts
// src/types/express.d.ts (excerpt — full file in validate-middleware.md)
declare module "express-serve-static-core" {
  interface Locals { responseSchema?: import("zod").ZodType }
}
```

## Rules

1. New semantic code = union entry + catalog row in `standards/error-handling.md`, same commit.
2. `DETAILS_EXPOSED_IN_PROD` entries require a documented opt-in in the catalog.
3. Never log inside services AND here — throw there, log here, once.
4. Grep guards: `new Error(` and `res.json({` in controllers/services are defects.

See also: [standards/error-handling.md](standards/error-handling.md),
[standards/response-format.md](standards/response-format.md),
[standards/pagination.md](standards/pagination.md),
[logging/observability.md](logging/observability.md),
[backend/controllers.md](backend/controllers.md),
[examples/core-modules/validate-middleware.md](examples/core-modules/validate-middleware.md).

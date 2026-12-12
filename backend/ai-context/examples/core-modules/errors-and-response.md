# Core module — errors, the exception filter and the envelope helpers

Canonical for: `#core/errors` (`AppError`, the closed vocabulary, the `Errors.*` factory, the one
`GlobalExceptionFilter`) and `#core/http` (envelope helpers that RETURN objects, `@Returns`). Rules, codes
and factory names are normative in [../../standards/error-handling.md](../../standards/error-handling.md) and
[../../standards/response-format.md](../../standards/response-format.md); this file is the code they
describe.

## `src/core/errors/app-error.ts`

```ts
// The closed vocabulary. Clients branch on `code` (English); `message` is tr-TR screen text.
// Extend this union only together with the catalog row in standards/error-handling.md and the
// client's error map: one change, three places.
export type ErrorCode =
  | "BAD_REQUEST" | "VALIDATION_ERROR" | "IDEMPOTENCY_KEY_REQUIRED"
  | "UNAUTHORIZED" | "TOKEN_MISSING" | "TOKEN_INVALID" | "TOKEN_EXPIRED" | "SESSION_REVOKED"
  | "REFRESH_TOKEN_STALE" | "REFRESH_TOKEN_REUSED" | "INVALID_CREDENTIALS" | "TENANT_UNRESOLVED"
  | "FORBIDDEN" | "PERMISSION_DENIED" | "CSRF_TOKEN_INVALID" | "USER_INACTIVE_OR_BANNED" | "USER_LOCKED" | "TENANT_MISMATCH"
  | "REAUTH_REQUIRED" | "REAUTH_INVALID" | "REAUTH_EXPIRED" | "REAUTH_USER_MISMATCH" | "REAUTH_SCOPE_MISMATCH"
  | "STEP_UP_REQUIRED" | "MFA_REQUIRED"
  | "NOT_FOUND" | "CONFLICT" | "DUPLICATE_KEY" | "STALE_VERSION" | "IN_USE" | "IDEMPOTENCY_KEY_IN_FLIGHT"
  | "PAYLOAD_TOO_LARGE" | "FILE_TOO_LARGE" | "UNPROCESSABLE" | "INVALID_STATE_TRANSITION"
  | "IDEMPOTENCY_KEY_PAYLOAD_MISMATCH" | "NOT_RUNTIME_MUTABLE" | "WRITES_DISABLED"
  | "RATE_LIMITED" | "LOGIN_RATE_LIMITED" | "INTERNAL_ERROR" | "TENANT_CONTEXT_MISSING" | "SERVICE_UNAVAILABLE";

export const ERROR_STATUS: Readonly<Record<ErrorCode, number>> = {
  BAD_REQUEST: 400, VALIDATION_ERROR: 400, IDEMPOTENCY_KEY_REQUIRED: 400,
  UNAUTHORIZED: 401, TOKEN_MISSING: 401, TOKEN_INVALID: 401, TOKEN_EXPIRED: 401, SESSION_REVOKED: 401,
  REFRESH_TOKEN_STALE: 401, REFRESH_TOKEN_REUSED: 401, INVALID_CREDENTIALS: 401, TENANT_UNRESOLVED: 401, MFA_REQUIRED: 401,
  FORBIDDEN: 403, PERMISSION_DENIED: 403, CSRF_TOKEN_INVALID: 403, USER_INACTIVE_OR_BANNED: 403, USER_LOCKED: 403, TENANT_MISMATCH: 403,
  REAUTH_REQUIRED: 403, REAUTH_INVALID: 403, REAUTH_EXPIRED: 403, REAUTH_USER_MISMATCH: 403, REAUTH_SCOPE_MISMATCH: 403, STEP_UP_REQUIRED: 403,
  NOT_FOUND: 404, CONFLICT: 409, DUPLICATE_KEY: 409, STALE_VERSION: 409, IN_USE: 409, IDEMPOTENCY_KEY_IN_FLIGHT: 409,
  PAYLOAD_TOO_LARGE: 413, FILE_TOO_LARGE: 413, UNPROCESSABLE: 422, INVALID_STATE_TRANSITION: 422,
  IDEMPOTENCY_KEY_PAYLOAD_MISMATCH: 422, NOT_RUNTIME_MUTABLE: 422, WRITES_DISABLED: 423,
  RATE_LIMITED: 429, LOGIN_RATE_LIMITED: 429, INTERNAL_ERROR: 500, TENANT_CONTEXT_MISSING: 500, SERVICE_UNAVAILABLE: 503,
};

// Default screen text, tr-TR. One sentence per code; never a library's text.
export const ERROR_MESSAGE: Readonly<Record<ErrorCode, string>> = {
  BAD_REQUEST: "İstek okunamadı. Sayfayı yenileyip tekrar dene.", VALIDATION_ERROR: "Gönderilen veri doğrulanamadı.",
  IDEMPOTENCY_KEY_REQUIRED: "İstek anahtarı (Idempotency-Key) eksik ya da hatalı.",
  UNAUTHORIZED: "Giriş yapman gerekiyor.", TOKEN_MISSING: "Giriş yapman gerekiyor.", TOKEN_INVALID: "Oturumun geçerli değil. Tekrar giriş yap.",
  TOKEN_EXPIRED: "Oturumunun süresi doldu.", SESSION_REVOKED: "Oturumun kapatıldı. Tekrar giriş yap.",
  REFRESH_TOKEN_STALE: "Oturum yenilenemedi. Tekrar dene.", REFRESH_TOKEN_REUSED: "Oturumun güvenlik nedeniyle kapatıldı.",
  INVALID_CREDENTIALS: "E-posta ya da şifre hatalı.", TENANT_UNRESOLVED: "Hesabın belirlenemedi.", MFA_REQUIRED: "İki adımlı doğrulama kodu gerekiyor.",
  FORBIDDEN: "Bu işlem için yetkin yok.", PERMISSION_DENIED: "Bu işlem için yetkin yok.", CSRF_TOKEN_INVALID: "Güvenlik anahtarı geçersiz. Sayfayı yenile.",
  USER_INACTIVE_OR_BANNED: "Hesabın aktif değil.", USER_LOCKED: "Çok fazla hatalı şifre. 15 dakika sonra tekrar dene ya da şifreni sıfırla.", TENANT_MISMATCH: "Bu hesap bu alana giremez.",
  REAUTH_REQUIRED: "Bu işlem için şifreni tekrar girmen gerekiyor.", REAUTH_INVALID: "Doğrulama geçerli değil.", REAUTH_EXPIRED: "Doğrulamanın süresi doldu.",
  REAUTH_USER_MISMATCH: "Doğrulama başka bir hesaba ait.", REAUTH_SCOPE_MISMATCH: "Doğrulama bu işlem için geçerli değil.", STEP_UP_REQUIRED: "Bu işlem ek doğrulama gerektiriyor.",
  NOT_FOUND: "Kayıt bulunamadı.", CONFLICT: "İşlem çakıştı. Yenileyip tekrar dene.", DUPLICATE_KEY: "Aynı anahtarla bir kayıt zaten var.",
  STALE_VERSION: "Bu kayıt başka bir yerden değiştirildi. Yenileyip tekrar dene.", IN_USE: "Kayıt kullanımda olduğu için işlem yapılamadı.",
  IDEMPOTENCY_KEY_IN_FLIGHT: "Aynı istek hâlâ işleniyor. Birazdan tekrar dene.",
  PAYLOAD_TOO_LARGE: "Gönderilen veri sınırı aşıyor.", FILE_TOO_LARGE: "Dosya boyut sınırını aşıyor.",
  UNPROCESSABLE: "İstek işlenemedi.", INVALID_STATE_TRANSITION: "Bu durum değişikliğine izin verilmiyor.",
  IDEMPOTENCY_KEY_PAYLOAD_MISMATCH: "Bu istek anahtarı farklı bir istek için kullanılmış.", NOT_RUNTIME_MUTABLE: "Bu ayar çalışırken değiştirilemez.",
  WRITES_DISABLED: "Yazma işlemleri şu anda kilitli.", RATE_LIMITED: "Çok fazla istek. Birazdan tekrar dene.", LOGIN_RATE_LIMITED: "Çok fazla giriş denemesi. Birazdan tekrar dene.",
  INTERNAL_ERROR: "Beklenmeyen bir hata oluştu.", TENANT_CONTEXT_MISSING: "Beklenmeyen bir hata oluştu.", SERVICE_UNAVAILABLE: "Bağlı olunan bir servis şu anda kullanılamıyor.",
};

// Production keeps only these `details` keys, per code (standards/error-handling.md §Body and production `details`).
export const DETAILS_EXPOSED_IN_PROD: Readonly<Partial<Record<ErrorCode, readonly string[]>>> = {
  VALIDATION_ERROR: ["formErrors", "fieldErrors"], MFA_REQUIRED: ["pendingToken", "enrolled"], STEP_UP_REQUIRED: ["level", "challenge"],
  DUPLICATE_KEY: ["fields"], IN_USE: ["count", "reason"], IDEMPOTENCY_KEY_IN_FLIGHT: ["retryAfterSeconds"], UNPROCESSABLE: ["missing"],
  RATE_LIMITED: ["retryAfterSeconds"], WRITES_DISABLED: ["lock"],
};

// Not an HttpException: the filter is the only translation point (standards/error-handling.md).
export class AppError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: ErrorCode,
    message: string,                                     // tr-TR, user-facing
    readonly details?: unknown,                          // machine tokens only
    readonly headers?: Readonly<Record<string, string>>, // e.g. Retry-After — written by the filter
    readonly isOperational = true,
  ) {
    super(message);
    this.name = "AppError";
  }
}
```

## `src/core/errors/errors.ts`

```ts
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
```

`src/core/errors/index.ts` re-exports `app-error.ts`, `errors.ts` and the filter. Adding a code
needs the union entry, the status and message rows, the factory, the catalog row and its
`DETAILS_EXPOSED_IN_PROD` decision — in one change; `tests/unit/error-catalog.test.ts` fails when they disagree.

## `src/core/errors/exception.filter.ts`

Registered as `APP_FILTER` by the root modules that serve HTTP ([README.md](README.md)).
Everything a handler, guard, interceptor or pipe throws ends here; nothing else writes an error body.

```ts
import { Catch, HttpException, Inject, type ArgumentsHost, type ExceptionFilter } from "@nestjs/common";
import type { FastifyReply, FastifyRequest } from "fastify";
import { ZodError } from "zod";
import { isProd } from "#config/env.js";
import { dbFailure } from "#db/failure.js";
import { getContext, type RequestContext } from "#core/context/request-context.js";
import { logger } from "#core/logging/index.js";
import { redact, redactText } from "#core/security/redact.js";
import { flattenIssues } from "#core/validation/issues.js";
import { AppError, DETAILS_EXPOSED_IN_PROD, ERROR_MESSAGE } from "./app-error.js";
import { Errors } from "./errors.js";

/** Bound by AuditModule (`{ provide: DETACHED_AUDIT, useExisting: AuditService }`) — the kernel never
 *  imports a module. `recordDetached` never rejects: a failed append logs AUDIT_APPEND_FAILED itself. */
export const DETACHED_AUDIT = Symbol("app:detached-audit");
export interface DetachedAudit { recordDetached(entry: { action: string; result: "DENIED" | "FAILED"; reason: string }): Promise<void> }

// Guard refusals and an out-of-scope 404 on a state-changing route get their DENIED row here (security/audit-and-reauth.md).
const DENIED_CODES = new Set(["RATE_LIMITED", "LOGIN_RATE_LIMITED", "TOKEN_MISSING", "TOKEN_INVALID", "TOKEN_EXPIRED", "SESSION_REVOKED",
  "CSRF_TOKEN_INVALID", "PERMISSION_DENIED", "REAUTH_REQUIRED", "STEP_UP_REQUIRED", "NOT_FOUND"]);
const READ_METHODS = new Set(["GET", "HEAD", "OPTIONS"]);

@Catch()
export class GlobalExceptionFilter implements ExceptionFilter {
  constructor(@Inject(DETACHED_AUDIT) private readonly audit: DetachedAudit) {}

  catch(exception: unknown, host: ArgumentsHost): void {
    const request = host.switchToHttp().getRequest<FastifyRequest>();
    const reply = host.switchToHttp().getResponse<FastifyReply>();
    const ctx = getContext();
    const error = toAppError(exception, request.method);
    this.log(error, exception, request, ctx);
    if (exception instanceof AppError && DENIED_CODES.has(error.code) && !READ_METHODS.has(request.method)) {
      void this.audit.recordDetached({   // action: the route's @Audit action, else its @RequirePermission key,
        action: ctx?.auditAction ?? `${request.method} ${request.routeOptions.url ?? "unmatched"}`,   // else METHOD url
        result: "DENIED", reason: error.code,
      });
    }
    for (const [name, value] of Object.entries(error.headers ?? {})) void reply.header(name, value);
    const is5xx = error.statusCode >= 500;
    const details = is5xx ? undefined : exposedDetails(error);   // a 5xx never sends details
    void reply.status(error.statusCode).send({
      error: {
        code: error.code,
        // 5xx: the fixed sentence — the real cause, the details and the stack stay in the log line.
        message: is5xx ? ERROR_MESSAGE.INTERNAL_ERROR : redactText(error.message),
        ...(details !== undefined ? { details: redact(details) } : {}),
        ...(ctx?.requestId ? { requestId: ctx.requestId } : {}),   // also the X-Request-Id header (onRequest hook)
      },
    });
  }

  private log(error: AppError, raw: unknown, request: FastifyRequest, ctx?: RequestContext): void {
    const meta = { method: request.method, path: request.url.split("?", 1)[0], status: error.statusCode, code: error.code };
    if (error.statusCode >= 500) {
      logger.error("UNHANDLED_ERROR", { ...meta, details: error.details, cause: raw instanceof Error ? raw.message : String(raw),
        stack: raw instanceof Error ? raw.stack : undefined });
    } else if ([401, 403, 423, 429].includes(error.statusCode)) {
      logger.warn("CLIENT_ERROR", { ...meta, actorId: ctx?.actor?.id });   // log only; detection reads security events and audit rows
    } else {
      logger.debug("REQUEST_REJECTED", meta);                              // expected 4xx, kept out of the noise floor
    }
  }
}

// Production: only the keys DETAILS_EXPOSED_IN_PROD lists for the code; dev and test send them all.
function exposedDetails({ code, details }: AppError): unknown {
  if (!isProd || details === undefined) return details;
  const kept = Object.entries(details ?? {}).filter(([key]) => DETAILS_EXPOSED_IN_PROD[code]?.includes(key));
  return kept.length > 0 ? Object.fromEntries(kept) : undefined;
}

// One fixed tr-TR sentence per framework case: never the framework's text, never its error code.
const FRAMEWORK_SENTENCE: Record<number, string> = { 413: "Gönderilen veri 1 MiB sınırını aşıyor.", 415: "Bu içerik türü desteklenmiyor." };
const MALFORMED_REQUEST = "İstek okunamadı. Sayfayı yenileyip tekrar dene.";   // malformed JSON, any other 4xx

// The first-match table of standards/error-handling.md §GlobalExceptionFilter. Repositories do not pre-translate.
function toAppError(exception: unknown, method: string): AppError {
  if (exception instanceof AppError) return exception;
  if (exception instanceof ZodError) return Errors.validation(flattenIssues(exception));   // a service's bare parse
  const db = dbFailure(exception);
  if (db?.code === "P2002" || db?.sqlState === "23505") return Errors.duplicate(db.fields);
  if (db?.code === "P2025") return Errors.notFound();
  if (db?.code === "P2003" || db?.sqlState === "23503") return method === "DELETE" ? Errors.inUse()
    : Errors.unprocessable("UNPROCESSABLE", { missing: db.fields });
  if (db?.code === "P1001" || db?.code === "P1002" || db?.code === "P1017") return Errors.serviceUnavailable("postgres");
  const status = exception instanceof HttpException ? exception.getStatus() : (exception as { statusCode?: unknown } | null)?.statusCode;
  if (exception instanceof HttpException && (status === 404 || status === 401 || status === 403)) {   // unknown route too
    return status === 404 ? Errors.notFound() : status === 401 ? Errors.unauthorized("TOKEN_MISSING") : Errors.forbidden("PERMISSION_DENIED");
  }
  if (typeof status === "number" && status >= 400 && status < 500) {   // malformed JSON, body over 1 MiB, media type
    return Errors.validation({ formErrors: [FRAMEWORK_SENTENCE[status] ?? MALFORMED_REQUEST], fieldErrors: {} });
  }
  return Errors.internal();                                        // isOperational: false; the log keeps the stack
}
```

## `src/core/http/response.ts`

Helpers **return** the envelope; the handler returns it; the status comes from `@HttpCode`
(Nest defaults `@Post` to 201). Nothing in a controller or service touches the Fastify reply.

```ts
export interface Envelope<T> { data: T; meta?: Record<string, unknown> }
export interface PaginationMeta { page: number; limit: number; total: number; totalPages: number; hasNext: boolean; hasPrev: boolean }
export interface Paginated<T> { data: T[]; meta: { pagination: PaginationMeta } }
export interface CursorPaginated<T> { data: T[]; meta: { cursor: { next: string | null; hasMore: boolean } } }

export function success<T>(data: T, meta?: Record<string, unknown>): Envelope<T> {
  return meta && Object.keys(meta).length > 0 ? { data, meta } : { data };   // never `meta: {}`
}
export function created<T>(data: T): Envelope<T> { return { data }; }        // pair with @HttpCode(201)
export function noContent(): undefined { return undefined; }                   // pair with @HttpCode(204): no body, not `{}`

export function paginated<T>(input: { data: T[]; page: number; limit: number; total: number }): Paginated<T> {
  const { data, page, limit, total } = input;
  const totalPages = Math.max(1, Math.ceil(total / limit));     // the last three fields are DERIVED here
  return {
    data,                                                        // data IS the array — never data.rows
    meta: { pagination: { page, limit, total, totalPages, hasNext: page < totalPages, hasPrev: page > 1 } },
  };
}

// Append-only resources (audit_logs, security_events, job_runs): never offset pages.
export function cursorPage<T>(input: { data: T[]; next: string | null }): CursorPaginated<T> {
  return { data: input.data, meta: { cursor: { next: input.next, hasMore: input.next !== null } } };
}
```

HARD RULE: adding a top-level envelope field is a breaking change — extend `meta` instead.

## `src/core/http/returns.decorator.ts`

```ts
import "reflect-metadata";
import type { ZodType } from "zod";

export const RESPONSE_SCHEMA = Symbol("app:response-schema");

export interface ResponseSchemaMeta {
  schema: ZodType | null;          // the `data` payload; null = 204 without a body
  list?: "page" | "cursor";        // absent = single value; page → paginated(), cursor → cursorPage()
  status: number; description?: string;
}

/** Declares the success `data` of the envelope. `npm run openapi:export` reads this metadata with
 *  the input schemas; a handler without `@Returns` fails the boot and the export (standards/openapi.md). */
export const Returns = (schema: ZodType | null, options: { status?: number; list?: "page" | "cursor"; description?: string } = {}) =>
  (target: object, propertyKey: string | symbol, descriptor: PropertyDescriptor): PropertyDescriptor => {
    const meta: ResponseSchemaMeta = { ...options, schema, status: options.status ?? (schema === null ? 204 : 200) };
    Reflect.defineMetadata(RESPONSE_SCHEMA, meta, target, propertyKey);
    return descriptor;
  };
```

## Anti-patterns (greppable)

- `new Error(` or `new AppError(` in `src/modules/**`; `HttpException` anywhere outside this filter.
- `@Res()` in a controller; `reply.send(` outside `exception.filter.ts`.
- `res.json({` / `{ data: { rows` — the envelope helpers are the only writers of the shape.
- A `message` outside tr-TR, a `code` outside English, or a factory name missing from the catalog.

See also: [../../standards/error-handling.md](../../standards/error-handling.md) · [../../standards/response-format.md](../../standards/response-format.md) ·
[../../standards/pagination.md](../../standards/pagination.md) · [../../standards/openapi.md](../../standards/openapi.md) · [../../backend/services.md](../../backend/services.md) ·
[validate-decorator.md](validate-decorator.md) · [logger-and-time-async.md](logger-and-time-async.md)

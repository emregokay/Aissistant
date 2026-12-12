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

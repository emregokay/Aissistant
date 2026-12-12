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
  client?: { platform?: string; appVersion?: string };   // X-App-Platform (picks the transport, security/auth.md), X-App-Version
  session?: { id: string; authVia: "cookie" | "bearer"; reauthStampAt?: Date | null };   // AuthGuard; absent for the dev API key
  authVia?: "cookie" | "bearer" | "api_key";  // AuthGuard: which credential authenticated the actor
  requiredPermission?: PermKey;              // PermissionGuard: the access row and the DENIED audit row read it
  auditAction?: string;                      // @Audit
  jobId?: string;                            // job_runs.id, set by the scheduler runner (log binding)
  queryBudget?: number;                      // a batch route's own N+1 threshold (database/indexing-and-performance.md)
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

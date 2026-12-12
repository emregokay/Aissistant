import type { PermKey } from "#constants/permissions.js";
import type { RequestContext } from "#core/context/request-context.js";

// Bound and exported by the owning module: { provide: SESSION_RESOLVER, useExisting: SessionService }
export const SESSION_RESOLVER = Symbol("app:session-resolver");    // IdentityModule → SessionService
export const PERMISSION_SOURCE = Symbol("app:permission-source");  // AuthorizationModule → AuthorizationService

export interface ActiveUser { id: string; displayName: string; tenantId?: string; sessionId: string; authVia: "cookie" | "bearer"; reauthStampAt?: Date | null }
export interface SessionResolver {
  /** Reads the session row by `sid` and the user cache: revoked or password-changed → SESSION_REVOKED; inactive → USER_INACTIVE_OR_BANNED. */
  resolve(claims: { sub: string; sid: string; iat: number }, authVia: "cookie" | "bearer"): Promise<ActiveUser>;
}
export interface PermissionSource { permissionsOf(ctx: RequestContext): Promise<ReadonlySet<PermKey>> }

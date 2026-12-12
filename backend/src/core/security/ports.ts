import type { PermKey } from "#constants/permissions.js";
import type { RequestContext } from "#core/context/request-context.js";

// Bound and exported by the owning module: { provide: SESSION_RESOLVER, useExisting: SessionService }
export const SESSION_RESOLVER = Symbol("app:session-resolver");    // IdentityModule → SessionService
export const PERMISSION_SOURCE = Symbol("app:permission-source");  // AuthorizationModule → AuthorizationService

export interface ActiveUser { id: string; displayName: string; tenantId?: string; sessionId: string; authVia: "cookie" | "bearer"; reauthStampAt?: Date | null }
/** A caller authenticated by the development API key: an actor with no session row (security/auth.md §Development API key). */
export interface KeyUser { id: string; displayName: string }
export interface SessionResolver {
  /** Reads the session row by `sid` and the user cache: revoked or password-changed → SESSION_REVOKED; inactive → USER_INACTIVE_OR_BANNED. */
  resolve(claims: { sub: string; sid: string; iat: number }, authVia: "cookie" | "bearer"): Promise<ActiveUser>;
  /** Called only after the guard matched DEV_API_KEY: the owner, or USER_INACTIVE_OR_BANNED / TOKEN_INVALID when there is none. */
  resolveDevApiKey(): Promise<KeyUser>;
}
export interface PermissionSource { permissionsOf(ctx: RequestContext): Promise<ReadonlySet<PermKey>> }

import { Injectable } from "@nestjs/common";
import type { PermKey } from "#constants/permissions.js";
import type { RequestContext } from "#core/context/request-context.js";
import { logger } from "#core/logging/index.js";
import type { ActiveUser, PermissionSource, SessionResolver } from "#core/security/ports.js";

/** STAND-IN until the identity module (users, sessions, permissions) exists: it satisfies the three ports the kernel
 *  injects. Nothing issues tokens yet, so `resolve` is unreachable in practice; it still refuses everything with no
 *  permissions rather than trusting a claim. Replace with the real SessionService / AuthorizationService / AuditService. */
@Injectable()
export class IdentityStub implements SessionResolver, PermissionSource {
  async resolve(): Promise<ActiveUser> { throw new Error("IDENTITY_NOT_IMPLEMENTED"); }
  async permissionsOf(_ctx: RequestContext): Promise<ReadonlySet<PermKey>> { return new Set(); }
  async recordDetached(entry: { action: string; result: "DENIED" | "FAILED"; reason: string }): Promise<void> {
    logger.warn("AUDIT_DETACHED_STUB", { action: entry.action, result: entry.result, reason: entry.reason });
  }
}

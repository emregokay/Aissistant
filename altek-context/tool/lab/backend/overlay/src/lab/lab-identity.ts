import { Injectable } from "@nestjs/common";
import { PERMS, type PermKey } from "#constants/permissions.js";
import type { RequestContext } from "#core/context/request-context.js";
import type { ActiveUser, PermissionSource, SessionResolver } from "#core/security/ports.js";

export const LAB_DENIED: { audited: string[] } = { audited: [] };
@Injectable()
export class LabIdentity implements SessionResolver, PermissionSource {
  async resolve(claims: { sub: string; sid: string; iat: number }, authVia: "cookie" | "bearer"): Promise<ActiveUser> {
    return { id: claims.sub, displayName: "lab", sessionId: claims.sid, authVia, tenantId: "t1" };
  }
  async permissionsOf(ctx: RequestContext): Promise<ReadonlySet<PermKey>> {
    return ctx.session?.id === "no-perms" ? new Set() : new Set([PERMS.COMMENT_READ, PERMS.COMMENT_WRITE]);
  }
  async recordDetached(entry: { action: string; result: "DENIED" | "FAILED"; reason: string }): Promise<void> { LAB_DENIED.audited.push(`${entry.reason} ${entry.action}`); }
}

import { Injectable } from "@nestjs/common";
import { PERMS, type PermKey } from "#constants/permissions.js";
import type { RequestContext } from "#core/context/request-context.js";
import type { PermissionSource } from "#core/security/ports.js";

const EVERY_KEY: ReadonlySet<PermKey> = new Set<PermKey>(Object.values(PERMS));

/** The PERMISSION_SOURCE port. No RBAC (single-user product): an authenticated user holds every key of the catalog;
 *  anything else (a SYSTEM actor, no actor) holds none. The guard chain keeps its shape for the day roles land. */
@Injectable()
export class AuthorizationService implements PermissionSource {
  async permissionsOf(ctx: RequestContext): Promise<ReadonlySet<PermKey>> {
    return ctx.actor?.type === "USER" ? EVERY_KEY : new Set();
  }
}

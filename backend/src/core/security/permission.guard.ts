import { Inject, Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { PermKey } from "#constants/permissions.js";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { AUTHENTICATED, IS_PUBLIC, REQUIRE_PERMISSION } from "./decorators.js";
import { PERMISSION_SOURCE, type PermissionSource } from "./ports.js";
@Injectable()
export class PermissionGuard implements CanActivate {
  constructor(private readonly reflector: Reflector, @Inject(PERMISSION_SOURCE) private readonly authz: PermissionSource) {}

  async canActivate(execution: ExecutionContext): Promise<boolean> {
    const targets = [execution.getHandler(), execution.getClass()];
    if (this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, targets)) return true;
    const ctx = requireContext();
    if (!ctx.actor) throw Errors.unauthorized("TOKEN_MISSING");
    const key = this.reflector.getAllAndOverride<PermKey | undefined>(REQUIRE_PERMISSION, targets);
    if (!key) {   // @Authenticated: the credential suffices. No marker at all: refused here AND at boot.
      if (this.reflector.getAllAndOverride(AUTHENTICATED, targets)) return true;
      throw Errors.forbidden("PERMISSION_DENIED");
    }
    // No bypass on any role name: a super-admin role is a bundle of keys, not a flag.
    ctx.actor.permissions = await this.authz.permissionsOf(ctx);
    if (!ctx.actor.permissions.has(key)) throw Errors.forbidden("PERMISSION_DENIED");   // KEY only; row scope is the service's (404)
    return true;
  }
}

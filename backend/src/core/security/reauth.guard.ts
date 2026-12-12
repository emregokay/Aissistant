import { Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { FastifyRequest } from "fastify";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { REQUIRE_REAUTH } from "./decorators.js";
import { verifyReauthToken } from "./reauth-token.js";

@Injectable()
export class ReauthGuard implements CanActivate {
  constructor(private readonly reflector: Reflector) {}

  canActivate(execution: ExecutionContext): boolean {
    const marker = this.reflector.getAllAndOverride<{ scope?: string } | undefined>(REQUIRE_REAUTH, [execution.getHandler(), execution.getClass()]);
    if (!marker) return true;                        // a route without the marker passes
    const actor = requireContext().actor;
    if (!actor) throw Errors.unauthorized("TOKEN_MISSING");
    const header = execution.switchToHttp().getRequest<FastifyRequest>().headers["x-reauth-token"];
    if (typeof header !== "string" || header === "") throw Errors.forbidden("REAUTH_REQUIRED");
    verifyReauthToken(header, actor.id, marker.scope);
    return true;
  }
}

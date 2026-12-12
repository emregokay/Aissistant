import { Inject, Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { FastifyRequest } from "fastify";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { IS_PUBLIC } from "./decorators.js";
import { SESSION_RESOLVER, type SessionResolver } from "./ports.js";
import { verifyAccessToken } from "./tokens.js";   // TOKEN_INVALID, TOKEN_EXPIRED

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private readonly reflector: Reflector, @Inject(SESSION_RESOLVER) private readonly sessions: SessionResolver) {}

  async canActivate(execution: ExecutionContext): Promise<boolean> {
    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, [execution.getHandler(), execution.getClass()]);
    const request = execution.switchToHttp().getRequest<FastifyRequest>();
    const bearer = request.headers.authorization?.startsWith("Bearer ") ? request.headers.authorization.slice(7) : undefined;
    const token = bearer ?? request.cookies?.["__Host-access"];
    if (!token) {
      if (isPublic) return true;
      throw Errors.unauthorized("TOKEN_MISSING");
    }
    // A credential on a @Public() route that fails verification leaves the caller anonymous: public routes never answer 401.
    let claims: { sub: string; sid: string; iat: number };
    try { claims = await verifyAccessToken(token); } catch (error) { if (isPublic) return true; throw error; }

    const user = await this.sessions.resolve(claims, bearer ? "bearer" : "cookie");
    const ctx = requireContext();
    ctx.session = { id: user.sessionId, authVia: user.authVia, reauthStampAt: user.reauthStampAt };
    ctx.actor = { type: "USER", id: user.id, displayName: user.displayName, permissions: new Set() };
    ctx.tenantId = user.tenantId;                      // absent without multi-tenancy
    return true;
  }
}

import { Inject, Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { FastifyRequest } from "fastify";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { IS_PUBLIC } from "./decorators.js";
import { devApiKeyMatches } from "./dev-api-key.js";   // constant-time; false for every input when DEV_API_KEY is unset
import { SESSION_RESOLVER, type SessionResolver } from "./ports.js";
import { verifyAccessToken } from "./tokens.js";   // TOKEN_INVALID, TOKEN_EXPIRED

const header = (request: FastifyRequest, name: string): string | undefined => {
  const value = request.headers[name];
  return Array.isArray(value) ? value[0] : value;
};

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private readonly reflector: Reflector, @Inject(SESSION_RESOLVER) private readonly sessions: SessionResolver) {}

  async canActivate(execution: ExecutionContext): Promise<boolean> {
    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, [execution.getHandler(), execution.getClass()]);
    const request = execution.switchToHttp().getRequest<FastifyRequest>();
    const bearer = request.headers.authorization?.startsWith("Bearer ") ? request.headers.authorization.slice(7) : undefined;
    const apiKey = header(request, "x-api-key");
    if (apiKey !== undefined) return this.viaDevApiKey(apiKey, bearer !== undefined, isPublic);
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
    ctx.authVia = user.authVia;
    ctx.actor = { type: "USER", id: user.id, displayName: user.displayName, permissions: new Set() };
    ctx.tenantId = user.tenantId;                      // absent without multi-tenancy
    return true;
  }

  /** X-Api-Key (development only: env.ts refuses DEV_API_KEY in production). Two credentials on one request → 400. */
  private async viaDevApiKey(presented: string, alsoBearer: boolean, isPublic: boolean): Promise<boolean> {
    if (alsoBearer) throw Errors.badRequest();
    if (!devApiKeyMatches(presented)) {
      if (isPublic) return true;
      throw Errors.unauthorized("TOKEN_INVALID");
    }
    const user = await this.sessions.resolveDevApiKey();
    const ctx = requireContext();
    ctx.authVia = "api_key";                           // no session row: CSRF has nothing to bind, logout revokes nothing
    ctx.actor = { type: "USER", id: user.id, displayName: user.displayName, permissions: new Set() };
    return true;
  }
}

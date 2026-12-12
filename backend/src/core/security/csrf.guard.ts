import { Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { FastifyRequest } from "fastify";
import { env } from "#config/env.js";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { verifyCsrfToken } from "./csrf-token.js";   // HMAC over the session id, timingSafeEqual (security/csrf.md)
const UNSAFE = new Set(["POST", "PUT", "PATCH", "DELETE"]);
const hasAuthCookie = (request: FastifyRequest) => Boolean(request.cookies?.["__Host-access"] ?? request.cookies?.["__Secure-refresh"]);

@Injectable()
export class CsrfGuard implements CanActivate {
  constructor(private readonly reflector: Reflector) {}
  canActivate(execution: ExecutionContext): boolean {
    const request = execution.switchToHttp().getRequest<FastifyRequest>();
    // Exactly when: a write method AND an auth cookie present AND no Bearer header.
    const enforce = UNSAFE.has(request.method) && hasAuthCookie(request) && !request.headers.authorization?.startsWith("Bearer ");
    if (!enforce) return true;
    if (request.headers["sec-fetch-site"] === "cross-site") throw Errors.forbidden("CSRF_TOKEN_INVALID");
    if (request.headers.origin !== undefined && request.headers.origin !== env.PANEL_ORIGIN) throw Errors.forbidden("CSRF_TOKEN_INVALID");
    const ctx = requireContext();
    if (!ctx.session?.id) return true;   // no verified session to bind: AuthGuard already answered, or the route is public
    const header = request.headers["x-csrf-token"];
    const presented = Array.isArray(header) ? header[0] : header;
    if (!presented || !verifyCsrfToken(presented, ctx.session.id)) throw Errors.forbidden("CSRF_TOKEN_INVALID");
    return true;
  }
}

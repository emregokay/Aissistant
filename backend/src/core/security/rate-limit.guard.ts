import { Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { FastifyReply, FastifyRequest } from "fastify";
import { env } from "#config/env.js";
import { Errors, type ErrorCode } from "#core/errors/index.js";
import { securityLogger } from "#core/logging/index.js";
import { isRedisUp, redis } from "#infra/redis.js";
import { RATE_LIMIT } from "./decorators.js";

// security/rate-limit.md: named budgets, ceilings from #config/env only, a fixed window in Redis (INCR + EXPIRE NX + TTL
// in one MULTI). This guard runs FIRST in the chain, before auth, so every budget here keys on the client address
// (Fastify resolved it through TRUSTED_PROXY_HOPS). The authenticated per-user stage is not built yet.
interface Budget { max: number; windowSeconds: number; code: ErrorCode; skipSuccessful?: boolean }
const BUDGETS: Readonly<Record<string, Budget>> = {
  base:  { max: env.RATE_LIMIT_GLOBAL_MAX, windowSeconds: 60, code: "RATE_LIMITED" },
  auth:  { max: env.RATE_LIMIT_AUTH_MAX, windowSeconds: 60, code: "RATE_LIMITED" },
  login: { max: env.RATE_LIMIT_LOGIN_MAX, windowSeconds: 60, code: "LOGIN_RATE_LIMITED", skipSuccessful: true },
};

@Injectable()
export class RateLimitGuard implements CanActivate {
  constructor(private readonly reflector: Reflector) {}

  async canActivate(execution: ExecutionContext): Promise<boolean> {
    const request = execution.switchToHttp().getRequest<FastifyRequest>();
    const reply = execution.switchToHttp().getResponse<FastifyReply>();
    if (!(request.routeOptions.url ?? "").startsWith("/api/")) return true;           // probes are exempt
    const meta = this.reflector.getAllAndOverride<{ budget: string } | undefined>(RATE_LIMIT, [execution.getHandler(), execution.getClass()]);
    const name = meta?.budget ?? "base";
    const budget = BUDGETS[name];
    if (!budget) throw Errors.internal();                                              // a typo fails closed, never unlimited
    const key = `rl:${name}:ip:${request.ip}`;
    const counted = await this.count(key, budget.windowSeconds);
    if (!counted) return true;                                                         // Redis down: pass, loudly
    const [count, ttl] = counted;
    void reply.header("RateLimit-Limit", String(budget.max));
    void reply.header("RateLimit-Remaining", String(Math.max(0, budget.max - count)));
    void reply.header("RateLimit-Reset", String(ttl));
    if (count > budget.max) throw Errors.tooMany(ttl, budget.code);
    // skipSuccessfulRequests: a successful sign-in gives its hit back, so only failures spend the budget.
    if (budget.skipSuccessful) reply.raw.once("finish", () => { if (reply.statusCode < 400) void redis.decr(key).catch(() => undefined); });
    return true;
  }

  private async count(key: string, windowSeconds: number): Promise<[number, number] | undefined> {
    if (!isRedisUp()) { securityLogger.warn("RATE_LIMIT_BACKEND_UNAVAILABLE", { key: key.split(":ip:")[0] }); return undefined; }
    try {
      const replies = await redis.multi().incr(key).expire(key, windowSeconds, "NX").ttl(key).exec();
      const count = replies?.[0]?.[1];
      const ttl = replies?.[2]?.[1];
      if (typeof count !== "number" || typeof ttl !== "number") throw new Error("RATE_LIMIT_NOT_COUNTED");
      return [count, ttl > 0 ? ttl : windowSeconds];
    } catch (error) {
      securityLogger.warn("RATE_LIMIT_BACKEND_UNAVAILABLE", { error });
      return undefined;
    }
  }
}

# Core module: access and refresh tokens, the reauth guard, attempt counters

Canonical for: `#core/security/tokens`, `ReauthGuard` with its stateless token, and `#core/security/attempts`, the counters of the account flows. Rules: [security/auth.md](security/auth.md), [security/audit-and-reauth.md](security/audit-and-reauth.md); this is the code.

<!-- IF:not auth.session_model=server_session -->
## `src/core/security/tokens.ts`

```ts
import { SignJWT, errors, jwtVerify, type JWTPayload } from "jose";
import { env } from "#config/env.js";
import { Errors } from "#core/errors/index.js";

// HARD RULE: jose is called here and nowhere else. `typ` keeps an access token from being replayed as a refresh token;
// `kid` lets a key rotate with a verification window.
export interface AccessClaims { sub: string; sid: string; iat: number; typ: "access" }
export interface RefreshClaims { sub: string; sid: string; fam: string; jti: string; iat: number; typ: "refresh" }
type TokenType = (AccessClaims | RefreshClaims)["typ"];

const KID = "k1";
const key = (secret: string | undefined) => new TextEncoder().encode(secret);   // env.ts refuses an api role without the secrets

const sign = (payload: JWTPayload, secret: string | undefined, ttl: string): Promise<string> =>
  new SignJWT(payload).setProtectedHeader({ alg: "HS256", kid: KID }).setIssuedAt().setExpirationTime(ttl).sign(key(secret));

export const issueAccessToken = (input: { userId: string; sessionId: string }): Promise<string> =>
  sign({ sub: input.userId, sid: input.sessionId, typ: "access" }, env.JWT_ACCESS_SECRET, env.JWT_ACCESS_TTL);

export const issueRefreshToken = (input: { userId: string; sessionId: string; familyId: string; jti: string }): Promise<string> =>
  sign({ sub: input.userId, sid: input.sessionId, fam: input.familyId, jti: input.jti, typ: "refresh" }, env.JWT_REFRESH_SECRET, env.JWT_REFRESH_TTL);

// Every failure lands on a code the client branches on.
async function verify<T>(token: string, secret: string | undefined, typ: TokenType): Promise<T> {
  try {
    const { payload } = await jwtVerify(token, key(secret), { algorithms: ["HS256"] });
    if (payload.typ === typ) return payload as T;
  } catch (error) {
    if (error instanceof errors.JWTExpired) throw Errors.unauthorized("TOKEN_EXPIRED");
  }
  throw Errors.unauthorized("TOKEN_INVALID");
}

export const verifyAccessToken = (token: string) => verify<AccessClaims>(token, env.JWT_ACCESS_SECRET, "access");
export const verifyRefreshToken = (token: string) => verify<RefreshClaims>(token, env.JWT_REFRESH_SECRET, "refresh");
```
<!-- /IF -->

<!-- IF:not auth.step_up_levels -->
## `src/core/security/reauth-token.ts`

```ts
import { createHmac, randomUUID, timingSafeEqual } from "node:crypto";
import { env } from "#config/env.js";
import { Errors } from "#core/errors/index.js";

interface Payload { v: "r1"; uid: string; scope: string | null; exp: number; jti: string }
const mac = (encoded: string) => createHmac("sha256", env.ADMIN_REAUTH_SECRET ?? "").update(encoded).digest();

export function issueReauthToken(userId: string, scope: string | null = null): { token: string; expiresAt: number } {
  const exp = Date.now() + env.ADMIN_REAUTH_TTL_MS;
  const encoded = Buffer.from(JSON.stringify({ v: "r1", uid: userId, scope, exp, jti: randomUUID() } satisfies Payload)).toString("base64url");
  return { token: `${encoded}.${mac(encoded).toString("base64url")}`, expiresAt: exp };
}

export function verifyReauthToken(token: string, userId: string, requiredScope?: string): void {
  const [encoded, signature] = token.split(".");
  const given = Buffer.from(signature ?? "", "base64url");
  const expected = mac(encoded ?? "");
  if (!encoded || given.length !== expected.length || !timingSafeEqual(given, expected)) throw Errors.forbidden("REAUTH_INVALID");
  const payload = JSON.parse(Buffer.from(encoded, "base64url").toString()) as Payload;
  if (payload.exp <= Date.now()) throw Errors.forbidden("REAUTH_EXPIRED");
  if (payload.uid !== userId) throw Errors.forbidden("REAUTH_USER_MISMATCH");
  if (requiredScope && payload.scope !== requiredScope) throw Errors.forbidden("REAUTH_SCOPE_MISMATCH");
}
```

## `src/core/security/reauth.guard.ts`

```ts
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
```
<!-- /IF -->

<!-- IF:auth.enabled -->
## `src/core/security/attempts.ts`

Counters per account, shared by every instance: the lockout and the reset-mail cooldown ([security/account-flows.md](security/account-flows.md)).

```ts
import { logger } from "#core/logging/index.js";
import { isRedisUp, redis } from "#infra/redis.js";

// The window runs from the first hit and a later hit never moves it, so nobody keeps a cooldown shut by asking again.
// The map keeps one process honest only while Redis is down: never the store (fence `resilience`: Redis stopped is no 500).
const LOCAL_MAX = 10_000;
const local = new Map<string, { count: number; until: number }>();
const liveLocal = (key: string) => {
  const row = local.get(key);
  if (row && row.until < Date.now()) { local.delete(key); return undefined; }
  return row;
};

async function viaRedis<T>(run: () => Promise<T>): Promise<T | undefined> {
  if (!isRedisUp()) return undefined;
  try { return await run(); } catch (error) { logger.warn("ATTEMPT_STORE_FAILED", { error }); return undefined; }
}

/** One more hit; answers the count in this window. */
export async function hitAttempt(key: string, ttlSeconds: number): Promise<number> {
  const shared = await viaRedis(async () => {
    // One MULTI: a process that dies between INCR and EXPIRE leaves a key with no TTL, an account locked for ever. NX needs Redis 7.
    const replies = await redis.multi().incr(key).expire(key, ttlSeconds, "NX").exec();
    const count = replies?.[0]?.[1];
    if (typeof count !== "number") throw new Error("ATTEMPT_NOT_COUNTED");
    return count;
  });
  if (shared !== undefined) return shared;
  const row = liveLocal(key) ?? { count: 0, until: Date.now() + ttlSeconds * 1000 };
  row.count += 1;
  if (local.size >= LOCAL_MAX && !local.has(key)) local.delete(local.keys().next().value as string);
  local.set(key, row);
  return row.count;
}

export async function readAttempts(key: string): Promise<number> {
  const shared = await viaRedis(async () => Number((await redis.get(key)) ?? 0));
  return shared ?? liveLocal(key)?.count ?? 0;
}

export async function clearAttempts(key: string): Promise<void> {
  local.delete(key);
  await viaRedis(() => redis.del(key));
}
```
<!-- /IF -->

See also: [examples/core-modules/auth-and-csrf-guards.md](examples/core-modules/auth-and-csrf-guards.md) · [security/auth.md](security/auth.md) · [security/audit-and-reauth.md](security/audit-and-reauth.md)

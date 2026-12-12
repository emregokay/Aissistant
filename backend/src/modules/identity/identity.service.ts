import { Injectable } from "@nestjs/common";
import { createHash, randomUUID, randomUUIDv7 } from "node:crypto";
import { LOCK_AFTER_FAILURES, LOCK_SECONDS, REFRESH_RACE_WINDOW_MS, lockoutKey } from "#constants/auth.js";
import type { RequestContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { DUMMY_PASSWORD_HASH, hash, needsRehash, verify } from "#core/hash.js";
import { authLogger, timeAsync } from "#core/logging/index.js";
import { clearAttempts, hitAttempt, readAttempts } from "#core/security/attempts.js";
import { expiresAtOf, issueAccessToken, issueRefreshToken, verifyRefreshToken } from "#core/security/tokens.js";
import { PrismaService, withTx, type DbClient } from "#db/index.js";
import { IdentityRepository } from "./identity.repository.js";
import type { LoginInput } from "./identity.schema.js";
import { SecurityEventsService } from "./security-events.service.js";
import { invalidateUserAuthCache } from "./user-auth-cache.js";

const sha256 = (value: string): string => createHash("sha256").update(value).digest("hex");

export interface TokenPair { accessToken: string; refreshToken: string; accessTokenExpiresAt: number }
export interface SessionBundle extends TokenPair { user: { id: string; username: string; displayName: string; createdAt: Date } }

/** Sign-in, rotation and sign-out (security/auth.md, security/account-flows.md). Bearer transport only: the mobile
 *  app is the one client, so tokens always travel in the JSON body. */
@Injectable()
export class AuthService {
  constructor(private readonly prisma: PrismaService, private readonly repo: IdentityRepository, private readonly events: SecurityEventsService) {}

  login(input: LoginInput, ctx: RequestContext): Promise<SessionBundle> {
    return timeAsync("SERVICE:identity.login", async () => {
      const user = await this.repo.findUserForLogin(this.prisma.db, input.username);
      // Lockout (per account) before any compare: a locked account answers USER_LOCKED without spending argon2 time.
      if (user && (await readAttempts(lockoutKey(user.id))) >= LOCK_AFTER_FAILURES) {
        await this.events.record({ eventType: "LOGIN_FAILED", result: "BLOCKED", reason: "USER_LOCKED", userId: user.id }, ctx);
        throw Errors.forbidden("USER_LOCKED");
      }
      // ALWAYS one argon2id verify: an unknown name is compared against the dummy hash, so timing reveals nothing.
      const ok = await verify(input.password, user?.passwordHash ?? DUMMY_PASSWORD_HASH);
      if (!user || !ok) {
        if (user && (await hitAttempt(lockoutKey(user.id), LOCK_SECONDS)) === LOCK_AFTER_FAILURES) {
          await this.events.record({ eventType: "LOCKOUT", result: "BLOCKED", reason: "USER_LOCKED", userId: user.id }, ctx);
        }
        await this.events.record({ eventType: "LOGIN_FAILED", result: "FAILURE", reason: "INVALID_CREDENTIALS", userId: user?.id }, ctx);
        throw Errors.unauthorized("INVALID_CREDENTIALS");             // one code for unknown name and wrong password
      }
      if (!user.isActive) {
        await this.events.record({ eventType: "LOGIN_FAILED", result: "BLOCKED", reason: "USER_INACTIVE_OR_BANNED", userId: user.id }, ctx);
        throw Errors.forbidden("USER_INACTIVE_OR_BANNED");
      }
      await clearAttempts(lockoutKey(user.id));
      if (needsRehash(user.passwordHash)) await this.repo.setPasswordHash(this.prisma.db, user.id, await hash(input.password), false);
      const pair = await this.issue(user.id, randomUUID(), ctx, async (tx, sessionId) => {
        await this.events.record({ eventType: "LOGIN_SUCCESS", result: "SUCCESS", userId: user.id, sessionId }, ctx, tx);
      });
      const me = await this.repo.findMe(this.prisma.db, user.id);
      if (!me) throw Errors.internal();
      return { ...pair, user: me };
    });
  }

  /** Rotation with reuse classification (security/auth.md §Refresh, security/session-variants.md). */
  refresh(refreshToken: string, ctx: RequestContext): Promise<SessionBundle> {
    return timeAsync("SERVICE:identity.refresh", async () => {
      const claims = await verifyRefreshToken(refreshToken);          // TOKEN_INVALID / TOKEN_EXPIRED
      const session = await this.repo.findSessionByRefreshHash(this.prisma.db, sha256(refreshToken));
      if (!session || session.id !== claims.sid || session.userId !== claims.sub) throw Errors.unauthorized("SESSION_REVOKED");
      if (session.revokedAt) {
        if (session.revokeReason !== "ROTATION") throw Errors.unauthorized("SESSION_REVOKED");   // logged out, reused, …: a stale client
        if (Date.now() - session.revokedAt.getTime() <= REFRESH_RACE_WINDOW_MS) throw Errors.unauthorized("REFRESH_TOKEN_STALE");
        // Outside the window: a replay. Revoke this FAMILY (never the user's other sessions) and leave evidence.
        const revoked = await this.repo.revokeFamily(this.prisma.db, session.familyId, "REUSE_DETECTED");
        await this.events.record({ eventType: "TOKEN_REUSE_DETECTED", result: "BLOCKED", reason: "REFRESH_TOKEN_REUSED", userId: session.userId, sessionId: session.id }, ctx);
        authLogger.warn("TOKEN_REUSE_DETECTED", { sessionId: session.id, revoked });
        throw Errors.unauthorized("REFRESH_TOKEN_REUSED");
      }
      if (session.expiresAt.getTime() <= Date.now()) throw Errors.unauthorized("TOKEN_EXPIRED");
      const user = await this.repo.findUserState(this.prisma.db, session.userId);
      if (!user) throw Errors.unauthorized("SESSION_REVOKED");
      if (!user.isActive) throw Errors.forbidden("USER_INACTIVE_OR_BANNED");
      if (user.passwordChangedAt && Math.floor(user.passwordChangedAt.getTime() / 1000) > claims.iat) throw Errors.unauthorized("SESSION_REVOKED");
      const pair = await this.issue(user.id, session.familyId, ctx, async (tx) => {
        // Conditional revoke: of two parallel refreshes with one token exactly one wins; the loser is a race.
        if (!(await this.repo.revokeIfActive(tx, session.id, "ROTATION"))) throw Errors.unauthorized("REFRESH_TOKEN_STALE");
      });
      const me = await this.repo.findMe(this.prisma.db, user.id);
      if (!me) throw Errors.internal();
      return { ...pair, user: me };
    });
  }

  /** `DELETE /sessions`: revokes the session of the presented access token. The dev API key has none: nothing to revoke. */
  logout(ctx: RequestContext): Promise<void> {
    return timeAsync("SERVICE:identity.logout", async () => {
      const sessionId = ctx.session?.id;
      if (!sessionId) return;
      if (await this.repo.revokeIfActive(this.prisma.db, sessionId, "LOGOUT")) {
        await this.events.record({ eventType: "LOGOUT", result: "SUCCESS", userId: ctx.actor?.id, sessionId }, ctx);
      }
    });
  }

  me(ctx: RequestContext) {
    return timeAsync("SERVICE:identity.me", async () => {
      const me = ctx.actor ? await this.repo.findMe(this.prisma.db, ctx.actor.id) : null;
      if (!me) throw Errors.notFound("User");
      return me;
    });
  }

  /** Signs the pair OUTSIDE the transaction, then writes the session row (hash only) and the caller's writes in one. */
  private async issue(userId: string, familyId: string, ctx: RequestContext, alsoInTx: (tx: DbClient, sessionId: string) => Promise<void>): Promise<TokenPair> {
    const sessionId = randomUUIDv7();
    const refreshToken = await issueRefreshToken({ userId, sessionId, familyId, jti: randomUUID() });
    const accessToken = await issueAccessToken({ userId, sessionId });
    await withTx(this.prisma.db, async (tx) => {
      await alsoInTx(tx, sessionId);
      await this.repo.createSession(tx, {
        id: sessionId, userId, familyId, refreshTokenHash: sha256(refreshToken), expiresAt: new Date(expiresAtOf(refreshToken)),
        platform: ctx.client?.platform, appVersion: ctx.client?.appVersion, createdIp: ctx.ip, createdUserAgent: ctx.userAgent,
      });
    }, { retry: false });
    return { accessToken, refreshToken, accessTokenExpiresAt: expiresAtOf(accessToken) };
  }
}

/** bootstrap:owner (scripts/bootstrap/owner.ts) and the tests: idempotent. Creates the owner, or re-hashes the
 *  password when the given one no longer verifies (and then revokes every session). Never stores the plain password. */
export async function bootstrapOwner(db: DbClient, input: { username: string; password: string; displayName?: string }):
  Promise<"created" | "unchanged" | "password_updated"> {
  const repo = new IdentityRepository();
  const existing = await repo.findUserForLogin(db, input.username);
  if (!existing) {
    await repo.createUser(db, { username: input.username, displayName: input.displayName ?? input.username, passwordHash: await hash(input.password) });
    return "created";
  }
  if (await verify(input.password, existing.passwordHash)) return "unchanged";
  const passwordHash = await hash(input.password);
  await withTx(db, async (tx) => {
    await repo.setPasswordHash(tx, existing.id, passwordHash, true);
    await repo.revokeAllForUser(tx, existing.id, "PASSWORD_CHANGED");
  });
  invalidateUserAuthCache(existing.id);
  return "password_updated";
}

/** Seed and maintenance scripts: the owner's id (the first user), or null before `bootstrap:owner`. Ensures the
 *  owner's targets row exists with its defaults. */
export async function ownerForSeed(db: DbClient): Promise<{ id: string; username: string } | null> {
  const repo = new IdentityRepository();
  const owner = await repo.findOwner(db);
  if (!owner) return null;
  await repo.ensureSettings(db, owner.id);
  const me = await repo.findMe(db, owner.id);
  return { id: owner.id, username: me?.username ?? "owner" };
}

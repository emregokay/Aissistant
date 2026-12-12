import { Injectable } from "@nestjs/common";
import { SESSION_TOUCH_INTERVAL_MS } from "#constants/auth.js";
import { getContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { authLogger, timeAsync } from "#core/logging/index.js";
import type { ActiveUser, KeyUser, SessionResolver } from "#core/security/ports.js";
import { PrismaService } from "#db/index.js";
import { IdentityRepository } from "./identity.repository.js";
import { readUserAuthCache, writeUserAuthCache, type UserAuthState } from "./user-auth-cache.js";

/** The SESSION_RESOLVER port: every bearer request reads its session row (revocation works on the next request,
 *  security/session-variants.md) and the user's state through the 60 s cache. */
@Injectable()
export class SessionService implements SessionResolver {
  constructor(private readonly prisma: PrismaService, private readonly repo: IdentityRepository) {}

  resolve(claims: { sub: string; sid: string; iat: number }, authVia: "cookie" | "bearer"): Promise<ActiveUser> {
    return timeAsync("SERVICE:identity.resolveSession", async () => {
      const session = await this.repo.findSessionById(this.prisma.db, claims.sid);
      if (!session || session.userId !== claims.sub || session.expiresAt.getTime() <= Date.now()) throw Errors.unauthorized("SESSION_REVOKED");
      // Rotation is not a sign-out: an access token of a rotated-away row lives out its short TTL while its family still has
      // an active row, so requests in flight during a refresh do not log the device out. Logout and reuse end the family.
      if (session.revokedAt && (session.revokeReason !== "ROTATION" || !(await this.repo.familyHasActiveSession(this.prisma.db, session.familyId)))) {
        throw Errors.unauthorized("SESSION_REVOKED");
      }
      const user = await this.userState(claims.sub);
      if (!user) throw Errors.unauthorized("SESSION_REVOKED");
      // A password change after the token was signed ends it (iat has second precision).
      if (user.passwordChangedAt && Math.floor(user.passwordChangedAt.getTime() / 1000) > claims.iat) throw Errors.unauthorized("SESSION_REVOKED");
      if (!session.revokedAt) await this.touch(session.id, session.lastSeenAt);
      return { id: user.id, displayName: user.displayName, sessionId: session.id, authVia };
    });
  }

  resolveDevApiKey(): Promise<KeyUser> {
    return timeAsync("SERVICE:identity.resolveDevApiKey", async () => {
      const owner = await this.repo.findOwner(this.prisma.db);
      if (!owner) throw Errors.unauthorized("TOKEN_INVALID");          // no owner bootstrapped yet
      const user = await this.userState(owner.id);
      if (!user) throw Errors.unauthorized("TOKEN_INVALID");
      return { id: user.id, displayName: user.displayName };
    });
  }

  /** Cached state; an inactive verdict is re-read fresh once before the 403 (closes the stale-403 window). */
  private async userState(userId: string): Promise<UserAuthState | undefined> {
    let state = readUserAuthCache(userId);
    if (!state || !state.isActive) {
      state = (await this.repo.findUserState(this.prisma.db, userId)) ?? undefined;
      if (state) writeUserAuthCache(state);
    }
    if (state && !state.isActive) throw Errors.forbidden("USER_INACTIVE_OR_BANNED");
    return state;
  }

  private async touch(sessionId: string, lastSeenAt: Date | null): Promise<void> {
    if (lastSeenAt && Date.now() - lastSeenAt.getTime() < SESSION_TOUCH_INTERVAL_MS) return;
    try { await this.repo.touchSession(this.prisma.db, sessionId, getContext()?.ip ?? "unknown"); }
    catch (error) { authLogger.warn("SESSION_TOUCH_FAILED", { error }); }   // bookkeeping never fails a request
  }
}

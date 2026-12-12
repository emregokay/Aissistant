import { Injectable } from "@nestjs/common";
import type { SecurityEventResult, SecurityEventType, SessionRevokeReason } from "#generated/prisma/client.js";
import type { DbClient } from "#db/index.js";

const AUTH_USER = { id: true, username: true, displayName: true, passwordHash: true, isActive: true, passwordChangedAt: true } as const;
const USER_STATE = { id: true, displayName: true, isActive: true, passwordChangedAt: true } as const;
const ME = { id: true, username: true, displayName: true, createdAt: true } as const;

export interface NewSession {
  id: string; userId: string; familyId: string; refreshTokenHash: string; expiresAt: Date;
  platform?: string; appVersion?: string; createdIp?: string; createdUserAgent?: string;
}
export interface NewSecurityEvent {
  eventType: SecurityEventType; result: SecurityEventResult; reason?: string; userId?: string; sessionId?: string;
  ip?: string; userAgent?: string; platform?: string; appVersion?: string;
}

/** Every database read and write of the identity module (backend/repositories.md): `db` first, minimal selects. */
@Injectable()
export class IdentityRepository {
  findUserForLogin(db: DbClient, username: string) {
    return db.user.findUnique({ where: { username }, select: AUTH_USER });
  }

  findUserState(db: DbClient, id: string) {
    return db.user.findUnique({ where: { id }, select: USER_STATE });
  }

  findMe(db: DbClient, id: string) {
    return db.user.findUnique({ where: { id }, select: ME });
  }

  /** Single-user product: the owner is the oldest account. */
  findOwner(db: DbClient) {
    return db.user.findFirst({ orderBy: { createdAt: "asc" }, select: USER_STATE });
  }

  /** The targets row with its schema defaults ("Ayarlar" sheet); an existing row is left as the owner set it. */
  ensureSettings(db: DbClient, userId: string) {
    return db.userSettings.upsert({ where: { userId }, create: { userId }, update: {} });
  }

  createUser(db: DbClient, data: { username: string; displayName: string; passwordHash: string }) {
    return db.user.create({ data, select: { id: true } });
  }

  setPasswordHash(db: DbClient, id: string, passwordHash: string, changed: boolean) {
    return db.user.update({ where: { id }, data: { passwordHash, ...(changed ? { passwordChangedAt: new Date() } : {}) }, select: { id: true } });
  }

  createSession(db: DbClient, data: NewSession) {
    return db.session.create({ data: { ...data, lastIp: data.createdIp, lastSeenAt: new Date() }, select: { id: true } });
  }

  findSessionById(db: DbClient, id: string) {
    return db.session.findUnique({ where: { id },
      select: { id: true, userId: true, familyId: true, revokedAt: true, revokeReason: true, expiresAt: true, lastSeenAt: true } });
  }

  async familyHasActiveSession(db: DbClient, familyId: string): Promise<boolean> {
    return (await db.session.count({ where: { familyId, revokedAt: null, expiresAt: { gt: new Date() } } })) > 0;
  }

  findSessionByRefreshHash(db: DbClient, refreshTokenHash: string) {
    return db.session.findUnique({ where: { refreshTokenHash },
      select: { id: true, userId: true, familyId: true, revokedAt: true, revokeReason: true, expiresAt: true } });
  }

  /** Conditional revoke: answers false when another request revoked it first (the rotation race). */
  async revokeIfActive(db: DbClient, id: string, reason: SessionRevokeReason): Promise<boolean> {
    const { count } = await db.session.updateMany({ where: { id, revokedAt: null }, data: { revokedAt: new Date(), revokeReason: reason } });
    return count === 1;
  }

  /** Reuse detection: the family only, never the user's other sessions (security/auth.md). */
  async revokeFamily(db: DbClient, familyId: string, reason: SessionRevokeReason): Promise<number> {
    const { count } = await db.session.updateMany({ where: { familyId, revokedAt: null }, data: { revokedAt: new Date(), revokeReason: reason } });
    return count;
  }

  async revokeAllForUser(db: DbClient, userId: string, reason: SessionRevokeReason): Promise<number> {
    const { count } = await db.session.updateMany({ where: { userId, revokedAt: null }, data: { revokedAt: new Date(), revokeReason: reason } });
    return count;
  }

  touchSession(db: DbClient, id: string, ip: string) {
    return db.session.update({ where: { id }, data: { lastSeenAt: new Date(), lastIp: ip }, select: { id: true } });
  }

  createSecurityEvent(db: DbClient, data: NewSecurityEvent) {
    return db.securityEvent.create({ data, select: { id: true } });
  }
}

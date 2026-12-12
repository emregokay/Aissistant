import { Injectable } from "@nestjs/common";
import type { RequestContext } from "#core/context/request-context.js";
import type { DetachedAudit } from "#core/errors/index.js";
import { securityLogger } from "#core/logging/index.js";
import { PrismaService, type DbClient } from "#db/index.js";
import { IdentityRepository, type NewSecurityEvent } from "./identity.repository.js";

type EventInput = Pick<NewSecurityEvent, "eventType" | "result" | "reason" | "userId" | "sessionId">;

/** security_events (security/session-and-device-tracking.md): the client block comes from ctx, never from raw headers.
 *  Also the DETACHED_AUDIT port: a guard refusal on a write lands here as ACCESS_DENIED (there is no audit table yet). */
@Injectable()
export class SecurityEventsService implements DetachedAudit {
  constructor(private readonly prisma: PrismaService, private readonly repo: IdentityRepository) {}

  /** Inside a transaction pass its `tx`; outside, the row is written on its own and a failure is logged, never thrown. */
  async record(input: EventInput, ctx: RequestContext, db?: DbClient): Promise<void> {
    const row: NewSecurityEvent = { ...input, ip: ctx.ip, userAgent: ctx.userAgent, platform: ctx.client?.platform, appVersion: ctx.client?.appVersion };
    if (db) { await this.repo.createSecurityEvent(db, row); return; }
    try { await this.repo.createSecurityEvent(this.prisma.db, row); }
    catch (error) { securityLogger.error("SECURITY_EVENT_APPEND_FAILED", { eventType: input.eventType, error }); }
  }

  async recordDetached(entry: { action: string; result: "DENIED" | "FAILED"; reason: string }): Promise<void> {
    try {
      await this.repo.createSecurityEvent(this.prisma.db, {
        eventType: "ACCESS_DENIED", result: entry.result === "DENIED" ? "BLOCKED" : "FAILURE", reason: `${entry.reason} ${entry.action}`.slice(0, 300),
      });
    } catch (error) {
      securityLogger.error("AUDIT_APPEND_FAILED", { action: entry.action, error });
    }
  }
}

import { readdirSync } from "node:fs";
import { resolve } from "node:path";
import { Injectable } from "@nestjs/common";
import { env } from "#config/env.js";
import { logger } from "#core/logging/index.js";
import { PrismaService } from "#db/index.js";
import { redis } from "#infra/redis.js";
import { isShuttingDown } from "./shutdown-state.js";
import type { ReadyData } from "./system.schema.js";

type MigrationState = ReadyData["checks"]["migrations"];
const SHIPPED_DIR = resolve(process.cwd(), "prisma/migrations");
const PENDING_RECHECK_MS = 10_000;

@Injectable()
export class SystemService {
  private verdict: { state: MigrationState; at: number } | undefined;
  private aheadLogged = false;
  constructor(private readonly prisma: PrismaService) {}

  private async withTimeout<T>(op: Promise<T>, ms = 2_000): Promise<T> {
    let timer: NodeJS.Timeout | undefined;
    try { return await Promise.race([op, new Promise<never>((_, reject) => { timer = setTimeout(() => reject(new Error("PROBE_TIMEOUT")), ms); })]); }
    finally { clearTimeout(timer); }
  }

  async pingDb(): Promise<boolean> {
    try { await this.withTimeout(this.prisma.db.$queryRaw`SELECT 1`); return true; } catch { return false; }
  }

  async pingRedis(): Promise<boolean> {
    if (!env.REDIS_URL) return true;                    // "when configured"
    try { return (await this.withTimeout(redis.ping())) === "PONG"; } catch { return false; }
  }

  /** applied == shipped → ok; shipped not applied → pending; applied not shipped → ahead (never fails readiness). */
  async migrationState(): Promise<MigrationState> {
    if (this.verdict && (this.verdict.state !== "pending" || Date.now() - this.verdict.at < PENDING_RECHECK_MS)) return this.verdict.state;
    let state: MigrationState;
    try {
      const shipped = new Set(readdirSync(SHIPPED_DIR, { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name));
      const rows = await this.withTimeout(this.prisma.db.$queryRaw<{ migration_name: string }[]>`SELECT migration_name FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL`);
      const applied = new Set(rows.map((r) => r.migration_name));
      state = [...shipped].some((m) => !applied.has(m)) ? "pending" : [...applied].some((m) => !shipped.has(m)) ? "ahead" : "ok";
    } catch { return "unknown"; }                      // not cached: the next probe asks again
    if (state === "ahead" && !this.aheadLogged) { this.aheadLogged = true; logger.warn("MIGRATIONS_AHEAD", {}); }
    this.verdict = { state, at: Date.now() };
    return state;
  }

  async ready(): Promise<ReadyData> {
    const [db, redisOk] = await Promise.all([this.pingDb(), this.pingRedis()]);
    const migrations = db ? await this.migrationState() : "unknown";
    const ok = db && redisOk && (migrations === "ok" || migrations === "ahead") && !isShuttingDown();
    return { status: ok ? "ready" : "unavailable", checks: { db, redis: redisOk, migrations } };
  }
}

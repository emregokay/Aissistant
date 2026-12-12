const POOL_MAX = { api: 10, worker: 5 } as const;
import { Injectable, type OnApplicationShutdown } from "@nestjs/common";
import { PrismaPg } from "@prisma/adapter-pg";
import { PrismaClient } from "#generated/prisma/client.js";
import { env } from "#config/env.js";
import { softDeleteExtension } from "#db/extensions/soft-delete.js";
import { queryLoggingExtension } from "#db/extensions/query-logging.js";

// const POOL_MAX = { … } as const;  — values normative in database/data-access.md, not repeated here

/** HARD RULE: the only `new PrismaClient(` in the codebase. Nest code injects PrismaService;
 *  scripts outside Nest (seed, maintenance) call buildClient() once. */
export function buildClient() {
  const adapter = new PrismaPg({
    connectionString: env.DATABASE_URL,
    max: POOL_MAX[env.PROCESS_ROLE],
    application_name: `planlayici-${env.PROCESS_ROLE}`,   // visible in pg_stat_activity
  });
  return new PrismaClient({ adapter, log: [{ emit: "event", level: "query" }, { emit: "event", level: "error" }] })
    .$extends(softDeleteExtension)      // 1 — injects `deleted_at IS NULL` on registered models
    .$extends(queryLoggingExtension);   // 2 — SLOW_QUERY log + per-request query counter
}

export type Db = ReturnType<typeof buildClient>;
/** What every repository takes FIRST: the client, or the transaction client inside `withTx`. */
export type DbClient = Omit<Db, "$connect" | "$disconnect" | "$on" | "$transaction" | "$extends">;

@Injectable()
export class PrismaService implements OnApplicationShutdown {
  readonly db: Db = buildClient();
  // after app.close() has closed the HTTP server — in-flight requests keep their pool (operations/health-and-shutdown.md)
  async onApplicationShutdown(): Promise<void> { await this.db.$disconnect(); }
}

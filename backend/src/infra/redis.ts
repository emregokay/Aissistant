import { Redis } from "ioredis";
import { env } from "#config/env.js";
import { logger } from "#core/logging/logger.js";

export type RedisState = "UP" | "DEGRADED";
let state: RedisState = "DEGRADED";               // until the first `ready`; mirrored by the redis_degraded gauge

function connect(label: string): Redis {
  const client = new Redis(env.REDIS_URL ?? "", {   // REDIS_URL carries the role's ACL user
    lazyConnect: true,
    enableOfflineQueue: false,                      // commands fail fast while down — nothing piles up
    maxRetriesPerRequest: 1,
    connectTimeout: 2_000,
    retryStrategy: (attempt) => Math.min(30_000, 500 * 2 ** attempt),
  });
  client.on("ready", () => { state = "UP"; logger.info("REDIS_READY", { label }); });   // ioredis pings on (re)connect
  client.on("error", (error: Error) => { state = "DEGRADED"; logger.warn("REDIS_ERROR", { label, error }); });
  client.on("end", () => { state = "DEGRADED"; });
  // A role without REDIS_URL never connects; its facade runs on the memory driver.
  if (env.REDIS_URL) void client.connect().catch(() => undefined);   // the retry strategy keeps trying
  return client;
}

export const redis = connect("main");              // commands: GET/SET, SET NX, counters, SCAN
export const redisSub = connect("sub");            // a subscriber connection cannot issue commands
export const isRedisUp = (): boolean => state === "UP";

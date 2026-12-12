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

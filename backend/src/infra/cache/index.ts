import { createHash } from "node:crypto";
import { env } from "#config/env.js";
import { getContext } from "#core/context/request-context.js";
import { cacheLogger } from "#core/logging/logger.js";
import { isRedisUp, redis } from "#infra/redis.js";
import { NAMESPACES, type CacheNamespace, type NamespaceDef } from "./namespaces.js";

interface CacheDriver {
  name: "redis" | "memory";
  get(key: string): Promise<string | null>;
  set(key: string, value: string, ttlSec: number): Promise<void>;
  delPrefix(prefix: string): Promise<number>;
  clear(): void;
}

const DEGRADED_TTL_CAP_SEC = 30;   // a per-process entry diverges between processes — keep the window short
const LRU_MAX_ENTRIES = 5_000;     // bounds the per-process fallback
const keyPrefix = (): string | undefined => "app";                    // one installation, one prefix

// memory: a Map kept in recency order = LRU. The test driver, a role without Redis, and the DEGRADED fallback.
function memoryDriver(): CacheDriver {
  const store = new Map<string, { value: string; expiresAt: number }>();
  return {
    name: "memory",
    async get(key) {
      const hit = store.get(key);
      store.delete(key);
      if (!hit || hit.expiresAt < Date.now()) return null;
      store.set(key, hit);                                         // touch: most recently used last
      return hit.value;
    },
    async set(key, value, ttlSec) {
      store.delete(key);
      store.set(key, { value, expiresAt: Date.now() + ttlSec * 1000 });
      if (store.size > LRU_MAX_ENTRIES) store.delete(store.keys().next().value!);   // evict the least recent
    },
    async delPrefix(prefix) {
      let n = 0;
      for (const key of store.keys()) if (key.startsWith(prefix)) { store.delete(key); n += 1; }
      return n;
    },
    clear() { store.clear(); },
  };
}

// HARD RULE: prefix deletes go through SCAN — `KEYS` is forbidden, it blocks the server.
async function scanDel(match: string): Promise<number> {
  let deleted = 0;
  let cursor = "0";
  do {
    const [next, keys] = await redis.scan(cursor, "MATCH", match, "COUNT", 500);
    cursor = next;
    if (keys.length > 0) deleted += await redis.del(...keys);
  } while (cursor !== "0");
  return deleted;
}

const redisDriver = (): CacheDriver => ({
  name: "redis",
  get: (key) => redis.get(key),
  async set(key, value, ttlSec) { await redis.set(key, value, "EX", ttlSec); },
  delPrefix: (prefix) => scanDel(`${prefix}*`),
  clear() { /* never flush Redis from the application */ },
});

class CacheFacade {
  private readonly primary = env.NODE_ENV === "test" || !env.REDIS_URL ? memoryDriver() : redisDriver();
  private readonly fallback = memoryDriver();
  private readonly inflight = new Map<string, Promise<unknown>>();
  private degraded = false;

  // DEGRADED: the per-process LRU answers, TTL capped. On recovery the LRU is dropped AND every
  // namespace in Redis is purged — invalidations during the outage could not reach Redis.
  private driver(): CacheDriver {
    if (this.primary.name === "memory" || isRedisUp()) {
      if (this.degraded) {
        this.degraded = false;
        this.fallback.clear();
        cacheLogger.info("DEGRADED_EXIT", { dependency: "redis" });
        void Promise.all(Object.keys(NAMESPACES).map((ns) => scanDel(`*:${ns}:*`))).catch(() => undefined);
      }
      return this.primary;
    }
    if (!this.degraded) { this.degraded = true; cacheLogger.warn("DEGRADED_ENTER", { dependency: "redis" }); }
    return this.fallback;
  }

  // Key = <prefix>:<namespace>:<hash(parts)>.
  private key(ns: CacheNamespace, parts: Record<string, unknown>): string | null {
    const prefix = keyPrefix();
    if (!prefix) return null;                                      // no tenant, no shared entry: the loader runs
    const digest = createHash("sha256").update(JSON.stringify(Object.entries(parts).sort(([a], [b]) => (a < b ? -1 : 1)))).digest("base64url");
    return `${prefix}:${ns}:${digest}`;
  }

  // HARD RULE: a cache failure degrades to a miss with one warn. The cache never fails a request.
  private async safe<R>(op: () => Promise<R>, fallback: R): Promise<R> {
    try { return await op(); } catch (error) { cacheLogger.warn("REDIS_ERROR", { error }); return fallback; }
  }

  private put(driver: CacheDriver, key: string, value: unknown, ttlSec: number): Promise<void> {
    const ttl = driver === this.fallback ? Math.min(ttlSec, DEGRADED_TTL_CAP_SEC) : ttlSec;
    return this.safe(() => driver.set(key, JSON.stringify(value), ttl), undefined);
  }

  /** Read-through with single-flight: concurrent misses on one key share ONE loader run. */
  private async wrap<T>(key: string, ttlSec: number, mode: NamespaceDef["inDegraded"], loader: () => Promise<T>): Promise<T> {
    const driver = this.driver();
    if (driver === this.fallback && mode === "bypass") return loader();   // fail-closed beats stale
    const hit = await this.safe(() => driver.get(key), null);
    if (hit !== null) return JSON.parse(hit) as T;
    const running = this.inflight.get(key);
    if (running) return running as Promise<T>;
    const fill = (async () => {
      try {
        const value = await loader();                              // loader errors propagate; the next caller retries
        if (value !== undefined) await this.put(driver, key, value, ttlSec);   // undefined is not cached; null is
        return value;
      } finally { this.inflight.delete(key); }
    })();
    this.inflight.set(key, fill);
    return fill;
  }

  /** Namespace handle — the only way modules touch the cache. */
  withNamespace(ns: CacheNamespace) {
    const { inDegraded }: NamespaceDef = NAMESPACES[ns];
    return {
      wrap: <T>(parts: Record<string, unknown>, ttlSec: number, loader: () => Promise<T>): Promise<T> => {
        const key = this.key(ns, parts);
        return key ? this.wrap(key, ttlSec, inDegraded, loader) : loader();
      },
      set: async (parts: Record<string, unknown>, value: unknown, ttlSec: number): Promise<void> => {   // write-through
        const key = this.key(ns, parts);
        if (key) await this.put(this.driver(), key, value, ttlSec);
      },
      invalidate: () => this.invalidatePrefix(`${ns}:`),
    };
  }

  /** Clears every key under `<keyPrefix>:<prefix>`: "catalog:" spans several namespaces at once. */
  async invalidatePrefix(prefix: string): Promise<number> {
    const scope = keyPrefix();
    return scope ? this.safe(() => this.driver().delPrefix(`${scope}:${prefix}`), 0) : 0;
  }
}

export const cache = new CacheFacade();

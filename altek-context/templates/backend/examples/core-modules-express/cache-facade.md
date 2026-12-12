# Core module: cache facade — `#infra/cache`

Canonical reference implementation. Copy to `src/infra/cache/` and adapt namespace names
— never re-design ([examples/core-modules/README.md](examples/core-modules/README.md)). Normative policy (what to cache, TTL tiers,
key conventions) lives in [`infrastructure/cache.md`](infrastructure/cache.md).

## `src/infra/cache/index.ts`

```ts
import { createClient } from "redis";
import { env } from "#config/env.js";
import { logger } from "#core/logging/logger.js";

interface CacheDriver {
  name: "redis" | "memory" | "null";
  get(key: string): Promise<string | null>;
  set(key: string, value: string, ttlSec: number): Promise<void>;
  del(key: string): Promise<void>;
  delPrefix(prefix: string): Promise<number>;
}

// ---- memory: Map + lazy expiry. Per-process only — dev/tests/small deploys. ----
function memoryDriver(): CacheDriver {
  const store = new Map<string, { value: string; expiresAt: number }>();
  return {
    name: "memory",
    async get(key) {
      const hit = store.get(key);
      if (!hit || hit.expiresAt < Date.now()) { store.delete(key); return null; }
      return hit.value;
    },
    async set(key, value, ttlSec) { store.set(key, { value, expiresAt: Date.now() + ttlSec * 1000 }); },
    async del(key) { store.delete(key); },
    async delPrefix(prefix) {
      let n = 0;
      for (const key of store.keys()) if (key.startsWith(prefix)) { store.delete(key); n++; }
      return n;
    },
  };
}

// ---- null: caching disabled (CACHE_DRIVER=null) — every read is a miss. ----
const nullDriver: CacheDriver = {
  name: "null",
  get: async () => null, set: async () => {}, del: async () => {}, delPrefix: async () => 0,
};

// ---- redis: prefix deletes via SCAN — NEVER `KEYS` (it blocks the server). ----
function redisDriver(): CacheDriver {
  const client = createClient({ url: env.REDIS_URL });
  client.on("error", (err: Error) => logger.warn("CACHE_REDIS_ERROR", { error: err.message }));
  void client.connect();
  return {
    name: "redis",
    get: (key) => client.get(key),
    async set(key, value, ttlSec) { await client.set(key, value, { EX: ttlSec }); },
    async del(key) { await client.del(key); },
    async delPrefix(prefix) {
      let deleted = 0;
      for await (const keys of client.scanIterator({ MATCH: `${prefix}*`, COUNT: 200 })) {
        if (keys.length > 0) deleted += await client.del(keys);   // node-redis v5 yields key batches
      }
      return deleted;
    },
  };
}

// ---- resolution: CACHE_DRIVER=auto|memory|redis|null (see config-env). ----
function resolveDriver(): CacheDriver {
  switch (env.CACHE_DRIVER) {
    case "null": return nullDriver;
    case "memory": return memoryDriver();
    case "redis":
      if (env.REDIS_URL) return redisDriver();
      // Graceful fallback — degraded and loudly logged, never a boot crash.
      logger.warn("CACHE_FALLBACK", { wanted: "redis", using: "memory", reason: "REDIS_URL unset" });
      return memoryDriver();
    default: return env.REDIS_URL ? redisDriver() : memoryDriver();   // "auto"
  }
}
const driver = resolveDriver();
const stats = { hits: 0, misses: 0, errors: 0 };
const inflight = new Map<string, Promise<unknown>>();   // single-flight registry

async function safeGet(key: string): Promise<string | null> {
  try { return await driver.get(key); }
  catch { stats.errors++; return null; }                // cache failure = miss, never a 500
}

/** Read-through with single-flight: concurrent misses on a key share ONE fill. */
export async function wrap<T>(key: string, ttlSec: number, fn: () => Promise<T>): Promise<T> {
  const hit = await safeGet(key);
  if (hit !== null) { stats.hits++; return JSON.parse(hit) as T; }
  const running = inflight.get(key);
  if (running) return running as Promise<T>;
  stats.misses++;
  const fill = (async () => {
    try {
      const value = await fn();
      try { await driver.set(key, JSON.stringify(value), ttlSec); } catch { stats.errors++; }
      return value;
    } finally { inflight.delete(key); }                 // errors propagate; next caller retries
  })();
  inflight.set(key, fill);
  return fill;
}

export function withNamespace(ns: string) {
  const k = (key: string) => `${ns}:${key}`;
  return {
    wrap: <T>(key: string, ttlSec: number, fn: () => Promise<T>) => wrap(k(key), ttlSec, fn),
    get: (key: string) => safeGet(k(key)),
    set: (key: string, value: string, ttlSec: number) => driver.set(k(key), value, ttlSec),
    del: (key: string) => driver.del(k(key)),
    invalidatePrefix: (prefix: string) => driver.delPrefix(k(prefix)),
  };
}

export const invalidatePrefix = (prefix: string) => driver.delPrefix(prefix);
export const getStats = () => ({ driver: driver.name, ...stats, inflight: inflight.size });
```

## Usage

```ts
const commentCache = withNamespace("comments");
const page = await commentCache.wrap(`${slug}:p1:v1`, 60, () => loadPage(slug));
await commentCache.invalidatePrefix(`${slug}:`);        // AFTER the write commits
```

- Values must survive a JSON round-trip — cache DTOs/plain data; `Date` comes back as a string.
- Version-key convention: `search:global:v1` → bump to `:v2` to bulk-invalidate a family.

## Rules

- HARD RULE: prefix deletes go through `invalidatePrefix` (SCAN-based) — `KEYS` is forbidden.
- HARD RULE: a cache error degrades to a miss; the cache must never fail a request.
- Single-flight is per-process; cross-instance stampedes are bounded, not eliminated.

See also: [infrastructure/cache.md](infrastructure/cache.md) ·
[examples/core-modules/config-env-and-registry.md](examples/core-modules/config-env-and-registry.md) · [examples/feature-example.md](examples/feature-example.md)

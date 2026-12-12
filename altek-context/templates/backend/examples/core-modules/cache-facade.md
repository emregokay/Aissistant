# Core module — Redis client and the cache facade

Canonical for: `#infra/redis` (the one client per process, its `UP` / `DEGRADED` state) and
`#infra/cache` (`cache.withNamespace`: prefixed keys, single-flight `wrap`, write-through
`set`, `invalidate` / `invalidatePrefix`, the in-process LRU while DEGRADED). What to cache, for
how long and who invalidates it is normative in [infrastructure/cache.md](infrastructure/cache.md);
this is the code.

## `src/infra/redis.ts` — one client, one state

```ts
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
```

`/ready` turns `DEGRADED` with `redis` in its list while the state is down; the api keeps
answering ([operations/health-and-shutdown.md](operations/health-and-shutdown.md)).

HARD RULE: session state, rate-limit counters, idempotency records and job locks are primary
Redis or PostgreSQL structures with their own semantics — never cache entries.

## `src/infra/cache/namespaces.ts`

```ts
export interface NamespaceDef { ttlSec: number; inDegraded: "lru" | "bypass" }

// One entry per row of infrastructure/cache.md § Namespaces — same TTL, same DEGRADED behaviour, same change.
export const NAMESPACES = {
  "catalog:items": { ttlSec: 60, inDegraded: "lru" },
  "settings:public": { ttlSec: 900, inDegraded: "lru" },
  // … the remaining rows of the table
} satisfies Record<string, NamespaceDef>;
export type CacheNamespace = keyof typeof NAMESPACES;
```

## `src/infra/cache/index.ts`

```ts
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
<!-- IF:modules.multi_tenancy -->
const keyPrefix = (): string | undefined => getContext()?.tenantId;   // from the request or job context only
<!-- /IF -->
<!-- IF:not modules.multi_tenancy -->
const keyPrefix = (): string | undefined => "app";                    // one installation, one prefix
<!-- /IF -->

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
```

## Usage

```ts
// src/modules/catalog/catalog.service.ts (excerpt)
private readonly items = cache.withNamespace("catalog:items");

async getItem(id: string, ctx: RequestContext) {
  return this.items.wrap({ id }, NAMESPACES["catalog:items"].ttlSec,
    () => this.repo.findById(this.prisma.db, id, ctx));
}
// A write never invalidates here: it enqueues catalog.changed inside its withTx.

// src/events/handlers/cache-invalidation.ts (excerpt): the ONE module that clears cross-cutting entries
async function onCatalogChanged(): Promise<void> {
  await cache.invalidatePrefix("catalog:");
}
```

- Values must survive a JSON round trip: cache DTOs and plain data. A `Date` comes back as a
  string; a `bigint` (`seq`) must be serialised to a string first.
- A shape change versions the namespace (`catalog:items:v2`); entries are never migrated.

## Rules

- HARD RULE: invalidate **after commit** — the outbox handler runs only once the business
  transaction committed. A rolled-back transaction that already purged the cache produces a
  re-read of stale data nobody can reproduce.
- HARD RULE: never cache a value the caller is not entitled to see — cache rows, never a
  per-caller view ([infrastructure/cache.md](infrastructure/cache.md) § Never cached).
- Permission checks read uncached (`security/rbac.md`); a permission
  cache needs a measured trigger and invalidation on every assignment write first.
- A measured value is cached only with its `measured_at`; the client shows the age, never a
  bare number ([standards/status-vocabulary.md](standards/status-vocabulary.md)).
- Single-flight is per process; cross-process stampedes are bounded, not eliminated.
- Adding a namespace means a row in the cache doc's table and an entry in `NAMESPACES`, same change.

## Anti-patterns (greppable)

- `redis.keys(`; `new Redis(` or an `ioredis` import outside `src/infra/redis.ts`; `flushall` / `flushdb` anywhere.
- `cache.wrap(` inside a `withTx` callback; `invalidatePrefix(` in a domain service instead of a `*.changed` event.
- A key built by hand, or `ctx.tenantId` typed into a namespace string; a namespace missing from `NAMESPACES`.
- A session, a rate-limit counter, an idempotency record or a lock stored through the facade.

See also: [infrastructure/cache.md](infrastructure/cache.md) ·
[operations/health-and-shutdown.md](operations/health-and-shutdown.md) ·
`architecture/multi-tenancy.md` ·
[architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md) ·
[examples/core-modules/config-env-and-registry.md](examples/core-modules/config-env-and-registry.md) ·
[examples/core-modules/idempotency-interceptor.md](examples/core-modules/idempotency-interceptor.md) · [examples/feature-example.md](examples/feature-example.md)

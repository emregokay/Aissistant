# Cache

One central facade (`#infra/cache`) in front of pluggable drivers. Services never talk
to a cache client directly.

HARD RULE: no direct `ioredis` / `redis` imports outside `#infra/cache` — every cached
read goes through the facade.

## Driver strategy (`CACHE_DRIVER`)

`CACHE_DRIVER=auto|memory|redis|null` (default `auto`):

| Value | Behavior |
|---|---|
| `auto` | redis if `REDIS_URL` is set, else memory |
| `memory` | in-process LRU+TTL — instance-local; invalidation does NOT propagate across a cluster |
| `redis` | distributed cache — required for multi-process deployments |
| `null` | cache disabled; every `wrap` runs the loader directly |

If Redis fails to connect, the facade **gracefully falls back to memory** — no boot
failure, one warn log. Cache get/set errors never fail the request.

## Facade API

```ts
import { cache } from "#infra/cache/index.js";

await cache.wrap(key, ttlSec, loader);         // single-flight get-or-load
const ns = cache.withNamespace("{{RESOURCES}}:list"); // → { get, set, del, wrap, invalidate }
await cache.invalidatePrefix("{{RESOURCES}}:");       // prefix-based cleanup
cache.getStats(); cache.clear(); cache.close();
```

Typical usage:

```ts
const listCache = cache.withNamespace("{{RESOURCES}}:list");

const core = await listCache.wrap(
  { page, limit, locale },          // parts object → deterministic key
  env.CACHE_LIST_TTL_SEC,
  () => loadListWithoutUserFlags(db, filters),
);
// user-specific overlay (bookmarks, favorites) applied AFTER the cache
await attachUserFlags(db, core.data, ctx);
```

- **Single-flight:** concurrent requests for the same key share one loader run
  (stampede protection).
- Loader returning `undefined` is not cached; `null` / `false` are cached.
- `withNamespace(ns).invalidate()` clears the `ns:` prefix.

Full implementation: [examples/core-modules/cache-facade.md](examples/core-modules/cache-facade.md).

## Namespace and version-key conventions

- Namespace format: `domain:resource` (`{{RESOURCES}}:list`, `search:query`, `comments:replies`).
- **Version the namespace when the cached shape changes**: `search:global:v1` → `:v2` —
  cheaper and safer than migrating or scanning entries.
- Keep a table of live namespaces (service, TTL env key, invalidation trigger) in this
  doc as the project grows.

## TTL guidance

| Data | TTL | Note |
|---|---|---|
| Hot public lists / feeds | 30–60s | freshness vs load balance |
| Detail views | 60s | invalidated on mutation anyway |
| Search results | 30–60s | key includes query hash |
| Comment threads | ~15s | high write rate |
| Lookup/config tables | 5m+ | invalidate explicitly on admin edit |

TTLs are runtime-tunable config keys ([standards/configuration-and-env.md](standards/configuration-and-env.md));
the driver choice is boot-time env.

## Central invalidation service

Map mutations → namespaces in ONE module (`#services/cache/cache-invalidation.service.ts`)
instead of sprinkling `invalidatePrefix` calls:

```ts
export async function invalidateFeedCaches(
  { prefixes = DEFAULT_FEED_PREFIXES }: { prefixes?: readonly string[] } = {},
): Promise<void> { /* cache.invalidatePrefix per prefix */ }
// DEFAULT_FEED_PREFIXES = ["{{RESOURCES}}:", "search:"]  (project-specific)
```

Callers: content publish hooks, admin CRUD services, scheduled publish jobs.
Fine-grained cases (one comment thread) invalidate their own narrow prefix. Expose an
admin endpoint (`POST {{ADMIN_PREFIX}}/cache/invalidate?prefix=`) for manual operations.

## Anonymous-only caching flag

Optional runtime flag (`CACHE_ONLY_ANONYMOUS=1`): only anonymous requests read from /
write into the cache; authenticated requests always run the loader. Default off — cache
for everyone and apply user-specific fields as a post-cache overlay.

HARD RULE: never cache user-specific data inside a shared namespace.

## Rules for new read-heavy features

1. `cache.withNamespace("domain:resource")` + `wrap`; version the namespace on shape changes.
2. Keep user-specific fields out of the cached payload; overlay after the cache.
3. Hook the relevant mutation/publish path into the central invalidation service.
4. Register the namespace in this doc's table.

## Anti-patterns

- `import Redis from "ioredis"` in a service/repository — facade only.
- Caching a payload that contains `ctx.actor`-derived fields in a shared namespace.
- Scattered `invalidatePrefix` calls for broad domains — route through the invalidation service.
- Swallowing loader errors inside `wrap` — the facade isolates cache errors; loader errors must propagate.

See also: [examples/core-modules/cache-facade.md](examples/core-modules/cache-facade.md),
[standards/configuration-and-env.md](standards/configuration-and-env.md),
[logging/logger.md](logging/logger.md) (cache category),
[standards/error-handling.md](standards/error-handling.md).

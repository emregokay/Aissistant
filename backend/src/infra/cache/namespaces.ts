export interface NamespaceDef { ttlSec: number; inDegraded: "lru" | "bypass" }

// One entry per row of infrastructure/cache.md § Namespaces — same TTL, same DEGRADED behaviour, same change.
export const NAMESPACES = {
  "catalog:items": { ttlSec: 60, inDegraded: "lru" },
  "settings:public": { ttlSec: 900, inDegraded: "lru" },
  // … the remaining rows of the table
} satisfies Record<string, NamespaceDef>;
export type CacheNamespace = keyof typeof NAMESPACES;

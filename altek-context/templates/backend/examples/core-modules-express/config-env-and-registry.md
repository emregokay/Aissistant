# Core Module: Env Schema and Config Registry

Full reference implementation of `#config/env` and the runtime config registry.
Normative rules: [standards/configuration-and-env.md](standards/configuration-and-env.md).

## `src/config/bootstrap-env.ts` + import order

```ts
// src/config/bootstrap-env.ts — the ONLY dotenv touchpoint
import "dotenv/config";

// {{ENTRY_FILE}} — ESM hoists imports; bootstrap MUST stay the first import
import "#config/bootstrap-env.js";
import "#validations/messages.js"; // Zod messages, once per process (standards/validation.md)
import { env } from "#config/env.js";
```

## `src/config/env.ts`

The ONLY module that reads `process.env`. Fails fast at boot, never at first request.

```ts
import { z } from "zod";

const appEnv = z.preprocess(
  (v) => ({ dev: "development", prod: "production" } as Record<string, string>)[String(v)] ?? v,
  z.enum(["development", "production", "test"]).default("development"),
);

const isIanaZone = (tz: string) => {
  try { new Intl.DateTimeFormat("en", { timeZone: tz }); return true; } catch { return false; }
};

const envSchema = z.object({
  NODE_ENV: appEnv,
  PORT: z.coerce.number().int().positive().default({{HTTP_PORT}}),

  DATABASE_URL: z.string().min(1),
  REDIS_URL: z.string().optional(),
  CACHE_DRIVER: z.enum(["auto", "memory", "redis", "null"]).default("auto"),

  JWT_SECRET: z.string().min(32),
  JWT_ACCESS_TTL: z.string().default("{{JWT_ACCESS_TTL}}"),
  JWT_REFRESH_TTL: z.string().default("{{JWT_REFRESH_TTL}}"),
  AUTH_WEB_PLATFORMS: z.string().default("WEB"),        // security/auth.md
  AUTH_COOKIE_ENABLED: z.stringbool().default(true),     // kill switch — security/csrf.md

  CORS_ORIGINS: z.string().default("http://localhost:5173"),
  LOG_PROFILE: z.enum(["local", "server", "test"]).default("local"),
  SENTRY_DSN: z.string().optional(),
  GIT_SHA: z.string().optional(),                        // injected by CI — logger `version`, Sentry release

  APP_TIMEZONE: z.string().refine(isIanaZone, "not an IANA time zone"), // required — jobs/scheduler.md
  FORCE_EXIT_MS: z.coerce.number().int().positive().default(15_000), // operations/health-and-shutdown.md
  HEALTH_PORT: z.coerce.number().int().positive().optional(),       // non-HTTP roles only
}).superRefine((cfg, ctx) => {
  if (cfg.NODE_ENV !== "production") return;             // prod-only guards
  if (cfg.SENTRY_DSN === undefined)
    ctx.addIssue({ code: "custom", path: ["SENTRY_DSN"], message: "Required in production" });
  if (cfg.CORS_ORIGINS.includes("*"))
    ctx.addIssue({ code: "custom", path: ["CORS_ORIGINS"], message: "Wildcard forbidden in production" });
  if (cfg.CACHE_DRIVER === "redis" && cfg.REDIS_URL === undefined)
    ctx.addIssue({ code: "custom", path: ["REDIS_URL"], message: "Required when CACHE_DRIVER=redis" });
});

// Empty/whitespace value counts as ABSENT — `KEY=` behaves like a deleted line.
const raw = Object.fromEntries(Object.entries(process.env)
  .map(([k, v]) => [k, typeof v === "string" && v.trim() === "" ? undefined : v]));

const parsed = envSchema.safeParse(raw);
if (!parsed.success) {
  console.error("ENV_INVALID\n" + z.prettifyError(parsed.error));
  process.exit(1);
}

export const env = Object.freeze(parsed.data);
export const isProd = env.NODE_ENV === "production";
```

HARD RULE: `process.env` outside `src/config/` is a greppable defect. Every schema
key gets a `.env.example` row in the same commit ([operations/ci-cd.md](operations/ci-cd.md)).

<!-- IF:backend.runtime_db_config -->
## `src/config/system-config-keys.ts`

```ts
export const systemConfigKeys = {
  SEARCH_CACHE_TTL_SEC: "SEARCH_CACHE_TTL_SEC",
  {{RESOURCE_UPPER}}_BATCH_CONCURRENCY: "{{RESOURCE_UPPER}}_BATCH_CONCURRENCY",
} as const;
export type SystemConfigKey = (typeof systemConfigKeys)[keyof typeof systemConfigKeys];
```

## `src/config/config-registry.ts`

```ts
import { systemConfigKeys, type SystemConfigKey } from "./system-config-keys.js";

export interface RegistryEntry<T = unknown> {
  defaultValue: T;
  envFallback?: string;              // when set AND present in .env → operator hard-pin
  parse: (raw: string) => T;         // DB/env values arrive as strings
  description: string;               // shown in the admin panel
}

export const registry = {
  [systemConfigKeys.SEARCH_CACHE_TTL_SEC]:
    { defaultValue: 300, envFallback: "SEARCH_CACHE_TTL_SEC", parse: Number,
      description: "TTL of the global search cache" },
  [systemConfigKeys.{{RESOURCE_UPPER}}_BATCH_CONCURRENCY]:
    { defaultValue: 4, parse: Number, description: "Parallelism of batch processing" },
} satisfies Record<SystemConfigKey, RegistryEntry>;
```

## `src/config/system-config.service.ts`

Precedence is fixed: **env pin > DB row > registry default**. A pinned key shows a
pinned-by-env badge in the admin UI and its input is disabled.

```ts
import { registry } from "./config-registry.js";
import type { SystemConfigKey } from "./system-config-keys.js";
import { db } from "#db/client.js";
import { systemConfigRepository } from "#repositories/system-config.repository.js";

const cache = new Map<SystemConfigKey, unknown>();   // per-process; invalidated by the bus

export const systemConfigService = {
  async get<T>(key: SystemConfigKey): Promise<T> {
    return (await this.getWithSource(key)).value as T;
  },

  async getWithSource(key: SystemConfigKey):
    Promise<{ value: unknown; source: "env" | "db" | "default" }> {
    const entry = registry[key];
    const pinned = entry.envFallback ? process.env[entry.envFallback] : undefined;
    if (pinned !== undefined && pinned.trim() !== "")
      return { value: entry.parse(pinned), source: "env" };   // operator pin wins always

    if (cache.has(key)) return { value: cache.get(key), source: "db" };
    const row = await systemConfigRepository.findByKey(db, key);
    if (row !== null) {
      const value = entry.parse(row.value);
      cache.set(key, value);
      return { value, source: "db" };
    }
    return { value: entry.defaultValue, source: "default" };
  },

  invalidate(key: SystemConfigKey): void { cache.delete(key); },
};
```

(`process.env` here is legal: the registry lives inside the `src/config/` boundary.)

## `src/config/config-bus.ts` — hot-reload stub

```ts
import { EventEmitter } from "node:events";
import { systemConfigService } from "./system-config.service.js";
import type { SystemConfigKey } from "./system-config-keys.js";

export const configBus = new EventEmitter();

configBus.on("config:changed", ({ key }: { key: SystemConfigKey }) => {
  systemConfigService.invalidate(key);
});
// Admin flow: PATCH {{ADMIN_PREFIX}}/system-config/:key → upsert row → audit log →
// configBus.emit("config:changed", { key }). Multi-process: bridge this emitter over
// the Redis pub/sub channel "config:changed" (infrastructure/cache.md).
```
<!-- /IF -->

## Rules

1. Secrets and connection strings live ONLY in `.env` — never in `SystemConfig`, never logged.
2. New env key = schema entry + `.env.example` row, same commit.
<!-- IF:backend.runtime_db_config -->
3. New runtime key = constant + registry entry (+ optional `envFallback` name);
   `npm run config:seed` upserts defaults idempotently at boot.
4. Every admin config write is audited.
<!-- IF:auth.admin_surface -->
   See [security/audit-and-reauth.md](security/audit-and-reauth.md).
<!-- /IF -->
<!-- /IF -->

See also: [standards/configuration-and-env.md](standards/configuration-and-env.md),
[security/secrets-management.md](security/secrets-management.md),
[infrastructure/cache.md](infrastructure/cache.md),
[examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md).

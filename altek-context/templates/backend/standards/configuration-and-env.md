# Configuration and Environment

Two layers, one rule: **machine/boot/secret settings live in `.env`; runtime-tunable,
admin-managed settings live in the database** (a `SystemConfig` table read through a
config registry).

## Central env module (`#config/env`)

Exactly one module reads `process.env`; everything else imports from it. The schema
IS the typed getters and the boot-time guard — Zod gives both for free.

```ts
// src/config/env.ts — the ONLY module that touches process.env
import { z } from "zod";

const appEnv = z.preprocess(
  (v) => ({ dev: "development", prod: "production" } as Record<string, string>)[String(v)] ?? v,
  z.enum(["development", "production", "test"]).default("development"),
); // code never branches on raw spellings — normalized once, here
const isIanaZone = (tz: string) => { try { new Intl.DateTimeFormat("en", { timeZone: tz }); return true; } catch { return false; } };

const envSchema = z.object({
  NODE_ENV: appEnv,
  PORT: z.coerce.number().int().positive().default({{HTTP_PORT}}),
  DATABASE_URL: z.string().min(1),
  JWT_SECRET: z.string().min(32),
  CACHE_DRIVER: z.enum(["auto", "memory", "redis", "null"]).default("auto"),
  AUTH_WEB_PLATFORMS: z.string().default("WEB"),        // security/auth.md
  AUTH_COOKIE_ENABLED: z.stringbool().default(true),     // kill switch — security/csrf.md
  APP_TIMEZONE: z.string().refine(isIanaZone, "not an IANA time zone"), // required: cron zone + business day
  FORCE_EXIT_MS: z.coerce.number().int().positive().default(15000), // per role — operations/health-and-shutdown.md
  PROCESS_ROLE: z.enum(["api", "worker"]),                          // no default: examples/core-modules/config-env-and-registry.md
  GIT_SHA: z.string().optional(),                                    // injected by CI — logger `version`, Sentry release
});

const parsed = envSchema.safeParse(process.env);
if (!parsed.success) {
  console.error("ENV_INVALID\n" + z.prettifyError(parsed.error));
  process.exit(1); // fail fast at boot — never at first request
}

export const env = Object.freeze(parsed.data);
export const isProd = env.NODE_ENV === "production";
```

- Empty/whitespace env value counts as **absent** — delete the line rather than leaving `KEY=`.
- HARD RULE: no `process.env.X` outside `src/config/` — greppable violation.

## Bootstrap import order (ESM)

`.env` must be loaded before any module reads `process.env`. With ESM import
hoisting, that means a dedicated bootstrap module imported **first**:

```ts
// src/config/bootstrap-env.ts
import "dotenv/config";

// {{ENTRY_FILE}}
import "#config/bootstrap-env"; // MUST stay the first import
import "#validations/messages";  // Zod messages, once per process (standards/validation.md)
import { env } from "#config/env.js";
```

## `.env.example` completeness

HARD RULE: every key in `envSchema` has a row in `.env.example` (placeholder values,
never real secrets), and CI runs `npm run check:env-example` — a script that diffs
schema keys against the file and fails on missing or extra entries
(`../operations/ci-cd.md`).

<!-- IF:backend.runtime_db_config -->
## Runtime DB config (SystemConfig + configRegistry)

Runtime-tunable values (cron schedules, TTLs, concurrency, feature flags, model
names) are declared in `src/config/config-registry.ts` with a key-constant module
(`src/config/system-config-keys.ts`) and stored in a `SystemConfig` table.

### Precedence

```
1. process.env[envFallback]   ← .env (operator hard-pin; wins always)
2. SystemConfig DB row        ← admin panel (runtime editable)
3. Registry default           ← config-registry.ts
```

When `.env` pins a key, the admin UI shows a **pinned-by-env badge** and disables the
input — silent env overrides that the admin panel contradicts are a defect.

```ts
// #config/registry
export const configRegistry = {
  get<T>(key: SystemConfigKey, defaultValue?: T): Promise<T>,          // env > DB > default
  getWithSource(key: SystemConfigKey): Promise<{ value: unknown; source: "env" | "db" | "default" }>,
};
```

### Registry entry contract

| Field | Rule |
|---|---|
| `schema` | Zod schema; the value is parsed on WRITE and on READ (env and DB values arrive as strings, so use `z.coerce.*`; booleans use `z.union([z.boolean(), z.stringbool()])`, since `z.coerce.boolean()` reads `"false"` as `true`) |
| `defaultValue` | must pass `schema`. A test iterates the registry and pins this. A key that is "not configured yet" admits its empty value explicitly: `z.union([z.literal(""), …])` |
| `description` | admin UI text |
| `runtimeMutable` / `requiresRestart` | a write to a non-mutable key answers 422 `NOT_RUNTIME_MUTABLE`; the UI badges a restart-required key |
| `envFallback` | operator pin (Precedence above) |

- Write body `{ value, version }`. `version` follows the optimistic-locking rule in
  [database/transactions.md](database/transactions.md); `0` means never saved (no row yet,
  or the seeded row). The read DTO carries `version`, `source`, `runtimeMutable` and
  `requiresRestart`, so a screen can send what the write needs and show the badges.
- Unknown key → 422 `UNPROCESSABLE`. A value failing `schema` → 400 `VALIDATION_ERROR`,
  paths prefixed `value.` ([standards/validation.md](standards/validation.md)).
- A stored row that no longer passes `schema` (the schema was tightened since) falls back
  to `defaultValue` and logs a `CONFIG_ROW_INVALID` warn. It never fails boot and never
  answers 500.
- A setting may report whether a secret is configured (`{ smtp: true }`), never the
  secret itself (Rule 1).

### Hot reload

`PATCH {{ADMIN_PREFIX}}/system-config/:key` → upsert DB row → **audit log**
(`../security/audit-and-reauth.md`) → invalidate config cache → publish a
config-changed event on the Redis bus so all processes re-read without restart.
Pub/sub invalidation is fire-and-forget. Every process also re-reads its cached keys
every 5 minutes, so a process that missed a message is stale for at most that window.
<!-- IF:modules.jobs -->
Keys matching `JOB_*_CRON` have a dedicated handler: the scheduler reschedules the
job live — see [jobs/scheduler.md](jobs/scheduler.md).
<!-- /IF -->

### Bootstrap commands

```
npm run config:seed   # idempotently upsert registry defaults into SystemConfig (also runs at boot)
```

### What goes where

| Category | Location | Examples |
|----------|----------|----------|
| Boot / process tier | `.env` | `NODE_ENV`, `PORT`, role flags, `LOG_PROFILE` |
| Connections & secrets | `.env` (never DB) | `DATABASE_URL`, `JWT_SECRET`, provider API keys |
| Boot-time security | `.env` | CORS origins, `CACHE_DRIVER`, `AUTH_COOKIE_ENABLED` |
| Cron schedules | DB | `JOB_*_CRON` keys — hot-rescheduled |
| Tuning (TTL, concurrency, rate budgets) | DB | cache TTLs, batch concurrency, provider RPS |
| Feature flags | DB | admin-toggled behavior switches |

### Decision test — `.env` or DB?

| # | Question | Yes → |
|---|---|---|
| 1 | Is it a secret or a connection string? | `.env` — never DB, no exceptions |
| 2 | Is it read before the DB is reachable (port, process role, log profile)? | `.env` |
| 3 | Should an admin change it at runtime without a deploy? | DB (`SystemConfig`) |
| 4 | Does it vary per machine/environment rather than per product decision? | `.env` |

Four times "no" → it is a code constant, not configuration.
<!-- /IF -->

## Rules

1. HARD RULE: secrets are never written to the DB, never logged, and appear in docs
   as variable **names** only (`../security/secrets-management.md`).
2. New env key: schema entry + `.env.example` row in the same commit.
<!-- IF:backend.runtime_db_config -->
3. New runtime-tunable key: constant in `system-config-keys.ts` + registry default +
   (optionally) an `.env` fallback name; the seed script writes defaults idempotently.
4. All admin config writes are audited.
5. New runtime key: `schema` + a `defaultValue` that passes it (the registry test fails
   otherwise).
<!-- /IF -->

See also: [security/secrets-management.md](security/secrets-management.md),
[logging/logger.md](logging/logger.md) (`LOG_PROFILE` + runtime logging config),
[infrastructure/cache.md](infrastructure/cache.md) (driver vs TTL split),
[examples/core-modules/config-env-and-registry.md](examples/core-modules/config-env-and-registry.md).

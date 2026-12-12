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
  PORT: z.coerce.number().int().positive().default(3000),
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

// src/main.ts
import "#config/bootstrap-env"; // MUST stay the first import
import "#validations/messages";  // Zod messages, once per process (standards/validation.md)
import { env } from "#config/env.js";
```

## `.env.example` completeness

HARD RULE: every key in `envSchema` has a row in `.env.example` (placeholder values,
never real secrets), and CI runs `npm run check:env-example` — a script that diffs
schema keys against the file and fails on missing or extra entries
(`../operations/ci-cd.md`).


## This project's auth and limit keys

| Key | Read by | Rule |
|---|---|---|
| `DEV_API_KEY` | `AuthGuard` (`X-Api-Key`) | min 32 chars; development and test only: the schema refuses to boot with it when `NODE_ENV=production`, and in a non-api role |
| `OWNER_USERNAME`, `OWNER_PASSWORD` | `bootstrap:owner` only | `a-z 0-9 . _ -`, 3–64 chars, stored lower-case; password min 12 chars, hashed, never stored plain; drop the password from a server env after the first run |
| `RATE_LIMIT_GLOBAL_MAX`, `RATE_LIMIT_AUTH_MAX`, `RATE_LIMIT_LOGIN_MAX` | `RateLimitGuard` | defaults 300 / 800 / 20 per 60 s ([../security/rate-limit.md](../security/rate-limit.md)) |

## Rules

1. HARD RULE: secrets are never written to the DB, never logged, and appear in docs
   as variable **names** only (`../security/secrets-management.md`).
2. New env key: schema entry + `.env.example` row in the same commit.

See also: [../security/secrets-management.md](../security/secrets-management.md),
[../logging/logger.md](../logging/logger.md) (`LOG_PROFILE` + runtime logging config),
[../infrastructure/cache.md](../infrastructure/cache.md) (driver vs TTL split),
[../examples/core-modules/config-env-and-registry.md](../examples/core-modules/config-env-and-registry.md).

# Core module — env schema, secret files and the runtime config registry

Canonical for: `#config`: `src/config/env.ts`, the only module that reads `process.env`
(Zod-parsed, frozen, per-role `superRefine`), the `*_FILE` secret reader, and the `system_config`
registry with its cached reader `ConfigRegistry`, the UNCACHED `writeLocks` reader and the
`config_change_logs` write path. Rules are normative in
[../../standards/configuration-and-env.md](../../standards/configuration-and-env.md); this is the code.

## `src/main.ts` (excerpt) — import order

```ts
// ESM evaluates imports in order: the Zod locale first, then the env parse (it exits on an invalid environment).
import "#core/validation/zod-locale.js";
import { env } from "#config/env.js";
```

## `src/config/env.ts`

```ts
import "dotenv/config";                 // a no-op in production: the process manager supplies the role's env file
import { statSync } from "node:fs";
import { z } from "zod";

export const PROCESS_ROLES = ["api", "worker"] as const;   // one row per role of architecture/process-roles.md
export type ProcessRole = (typeof PROCESS_ROLES)[number];
const DEFAULT_PORT: Record<ProcessRole, number> = { api: 3000, worker: 3000 + 2 };

const keyFile = z.string().min(1).optional();         // path to a 0400 file; secrets.ts reads the content

const envSchema = z.object({
  NODE_ENV: z.enum(["development", "production", "test"]).default("development"),
  PROCESS_ROLE: z.enum(PROCESS_ROLES),                     // no default, no "mixed": a process says what it is
  PORT: z.coerce.number().int().positive().optional(),     // per-role default applied below
  LOG_LEVEL: z.enum(["trace", "debug", "info", "warn", "error"]).default("info"),
  TRUSTED_PROXY_HOPS: z.coerce.number().int().min(0).max(2).default(1),   // nginx in front → Fastify trustProxy
  FORCE_EXIT_MS: z.coerce.number().int().positive().default(15_000),      // shutdown timer; a worker env file sets 30000

  DATABASE_URL: z.string().min(1),                         // the role's own DB user
  REDIS_URL: z.string().min(1).optional(),                 // the role's ACL user on the loopback Redis

  // api
  PANEL_ORIGIN: z.url().optional(),                        // the one allowed Origin: CORS and CSRF
  JWT_ACCESS_SECRET: z.string().min(32).optional(), JWT_REFRESH_SECRET: z.string().min(32).optional(), ADMIN_REAUTH_SECRET: z.string().min(32).optional(),
  JWT_ACCESS_TTL: z.string().default("15m"), JWT_REFRESH_TTL: z.string().default("30d"), ADMIN_REAUTH_TTL_MS: z.coerce.number().int().positive().default(600_000),
  AUTH_COOKIE_ENABLED: z.stringbool().default(true), AUTH_WEB_PLATFORMS: z.string().default("WEB"),   // security/auth.md
  CSRF_SECRET: z.string().min(32).optional(),
  DEV_API_KEY: z.string().min(32).optional(),             // X-Api-Key = the owner; development only, refused in production (security/auth.md)
  RATE_LIMIT_GLOBAL_MAX: z.coerce.number().int().positive().default(300),   // security/rate-limit.md
  RATE_LIMIT_AUTH_MAX: z.coerce.number().int().positive().default(800),
  RATE_LIMIT_LOGIN_MAX: z.coerce.number().int().positive().default(20),

  // bootstrap:owner only (scripts/bootstrap/owner.ts); the api never reads them
  OWNER_USERNAME: z.string().trim().toLowerCase().regex(/^[a-z0-9._-]{3,64}$/u, "3-64 chars: a-z 0-9 . _ -").optional(),
  OWNER_PASSWORD: z.string().min(12).max(256).optional(),

  // key files: 0400, read once by secrets.ts; the content never enters this object
  AUDIT_CHAIN_KEY_FILE: keyFile, KEK_FILE: keyFile,

  // worker
  MAIL_HOST: z.string().optional(),               MAIL_PORT: z.coerce.number().int().positive().default(587),
  MAIL_SECURE: z.stringbool().default(false),     MAIL_USER: z.string().optional(),
  MAIL_PASSWORD: z.string().optional(),           MAIL_FROM: z.email().optional(),
  BACKUP_ENABLED: z.stringbool().default(false),  BACKUP_CRON: z.string().default("0 3 * * *"),
  BACKUP_DIR: z.string().optional(),              BACKUP_RETENTION_DAYS: z.coerce.number().int().min(1).default(14),
});

type EnvKey = keyof z.output<typeof envSchema>;

// A secret the role does not REQUIRE must be ABSENT: a leaked worker environment holds no session secret.
const AUTH_SECRETS = ["JWT_ACCESS_SECRET", "JWT_REFRESH_SECRET", "ADMIN_REAUTH_SECRET"] as const satisfies readonly EnvKey[];
const SECRET_KEYS = [...AUTH_SECRETS, "CSRF_SECRET", "AUDIT_CHAIN_KEY_FILE", "KEK_FILE"] as const satisfies readonly EnvKey[];
const REQUIRED: Record<ProcessRole, readonly EnvKey[]> = {
  api:    ["REDIS_URL", "PANEL_ORIGIN", ...AUTH_SECRETS, "CSRF_SECRET", "AUDIT_CHAIN_KEY_FILE", "KEK_FILE"],
  worker: ["REDIS_URL", "AUDIT_CHAIN_KEY_FILE", "KEK_FILE"],
};

// Production: a key file exists, is a regular file, has mode exactly 0400 and belongs to the role's OS user.
function keyFileProblem(path: string): string | undefined {
  try {
    const st = statSync(path);
    if (!st.isFile()) return "not a regular file";
    if ((st.mode & 0o777) !== 0o400) return "mode must be 0400";
    return st.uid === process.getuid?.() ? undefined : "must be owned by the role's OS user";
  } catch { return "missing"; }
}

const ENV_EXAMPLE_PLACEHOLDER = "dev-only-replace-with-32-random-bytes";   // the placeholder value of the secrets in deploy/env.api.example
const refined = envSchema.superRefine((e, ctx) => {
  const issue = (path: EnvKey, message: string) => ctx.addIssue({ code: "custom", path: [path], message });
  const required = REQUIRED[e.PROCESS_ROLE];
  for (const k of required) if (e[k] === undefined) issue(k, `${k} is required when PROCESS_ROLE=${e.PROCESS_ROLE}`);
  for (const k of SECRET_KEYS) if (e[k] !== undefined && !required.includes(k)) issue(k, `${k} must not be present in the ${e.PROCESS_ROLE} environment`);
  if (e.DEV_API_KEY !== undefined && e.PROCESS_ROLE !== "api") issue("DEV_API_KEY", `DEV_API_KEY must not be present in the ${e.PROCESS_ROLE} environment`);
  if (e.NODE_ENV !== "production") return;                                       // production-only guards
  // HARD RULE (security/auth.md §Development API key): a production process with a dev key does not start.
  if (e.DEV_API_KEY !== undefined) issue("DEV_API_KEY", "DEV_API_KEY must not be set when NODE_ENV=production");
  for (const k of SECRET_KEYS) {
    const path = e[k];
    const why = k.endsWith("_FILE") && path ? keyFileProblem(path) : undefined;
    if (why) issue(k, why);
  }
  for (const k of [...AUTH_SECRETS, "CSRF_SECRET"] as const) if (e[k] === ENV_EXAMPLE_PLACEHOLDER) issue(k, "placeholder from deploy/env.api.example");
  if (e.PANEL_ORIGIN && !e.PANEL_ORIGIN.startsWith("https://")) issue("PANEL_ORIGIN", "https only in production");
  if (e.TRUSTED_PROXY_HOPS === 0) issue("TRUSTED_PROXY_HOPS", "nginx is always in front in production");
});

// An empty or whitespace value counts as ABSENT — `KEY=` behaves like a deleted line.
const raw = Object.fromEntries(Object.entries(process.env)
  .map(([k, v]) => [k, typeof v === "string" && v.trim() === "" ? undefined : v]));

const parsed = refined.safeParse(raw);
if (!parsed.success) {
  console.error("ENV_INVALID\n" + z.prettifyError(parsed.error));   // the one sanctioned console call
  process.exit(1);                                                   // fail at boot, never at first request
}

export const env = Object.freeze({ ...parsed.data, PORT: parsed.data.PORT ?? DEFAULT_PORT[parsed.data.PROCESS_ROLE] });
export const isProd = env.NODE_ENV === "production";
export const isTest = env.NODE_ENV === "test";
export type Env = typeof env;
```

HARD RULE: `process.env` is read only in `src/config/env.ts` — a greppable defect anywhere else;
scripts may WRITE it before a dynamic import, never read it. `@nestjs/config` and
`ConfigService.get("X")` are not used; kernel code imports `env` directly.

HARD RULE: every schema key has a row in `deploy/env.<role>.example` for each role that uses it
(placeholder values, never real secrets) and in the env catalog; `npm run check:env-example`
fails on a missing, misplaced or unknown key.

## `src/config/secrets.ts` — `*_FILE` read once, with mode checks

```ts
import { createHash } from "node:crypto";
import { readFileSync, statSync } from "node:fs";
import { env } from "./env.js";

export type SecretFileKey = "AUDIT_CHAIN_KEY_FILE" | "KEK_FILE";
const cache = new Map<SecretFileKey, Buffer>();

/** Reads a key file ONCE per process. Refuses anything but a regular file, mode exactly 0400, owned by the process
 *  uid — in every environment, not only at the production boot check. The content never enters env, logs, config rows
 *  or error messages. Boot-time throws are plain Errors on purpose: there is no request to answer. */
export function readSecretFile(key: SecretFileKey): Buffer {
  const hit = cache.get(key);
  if (hit) return hit;
  const path = env[key];
  if (!path) throw new Error(`SECRET_FILE_UNSET: ${key}`);                 // unreachable after superRefine
  const st = statSync(path);
  if (!st.isFile()) throw new Error(`SECRET_FILE_NOT_REGULAR: ${key}`);
  if ((st.mode & 0o777) !== 0o400) throw new Error(`SECRET_FILE_MODE: ${key} must be 0400`);
  if (st.uid !== process.getuid?.()) throw new Error(`SECRET_FILE_OWNER: ${key} must be owned by the process user`);
  const content = readFileSync(path);
  if (content.length < 32) throw new Error(`SECRET_FILE_TOO_SHORT: ${key}`);
  cache.set(key, content);
  return content;
}

/** Stable id of a key (first 8 hex of its SHA-256) — the version tag of encrypted fields and the
 *  `key_id` of chained rows, so a rotation is attributable without exposing the key. */
export const secretKeyId = (key: SecretFileKey): string =>
  createHash("sha256").update(readSecretFile(key)).digest("hex").slice(0, 8);
```


## Rules

1. HARD RULE: secrets and connection strings live only in env or in `*_FILE` key files — never in
   `system_config`, never logged, documented as variable **names** only.
3. New env key = schema entry + `REQUIRED` / `SECRET_KEYS` decision + `deploy/env.<role>.example` row.
4. Rate-limit ceilings and cookie flags are code constants; the panel origin and proxy hops are env —
   none of them is runtime config.
5. WebAuthn adds `RP_ID` to the api role; a provider credential held as a reference adds a `*_REF` key
   resolved at use time (`security/data-classification.md`).

## Anti-patterns (greppable)

- `process.env.` outside `src/config/env.ts`; `ConfigService.get(`; `@nestjs/config` in `package.json`.
- `readFileSync(env.KEK_FILE` outside `secrets.ts`; a key file at mode 0600 "because the deploy script wrote it".
- `PROCESS_ROLE=mixed`; a default for `PROCESS_ROLE`; a signing key in a role that does not sign.

See also: [../../standards/configuration-and-env.md](../../standards/configuration-and-env.md) · `architecture/process-roles.md` ·
[../../security/secrets-management.md](../../security/secrets-management.md) · [cache-facade.md](cache-facade.md) · [auth-and-csrf-guards.md](auth-and-csrf-guards.md)

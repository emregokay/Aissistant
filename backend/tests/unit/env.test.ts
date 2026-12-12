import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { TEST_DEV_API_KEY } from "../helpers/test-env.js";

// env.ts parses at import and exits on failure, so each case is a fresh process (the documented SWC runner).
const dir = mkdtempSync(join(tmpdir(), "env-test-"));
const keyFile = (name: string) => { const p = join(dir, name); writeFileSync(p, "k".repeat(64)); chmodSync(p, 0o400); return p; };
const PROD_BASE: Record<string, string> = {
  NODE_ENV: "production", PROCESS_ROLE: "api", DATABASE_URL: "postgresql://u:p@127.0.0.1:1/db", REDIS_URL: "redis://127.0.0.1:1",
  PANEL_ORIGIN: "https://panel.example.test", TRUSTED_PROXY_HOPS: "1",
  JWT_ACCESS_SECRET: "a".repeat(40), JWT_REFRESH_SECRET: "b".repeat(40), ADMIN_REAUTH_SECRET: "c".repeat(40), CSRF_SECRET: "d".repeat(40),
  AUDIT_CHAIN_KEY_FILE: keyFile("audit.key"), KEK_FILE: keyFile("kek.key"),
};

const emptyEnvFile = join(dir, "empty.env");
writeFileSync(emptyEnvFile, "");

function boot(env: Record<string, string>) {
  // A clean environment (no inherited keys), and dotenv pointed at an empty file: backend/.env adds nothing.
  return spawnSync(process.execPath, ["--conditions=development", "--import", "@swc-node/register/esm-register",
    "--input-type=module", "-e", `await import(${JSON.stringify(join(process.cwd(), "src/config/env.ts"))}); process.exit(0);`],
  { env: { PATH: process.env.PATH ?? "", DOTENV_CONFIG_PATH: emptyEnvFile, ...env }, encoding: "utf8" });
}

describe("env schema", () => {
  it("boots a valid production environment without DEV_API_KEY (control)", () => {
    const res = boot(PROD_BASE);
    expect(res.stderr).not.toContain("ENV_INVALID");
    expect(res.status).toBe(0);
  });

  it("refuses to boot in production when DEV_API_KEY is set", () => {
    const res = boot({ ...PROD_BASE, DEV_API_KEY: TEST_DEV_API_KEY });
    expect(res.status).toBe(1);
    expect(res.stderr).toContain("ENV_INVALID");
    expect(res.stderr).toContain("DEV_API_KEY");
    expect(res.stderr).not.toContain(TEST_DEV_API_KEY);                 // the value is never printed
  });

  it("refuses a DEV_API_KEY shorter than 32 characters", () => {
    const res = boot({ ...PROD_BASE, NODE_ENV: "development", DEV_API_KEY: "short" });
    expect(res.status).toBe(1);
    expect(res.stderr).toContain("DEV_API_KEY");
  });
});

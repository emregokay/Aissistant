import { execFileSync } from "node:child_process";
import { Redis } from "ioredis";
import pg from "pg";
import { TEST_DATABASE_URL, TEST_REDIS_URL } from "./helpers/test-env.js";

// Once per run: create the test database if missing, apply the committed migrations (never `migrate dev`), start empty.
export default async function setup(): Promise<void> {
  const admin = new pg.Client({ connectionString: TEST_DATABASE_URL.replace(/\/planlayici_test$/u, "/planlayici") });
  await admin.connect();
  const exists = await admin.query("SELECT 1 FROM pg_database WHERE datname = 'planlayici_test'");
  if (exists.rowCount === 0) await admin.query("CREATE DATABASE planlayici_test");
  await admin.end();
  execFileSync("npx", ["prisma", "migrate", "deploy"], { env: { ...process.env, DATABASE_URL: TEST_DATABASE_URL }, stdio: "pipe" });
  const db = new pg.Client({ connectionString: TEST_DATABASE_URL });
  await db.connect();
  await db.query('TRUNCATE "SecurityEvent", "Session", "User", "OutboxEvent", "SystemConfig" RESTART IDENTITY CASCADE');
  await db.end();
  const redis = new Redis(TEST_REDIS_URL);
  await redis.flushdb();
  redis.disconnect();
}

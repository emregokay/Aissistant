// One place for the test run's environment: vitest.config.ts hands it to the workers, global-setup.ts prepares it.
// A dedicated database and Redis index on the dev compose services: a test run never touches dev data.
// PG_HOST_PORT: the compose.dev.yml host port when 5432 is taken (set in .env).
export const TEST_DATABASE_URL =
  `postgresql://planlayici:planlayici_dev@127.0.0.1:${process.env.PG_HOST_PORT ?? "5432"}/planlayici_test`;
export const TEST_REDIS_URL = "redis://127.0.0.1:6379/15";
export const TEST_DEV_API_KEY = "pdk_test-only-key-0123456789abcdefghijklmnopqrstuv";
export const TEST_OWNER = { username: "owner", password: "test-owner-password-1" } as const;

export const TEST_ENV: Record<string, string> = {
  NODE_ENV: "test", PROCESS_ROLE: "api", LOG_LEVEL: "error",
  DATABASE_URL: TEST_DATABASE_URL, REDIS_URL: TEST_REDIS_URL, DEV_API_KEY: TEST_DEV_API_KEY,
};

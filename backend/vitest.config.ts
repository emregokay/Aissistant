import { defineConfig } from "vitest/config";
import { TEST_ENV } from "./tests/helpers/test-env.js";

// Decorator metadata through oxc (Nest constructor injection); `development` resolves the #aliases to src/.
export default defineConfig({
  test: {
    include: ["tests/**/*.test.ts"], environment: "node", globalSetup: ["tests/global-setup.ts"],
    env: TEST_ENV, fileParallelism: false, testTimeout: 20_000, hookTimeout: 60_000,
  },
  resolve: { conditions: ["development"] },
  oxc: { decorator: { legacy: true, emitDecoratorMetadata: true } },
} as never);

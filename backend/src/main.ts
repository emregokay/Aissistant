// ESM evaluates imports in order: the Zod locale first, then the env parse (it exits on an invalid environment).
import "#core/validation/zod-locale.js";
import { env } from "#config/env.js";
import "reflect-metadata";
import cookie from "@fastify/cookie";
import { NestFactory } from "@nestjs/core";
import { FastifyAdapter, type NestFastifyApplication } from "@nestjs/platform-fastify";
import { registerRequestContextHook } from "#core/context/request-context.hook.js";
import { logger } from "#core/logging/index.js";
import { API_PREFIX, UNPREFIXED, assertEndpointCoverage, trackRoutes } from "#core/security/endpoint-coverage.js";
import { markShuttingDown } from "#modules/system/shutdown-state.js";
import { registerStripNulHook } from "#core/validation/strip-nul.hook.js";

/** The app with its routes not yet judged. Only a fixture that must hold a route the contract refuses starts here. */
export async function createApp(): Promise<NestFastifyApplication> {
  const { ApiModule } = await import("./roles/api.module.js");
  const app = await NestFactory.create<NestFastifyApplication>(
    ApiModule,
    new FastifyAdapter({ trustProxy: (_address: string, hop: number) => hop < env.TRUSTED_PROXY_HOPS, bodyLimit: 1_048_576, routerOptions: { maxParamLength: 256 }, logger: false }),
    { rawBody: true, logger: false, abortOnError: false },   // a boot failure reaches BOOT_FAILED: Nest's default is process.abort(), silent under `logger: false`
  );
  const fastify = app.getHttpAdapter().getInstance();
  trackRoutes(fastify as never);                             // before any plugin: the contract reads the whole table
  // Plugins and hooks in the order of backend/middlewares.md; helmet, cors and the onResponse hooks join them here.
  await app.register(cookie as never);
  registerRequestContextHook(fastify as never);
  registerStripNulHook(fastify as never);
  app.setGlobalPrefix(API_PREFIX, { exclude: [...UNPREFIXED] });
  await app.init();
  await fastify.ready();
  return app;
}

/** What serves, what every test builds and what `check:endpoint-coverage` runs. */
export async function buildApp(): Promise<NestFastifyApplication> {
  const app = await createApp();
  assertEndpointCoverage(app);
  return app;
}

async function start(): Promise<void> {
  const app = await buildApp();
  await app.listen({ port: env.PORT, host: "127.0.0.1" });
  logger.info("API_LISTENING", { port: env.PORT });
  if (env.DEV_API_KEY) logger.warn("DEV_API_KEY_ENABLED", { header: "X-Api-Key" });   // never the value (security/auth.md)
  // The single signal handler (operations/health-and-shutdown.md): /ready answers 503, then app.close() runs the Nest hooks.
  let closing = false;
  const shutdown = (signal: string): void => {
    if (closing) return;
    closing = true;
    markShuttingDown();
    logger.info("SHUTDOWN_START", { signal });
    setTimeout(() => process.exit(1), env.FORCE_EXIT_MS).unref();
    app.close().then(() => process.exit(0), () => process.exit(1));
  };
  process.on("SIGTERM", () => shutdown("SIGTERM"));
  process.on("SIGINT", () => shutdown("SIGINT"));
}

// A test or a script imports buildApp and boots nothing else.
const isEntry = process.argv[1]?.endsWith("/main.ts") || process.argv[1]?.endsWith("/main.js");
if (isEntry) {
  await start().catch((error: unknown) => {
    logger.error("BOOT_FAILED", { error });
    process.exit(1);
  });
}

// Only for a tree older than examples/core-modules/route-contract.md: prepare.py keeps the doc's entry when the tree has one.
// ESM evaluates imports in order: the Zod locale first, then the env parse (it exits on an invalid environment).
import "#core/validation/zod-locale.js";
import { env } from "#config/env.js";
import cookie from "@fastify/cookie";
import { NestFactory } from "@nestjs/core";
import { FastifyAdapter, type NestFastifyApplication } from "@nestjs/platform-fastify";
import { registerRequestContextHook } from "#core/context/request-context.hook.js";
import { registerStripNulHook } from "#core/validation/strip-nul.hook.js";
import { ApiModule } from "./roles/api.module.js";

export async function buildApp(): Promise<NestFastifyApplication> {
  const app = await NestFactory.create<NestFastifyApplication>(
    ApiModule,
    new FastifyAdapter({ trustProxy: (_address: string, hop: number) => hop < env.TRUSTED_PROXY_HOPS, bodyLimit: 1_048_576, routerOptions: { maxParamLength: 256 }, logger: false }),
    { rawBody: true, logger: false },
  );
  await app.register(cookie as never);
  const fastify = app.getHttpAdapter().getInstance();
  registerRequestContextHook(fastify as never);
  registerStripNulHook(fastify as never);
  app.setGlobalPrefix("api/v1", { exclude: ["health", "ready"] });
  await app.init();
  await fastify.ready();
  return app;
}
export const createApp = buildApp;

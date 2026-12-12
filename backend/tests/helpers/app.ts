import "reflect-metadata";
import type { NestFastifyApplication } from "@nestjs/platform-fastify";
import { buildApp } from "../../src/main.js";
import { PrismaService } from "#db/index.js";
import { isRedisUp } from "#infra/redis.js";

/** The real app (full guard chain, real PostgreSQL and Redis), driven through inject(): no port is opened. */
export async function startApp(): Promise<{ app: NestFastifyApplication; db: PrismaService["db"] }> {
  const app = await buildApp();
  for (let i = 0; i < 40 && !isRedisUp(); i += 1) await new Promise((r) => setTimeout(r, 50));
  return { app, db: app.get(PrismaService).db };
}

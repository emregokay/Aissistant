import { randomUUID } from "node:crypto";
import type { FastifyInstance } from "fastify";
import { runWithContext } from "./request-context.js";

const REQUEST_ID = /^[A-Za-z0-9._-]{8,64}$/u;
const shortHeader = (value: string | string[] | undefined): string | undefined => (typeof value === "string" ? value.slice(0, 64) : undefined);

/** First hook of every request. Fastify's trustProxy (TRUSTED_PROXY_HOPS) already resolved the
 *  client IP behind nginx. A well-formed incoming id is adopted, otherwise one is minted; it is
 *  echoed as X-Request-Id either way. */
export function registerRequestContextHook(app: FastifyInstance): void {
  app.addHook("onRequest", (request, reply, done) => {
    const incoming = request.headers["x-request-id"];
    const requestId = typeof incoming === "string" && REQUEST_ID.test(incoming) ? incoming : randomUUID();
    void reply.header("X-Request-Id", requestId);
    // run(), not enterWith(): every later hook, guard, interceptor and handler continues inside done().
    runWithContext({ requestId, ip: request.ip, userAgent: request.headers["user-agent"]?.slice(0, 512), platform: "WEB",
      client: { platform: shortHeader(request.headers["x-app-platform"]), appVersion: shortHeader(request.headers["x-app-version"]) } }, done);
  });
}

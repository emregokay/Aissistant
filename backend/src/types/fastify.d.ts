import "fastify";

declare module "fastify" {
  interface FastifyRequest {
    context: import("#core/context/request-context.js").RequestContext;   // built by the onRequest hook
    rawBody?: Buffer;                                            // NestFactory option `rawBody: true`
  }
}

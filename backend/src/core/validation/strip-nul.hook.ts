import type { FastifyInstance } from "fastify";

// PostgreSQL rejects U+0000 inside text; a NUL in a search term would turn into a 500 deep in
// the repository. Stripped once, before validation, on body, query and params — to a depth of 32
// (security/http-security.md): deeper values are left as they are, so a hostile nesting cannot turn
// the walk into a stack overflow, and no schema of this backend accepts that depth.
const MAX_DEPTH = 32;

export function stripNul(value: unknown, depth = 0): unknown {
  if (typeof value === "string") return value.includes("\u0000") ? value.replaceAll("\u0000", "") : value;
  if (depth >= MAX_DEPTH) return value;
  if (Array.isArray(value)) return value.map((v) => stripNul(v, depth + 1));
  if (value && typeof value === "object") {
    return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, stripNul(v, depth + 1)]));
  }
  return value;
}

export function registerStripNulHook(app: FastifyInstance): void {
  app.addHook("preValidation", (request, _reply, done) => {
    request.body = stripNul(request.body);
    request.query = stripNul(request.query);
    request.params = stripNul(request.params);
    done();
  });
}

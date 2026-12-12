import "reflect-metadata";
import { createApp } from "../main.js";
import { issueAccessToken } from "#core/security/tokens.js";

const mode = process.argv[2];
let fails = 0, passes = 0;
const check = (name: string, ok: boolean, got?: unknown) => {
  if (ok) passes += 1; else fails += 1;
  console.log(`${ok ? "PASS" : "FAIL"} [${mode}] ${name}${ok ? "" : "  ::  " + JSON.stringify(got)?.slice(0, 420)}`);
};
const app = await createApp();
const f = app.getHttpAdapter().getInstance();
const call = async (method: string, url: string, o: { headers?: Record<string, string>; body?: object } = {}) => {
  const res = await f.inject({ method: method as "GET", url, headers: o.headers, ...(o.body ? { payload: o.body } : {}) });
  let json: { data?: unknown; error?: { code: string; message: string; details?: unknown; requestId?: string }; meta?: unknown } = {};
  try { json = res.body ? JSON.parse(res.body) : {}; } catch { /* non-JSON */ }
  return { status: res.statusCode, json, headers: res.headers, body: res.body };
};
const token = await issueAccessToken({ userId: "00000000-0000-7000-8000-000000000001", sessionId: "s1" });
const auth = { authorization: `Bearer ${token}` };
const url = "/api/v1/contacts/00000000-0000-7000-8000-000000000000/comments";

if (mode === "redis-down") {
  await new Promise((r) => setTimeout(r, 300));
  let r = await call("POST", url, { headers: { ...auth, "idempotency-key": "key-00000001" }, body: { content: "x" } });
  check("idempotent write with Redis down: 503, fixed sentence", r.status === 503 && r.json.error?.code === "SERVICE_UNAVAILABLE" && r.json.error?.details === undefined, r);
  r = await call("GET", "/api/v1/lab/cache", { headers: auth });
  const c = r.json.data as { a: { v: number }; b: { v: number }; calls: number } | undefined;
  check("cache with Redis down: the LRU answers, the request lives", r.status === 200 && c?.a.v === 1 && c?.b.v === 1, r);
  r = await call("POST", "/api/v1/lab/echo", { body: { name: "n" } });
  check("a route without Redis still answers", r.status === 200, r);
}
if (mode === "pg-down") {
  let r = await call("GET", "/api/v1/lab/p2025");
  check("Postgres down: 503 SERVICE_UNAVAILABLE, not a 500", r.status === 503 && r.json.error?.code === "SERVICE_UNAVAILABLE", r);
  r = await call("POST", "/api/v1/lab/echo", { body: { name: "n" } });
  check("a route without a query still answers", r.status === 200, r);
}
if (mode === "prod") {
  let r = await call("POST", url, { headers: auth, body: { content: "x" } });
  check("production: IDEMPOTENCY_KEY_REQUIRED without its details", r.status === 400 && r.json.error?.code === "IDEMPOTENCY_KEY_REQUIRED" && r.json.error?.details === undefined, r);
  r = await call("POST", "/api/v1/lab/echo", { body: { name: "" } });
  check("production: VALIDATION_ERROR keeps fieldErrors", r.status === 400 && Boolean((r.json.error?.details as { fieldErrors?: unknown } | undefined)?.fieldErrors), r);
  r = await call("GET", "/api/v1/lab/dup");
  check("production: DUPLICATE_KEY keeps fields", r.status === 409 && JSON.stringify((r.json.error?.details as { fields?: string[] } | undefined)?.fields) === JSON.stringify(["publicId"]), r);
  r = await call("GET", "/api/v1/lab/boom");
  check("production: 500 hides everything", r.status === 500 && r.json.error?.details === undefined && !r.body.includes("hunter2") && !r.body.includes("stack"), r);
  r = await call("GET", "/api/v1/nope");
  check("production: 404 envelope", r.status === 404 && r.json.error?.code === "NOT_FOUND", r);
}
console.log(`[${mode}] ${passes} passed, ${fails} failed`);
process.exit(fails ? 1 : 0);

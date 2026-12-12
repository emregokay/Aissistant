import { afterAll, beforeAll, describe, expect, it } from "vitest";
import type { NestFastifyApplication } from "@nestjs/platform-fastify";
import { bootstrapOwner } from "#modules/identity/index.js";
import { startApp } from "../helpers/app.js";
import { TEST_DEV_API_KEY, TEST_OWNER } from "../helpers/test-env.js";

let app: NestFastifyApplication;
let db: Awaited<ReturnType<typeof startApp>>["db"];

const call = (method: "GET" | "POST" | "DELETE", url: string, opts: { body?: unknown; headers?: Record<string, string> } = {}) =>
  app.getHttpAdapter().getInstance().inject({ method, url: `/api/v1${url}`, payload: opts.body as never, headers: opts.headers });
const login = (password: string = TEST_OWNER.password) => call("POST", "/auth/login", { body: { username: TEST_OWNER.username, password } });

beforeAll(async () => {
  ({ app, db } = await startApp());
  expect(await bootstrapOwner(db, TEST_OWNER)).toBe("created");
});
afterAll(async () => { await app.close(); });

describe("bootstrap:owner", () => {
  it("is idempotent and never stores the plain password", async () => {
    expect(await bootstrapOwner(db, TEST_OWNER)).toBe("unchanged");
    const row = await db.user.findUniqueOrThrow({ where: { username: TEST_OWNER.username } });
    expect(row.passwordHash.startsWith("$argon2id$")).toBe(true);
    expect(row.passwordHash).not.toContain(TEST_OWNER.password);
  });
});

describe("POST /auth/login", () => {
  it("answers a bearer session bundle and stores only the refresh token's hash", async () => {
    const res = await login();
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data).toMatchObject({ tokenDelivery: "json", user: { username: TEST_OWNER.username } });
    expect(typeof data.accessToken).toBe("string");
    expect(data.accessTokenExpiresAt).toBeGreaterThan(Date.now());
    expect(res.headers["ratelimit-limit"]).toBeDefined();
    const sessions = await db.session.findMany({ where: { refreshTokenHash: data.refreshToken } });
    expect(sessions).toHaveLength(0);                                   // never the raw token
  });

  it("wrong password → 401 INVALID_CREDENTIALS, and an unknown name answers the same", async () => {
    const wrong = await login("not-the-password");
    expect(wrong.statusCode).toBe(401);
    expect(wrong.json().error.code).toBe("INVALID_CREDENTIALS");
    const unknown = await call("POST", "/auth/login", { body: { username: "nobody", password: "whatever" } });
    expect(unknown.statusCode).toBe(401);
    expect(unknown.json().error.code).toBe("INVALID_CREDENTIALS");
    const failed = await db.securityEvent.count({ where: { eventType: "LOGIN_FAILED" } });
    expect(failed).toBeGreaterThanOrEqual(2);                           // a failed login leaves a row
  });

  it("refuses an unknown body key (strict body)", async () => {
    const res = await call("POST", "/auth/login", { body: { username: "owner", password: "x", extra: 1 } });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("VALIDATION_ERROR");
  });
});

describe("POST /auth/refresh", () => {
  it("rotates: a new pair, the old token is a race inside 120 s, and the new one works", async () => {
    const first = (await login()).json().data;
    const rotated = await call("POST", "/auth/refresh", { body: { refreshToken: first.refreshToken } });
    expect(rotated.statusCode).toBe(200);
    const second = rotated.json().data;
    expect(second.refreshToken).not.toBe(first.refreshToken);
    expect(second.accessToken).not.toBe(first.accessToken);

    const replay = await call("POST", "/auth/refresh", { body: { refreshToken: first.refreshToken } });
    expect(replay.statusCode).toBe(401);
    expect(replay.json().error.code).toBe("REFRESH_TOKEN_STALE");

    const again = await call("POST", "/auth/refresh", { body: { refreshToken: second.refreshToken } });
    expect(again.statusCode).toBe(200);
  });

  it("a replay outside the window revokes the family: REFRESH_TOKEN_REUSED", async () => {
    const first = (await login()).json().data;
    const second = (await call("POST", "/auth/refresh", { body: { refreshToken: first.refreshToken } })).json().data;
    await db.session.updateMany({ where: { revokeReason: "ROTATION", revokedAt: { not: null } }, data: { revokedAt: new Date(Date.now() - 10 * 60_000) } });
    const replay = await call("POST", "/auth/refresh", { body: { refreshToken: first.refreshToken } });
    expect(replay.json().error.code).toBe("REFRESH_TOKEN_REUSED");
    const victim = await call("POST", "/auth/refresh", { body: { refreshToken: second.refreshToken } });
    expect(victim.statusCode).toBe(401);                                 // the whole family is gone
  });

  it("a garbage token → 401 TOKEN_INVALID", async () => {
    const res = await call("POST", "/auth/refresh", { body: { refreshToken: "not-a-jwt" } });
    expect(res.statusCode).toBe(401);
    expect(res.json().error.code).toBe("TOKEN_INVALID");
  });
});

describe("GET /me", () => {
  it("with a bearer access token", async () => {
    const { accessToken } = (await login()).json().data;
    const res = await call("GET", "/me", { headers: { authorization: `Bearer ${accessToken}` } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toMatchObject({ username: TEST_OWNER.username });
    expect(res.json().data.passwordHash).toBeUndefined();
  });

  it("with X-Api-Key (the dev key) as the owner", async () => {
    const res = await call("GET", "/me", { headers: { "x-api-key": TEST_DEV_API_KEY } });
    expect(res.statusCode).toBe(200);
    expect(res.json().data.username).toBe(TEST_OWNER.username);
  });

  it("with a wrong X-Api-Key → 401 TOKEN_INVALID", async () => {
    const res = await call("GET", "/me", { headers: { "x-api-key": `${TEST_DEV_API_KEY}x` } });
    expect(res.statusCode).toBe(401);
    expect(res.json().error.code).toBe("TOKEN_INVALID");
  });

  it("with neither → 401 TOKEN_MISSING", async () => {
    const res = await call("GET", "/me");
    expect(res.statusCode).toBe(401);
    expect(res.json().error.code).toBe("TOKEN_MISSING");
  });
});

describe("DELETE /sessions", () => {
  it("signs this device out: the access token stops working", async () => {
    const { accessToken, refreshToken } = (await login()).json().data;
    const auth = { authorization: `Bearer ${accessToken}` };
    expect((await call("DELETE", "/sessions", { headers: auth })).statusCode).toBe(204);
    const after = await call("GET", "/me", { headers: auth });
    expect(after.json().error.code).toBe("SESSION_REVOKED");
    const refresh = await call("POST", "/auth/refresh", { body: { refreshToken } });
    expect(refresh.json().error.code).toBe("SESSION_REVOKED");
  });
});

describe("lockout", () => {
  it("five wrong passwords lock the account: 403 USER_LOCKED, even with the right password", async () => {
    const victim = { username: "lockout-probe", password: "probe-password-123" };
    await bootstrapOwner(db, victim);
    const attempt = (password: string) => call("POST", "/auth/login", { body: { username: victim.username, password } });
    for (let i = 0; i < 5; i += 1) expect((await attempt("wrong-password")).json().error.code).toBe("INVALID_CREDENTIALS");
    const locked = await attempt(victim.password);
    expect(locked.statusCode).toBe(403);
    expect(locked.json().error.code).toBe("USER_LOCKED");
  });
});

import { afterAll, beforeAll, describe, expect, it } from "vitest";
import type { NestFastifyApplication } from "@nestjs/platform-fastify";
import { randomUUID } from "node:crypto";
import { uuidv7 } from "#core/ids.js";
import { bootstrapOwner } from "#modules/identity/index.js";
import { startApp } from "../helpers/app.js";
import { TEST_DEV_API_KEY, TEST_OWNER } from "../helpers/test-env.js";

let app: NestFastifyApplication;
let db: Awaited<ReturnType<typeof startApp>>["db"];
let secondBearer: string;

const SECOND = { username: "second-user", password: "second-user-password-1" } as const;
type Headers = Record<string, string>;
const OWNER: Headers = { "x-api-key": TEST_DEV_API_KEY };

const call = (method: "GET" | "POST", url: string, opts: { body?: unknown; headers?: Headers } = {}) =>
  app.getHttpAdapter().getInstance().inject({ method, url: `/api/v1${url}`, payload: opts.body as never, headers: opts.headers });
const pull = (cursor?: string, limit?: number, headers: Headers = OWNER) => {
  const qs = new URLSearchParams({ ...(cursor ? { cursor } : {}), ...(limit ? { limit: String(limit) } : {}) });
  return call("GET", `/sync/pull?${qs}`, { headers });
};
const push = (mutations: unknown[], opts: { headers?: Headers; key?: string } = {}) =>
  call("POST", "/sync/push", { body: { mutations }, headers: { ...(opts.headers ?? OWNER), "idempotency-key": opts.key ?? randomUUID() } });
const results = async (mutations: unknown[], headers?: Headers) => {
  const res = await push(mutations, { headers });
  expect(res.statusCode).toBe(200);
  return res.json().data.results as Record<string, any>[];
};
/** Every change after `cursor`, page by page. */
async function pullAll(cursor = "0", limit = 200, headers: Headers = OWNER) {
  const changes: { entity: string; record: Record<string, any> }[] = [];
  for (;;) {
    const data = (await pull(cursor, limit, headers)).json().data;
    changes.push(...data.changes);
    cursor = data.cursor;
    if (!data.hasMore) return { changes, cursor };
  }
}

const project = (id: string, name = "Örnek Proje 1") =>
  ({ entity: "project", op: "upsert", id, data: { name, people: "Ali, Ayşe", startDate: "2026-11-01", targetDate: "2027-02-01" } });
const task = (id: string, projectId: string | null, title = "Yatırımcı sunumunu güncelle") =>
  ({ entity: "task", op: "upsert", id, data: { title, area: "work", projectId, priority: "high", dueDate: "2026-12-09" } });

beforeAll(async () => {
  ({ app, db } = await startApp());
  await bootstrapOwner(db, TEST_OWNER);                       // first user = the owner the dev key acts as
  await bootstrapOwner(db, SECOND);                           // a second account, for this file only
  const login = await call("POST", "/auth/login", { body: SECOND });
  secondBearer = `Bearer ${login.json().data.accessToken}`;
});
afterAll(async () => {
  await db.$executeRawUnsafe('TRUNCATE "User" CASCADE');      // users cascade to their rows: the next file starts clean
  await app.close();
});

describe("auth and envelope", () => {
  it("refuses an unauthenticated pull and push → 401 TOKEN_MISSING", async () => {
    const res = await call("GET", "/sync/pull");
    expect(res.statusCode).toBe(401);
    expect(res.json().error.code).toBe("TOKEN_MISSING");
    expect((await call("POST", "/sync/push", { body: { mutations: [] } })).json().error.code).toBe("TOKEN_MISSING");
  });

  it("push without Idempotency-Key → 400 IDEMPOTENCY_KEY_REQUIRED", async () => {
    const res = await call("POST", "/sync/push", { body: { mutations: [project(uuidv7())] }, headers: OWNER });
    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("IDEMPOTENCY_KEY_REQUIRED");
  });

  it("refuses a batch over the cap and a malformed envelope → 400 VALIDATION_ERROR", async () => {
    const tooMany = await push(Array.from({ length: 101 }, () => project(uuidv7())));
    expect(tooMany.statusCode).toBe(400);
    expect(tooMany.json().error.details.fieldErrors.mutations).toBeDefined();
    const badEntity = await push([{ entity: "order", op: "upsert", id: uuidv7(), data: {} }]);
    expect(badEntity.json().error.details.fieldErrors["mutations.0.entity"]).toBeDefined();
    const v4 = await push([{ ...project(randomUUID()) }]);
    expect(v4.json().error.details.fieldErrors["mutations.0.id"]).toBeDefined();
  });
});

describe("pull and push", () => {
  it("pull from empty → no changes, cursor 0", async () => {
    const res = await pull();
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toEqual({ changes: [], cursor: "0", hasMore: false });
  });

  it("push upsert → applied v1; pull sees the records in change order", async () => {
    const projectId = uuidv7(), taskId = uuidv7();
    const out = await results([project(projectId), task(taskId, projectId)]);
    expect(out.map((r) => [r.status, r.version])).toEqual([["applied", 1], ["applied", 1]]);
    expect(out[1]!.record).toMatchObject({ id: taskId, projectId, status: "todo", dueDate: "2026-12-09", deletedAt: null });

    const { changes, cursor } = await pullAll();
    expect(changes.map((c) => [c.entity, c.record.id])).toEqual([["project", projectId], ["task", taskId]]);
    expect(changes[0]!.record).toMatchObject({ name: "Örnek Proje 1", version: 1, startDate: "2026-11-01" });
    expect(BigInt(cursor)).toBeGreaterThan(0n);
    expect((await pull(cursor)).json().data).toEqual({ changes: [], cursor, hasMore: false });
  });

  it("cursor paging returns every change once, in order", async () => {
    const start = (await pullAll()).cursor;
    const ids = Array.from({ length: 5 }, () => uuidv7());
    await results(ids.map((id, i) => ({ entity: "note", op: "upsert", id,
      data: { date: "2026-12-07", area: "meeting", title: `Not ${i}`, tags: ["demo"] } })));
    const pages: number[] = [];
    let cursor = start, seen: string[] = [];
    for (;;) {
      const data = (await pull(cursor, 2)).json().data;
      pages.push(data.changes.length);
      seen = [...seen, ...data.changes.map((c: { record: { id: string } }) => c.record.id)];
      cursor = data.cursor;
      if (!data.hasMore) break;
    }
    expect(seen).toEqual(ids);
    expect(pages).toEqual([2, 2, 1]);
  });

  it("delete → tombstone travels through pull", async () => {
    const id = uuidv7();
    await results([{ entity: "meal", op: "upsert", id, data: { date: "2026-12-07", meal: "breakfast", text: "3 yumurta", proteinG: 30, kcal: 550 } }]);
    const before = (await pullAll()).cursor;
    const [del] = await results([{ entity: "meal", op: "delete", id, baseVersion: 1 }]);
    expect(del).toMatchObject({ status: "applied", version: 2 });
    expect(del!.record.deletedAt).not.toBeNull();
    const { changes } = await pullAll(before);
    expect(changes).toHaveLength(1);
    expect(changes[0]).toMatchObject({ entity: "meal", record: { id, version: 2, proteinG: 30 } });
    expect(changes[0]!.record.deletedAt).not.toBeNull();
    const [again] = await results([{ entity: "meal", op: "delete", id, baseVersion: 1 }]);   // deletes are idempotent
    expect(again).toMatchObject({ status: "applied", version: 2 });
    const row = await db.$queryRaw<{ deletedAt: Date | null }[]>`SELECT "deletedAt" FROM "Meal" WHERE id = ${id}::uuid`;
    expect(row[0]!.deletedAt).toBeInstanceOf(Date);                                             // soft, never hard
  });

  it("stale baseVersion → STALE_VERSION with the server copy; the server row stays", async () => {
    const id = uuidv7();
    await results([task(id, null, "v1")]);
    const [v2] = await results([{ entity: "task", op: "upsert", id, baseVersion: 1, data: { title: "v2", status: "done", completedAt: "2026-12-08T10:00:00+03:00" } }]);
    expect(v2).toMatchObject({ status: "applied", version: 2, record: { title: "v2", area: "work", completedAt: "2026-12-08T07:00:00.000Z" } });
    const [stale] = await results([{ entity: "task", op: "upsert", id, baseVersion: 1, data: { title: "offline edit" } }]);
    expect(stale).toMatchObject({ status: "rejected", code: "STALE_VERSION", version: 2, record: { id, title: "v2", version: 2 } });
    const [staleDelete] = await results([{ entity: "task", op: "delete", id, baseVersion: 1 }]);
    expect(staleDelete).toMatchObject({ status: "rejected", code: "STALE_VERSION", version: 2 });
    const [resent] = await results([{ entity: "task", op: "upsert", id, baseVersion: 1, data: { title: "v2" } }]);
    expect(resent).toMatchObject({ status: "applied", version: 2 });        // asks for what the server holds: converges
  });

  it("invalid payloads → VALIDATION_ERROR per item, the valid item still applies", async () => {
    const out = await results([
      { entity: "meal", op: "upsert", id: uuidv7(), data: { date: "2026-12-07", meal: "lunch", text: "Tavuk, bulgur", proteinG: 45 } },
      { entity: "meal", op: "upsert", id: uuidv7(), data: { date: "07.12.2026", meal: "brunch", proteinG: -1 } },
      { entity: "body_measurement", op: "upsert", id: uuidv7(), data: { date: "2026-12-07", weightKg: 80.123, color: "red" } },
      { entity: "time_block", op: "upsert", id: uuidv7(), data: { date: "2026-12-07", start: "10:00", end: "09:00", category: "work", title: "Sunum" } },
      { entity: "task", op: "upsert", id: uuidv7(), data: { title: "Yetim", area: "work", projectId: uuidv7() } },
    ]);
    expect(out.map((r) => r.status)).toEqual(["applied", "rejected", "rejected", "rejected", "rejected"]);
    expect(Object.keys(out[1]!.errors.fieldErrors).sort()).toEqual(["data.date", "data.meal", "data.proteinG", "data.text"]);
    expect(Object.keys(out[2]!.errors.fieldErrors).sort()).toEqual(["data", "data.weightKg"]);   // unknown key + scale
    expect(out[3]!.errors.fieldErrors["data.end"]).toBeDefined();
    expect(out[4]).toMatchObject({ code: "VALIDATION_ERROR", errors: { fieldErrors: { "data.projectId": ["Bağlı kayıt bulunamadı."] } } });
  });

  it("an idempotent replay returns the same results and writes nothing", async () => {
    const key = randomUUID();
    const batch = [{ entity: "exercise", op: "upsert", id: uuidv7(), data: { name: "Hip Thrust" } }];
    const first = await push(batch, { key });
    const cursor = (await pullAll()).cursor;
    const replay = await push(batch, { key });
    expect(replay.statusCode).toBe(200);
    expect(replay.headers["idempotency-replayed"]).toBe("true");
    expect(replay.json()).toEqual(first.json());
    expect((await pullAll(cursor)).changes).toHaveLength(0);
    const mismatch = await push([{ ...batch[0], data: { name: "Lunge" } }], { key });
    expect(mismatch.statusCode).toBe(422);
    expect(mismatch.json().error.code).toBe("IDEMPOTENCY_KEY_PAYLOAD_MISMATCH");
  });
});

describe("expenses (money on the wire)", () => {
  const category = (id: string, name = "Yemek") => ({ entity: "expense_category", op: "upsert", id, data: { name } });
  const expense = (id: string, categoryId: string, data: Record<string, unknown> = {}) =>
    ({ entity: "expense", op: "upsert", id, data: { date: "2026-12-17", amount: "1250.5", categoryId, ...data } });

  it("amount travels as a decimal string at scale 2; currency defaults to TRY; a re-sent create converges", async () => {
    const before = (await pullAll()).cursor;
    const categoryId = uuidv7(), expenseId = uuidv7();
    const out = await results([category(categoryId), expense(expenseId, categoryId, { note: "Öğle" })]);
    expect(out.map((r) => r.status)).toEqual(["applied", "applied"]);
    expect(out[0]!.record).toMatchObject({ name: "Yemek", position: 0 });
    expect(out[1]!.record).toMatchObject({ amount: "1250.50", currency: "TRY", categoryId, date: "2026-12-17", note: "Öğle" });

    const again = await results([expense(expenseId, categoryId, { amount: "01250.50", note: "Öğle" })]);
    expect(again[0]).toMatchObject({ status: "applied", version: 1 });
    const usd = await results([{ entity: "expense", op: "upsert", id: expenseId, baseVersion: 1, data: { amount: "9999999999.99", currency: "USD" } }]);
    expect(usd[0]!.record).toMatchObject({ version: 2, amount: "9999999999.99", currency: "USD" });

    const { changes } = await pullAll(before);
    expect(changes.map((c) => c.entity)).toEqual(["expense_category", "expense"]);   // parents first, one row each
    expect(changes[1]!.record.amount).toBe("9999999999.99");
  });

  it("refuses a number, zero, a third fraction digit, an unknown currency and a missing category", async () => {
    const categoryId = uuidv7();
    await results([category(categoryId, "Ulaşım")]);
    const out = await results([
      expense(uuidv7(), categoryId, { amount: 12.5 }),
      expense(uuidv7(), categoryId, { amount: "0.00" }),
      expense(uuidv7(), categoryId, { amount: "1.234", currency: "TL" }),
      expense(uuidv7(), uuidv7()),
      category(uuidv7(), ""),
    ]);
    expect(out.map((r) => r.code)).toEqual(Array(5).fill("VALIDATION_ERROR"));
    expect(Object.keys(out[0]!.errors.fieldErrors)).toEqual(["data.amount"]);
    expect(out[1]!.errors.fieldErrors["data.amount"]).toEqual(["Tutar sıfırdan büyük olmalı."]);
    expect(Object.keys(out[2]!.errors.fieldErrors).sort()).toEqual(["data.amount", "data.currency"]);
    expect(out[3]!.errors.fieldErrors["data.categoryId"]).toEqual(["Bağlı kayıt bulunamadı."]);
    expect(out[4]!.errors.fieldErrors["data.name"]).toBeDefined();
  });
});

describe("ownership", () => {
  it("another user's ids are invisible: pull, upsert, delete and references", async () => {
    const SECOND_H: Headers = { authorization: secondBearer };
    const projectId = uuidv7(), taskId = uuidv7();
    await results([project(projectId, "Gizli"), task(taskId, projectId, "Gizli görev")]);

    const theirs = await pullAll("0", 200, SECOND_H);
    expect(theirs.changes).toEqual([]);
    const out = await results([
      { entity: "task", op: "upsert", id: taskId, baseVersion: 1, data: { title: "ele geçir" } },
      { entity: "task", op: "delete", id: taskId, baseVersion: 1 },
      task(uuidv7(), projectId, "Başkasının projesine bağlı"),
    ], SECOND_H);
    expect(out.map((r) => r.code)).toEqual(["NOT_FOUND", "NOT_FOUND", "VALIDATION_ERROR"]);
    expect(out[0]).not.toHaveProperty("record");
    expect(out[2]!.errors.fieldErrors["data.projectId"]).toBeDefined();

    const mine = (await pullAll()).changes.find((c) => c.record.id === taskId);
    expect(mine!.record).toMatchObject({ title: "Gizli görev", version: 1, deletedAt: null });
  });
});

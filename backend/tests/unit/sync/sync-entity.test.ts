import { describe, expect, it } from "vitest";
import { SYNC_ENTITY_NAMES } from "#constants/sync.js";
import { uuidv7, uuidv7From } from "#core/ids.js";
import { recordMapper, type SyncEntity } from "#core/sync/sync-entity.js";
import { taskDef } from "#modules/tasks/tasks.schema.js";
import { timeBlockDef } from "#modules/planning/planning.schema.js";
import { mealDef } from "#modules/nutrition/nutrition.schema.js";
import { expenseDef } from "#modules/expenses/expenses.schema.js";
import { zMoney } from "#core/validation/rules.js";
import { SyncRegistry } from "#modules/sync/sync.registry.js";
import { z } from "zod";

const V7 = /^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u;

describe("uuidv7", () => {
  it("mints v7 ids; the seeded form is stable per key", () => {
    expect(uuidv7()).toMatch(V7);
    expect(uuidv7From("a", 1_765_497_600_000)).toBe(uuidv7From("a", 1_765_497_600_000));
    expect(uuidv7From("a", 1_765_497_600_000)).not.toBe(uuidv7From("b", 1_765_497_600_000));
    expect(z.uuid({ version: "v7" }).safeParse(uuidv7From("x", 0)).success).toBe(true);
  });
});

describe("recordMapper (wire formats)", () => {
  it("dates as YYYY-MM-DD, instants as UTC ISO, decimals as numbers, nulls kept", () => {
    const row = { id: "i", userId: "u", version: 3, changeSeq: 9n, createdAt: new Date("2026-12-01T00:00:00Z"),
      updatedAt: new Date("2026-12-02T00:00:00Z"), deletedAt: null, title: "t", area: "work", projectId: null,
      priority: "high", dueDate: new Date("2026-12-09T00:00:00Z"), status: "done",
      completedAt: new Date("2026-12-08T07:00:00Z"), note: null };
    expect(recordMapper(taskDef)(row)).toEqual({ id: "i", version: 3, createdAt: "2026-12-01T00:00:00.000Z",
      updatedAt: "2026-12-02T00:00:00.000Z", deletedAt: null, title: "t", area: "work", projectId: null, priority: "high",
      dueDate: "2026-12-09", status: "done", completedAt: "2026-12-08T07:00:00.000Z", note: null });
    const meal = recordMapper(mealDef)({ ...row, date: new Date("2026-12-07T00:00:00Z"), meal: "lunch", text: "x",
      proteinG: { toString: () => "45.5" }, kcal: 700 });
    expect(meal.proteinG).toBe(45.5);
    const spent = recordMapper(expenseDef)({ ...row, date: new Date("2026-12-17T00:00:00Z"), amount: { toFixed: () => "1250.50" },
      currency: "TRY", categoryId: "c" });
    expect(spent.amount).toBe("1250.50");
  });
});

describe("zMoney", () => {
  it("normalises to scale 2 and refuses numbers, zero, signs and a third fraction digit", () => {
    expect(["12", "12.5", "0012.50", "0.01", "9999999999.99"].map((v) => zMoney.parse(v)))
      .toEqual(["12.00", "12.50", "12.50", "0.01", "9999999999.99"]);
    for (const bad of [12.5, "0", "0.00", "-1", "1.234", "1,5", "", "12345678901"]) expect(zMoney.safeParse(bad).success).toBe(false);
  });
});

describe("entity schemas", () => {
  it("time block: end after start; status defaults on create only", () => {
    const schema = z.strictObject(timeBlockDef.shape).superRefine(timeBlockDef.refine!);
    expect(schema.safeParse({ date: "2026-12-07", start: "10:00", end: "09:00", category: "work", title: "x" }).success).toBe(false);
    const ok = schema.parse({ date: "2026-12-07", start: "23:00", end: "24:00", category: "rest", title: "x" });
    expect(ok.status).toBe("planned");
  });
});

describe("SyncRegistry", () => {
  const entity = (name: string) => ({ name }) as unknown as SyncEntity;
  it("refuses to boot without every contract entity, and with a duplicate", () => {
    expect(() => new SyncRegistry([{ entities: [entity("week")] }])).toThrow(/SYNC_REGISTRY_INCOMPLETE/u);
    const all = SYNC_ENTITY_NAMES.map(entity);
    expect(new SyncRegistry([{ entities: all }]).all()).toHaveLength(SYNC_ENTITY_NAMES.length);
    expect(() => new SyncRegistry([{ entities: [...all, entity("week")] }])).toThrow(/SYNC_REGISTRY_DUPLICATE/u);
  });
});

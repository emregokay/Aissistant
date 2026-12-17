import { z } from "zod";
import type { SyncEntityName } from "#constants/sync.js";
import type { SyncRecord } from "#core/sync/sync-entity.js";
import type { SyncRow } from "#db/index.js";
import { courseRecords } from "#modules/course/index.js";
import { expensesRecords } from "#modules/expenses/index.js";
import { notesRecords } from "#modules/notes/index.js";
import { nutritionRecords } from "#modules/nutrition/index.js";
import { planningRecords } from "#modules/planning/index.js";
import { tasksRecords } from "#modules/tasks/index.js";
import { workoutsRecords } from "#modules/workouts/index.js";
import type { PullResult, PushOutcome } from "./sync.service.js";

const RECORDS: Record<SyncEntityName, { schema: z.ZodObject; toRecord: (row: SyncRow) => SyncRecord }> = {
  ...planningRecords, ...tasksRecords, ...courseRecords, ...workoutsRecords, ...nutritionRecords, ...notesRecords,
  ...expensesRecords,
};
const entries = Object.entries(RECORDS) as [SyncEntityName, (typeof RECORDS)[SyncEntityName]][];
const recordOf = (entity: SyncEntityName, row: SyncRow) => RECORDS[entity].toRecord(row);

const anyRecord = z.union(entries.map(([, r]) => r.schema) as unknown as [z.ZodObject, z.ZodObject, ...z.ZodObject[]]);
const changeSchema = z.discriminatedUnion("entity", entries.map(([name, r]) =>
  z.object({ entity: z.literal(name), record: r.schema })) as unknown as [z.ZodObject, ...z.ZodObject[]]);

export const pullResponseSchema = z.object({
  changes: z.array(changeSchema), cursor: z.string(), hasMore: z.boolean(),
}).meta({ id: "SyncPullResponse" });

const resultBase = { entity: z.string(), id: z.uuid() };
export const pushResponseSchema = z.object({
  results: z.array(z.union([
    z.object({ ...resultBase, status: z.literal("applied"), version: z.int(), record: anyRecord }),
    z.object({ ...resultBase, status: z.literal("rejected"), code: z.literal("STALE_VERSION"), version: z.int(), record: anyRecord }),
    z.object({ ...resultBase, status: z.literal("rejected"), code: z.literal("VALIDATION_ERROR"),
      errors: z.object({ formErrors: z.array(z.string()), fieldErrors: z.record(z.string(), z.array(z.string())) }) }),
    z.object({ ...resultBase, status: z.literal("rejected"), code: z.literal("NOT_FOUND") }),
  ])),
}).meta({ id: "SyncPushResponse" });

export const syncMapper = {
  toPull: (r: PullResult) => ({
    changes: r.changes.map((c) => ({ entity: c.entity, record: recordOf(c.entity, c.row) })),
    cursor: r.cursor.toString(),                              // BigInt → decimal string (api-standards.md)
    hasMore: r.hasMore,
  }),
  toPush: (outcomes: PushOutcome[]) => ({
    results: outcomes.map((o) => {
      const base = { entity: o.entity, id: o.id, status: o.status };
      if (o.status === "applied") return { ...base, version: o.row.version, record: recordOf(o.entity, o.row) };
      if (o.code === "STALE_VERSION") return { ...base, code: o.code, version: o.row.version, record: recordOf(o.entity, o.row) };
      if (o.code === "VALIDATION_ERROR") return { ...base, code: o.code, errors: o.errors };
      return { ...base, code: o.code };
    }),
  }),
};

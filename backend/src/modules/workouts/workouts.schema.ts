import { z } from "zod";
import { defineSyncEntity } from "#core/sync/sync-entity.js";
import { zDateOnly, zId, zMeasure, zOptionalText, zText } from "#core/validation/rules.js";

// Wire values of contracts.md §Enums. Each shape is the client-writable part of one entity's record.
const zWorkoutDay = z.enum(["a", "b", "c", "cardio", "other"]);

export const exerciseDef = defineSyncEntity({
  name: "exercise",
  shape: { name: zText(100).min(1), note: zOptionalText(1000) },
});

export const programItemDef = defineSyncEntity({
  name: "program_item",
  shape: {
    day: zWorkoutDay, position: z.int().min(0).max(100).default(0), exerciseId: zId,
    sets: z.int().min(1).max(20), repMin: z.int().min(1).max(500), repMax: z.int().min(1).max(500),
    startLoadKg: zMeasure(1000, 2).nullish(), restSec: z.int().min(0).max(3600).nullish(), note: zOptionalText(1000),
  },
  codec: { decimals: ["startLoadKg"] }, references: { exerciseId: "exercise" },
  refine: (v, ctx) => { if (v.repMax < v.repMin) ctx.addIssue({ code: "custom", path: ["repMax"], message: "En az tekrar sayısından küçük olamaz." }); },
});

export const workoutSetDef = defineSyncEntity({
  name: "workout_set",
  shape: {
    date: zDateOnly, day: zWorkoutDay, exerciseId: zId, sets: z.int().min(1).max(50), reps: z.int().min(0).max(1000),
    loadKg: zMeasure(1000, 2).nullish(), durationMin: z.int().min(0).max(600).nullish(),
    rpe: z.int().min(1).max(10).nullish(), note: zOptionalText(1000),
  },
  codec: { dates: ["date"], decimals: ["loadKg"] }, references: { exerciseId: "exercise" },
});

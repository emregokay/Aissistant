import { z } from "zod";
import { defineSyncEntity } from "#core/sync/sync-entity.js";
import { zDateOnly, zMeasure, zOptionalText, zText } from "#core/validation/rules.js";

// Wire values of contracts.md §Enums. Each shape is the client-writable part of one entity's record.
export const mealDef = defineSyncEntity({
  name: "meal",
  shape: {
    date: zDateOnly, meal: z.enum(["breakfast", "snack", "lunch", "pre_workout", "post_workout", "dinner", "night"]),
    text: zText(500).min(1), proteinG: zMeasure(1000, 1).nullish(), kcal: z.int().min(0).max(20000).nullish(),
    note: zOptionalText(1000),
  },
  codec: { dates: ["date"], decimals: ["proteinG"] },
});

export const bodyMeasurementDef = defineSyncEntity({
  name: "body_measurement",
  shape: {
    date: zDateOnly, weightKg: zMeasure(500, 2).nullish(), waistCm: zMeasure(300, 1).nullish(),
    fatPct: zMeasure(100, 1).nullish(), note: zOptionalText(1000),
  },
  codec: { dates: ["date"], decimals: ["weightKg", "waistCm", "fatPct"] },
});

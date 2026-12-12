import { z } from "zod";
import { defineSyncEntity } from "#core/sync/sync-entity.js";
import { zDateOnly, zId, zMeasure, zOptionalText, zText } from "#core/validation/rules.js";

// Wire values of contracts.md §Enums. Each shape is the client-writable part of one entity's record.
const zCategory = z.enum(["work", "course", "gym", "personal", "rest"]);
const zClock = z.string().regex(/^(?:[01]\d|2[0-3]):[0-5]\d$/u, { message: "SS:DD biçiminde olmalı." });
const zMonday = zDateOnly.refine((d) => new Date(`${d}T00:00:00Z`).getUTCDay() === 1, { message: "Pazartesi olmalı." });

export const weekDef = defineSyncEntity({
  name: "week",
  shape: {
    startDate: zMonday, focus: zOptionalText(500),
    reviewGood: zOptionalText(2000), reviewHard: zOptionalText(2000), reviewChange: zOptionalText(2000),
  },
  codec: { dates: ["startDate"] },
});

export const timeBlockDef = defineSyncEntity({
  name: "time_block",
  shape: {
    date: zDateOnly, start: zClock, end: z.union([zClock, z.literal("24:00")]), category: zCategory,
    title: zText(200).min(1), doneTitle: zOptionalText(200), projectId: zId.nullish(),
    status: z.enum(["planned", "done_as_planned", "done_other", "skipped"]).default("planned"),
  },
  codec: { dates: ["date"] }, references: { projectId: "project" },
  refine: (v, ctx) => { if (v.end <= v.start) ctx.addIssue({ code: "custom", path: ["end"], message: "Bitiş başlangıçtan sonra olmalı." }); },
});

export const dailyCheckInDef = defineSyncEntity({
  name: "daily_check_in",
  shape: {
    date: zDateOnly, sleepHours: zMeasure(24, 2).nullish(), waterLiters: zMeasure(20, 2).nullish(),
    energy: z.int().min(1).max(5).nullish(), mood: z.enum(["great", "good", "normal", "bad", "awful"]).nullish(),
    nutritionRating: z.enum(["very_good", "good", "fair", "poor"]).nullish(), note: zOptionalText(2000),
  },
  codec: { dates: ["date"], decimals: ["sleepHours", "waterLiters"] },
});

export const weeklyGoalDef = defineSyncEntity({
  name: "weekly_goal",
  shape: {
    weekId: zId, position: z.int().min(0).max(100).default(0), text: zText(500).min(1),
    mark: z.enum(["done", "in_progress", "missed"]).nullish(),
  },
  references: { weekId: "week" },
});

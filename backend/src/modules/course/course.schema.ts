import { z } from "zod";
import { defineSyncEntity } from "#core/sync/sync-entity.js";
import { zDateOnly, zMeasure, zOptionalText, zText } from "#core/validation/rules.js";

// Wire values of contracts.md §Enums. Each shape is the client-writable part of one entity's record.
export const courseDeadlineDef = defineSyncEntity({
  name: "course_deadline",
  shape: {
    kind: z.enum(["midterm", "final", "quiz", "assignment", "project", "presentation", "other"]),
    title: zText(200).min(1), date: zDateOnly, weightPct: zMeasure(100, 2).nullish(),
    status: z.enum(["pending", "preparing", "completed"]).default("pending"), score: zMeasure(100, 2).nullish(),
    note: zOptionalText(2000),
  },
  codec: { dates: ["date"], decimals: ["weightPct", "score"] },
});

export const courseTopicDef = defineSyncEntity({
  name: "course_topic",
  shape: {
    position: z.int().min(0).max(1000).default(0), topic: zText(200).min(1), source: zOptionalText(500),
    plannedDate: zDateOnly.nullish(), status: z.enum(["not_started", "studying", "done", "needs_review"]).default("not_started"),
    understanding: z.int().min(1).max(5).nullish(), studyHours: zMeasure(1000, 2).nullish(), note: zOptionalText(2000),
  },
  codec: { dates: ["plannedDate"], decimals: ["studyHours"] },
});

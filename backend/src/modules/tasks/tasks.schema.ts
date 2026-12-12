import { z } from "zod";
import { defineSyncEntity } from "#core/sync/sync-entity.js";
import { zDateOnly, zId, zInstant, zOptionalText, zText } from "#core/validation/rules.js";

// Wire values of contracts.md §Enums. Each shape is the client-writable part of one entity's record.
export const zArea = z.enum(["work", "course", "gym", "nutrition", "personal", "meeting", "idea"]);

export const projectDef = defineSyncEntity({
  name: "project",
  shape: {
    name: zText(200).min(1), description: zOptionalText(2000), people: zOptionalText(500),
    status: z.enum(["active", "on_hold", "idea", "done"]).default("active"),
    startDate: zDateOnly.nullish(), targetDate: zDateOnly.nullish(), nextStep: zOptionalText(500), notes: zOptionalText(5000),
  },
  codec: { dates: ["startDate", "targetDate"] },
  refine: (v, ctx) => {
    if (v.startDate && v.targetDate && v.targetDate < v.startDate) {
      ctx.addIssue({ code: "custom", path: ["targetDate"], message: "Hedef tarih başlangıçtan önce olamaz." });
    }
  },
});

export const taskDef = defineSyncEntity({
  name: "task",
  shape: {
    title: zText(200).min(1), area: zArea, projectId: zId.nullish(),
    priority: z.enum(["high", "medium", "low"]).default("medium"), dueDate: zDateOnly.nullish(),
    status: z.enum(["todo", "in_progress", "waiting", "done"]).default("todo"), completedAt: zInstant.nullish(),
    note: zOptionalText(2000),
  },
  codec: { dates: ["dueDate"], instants: ["completedAt"] }, references: { projectId: "project" },
});

import { z } from "zod";
import { defineSyncEntity } from "#core/sync/sync-entity.js";
import { zDateOnly, zId, zOptionalText, zText } from "#core/validation/rules.js";
import { zArea } from "#modules/tasks/index.js";

// Wire values of contracts.md §Enums (`area` is the tasks module's). Each shape is the client-writable part of one entity's record.
export const noteDef = defineSyncEntity({
  name: "note",
  shape: {
    date: zDateOnly, area: zArea,
    projectId: zId.nullish(), title: zText(200).min(1), body: zOptionalText(10000),
    action: z.enum(["required", "task_created", "none"]).nullish(),
    tags: z.array(zText(50).min(1)).max(20).default([]),
  },
  codec: { dates: ["date"] }, references: { projectId: "project" },
});

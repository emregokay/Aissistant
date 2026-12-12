import { recordMapper, recordSchema } from "#core/sync/sync-entity.js";
import { projectDef, taskDef } from "./tasks.schema.js";

// Row → wire record per entity, and the record schemas the sync routes declare (@Returns).
export const tasksRecords = {
  project: { schema: recordSchema(projectDef, "ProjectRecord"), toRecord: recordMapper(projectDef) },
  task: { schema: recordSchema(taskDef, "TaskRecord"), toRecord: recordMapper(taskDef) },
} as const;

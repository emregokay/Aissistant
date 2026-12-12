import { recordMapper, recordSchema } from "#core/sync/sync-entity.js";
import { courseDeadlineDef, courseTopicDef } from "./course.schema.js";

// Row → wire record per entity, and the record schemas the sync routes declare (@Returns).
export const courseRecords = {
  course_deadline: { schema: recordSchema(courseDeadlineDef, "CourseDeadlineRecord"), toRecord: recordMapper(courseDeadlineDef) },
  course_topic: { schema: recordSchema(courseTopicDef, "CourseTopicRecord"), toRecord: recordMapper(courseTopicDef) },
} as const;

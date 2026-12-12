import { Injectable } from "@nestjs/common";
import { syncableTable } from "#db/index.js";

/** ALL course table access: one syncable table per model (database/data-access.md). */
@Injectable()
export class CourseRepository {
  readonly deadlines = syncableTable("courseDeadline");
  readonly topics = syncableTable("courseTopic");
}

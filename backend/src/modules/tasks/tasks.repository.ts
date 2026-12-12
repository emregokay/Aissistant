import { Injectable } from "@nestjs/common";
import { syncableTable } from "#db/index.js";

/** ALL tasks table access: one syncable table per model (database/data-access.md). */
@Injectable()
export class TasksRepository {
  readonly projects = syncableTable("project");
  readonly tasks = syncableTable("task");
}

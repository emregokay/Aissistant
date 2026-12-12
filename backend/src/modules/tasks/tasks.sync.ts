import { Injectable } from "@nestjs/common";
import { syncEntity, type SyncEntity, type SyncEntitySource } from "#core/sync/sync-entity.js";
import { TasksRepository } from "./tasks.repository.js";
import { projectDef, taskDef } from "./tasks.schema.js";

/** The tasks entities the sync module applies and serves (ai-context/contracts.md §Syncable entities). Parents first. */
@Injectable()
export class TasksSync implements SyncEntitySource {
  readonly entities: readonly SyncEntity[];
  constructor(repo: TasksRepository) {
    this.entities = [syncEntity(projectDef, repo.projects), syncEntity(taskDef, repo.tasks)];
  }
}

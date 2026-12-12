import { Injectable } from "@nestjs/common";
import { syncEntity, type SyncEntity, type SyncEntitySource } from "#core/sync/sync-entity.js";
import { CourseRepository } from "./course.repository.js";
import { courseDeadlineDef, courseTopicDef } from "./course.schema.js";

/** The course entities the sync module applies and serves (ai-context/contracts.md §Syncable entities). Parents first. */
@Injectable()
export class CourseSync implements SyncEntitySource {
  readonly entities: readonly SyncEntity[];
  constructor(repo: CourseRepository) {
    this.entities = [syncEntity(courseDeadlineDef, repo.deadlines), syncEntity(courseTopicDef, repo.topics)];
  }
}

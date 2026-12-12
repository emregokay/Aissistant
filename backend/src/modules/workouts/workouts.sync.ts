import { Injectable } from "@nestjs/common";
import { syncEntity, type SyncEntity, type SyncEntitySource } from "#core/sync/sync-entity.js";
import { WorkoutsRepository } from "./workouts.repository.js";
import { exerciseDef, programItemDef, workoutSetDef } from "./workouts.schema.js";

/** The workouts entities the sync module applies and serves (ai-context/contracts.md §Syncable entities). Parents first. */
@Injectable()
export class WorkoutsSync implements SyncEntitySource {
  readonly entities: readonly SyncEntity[];
  constructor(repo: WorkoutsRepository) {
    this.entities = [syncEntity(exerciseDef, repo.exercises), syncEntity(programItemDef, repo.programItems), syncEntity(workoutSetDef, repo.workoutSets)];
  }
}

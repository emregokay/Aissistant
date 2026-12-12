import { Injectable } from "@nestjs/common";
import { syncEntity, type SyncEntity, type SyncEntitySource } from "#core/sync/sync-entity.js";
import { PlanningRepository } from "./planning.repository.js";
import { dailyCheckInDef, timeBlockDef, weekDef, weeklyGoalDef } from "./planning.schema.js";

/** The planning entities the sync module applies and serves (ai-context/contracts.md §Syncable entities). */
@Injectable()
export class PlanningSync implements SyncEntitySource {
  readonly entities: readonly SyncEntity[];
  constructor(repo: PlanningRepository) {
    this.entities = [
      syncEntity(weekDef, repo.weeks), syncEntity(timeBlockDef, repo.timeBlocks),
      syncEntity(dailyCheckInDef, repo.dailyCheckIns), syncEntity(weeklyGoalDef, repo.weeklyGoals),
    ];
  }
}

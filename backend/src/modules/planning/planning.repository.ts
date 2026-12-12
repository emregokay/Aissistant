import { Injectable } from "@nestjs/common";
import { syncableTable } from "#db/index.js";

/** ALL planning table access: one syncable table per model (database/data-access.md). */
@Injectable()
export class PlanningRepository {
  readonly weeks = syncableTable("week");
  readonly timeBlocks = syncableTable("timeBlock");
  readonly dailyCheckIns = syncableTable("dailyCheckIn");
  readonly weeklyGoals = syncableTable("weeklyGoal");
}

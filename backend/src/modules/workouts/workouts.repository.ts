import { Injectable } from "@nestjs/common";
import { syncableTable } from "#db/index.js";

/** ALL workouts table access: one syncable table per model (database/data-access.md). */
@Injectable()
export class WorkoutsRepository {
  readonly exercises = syncableTable("exercise");
  readonly programItems = syncableTable("programItem");
  readonly workoutSets = syncableTable("workoutSet");
}

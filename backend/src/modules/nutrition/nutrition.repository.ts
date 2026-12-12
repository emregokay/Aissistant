import { Injectable } from "@nestjs/common";
import { syncableTable } from "#db/index.js";

/** ALL nutrition table access: one syncable table per model (database/data-access.md). */
@Injectable()
export class NutritionRepository {
  readonly meals = syncableTable("meal");
  readonly bodyMeasurements = syncableTable("bodyMeasurement");
}

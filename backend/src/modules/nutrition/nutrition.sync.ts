import { Injectable } from "@nestjs/common";
import { syncEntity, type SyncEntity, type SyncEntitySource } from "#core/sync/sync-entity.js";
import { NutritionRepository } from "./nutrition.repository.js";
import { mealDef, bodyMeasurementDef } from "./nutrition.schema.js";

/** The nutrition entities the sync module applies and serves (ai-context/contracts.md §Syncable entities). Parents first. */
@Injectable()
export class NutritionSync implements SyncEntitySource {
  readonly entities: readonly SyncEntity[];
  constructor(repo: NutritionRepository) {
    this.entities = [syncEntity(mealDef, repo.meals), syncEntity(bodyMeasurementDef, repo.bodyMeasurements)];
  }
}

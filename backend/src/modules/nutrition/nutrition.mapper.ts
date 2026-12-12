import { recordMapper, recordSchema } from "#core/sync/sync-entity.js";
import { mealDef, bodyMeasurementDef } from "./nutrition.schema.js";

// Row → wire record per entity, and the record schemas the sync routes declare (@Returns).
export const nutritionRecords = {
  meal: { schema: recordSchema(mealDef, "MealRecord"), toRecord: recordMapper(mealDef) },
  body_measurement: { schema: recordSchema(bodyMeasurementDef, "BodyMeasurementRecord"), toRecord: recordMapper(bodyMeasurementDef) },
} as const;

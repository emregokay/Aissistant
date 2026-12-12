import { recordMapper, recordSchema } from "#core/sync/sync-entity.js";
import { exerciseDef, programItemDef, workoutSetDef } from "./workouts.schema.js";

// Row → wire record per entity, and the record schemas the sync routes declare (@Returns).
export const workoutsRecords = {
  exercise: { schema: recordSchema(exerciseDef, "ExerciseRecord"), toRecord: recordMapper(exerciseDef) },
  program_item: { schema: recordSchema(programItemDef, "ProgramItemRecord"), toRecord: recordMapper(programItemDef) },
  workout_set: { schema: recordSchema(workoutSetDef, "WorkoutSetRecord"), toRecord: recordMapper(workoutSetDef) },
} as const;

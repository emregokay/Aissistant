import { recordMapper, recordSchema } from "#core/sync/sync-entity.js";
import { dailyCheckInDef, timeBlockDef, weekDef, weeklyGoalDef } from "./planning.schema.js";

// Row → wire record per entity, and the record schemas the sync routes declare (@Returns).
export const planningRecords = {
  week: { schema: recordSchema(weekDef, "WeekRecord"), toRecord: recordMapper(weekDef) },
  time_block: { schema: recordSchema(timeBlockDef, "TimeBlockRecord"), toRecord: recordMapper(timeBlockDef) },
  daily_check_in: { schema: recordSchema(dailyCheckInDef, "DailyCheckInRecord"), toRecord: recordMapper(dailyCheckInDef) },
  weekly_goal: { schema: recordSchema(weeklyGoalDef, "WeeklyGoalRecord"), toRecord: recordMapper(weeklyGoalDef) },
} as const;

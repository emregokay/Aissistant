// The sync contract's vocabulary and limits (ai-context/contracts.md §Sync). Wire names are lower_snake.
export const SYNC_ENTITY_NAMES = [
  "week", "time_block", "daily_check_in", "weekly_goal",       // planning
  "task", "project",                                            // tasks
  "course_deadline", "course_topic",                            // course
  "exercise", "program_item", "workout_set",                    // workouts
  "meal", "body_measurement",                                   // nutrition
  "note",                                                       // notes
  "expense_category", "expense",                                // expenses
] as const;
export type SyncEntityName = (typeof SYNC_ENTITY_NAMES)[number];

export const PUSH_BATCH_MAX = 100;          // mutations per POST /sync/push; more → 400 VALIDATION_ERROR
export const PULL_LIMIT_DEFAULT = 200;      // changes per GET /sync/pull page
export const PULL_LIMIT_MAX = 500;          // larger limits are clamped, never rejected
export const PUSH_QUERIES_PER_ITEM = 6;     // counter + read + references + write: the push request's query budget

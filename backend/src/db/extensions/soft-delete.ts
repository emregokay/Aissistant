import { AsyncLocalStorage } from "node:async_hooks";
import { Prisma } from "#generated/prisma/client.js";

/** A model is soft-deletable ONLY if listed here. An append-only ledger stays out: it is never deleted at all, and a
 *  `deletedAt` column on it would suggest otherwise. The model name, not the table name. */
export const SOFT_DELETE_MODELS: ReadonlySet<string> = new Set<string>([
  "Week", "TimeBlock", "DailyCheckIn", "WeeklyGoal", "Task", "Project", "CourseDeadline", "CourseTopic",
  "Exercise", "ProgramItem", "WorkoutSet", "Meal", "BodyMeasurement", "Note", "ExpenseCategory", "Expense",   // every syncable entity
]);

const READ_OPS = new Set(["findMany", "findFirst", "findFirstOrThrow", "findUnique", "findUniqueOrThrow", "count", "aggregate", "groupBy"]);
const visibility = new AsyncLocalStorage<true>();

/** The ONLY way to read dead rows: restore flows, retention jobs, recycle bins. `await fn()` stays INSIDE `run`. Prisma's
 *  promise is lazy: the query runs when awaited and the extension reads the store then. Returned unawaited, the await
 *  happens after the store closed: the filter comes back, the dead row answers null, and nothing fails. */
export async function withDeleted<T>(fn: () => Promise<T>): Promise<T> {
  return visibility.run(true, async () => await fn());
}

export const softDeleteExtension = Prisma.defineExtension({
  name: "softDelete",
  query: {
    $allModels: {
      async $allOperations({ model, operation, args, query }) {
        if (!SOFT_DELETE_MODELS.has(model) || visibility.getStore()) return query(args);
        if (READ_OPS.has(operation)) {
          const a = args as { where?: Record<string, unknown> };
          return query({ ...a, where: { ...a.where, deletedAt: null } } as typeof args);
        }
        // An extension never receives the transaction's client: rewriting this to an update would run outside the
        // transaction, and a rollback would keep the delete. Refused, loudly.
        if (operation === "delete" || operation === "deleteMany") {
          throw new Error(`SOFT_DELETE_HARD_DELETE: ${model}.${operation}. Write update({ data: { deletedAt: new Date() } }): it stays in its transaction.`);
        }
        return query(args);                          // an update reaches a dead row: that is the restore path
      },
    },
  },
});

import { withDeleted } from "./extensions/soft-delete.js";
import type { DbClient } from "./prisma.service.js";

/** The columns every syncable model carries (prisma/schema.prisma §Syncable entities). */
export interface SyncRow {
  id: string; userId: string; version: number; changeSeq: bigint;
  createdAt: Date; updatedAt: Date; deletedAt: Date | null;
  [field: string]: unknown;
}

/** Prisma client keys of the syncable models. */
export type SyncModel = "week" | "timeBlock" | "dailyCheckIn" | "weeklyGoal" | "task" | "project" | "courseDeadline"
  | "courseTopic" | "exercise" | "programItem" | "workoutSet" | "meal" | "bodyMeasurement" | "note" | "expenseCategory"
  | "expense";

// The delegates differ only in their field types; the generic table needs the shared columns alone.
interface Delegate {
  findUnique(args: unknown): Promise<SyncRow | null>;
  findFirst(args: unknown): Promise<{ id: string } | null>;
  findMany(args: unknown): Promise<SyncRow[]>;
  create(args: unknown): Promise<SyncRow>;
  update(args: unknown): Promise<SyncRow>;
}

/**
 * Data access shared by every syncable model; a domain repository holds one per model it owns. Reads see dead rows
 * (`withDeleted`): sync moves tombstones. Writes stamp `changeSeq` (from `nextChangeSeq`) and bump `version`; an
 * update or delete names the version it read, so a stale write matches no row (P2025) instead of overwriting.
 */
export function syncableTable(model: SyncModel) {
  const of = (db: DbClient) => (db as unknown as Record<SyncModel, Delegate>)[model];
  return {
    findById: (db: DbClient, id: string) => withDeleted(() => of(db).findUnique({ where: { id } })),
    existsFor: async (db: DbClient, userId: string, id: string) =>
      (await withDeleted(() => of(db).findFirst({ where: { id, userId }, select: { id: true } }))) !== null,
    create: (db: DbClient, row: { id: string; userId: string; changeSeq: bigint; data: Record<string, unknown> }) =>
      of(db).create({ data: { ...row.data, id: row.id, userId: row.userId, changeSeq: row.changeSeq } }),
    update: (db: DbClient, key: { id: string; version: number }, changeSeq: bigint, data: Record<string, unknown>) =>
      of(db).update({ where: key, data: { ...data, changeSeq, version: { increment: 1 } } }),
    softDelete: (db: DbClient, key: { id: string; version: number }, changeSeq: bigint) =>
      of(db).update({ where: key, data: { deletedAt: new Date(), changeSeq, version: { increment: 1 } } }),
    /** Changes in (after, upTo], oldest first; served by the `(userId, changeSeq)` unique index. */
    changedSince: (db: DbClient, q: { userId: string; after: bigint; upTo: bigint; take: number }) =>
      withDeleted(() => of(db).findMany({
        where: { userId: q.userId, changeSeq: { gt: q.after, lte: q.upTo } }, orderBy: { changeSeq: "asc" }, take: q.take,
      })),
  };
}
export type SyncableTable = ReturnType<typeof syncableTable>;

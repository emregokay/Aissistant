import type { DbClient } from "./prisma.service.js";

/**
 * The owner's next change sequence: the pull cursor (ai-context/contracts.md §Sync). Call it FIRST inside the
 * write's `withTx`: the upsert holds the owner's `SyncCounter` row lock until commit, so one user's writes commit in
 * sequence order and a committed counter value C proves every change ≤ C is visible. Rejected items leave gaps.
 */
export async function nextChangeSeq(tx: DbClient, userId: string): Promise<bigint> {
  const rows = await tx.$queryRaw<{ seq: bigint }[]>`
    INSERT INTO "SyncCounter" ("userId", "seq") VALUES (${userId}::uuid, 1)
    ON CONFLICT ("userId") DO UPDATE SET "seq" = "SyncCounter"."seq" + 1
    RETURNING "seq"`;
  return rows[0]!.seq;
}

/** The highest committed change sequence of the owner (0 before the first write): the pull's upper bound. */
export async function currentChangeSeq(db: DbClient, userId: string): Promise<bigint> {
  const rows = await db.$queryRaw<{ seq: bigint }[]>`SELECT "seq" FROM "SyncCounter" WHERE "userId" = ${userId}::uuid`;
  return rows[0]?.seq ?? 0n;
}

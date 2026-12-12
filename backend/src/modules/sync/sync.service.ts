import { Inject, Injectable } from "@nestjs/common";
import { PUSH_QUERIES_PER_ITEM, type SyncEntityName } from "#constants/sync.js";
import type { RequestContext } from "#core/context/request-context.js";
import { timeAsync } from "#core/logging/index.js";
import { N_PLUS_ONE_THRESHOLD } from "#core/logging/thresholds.js";
import type { SyncEntity } from "#core/sync/sync-entity.js";
import { flattenIssues } from "#core/validation/issues.js";
import { currentChangeSeq, nextChangeSeq, PrismaService, withTx, type DbClient, type SyncRow } from "#db/index.js";
import type { PullQuery, PushInput, PushMutation } from "./sync.schema.js";
import { SyncRegistry } from "./sync.registry.js";

type FieldErrors = { formErrors: string[]; fieldErrors: Record<string, string[]> };
type Ref = { entity: SyncEntityName; id: string };
export type PushOutcome = Ref & (
  | { status: "applied"; row: SyncRow }
  | { status: "rejected"; code: "STALE_VERSION"; row: SyncRow }
  | { status: "rejected"; code: "VALIDATION_ERROR"; errors: FieldErrors }
  | { status: "rejected"; code: "NOT_FOUND" });
export interface PullResult { changes: { entity: SyncEntityName; row: SyncRow }[]; cursor: bigint; hasMore: boolean }

const REFERENCE_MISSING = "Bağlı kayıt bulunamadı.";
const PUSH_SLOW_MS = 5_000;

/**
 * Offline-first sync (ai-context/contracts.md §Sync). Domain tables are reached only through the registry's
 * `SyncEntity` ports; this service decides cursors, versions and conflicts. Server wins: a stale or tombstoned
 * row answers STALE_VERSION with the server copy and is never overwritten.
 */
@Injectable()
export class SyncService {
  constructor(private readonly prisma: PrismaService, @Inject(SyncRegistry) private readonly registry: SyncRegistry) {}

  /** Changes after `cursor`, tombstones included, oldest first, across every entity. */
  pull(query: PullQuery, ctx: RequestContext): Promise<PullResult> {
    return timeAsync("SERVICE:sync.pull", async () => {
      const userId = ctx.actor!.id;
      const entities = this.registry.all();
      ctx.queryBudget = N_PLUS_ONE_THRESHOLD + entities.length;
      const after = BigInt(query.cursor ?? "0");
      // Upper bound first: every change ≤ the committed counter is visible (#db/change-seq), so no page skips one.
      const upTo = await currentChangeSeq(this.prisma.db, userId);
      if (after >= upTo) return { changes: [], cursor: after, hasMore: false };
      const perEntity = await Promise.all(entities.map(async (entity) =>
        (await entity.changedSince(this.prisma.db, { userId, after, upTo, take: query.limit + 1 }))
          .map((row) => ({ entity: entity.name, row }))));
      const merged = perEntity.flat().sort((a, b) => (a.row.changeSeq < b.row.changeSeq ? -1 : 1));
      const changes = merged.slice(0, query.limit);
      const hasMore = merged.length > query.limit;
      return { changes, cursor: hasMore ? changes.at(-1)!.row.changeSeq : upTo, hasMore };
    }, { requestId: ctx.requestId });
  }

  /** Applies the batch in order, one transaction per item; one item's refusal never touches another. */
  push(input: PushInput, ctx: RequestContext): Promise<PushOutcome[]> {
    return timeAsync("SERVICE:sync.push", async () => {
      const userId = ctx.actor!.id;
      ctx.queryBudget = N_PLUS_ONE_THRESHOLD + input.mutations.length * PUSH_QUERIES_PER_ITEM;
      const outcomes: PushOutcome[] = [];
      for (const mutation of input.mutations) outcomes.push(await this.apply(userId, mutation));
      return outcomes;
    }, { requestId: ctx.requestId, count: input.mutations.length }, PUSH_SLOW_MS);
  }

  private apply(userId: string, m: PushMutation): Promise<PushOutcome> {
    const entity = this.registry.get(m.entity);
    const ref: Ref = { entity: m.entity, id: m.id };
    return withTx(this.prisma.db, async (tx) => {
      const changeSeq = await nextChangeSeq(tx, userId);       // first: serialises this owner's writes
      const current = await entity.findById(tx, m.id);
      // Another owner's id answers like an unknown one: nothing about the row leaks.
      if (current && current.userId !== userId) return { ...ref, status: "rejected", code: "NOT_FOUND" };
      if (m.op === "delete") {
        if (!current) return { ...ref, status: "rejected", code: "NOT_FOUND" };
        if (current.deletedAt) return { ...ref, status: "applied", row: current };        // deletes are idempotent
        if (m.baseVersion !== current.version) return { ...ref, status: "rejected", code: "STALE_VERSION", row: current };
        return { ...ref, status: "applied", row: await entity.softDelete(tx, { id: m.id, version: current.version }, changeSeq) };
      }
      if (!current) {
        const parsed = entity.schema.safeParse(m.data ?? {});
        if (!parsed.success) return { ...ref, status: "rejected", code: "VALIDATION_ERROR", errors: flattenIssues(parsed.error, "data") };
        const missing = await this.missingReferences(tx, userId, entity, parsed.data, null);
        if (missing) return { ...ref, status: "rejected", code: "VALIDATION_ERROR", errors: missing };
        return { ...ref, status: "applied", row: await entity.create(tx, { id: m.id, userId, changeSeq, input: parsed.data }) };
      }
      const stored = pick(entity.toRecord(current), entity.fields);
      const parsed = entity.schema.safeParse({ ...stored, ...m.data });   // top-level keys merge onto the server copy
      const unchanged = parsed.success && sameValues(parsed.data, stored, entity.fields);
      // A tombstone wins over an edit; a stale base loses unless it asks for exactly what the server already holds
      // (a retried create or a re-sent edit converges instead of raising a false conflict).
      if (current.deletedAt || m.baseVersion !== current.version) {
        return unchanged && !current.deletedAt
          ? { ...ref, status: "applied", row: current }
          : { ...ref, status: "rejected", code: "STALE_VERSION", row: current };
      }
      if (!parsed.success) return { ...ref, status: "rejected", code: "VALIDATION_ERROR", errors: flattenIssues(parsed.error, "data") };
      if (unchanged) return { ...ref, status: "applied", row: current };
      const missing = await this.missingReferences(tx, userId, entity, parsed.data, stored);
      if (missing) return { ...ref, status: "rejected", code: "VALIDATION_ERROR", errors: missing };
      return { ...ref, status: "applied", row: await entity.update(tx, { id: m.id, version: current.version }, changeSeq, parsed.data) };
    });
  }

  /** A reference must name a row of the same owner (alive or tombstoned); unchanged references are not re-read. */
  private async missingReferences(tx: DbClient, userId: string, entity: SyncEntity, data: Record<string, unknown>,
                                  stored: Record<string, unknown> | null): Promise<FieldErrors | null> {
    const fieldErrors: Record<string, string[]> = {};
    for (const [field, target] of Object.entries(entity.references)) {
      const id = data[field];
      if (typeof id !== "string" || id === stored?.[field] || !target) continue;
      if (!(await this.registry.get(target).existsFor(tx, userId, id))) fieldErrors[`data.${field}`] = [REFERENCE_MISSING];
    }
    return Object.keys(fieldErrors).length > 0 ? { formErrors: [], fieldErrors } : null;
  }
}

const pick = (record: Record<string, unknown>, keys: readonly string[]) =>
  Object.fromEntries(keys.map((key) => [key, record[key]]));

const sameValues = (a: Record<string, unknown>, b: Record<string, unknown>, keys: readonly string[]) =>
  keys.every((key) => JSON.stringify(a[key] ?? null) === JSON.stringify(b[key] ?? null));

import { z } from "zod";
import type { SyncEntityName } from "#constants/sync.js";
import type { DbClient, SyncableTable, SyncRow } from "#db/index.js";

/** The wire record of any syncable entity: system fields plus the entity's own fields. */
export type SyncRecord = { id: string; version: number; createdAt: string; updatedAt: string; deletedAt: string | null } & Record<string, unknown>;

/** How a field crosses the wire when it is not a plain JSON value (standards/api-standards.md §Wire formats). */
export interface FieldCodec {
  dates?: readonly string[];      // @db.Date ↔ "YYYY-MM-DD"
  instants?: readonly string[];   // DateTime ↔ ISO 8601 UTC
  decimals?: readonly string[];   // Decimal ↔ JSON number (measures, never money)
  money?: readonly string[];      // Decimal(12,2) ↔ decimal string at scale 2 ("1250.50"); written as the string
}

/**
 * The port a domain module hands the sync module (ai-context/contracts.md §Sync): the entity's wire name, its
 * validation, its references and its data access. The sync module decides versions and conflicts; it never reads a
 * domain table except through this object.
 */
export interface SyncEntity {
  readonly name: SyncEntityName;
  readonly schema: z.ZodType<Record<string, unknown>>;            // the full record a create needs (strict)
  readonly fields: readonly string[];                               // the client-writable keys of `schema`
  readonly references: Readonly<Partial<Record<string, SyncEntityName>>>;   // field → entity that must belong to the owner
  toRecord(row: SyncRow): SyncRecord;
  findById(db: DbClient, id: string): Promise<SyncRow | null>;     // any owner, tombstones too
  existsFor(db: DbClient, userId: string, id: string): Promise<boolean>;
  create(db: DbClient, row: { id: string; userId: string; changeSeq: bigint; input: Record<string, unknown> }): Promise<SyncRow>;
  update(db: DbClient, key: { id: string; version: number }, changeSeq: bigint, input: Record<string, unknown>): Promise<SyncRow>;
  softDelete(db: DbClient, key: { id: string; version: number }, changeSeq: bigint): Promise<SyncRow>;
  changedSince(db: DbClient, q: { userId: string; after: bigint; upTo: bigint; take: number }): Promise<SyncRow[]>;
}

/** What each domain module exports for the sync registry: its entities, in dependency order (parents first). */
export interface SyncEntitySource { readonly entities: readonly SyncEntity[] }

export interface SyncEntityDefinition<S extends z.ZodRawShape> {
  name: SyncEntityName;
  shape: S;                                                         // client-writable fields
  refine?: (value: z.output<z.ZodObject<S>>, ctx: z.RefinementCtx) => void;   // cross-field rules
  codec?: FieldCodec;
  references?: Partial<Record<keyof S & string, SyncEntityName>>;
}

/** Identity function that infers the shape, so `refine` and `references` are typed against it. */
export const defineSyncEntity = <S extends z.ZodRawShape>(def: SyncEntityDefinition<S>): SyncEntityDefinition<S> => def;

const SYSTEM_FIELDS = {
  id: z.uuid(), version: z.int().min(1), createdAt: z.iso.datetime(), updatedAt: z.iso.datetime(),
  deletedAt: z.iso.datetime().nullable(),
};

/** The response schema of an entity's wire record (`@Returns` of the sync routes). */
export const recordSchema = <S extends z.ZodRawShape>(def: SyncEntityDefinition<S>, id: string) =>
  z.object({ ...SYSTEM_FIELDS, ...def.shape }).meta({ id });

/** Row → wire record: pure, the entity's mapper. */
export function recordMapper(def: { shape: z.ZodRawShape; codec?: FieldCodec }) {
  const fields = Object.keys(def.shape);
  const { dates = [], instants = [], decimals = [], money = [] } = def.codec ?? {};
  return (row: SyncRow): SyncRecord => {
    const out: SyncRecord = {
      id: row.id, version: row.version, createdAt: row.createdAt.toISOString(), updatedAt: row.updatedAt.toISOString(),
      deletedAt: row.deletedAt?.toISOString() ?? null,
    };
    for (const key of fields) {
      const value = row[key];
      if (value === null || value === undefined) out[key] = null;
      else if (dates.includes(key)) out[key] = (value as Date).toISOString().slice(0, 10);
      else if (instants.includes(key)) out[key] = (value as Date).toISOString();
      else if (decimals.includes(key)) out[key] = Number(String(value));   // Decimal(p,s) of a measure: exact in a double
      else if (money.includes(key)) out[key] = (value as { toFixed(digits: number): string }).toFixed(2);   // never a number
      else out[key] = value;
    }
    return out;
  };
}

/** Parsed wire input → Prisma data. `undefined` stays absent (the column default applies on create). */
function toData(input: Record<string, unknown>, codec: FieldCodec = {}): Record<string, unknown> {
  const { dates = [], instants = [] } = codec;
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(input)) {
    if (value === undefined) continue;
    if (value !== null && dates.includes(key)) out[key] = new Date(`${value as string}T00:00:00.000Z`);
    else if (value !== null && instants.includes(key)) out[key] = new Date(value as string);
    else out[key] = value;
  }
  return out;
}

/** Builds the port from a definition and the domain repository's table. */
export function syncEntity<S extends z.ZodRawShape>(def: SyncEntityDefinition<S>, table: SyncableTable): SyncEntity {
  const strict = z.strictObject(def.shape);
  const schema = (def.refine ? strict.superRefine(def.refine) : strict) as unknown as z.ZodType<Record<string, unknown>>;
  return {
    name: def.name, schema, fields: Object.keys(def.shape), references: def.references ?? {},
    toRecord: recordMapper(def),
    findById: table.findById, existsFor: table.existsFor, softDelete: table.softDelete, changedSince: table.changedSince,
    create: (db, row) => table.create(db, { id: row.id, userId: row.userId, changeSeq: row.changeSeq, data: toData(row.input, def.codec) }),
    update: (db, key, changeSeq, input) => table.update(db, key, changeSeq, toData(input, def.codec)),
  };
}

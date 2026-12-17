import { Cron } from "croner";
import { z } from "zod";
import { DEFAULT_PAGE_SIZE, MAX_PAGE_SIZE } from "#constants/pagination.js";

export const zId = z.uuid();                                       // uuid v7 ids, exposed as `id`
export const zIdParams = z.strictObject({ id: zId });
export type IdParams = z.infer<typeof zIdParams>;
export const zKeyParams = <const K extends readonly [string, ...string[]]>(keys: K) =>
  z.strictObject({ key: z.enum(keys) });                           // /jobs/:key, /settings/system/:key
export const zIds = z.array(zId).min(1).max(500);                  // bulk bodies
export const zVersion = z.number().int().min(0);                   // optimistic concurrency → STALE_VERSION
export const zText = (max: number) => z.string().trim().max(max);
// `""` → null clears the column; an ABSENT key stays undefined ("leave the column").
export const zOptionalText = (max: number) =>
  z.string().trim().max(max).nullish().transform((v) => (v === "" ? null : v));
export const zQueryBool = z.stringbool().optional();               // "true" / "1" → true
export const zEmail = z.email().trim().toLowerCase();
// Shape only: the SERVICE asserts the minimum length and throws REASON_TOO_SHORT (a dedicated client hint).
export const zReason = z.string().trim().max(500);
const parsesAsCron = (v: string) => { try { new Cron(v, { paused: true }).stop(); return true; } catch { return false; } };
export const zCron = z.string().trim().max(64)                     // the time zone is APP_TIMEZONE
  .refine((v) => v.split(/\s+/).length === 5 && parsesAsCron(v));

// Update bodies: every field optional, `.default()` wrappers removed — `.partial()` alone keeps the
// defaults, and a PATCH that omits `state` would reset it (`npm run check:update-defaults`).
export const forUpdate = <S extends z.ZodRawShape>(create: z.ZodObject<S>) =>
  z.strictObject(Object.fromEntries(Object.entries(create.shape).map(([key, field]) =>
    [key, z.optional(field instanceof z.ZodDefault ? field.unwrap() : field)])) as unknown as { [K in keyof S]: z.ZodOptional<S[K]> });

// Offset and cursor paging (standards/pagination.md): out-of-range limits are clamped, never rejected.
const zLimit = z.coerce.number().int().default(DEFAULT_PAGE_SIZE)
  .transform((v) => Math.min(Math.max(v, 1), MAX_PAGE_SIZE));
export const zCursorQuery = z.object({ cursor: z.string().max(512).optional(), limit: zLimit });

// The one list query (standards/list-query-contract.md). Resources extend it with equality filters;
// the resource's default sort is applied by buildOrder. `from` inclusive, `to` exclusive; a bare
// day is a whole APP_TIMEZONE day (buildDateRange in #db/query-utils).
const zInstantOrDay = z.union([z.iso.datetime({ offset: true }), z.iso.date()]);
export const zListQuery = <const T extends readonly [string, ...string[]]>(sortFields: T) =>
  z.object({
    page: z.coerce.number().int().min(1).default(1),
    limit: zLimit,
    q: z.string().trim().max(200).optional(),                      // ≤ 6 words, AND of per-word ORs
    sortBy: z.enum(sortFields).optional(),                         // allow-list only — a security boundary
    sortOrder: z.enum(["asc", "desc"]).default("desc"),
    includeDeleted: zQueryBool.default(false),                     // audited when true
    from: zInstantOrDay.optional(),
    to: zInstantOrDay.optional(),
  });
export type ListQuery = z.infer<ReturnType<typeof zListQuery>>;


// Wire formats of the syncable entities (standards/api-standards.md §Wire formats).
export const zDateOnly = z.iso.date();                             // business date "YYYY-MM-DD": stays a string
export const zInstant = z.iso.datetime({ offset: true });          // ISO 8601 with zone; stored as UTC
// A measure (kg, hours, litres, %) as a JSON number in [0, max] with at most `scale` fraction digits — never money.
export const zMeasure = (max: number, scale: number) => z.number().min(0).max(max)
  .refine((v) => Math.abs(v * 10 ** scale - Math.round(v * 10 ** scale)) < 1e-6, { message: `En fazla ${scale} ondalık basamak.` });
// Money as a decimal string > 0 for a Decimal(12,2) column: ≤ 10 integer and ≤ 2 fraction digits, normalised to the
// column's scale ("012.5" → "12.50") so a re-sent value equals the stored one. Never a JSON number, never a float.
export const zMoney = z.string().trim()
  .regex(/^\d{1,10}(\.\d{1,2})?$/u, { message: 'Tutar en fazla 2 ondalık basamaklı bir metin olmalı (ör. "1250.50").' })
  .transform((v) => { const [whole = "0", frac = ""] = v.split("."); return `${BigInt(whole).toString()}.${frac.padEnd(2, "0")}`; })
  .refine((v) => v !== "0.00", { message: "Tutar sıfırdan büyük olmalı." });

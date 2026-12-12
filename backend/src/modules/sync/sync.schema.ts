import { z } from "zod";
import { PULL_LIMIT_DEFAULT, PULL_LIMIT_MAX, PUSH_BATCH_MAX, SYNC_ENTITY_NAMES } from "#constants/sync.js";

const INT8_MAX = 9_223_372_036_854_775_807n;

// GET /sync/pull — `cursor` is opaque to the client: send back the last answer's value, or nothing for a first pull.
export const pullQuerySchema = z.object({
  cursor: z.string().regex(/^(?:0|[1-9]\d{0,18})$/u).refine((v) => BigInt(v) <= INT8_MAX).optional(),
  limit: z.coerce.number().int().default(PULL_LIMIT_DEFAULT).transform((v) => Math.min(Math.max(v, 1), PULL_LIMIT_MAX)),
});

// The envelope of one outbox mutation. A malformed envelope refuses the whole batch (400); `data` is validated per
// item by the entity's own schema, so one bad record answers VALIDATION_ERROR for that item only.
const mutationSchema = z.strictObject({
  entity: z.enum(SYNC_ENTITY_NAMES),
  op: z.enum(["upsert", "delete"]),
  id: z.uuid({ version: "v7" }),
  baseVersion: z.int().min(1).nullish(),                       // the version the client last saw; absent/null = new
  data: z.record(z.string(), z.unknown()).optional(),          // upsert: changed fields (all fields on create)
});

export const pushBodySchema = z.strictObject({ mutations: z.array(mutationSchema).min(1).max(PUSH_BATCH_MAX) });

export type PullQuery = z.infer<typeof pullQuerySchema>;
export type PushInput = z.infer<typeof pushBodySchema>;
export type PushMutation = PushInput["mutations"][number];

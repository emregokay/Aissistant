// npm run seed — the owner's exercise catalog, A/B/C program and default expense categories (operations/scripts.md §Seed). Idempotent: rows
// carry stable ids and go through the sync push path, so a re-run changes nothing and an owner's later edit or
// delete of a seeded row is kept (it answers STALE_VERSION and stays as the owner left it).
import "#core/validation/zod-locale.js";
import "#config/env.js";
import "reflect-metadata";
import { Module } from "@nestjs/common";
import { NestFactory } from "@nestjs/core";
import { PUSH_BATCH_MAX } from "#constants/sync.js";
import { systemContext, type RequestContext } from "#core/context/request-context.js";
import { uuidv7From } from "#core/ids.js";
import { DbModule, PrismaService } from "#db/index.js";
import { ownerForSeed } from "#modules/identity/index.js";
import { SyncModule, SyncService } from "#modules/sync/index.js";
import { EXERCISE_CATALOG, PROGRAM } from "./workout-program.js";

@Module({ imports: [DbModule, SyncModule] })
class SeedModule {}

const SEED_EPOCH_MS = Date.UTC(2026, 11, 12);   // the timestamp part of every seeded id
// The default spending categories (owner, 2026-12-17); the app adds more. The key is the stable part of the id.
const EXPENSE_CATEGORIES = [["food", "Yemek"], ["transport", "Ulaşım"], ["company", "Şirket"], ["course", "Ders"],
  ["gym", "Spor"], ["personal", "Kişisel"], ["other", "Diğer"]] as const;

const app = await NestFactory.createApplicationContext(SeedModule, { logger: false });
try {
  const owner = await ownerForSeed(app.get(PrismaService).db);
  if (!owner) throw new Error("SEED_REFUSED: no owner yet — run `npm run bootstrap:owner` first");
  // Acts as the owner on the owner's own rows: the same checks a pushing device gets.
  const ctx: RequestContext = { ...systemContext("seed"),
    actor: { type: "USER", id: owner.id, displayName: owner.username, permissions: new Set() } };
  const id = (key: string) => uuidv7From(`seed:${owner.id}:${key}`, SEED_EPOCH_MS);
  const mutations = [
    ...EXERCISE_CATALOG.map((name) => ({ entity: "exercise" as const, op: "upsert" as const, id: id(`exercise:${name}`), data: { name } })),
    ...PROGRAM.map((row, i) => ({ entity: "program_item" as const, op: "upsert" as const, id: id(`program:${row.day}:${row.exercise}`),
      data: { day: row.day, position: i, exerciseId: id(`exercise:${row.exercise}`), sets: row.sets, repMin: row.repMin,
        repMax: row.repMax, restSec: row.restSec, note: row.note ?? null } })),
    ...EXPENSE_CATEGORIES.map(([key, name], position) => ({ entity: "expense_category" as const, op: "upsert" as const,
      id: id(`expense_category:${key}`), data: { name, position } })),
  ];
  const tally: Record<string, number> = {};
  for (let i = 0; i < mutations.length; i += PUSH_BATCH_MAX) {
    for (const o of await app.get(SyncService).push({ mutations: mutations.slice(i, i + PUSH_BATCH_MAX) }, ctx)) {
      // applied = created now or already identical (the push path converges); kept = the owner changed it since
      const key = o.status === "applied" ? "applied" : o.code === "STALE_VERSION" ? "kept_owner_edit" : o.code;
      tally[key] = (tally[key] ?? 0) + 1;
      if (o.status === "rejected" && o.code !== "STALE_VERSION") process.exitCode = 1;
    }
  }
  console.log(`SEED_DONE owner=${owner.username} ${Object.entries(tally).map(([k, v]) => `${k}=${v}`).join(" ")}`);
} catch (error) {
  console.error("SEED_FAILED", error instanceof Error ? error.message : error);
  process.exitCode = 1;
} finally {
  await app.close();
}
process.exit(process.exitCode ?? 0);

import { Body, Controller, Get, HttpCode, Module, Post } from "@nestjs/common";
import { z } from "zod";
import { Errors } from "#core/errors/index.js";
import { success, paginated } from "#core/http/response.js";
import { Idempotent } from "#core/interceptors/decorators.js";
import { Authenticated, Public, RequireReauth } from "#core/security/decorators.js";
import { forUpdate, zListQuery } from "#core/validation/rules.js";
import { Validated } from "#core/validation/validated.decorator.js";
import { PrismaService, advisoryXactLock, dbFailure, tryAdvisoryXactLock, withTx, type DbClient } from "#db/index.js";
import { ConfigRegistry, writeLocks } from "#config/registry.js";
import { SYSTEM_CONFIG_KEYS } from "#config/system-config-keys.js";
import { cache } from "#infra/cache/index.js";
import { withDeleted } from "#db/extensions/soft-delete.js";

const createSchema = z.strictObject({ name: z.string().trim().min(1), state: z.enum(["a", "b"]).default("a") });
const updateSchema = forUpdate(createSchema);
const listSchema = zListQuery(["createdAt"]);

@Controller("lab")
export class LabController {
  constructor(private readonly prisma: PrismaService, private readonly registry: ConfigRegistry) {}

  @Get("boom") @Public() boom() { throw new Error("secret-password=hunter2 stack"); }
  @Get("forbid5xx") @Public() forbid5xx() { throw Errors.serviceUnavailable("redis"); }
  @Get("unmarked") unmarked() { return success({ open: true }); }
  @Get("auth-only") @Authenticated() authOnly() { return success({ ok: true }); }
  @Get("dup") @Public() async dup() {
    const a = await this.prisma.db.contact.create({ data: { name: "x" } });
    return this.prisma.db.contact.create({ data: { name: "y", publicId: a.publicId } });
  }
  @Get("rawdup") @Public() async rawdup() {
    const a = await this.prisma.db.contact.create({ data: { name: "x" } });
    await this.prisma.db.$executeRaw`INSERT INTO "Contact"("publicId","name") VALUES (${a.publicId}::uuid,'r')`;
  }
  @Post("fk") @Public() async fk() { return this.prisma.db.comment.create({ data: { resourceId: 999999n, userId: "00000000-0000-7000-8000-000000000001", content: "x" } }); }
  @Get("p2025") @Public() p2025() { return this.prisma.db.comment.update({ where: { id: 999999999n }, data: { content: "x" } }); }
  @Post("echo") @Public() @HttpCode(200) echo(@Validated(createSchema) body: z.infer<typeof createSchema>) { return success(body); }
  @Post("patch") @Public() @HttpCode(200) patch(@Validated(updateSchema) body: z.infer<typeof updateSchema>) { return success(body); }
  @Get("list") @Public() list(@Validated(listSchema, "query") q: z.infer<typeof listSchema>) { return paginated({ data: [q], page: q.page, limit: q.limit, total: 1 }); }
  @Post("full") @Authenticated() @HttpCode(201) @Idempotent() full(@Validated(createSchema) body: z.infer<typeof createSchema>) { return success({ id: "x", ...body, at: Date.now() }); }
  @Get("reauth") @Authenticated() @RequireReauth("scope-a") reauth() { return success({ ok: true }); }
  @Get("rollback") @Public() async rollback() {
    const before = await this.prisma.db.contact.count();
    await withTx(this.prisma.db, async (tx) => {
      await tx.contact.create({ data: { name: "rolled-back" } });
      await withTx(tx, async (inner) => { await inner.contact.create({ data: { name: "nested" } }); });
      throw Errors.conflict();
    }).catch(() => undefined);
    return success({ before, after: await this.prisma.db.contact.count() });
  }
  @Get("retry") @Public() async retry() {
    const seed = await this.prisma.db.contact.create({ data: { name: "0" } });
    let attempts = 0;
    const bump = () => withTx(this.prisma.db, async (tx) => {
      attempts += 1;
      const row = await tx.contact.findFirst({ where: { id: seed.id } });
      await new Promise((r) => setTimeout(r, 60));
      await tx.contact.update({ where: { id: seed.id }, data: { name: String(Number(row!.name) + 1) } });
    }, { isolationLevel: "Serializable" });
    await Promise.all([bump(), bump(), bump()]);
    const final = await this.prisma.db.contact.findFirst({ where: { id: seed.id } });
    return success({ attempts, name: final!.name });
  }
  @Get("rawretry") @Public() async rawretry() {
    const seed = await this.prisma.db.contact.create({ data: { name: "0" } });
    let attempts = 0;
    const bump = () => withTx(this.prisma.db, async (tx) => {
      attempts += 1;
      const rows = await tx.$queryRaw<{ name: string }[]>`SELECT name FROM "Contact" WHERE id = ${seed.id}`;
      await new Promise((r) => setTimeout(r, 60));
      await tx.$executeRaw`UPDATE "Contact" SET name = ${String(Number(rows[0]!.name) + 1)} WHERE id = ${seed.id}`;
    }, { isolationLevel: "Serializable" });
    await Promise.all([bump(), bump(), bump()]);
    const final = await this.prisma.db.contact.findFirst({ where: { id: seed.id } });
    return success({ attempts, name: final!.name });
  }
  // database/transactions.md §Row locks: the path with its lock, the same path with the lock out, and why the lock is FOR NO KEY UPDATE.
  @Get("lock-race") @Public() async lockRace() {
    const db = this.prisma.db;
    const refundAll = (paymentId: bigint, lock: boolean) => withTx(db, async (tx) => {
      if (lock) await tx.$queryRaw`SELECT 1 FROM "LabPayment" WHERE "id" = ${paymentId} FOR NO KEY UPDATE`;
      const row = await tx.labPayment.findUniqueOrThrow({ where: { id: paymentId }, include: { refunds: true } });
      const left = row.amountMinor - row.refunds.reduce((sum, r) => sum + r.amountMinor, 0);
      await new Promise((r) => setTimeout(r, 40));   // the gap every real path has between its read and its write
      if (left < row.amountMinor) return false;
      await tx.labRefund.create({ data: { paymentId, amountMinor: row.amountMinor } });
      return true;
    });
    const race = async (lock: boolean) => {
      const payment = await db.labPayment.create({ data: { amountMinor: 1000 } });
      const sent = await Promise.all([1, 2, 3].map(() => refundAll(payment.id, lock)));
      const rows = await db.labRefund.findMany({ where: { paymentId: payment.id } });
      return { sent: sent.filter(Boolean).length, refundedMinor: rows.reduce((sum, r) => sum + r.amountMinor, 0) };
    };
    // Two flows that each inserted a child hold FOR KEY SHARE on the parent, and then both lock it.
    const childThenLock = async (lock: (tx: DbClient, id: bigint) => Promise<unknown>) => {
      const payment = await db.labPayment.create({ data: { amountMinor: 1000 } });
      let arrived = 0;
      let open = () => {};
      const gate = new Promise<void>((resolve) => { open = resolve; });
      const flow = () => withTx(db, async (tx) => {
        await tx.labRefund.create({ data: { paymentId: payment.id, amountMinor: 1 } });
        arrived += 1;
        if (arrived === 2) open();
        await gate;
        await lock(tx, payment.id);
      }, { retry: false });
      const settled = await Promise.allSettled([flow(), flow()]);
      return settled.flatMap((s) => (s.status === "rejected" ? [dbFailure(s.reason)?.sqlState ?? dbFailure(s.reason)?.code ?? String(s.reason)] : []));
    };
    return success({
      locked: await race(true),
      unlocked: await race(false),
      forUpdate: await childThenLock((tx, id) => tx.$queryRaw`SELECT 1 FROM "LabPayment" WHERE "id" = ${id} FOR UPDATE`),
      noKey: await childThenLock((tx, id) => tx.$queryRaw`SELECT 1 FROM "LabPayment" WHERE "id" = ${id} FOR NO KEY UPDATE`),
    });
  }
  @Get("locks") @Public() async locks() {
    const out = await withTx(this.prisma.db, async (tx) => {
      await advisoryXactLock(tx, "job:lab-a");
      const first = await tryAdvisoryXactLock(tx, "job:lab-b");
      const other = await withTx(this.prisma.db, (o) => tryAdvisoryXactLock(o, "job:lab-b"), { retry: false }).catch((e: Error) => e.message);
      return { first, other };
    });
    return success(out);
  }
  @Get("registry") @Public() async reg() {
    const closed = await this.registry.getWithSource(SYSTEM_CONFIG_KEYS.WRITES_ENABLED);
    let code = "open";
    await writeLocks.assertOpen(this.prisma.db, SYSTEM_CONFIG_KEYS.WRITES_ENABLED).catch((e: { code: string }) => { code = e.code; });
    return success({ closed, code });
  }
  @Get("softdelete") @Public() async sd() {
    const db = this.prisma.db;
    const c = await db.contact.create({ data: { name: "dead", deletedAt: new Date() } });
    const live = await db.contact.create({ data: { name: "live" } });
    const user = await db.user.findFirstOrThrow();
    await db.comment.create({ data: { resourceId: live.id, userId: user.id, content: "dead-comment", deletedAt: new Date() } });
    const visible = await db.contact.findFirst({ where: { publicId: c.publicId } });
    const unique = await db.contact.findUnique({ where: { publicId: c.publicId } });
    const uniqueSelect = await db.contact.findUnique({ where: { publicId: c.publicId }, select: { name: true } });
    const uniqueLive = await db.contact.findUnique({ where: { publicId: live.publicId } });
    const inTx = await withTx(db, async (tx) => {
      const made = await tx.contact.create({ data: { name: "in-tx" } });
      return tx.contact.findUnique({ where: { publicId: made.publicId } });
    });
    const dead = await withDeleted(() => db.contact.findFirst({ where: { publicId: c.publicId } }));
    const count = await db.contact.count({ where: { publicId: c.publicId } });
    const aggregate = await db.contact.aggregate({ where: { publicId: c.publicId }, _count: true });
    const grouped = await db.contact.groupBy({ by: ["name"], where: { publicId: c.publicId }, _count: true });
    const included = await db.contact.findFirstOrThrow({ where: { id: live.id }, include: { comments: true } });
    let hardDelete = "allowed";
    await db.contact.delete({ where: { id: live.id } }).catch((e: Error) => { hardDelete = e.message.includes("SOFT_DELETE_HARD_DELETE") ? "refused" : e.message; });
    let orThrow = "found";
    await db.contact.findUniqueOrThrow({ where: { publicId: c.publicId } }).catch((e: { code?: string }) => { orThrow = String(e.code); });
    await withDeleted(() => db.contact.update({ where: { id: c.id }, data: { deletedAt: null } }));
    const restored = await db.contact.findFirst({ where: { publicId: c.publicId } });
    return success({ visible: visible !== null, unique: unique !== null, uniqueSelect: uniqueSelect !== null, uniqueLive: uniqueLive !== null, inTx: inTx !== null, dead: dead !== null,
      count, aggregate: aggregate._count, grouped: grouped.length, included: included.comments.length, hardDelete, orThrow, restored: restored !== null });
  }
  @Get("cache") @Authenticated() async cacheTest() {
    const c = cache.withNamespace("catalog:items");
    let calls = 0;
    const a = await c.wrap({ id: 1 }, 60, async () => { calls += 1; return { v: 1 }; });
    const b = await c.wrap({ id: 1 }, 60, async () => { calls += 1; return { v: 2 }; });
    const nested1 = await c.wrap({ filter: { status: "open" } }, 60, async () => ({ v: "open" }));
    const nested2 = await c.wrap({ filter: { status: "closed" } }, 60, async () => ({ v: "closed" }));
    await cache.invalidatePrefix("catalog:");
    const d = await c.wrap({ id: 1 }, 60, async () => { calls += 1; return { v: 3 }; });
    return success({ a, b, d, calls, nested1, nested2 });
  }
  @Get("nplus") @Public() async nplus() { for (let i = 0; i < 20; i += 1) await this.prisma.db.$queryRaw`SELECT 1`; return success({ ok: true }); }
  @Get("slow") @Public() async slow() { await this.prisma.db.$queryRaw`SELECT pg_sleep(0.3)::text`; return success({ ok: true }); }
  @Post("raw") @Public() @HttpCode(200) raw(@Body() body: unknown) { return success(body); }
}
@Module({ controllers: [LabController] })
export class LabModule {}

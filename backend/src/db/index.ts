// src/db/index.ts — the kernel's import surface. Prisma types (`Prisma`, row types, enums) come
// from #generated/prisma/*.js directly (database/data-access.md).
export { DbModule } from "./db.module.js";
export { PrismaService, buildClient, type Db, type DbClient } from "./prisma.service.js";
export * from "./failure.js";
export * from "./tx.js";
export * from "./query-utils.js";   // buildPagination, buildOrder, buildSearch, buildDateRange, buildCursorWhere, encodeCursor
export * from "./change-seq.js";
export * from "./syncable.js";

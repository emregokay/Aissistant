import { z } from "zod";
import { defineSyncEntity } from "#core/sync/sync-entity.js";
import { zDateOnly, zId, zMoney, zOptionalText, zText } from "#core/validation/rules.js";

// ISO 4217 codes, upper case on the wire (standards/api-standards.md §Wire formats: money + sibling currency).
export const zCurrency = z.enum(["TRY", "USD", "EUR", "GBP"]);

// The owner's own categories: `npm run seed` adds the defaults, the app adds more. Each shape is the client-writable
// part of one entity's record (contracts.md §Syncable entities).
export const expenseCategoryDef = defineSyncEntity({
  name: "expense_category",
  shape: { name: zText(40).min(1), position: z.int().min(0).max(1000).default(0) },
});

export const expenseDef = defineSyncEntity({
  name: "expense",
  shape: {
    date: zDateOnly, amount: zMoney, currency: zCurrency.default("TRY"), categoryId: zId, note: zOptionalText(500),
  },
  codec: { dates: ["date"], money: ["amount"] }, references: { categoryId: "expense_category" },
});

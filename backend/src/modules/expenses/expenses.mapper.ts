import { recordMapper, recordSchema } from "#core/sync/sync-entity.js";
import { expenseCategoryDef, expenseDef } from "./expenses.schema.js";

// Row → wire record per entity, and the record schemas the sync routes declare (@Returns).
export const expensesRecords = {
  expense_category: { schema: recordSchema(expenseCategoryDef, "ExpenseCategoryRecord"), toRecord: recordMapper(expenseCategoryDef) },
  expense: { schema: recordSchema(expenseDef, "ExpenseRecord"), toRecord: recordMapper(expenseDef) },
} as const;

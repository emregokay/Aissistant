import { Injectable } from "@nestjs/common";
import { syncableTable } from "#db/index.js";

/** ALL expenses table access: one syncable table per model (database/data-access.md). */
@Injectable()
export class ExpensesRepository {
  readonly categories = syncableTable("expenseCategory");
  readonly expenses = syncableTable("expense");
}

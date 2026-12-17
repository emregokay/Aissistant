import { Injectable } from "@nestjs/common";
import { syncEntity, type SyncEntity, type SyncEntitySource } from "#core/sync/sync-entity.js";
import { ExpensesRepository } from "./expenses.repository.js";
import { expenseCategoryDef, expenseDef } from "./expenses.schema.js";

/** The expenses entities the sync module applies and serves (ai-context/contracts.md §Syncable entities). Parents first. */
@Injectable()
export class ExpensesSync implements SyncEntitySource {
  readonly entities: readonly SyncEntity[];
  constructor(repo: ExpensesRepository) {
    this.entities = [syncEntity(expenseCategoryDef, repo.categories), syncEntity(expenseDef, repo.expenses)];
  }
}

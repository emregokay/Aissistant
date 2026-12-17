import { Module } from "@nestjs/common";
import { ExpensesRepository } from "./expenses.repository.js";
import { ExpensesSync } from "./expenses.sync.js";

/** The owner's spending and its categories. No routes yet: writes and reads go through `sync`. */
@Module({ providers: [ExpensesRepository, ExpensesSync], exports: [ExpensesSync] })
export class ExpensesModule {}

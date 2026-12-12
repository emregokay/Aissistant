import { Module } from "@nestjs/common";
import { PlanningRepository } from "./planning.repository.js";
import { PlanningSync } from "./planning.sync.js";

/** Weeks, time blocks, daily check-ins, weekly goals. No routes yet: writes and reads go through `sync`. */
@Module({ providers: [PlanningRepository, PlanningSync], exports: [PlanningSync] })
export class PlanningModule {}

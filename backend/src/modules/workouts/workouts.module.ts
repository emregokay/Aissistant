import { Module } from "@nestjs/common";
import { WorkoutsRepository } from "./workouts.repository.js";
import { WorkoutsSync } from "./workouts.sync.js";

/** Exercise catalog, the A/B/C program, the workout log. No routes yet: writes and reads go through `sync`. */
@Module({ providers: [WorkoutsRepository, WorkoutsSync], exports: [WorkoutsSync] })
export class WorkoutsModule {}

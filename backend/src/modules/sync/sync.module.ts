import { Module } from "@nestjs/common";
import { CourseModule, CourseSync } from "#modules/course/index.js";
import { ExpensesModule, ExpensesSync } from "#modules/expenses/index.js";
import { NotesModule, NotesSync } from "#modules/notes/index.js";
import { NutritionModule, NutritionSync } from "#modules/nutrition/index.js";
import { PlanningModule, PlanningSync } from "#modules/planning/index.js";
import { TasksModule, TasksSync } from "#modules/tasks/index.js";
import { WorkoutsModule, WorkoutsSync } from "#modules/workouts/index.js";
import { SyncController } from "./sync.controller.js";
import { SyncRegistry } from "./sync.registry.js";
import { SyncService } from "./sync.service.js";

const SOURCES = [PlanningSync, TasksSync, CourseSync, WorkoutsSync, NutritionSync, NotesSync, ExpensesSync] as const;

/** Orchestrates pull/push over the domain modules' exported `*Sync` providers; owns no table. */
@Module({
  imports: [PlanningModule, TasksModule, CourseModule, WorkoutsModule, NutritionModule, NotesModule, ExpensesModule],
  controllers: [SyncController],
  providers: [SyncService, {
    provide: SyncRegistry, inject: [...SOURCES],
    useFactory: (...sources: InstanceType<(typeof SOURCES)[number]>[]) => new SyncRegistry(sources),
  }],
  exports: [SyncService],
})
export class SyncModule {}

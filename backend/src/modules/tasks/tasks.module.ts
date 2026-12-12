import { Module } from "@nestjs/common";
import { TasksRepository } from "./tasks.repository.js";
import { TasksSync } from "./tasks.sync.js";

/** Tasks and projects. No routes yet: writes and reads go through `sync`. */
@Module({ providers: [TasksRepository, TasksSync], exports: [TasksSync] })
export class TasksModule {}

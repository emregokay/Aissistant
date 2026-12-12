import { Module } from "@nestjs/common";
import { CourseRepository } from "./course.repository.js";
import { CourseSync } from "./course.sync.js";

/** Course deadlines (weighted grade) and the topic plan. No routes yet: writes and reads go through `sync`. */
@Module({ providers: [CourseRepository, CourseSync], exports: [CourseSync] })
export class CourseModule {}

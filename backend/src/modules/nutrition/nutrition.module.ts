import { Module } from "@nestjs/common";
import { NutritionRepository } from "./nutrition.repository.js";
import { NutritionSync } from "./nutrition.sync.js";

/** Meals and body measurements. No routes yet: writes and reads go through `sync`. */
@Module({ providers: [NutritionRepository, NutritionSync], exports: [NutritionSync] })
export class NutritionModule {}

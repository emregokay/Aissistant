import { Injectable, type PipeTransform } from "@nestjs/common";
import type { z } from "zod";
import { Errors } from "#core/errors/index.js";
import { flattenIssues } from "./issues.js";

export type ValidationSource = "body" | "query" | "params";

@Injectable()
export class ZodValidationPipe<T> implements PipeTransform<unknown, T> {
  constructor(private readonly schema: z.ZodType<T>, private readonly source: ValidationSource) {
    // Boot-time guard: runs when the decorator is evaluated, never per request.
    if (source === "body") assertStrictBody(schema);
  }

  transform(raw: unknown): T {
    const result = this.schema.safeParse(raw ?? {});
    // One 400 VALIDATION_ERROR carrying formErrors / fieldErrors (full dotted paths) in `details`.
    if (!result.success) throw Errors.validation(flattenIssues(result.error));
    // HARD RULE: request.body / query / params are never mutated. The parsed output exists only
    // on the handler parameter.
    return result.data;
  }
}

// A plain z.object() body is the mass-assignment defect. Throwing here fails the boot, not
// production traffic. Zod 4 keeps the object type through `.refine()`, so refined strict bodies pass.
function assertStrictBody(schema: z.ZodType): void {
  const def = (schema as z.ZodObject).def;
  if (def?.type === "object" && (def.catchall as z.ZodType | undefined)?.def?.type !== "never") {
    throw new Error("VALIDATION_SCHEMA_NOT_STRICT: request bodies must use z.strictObject()");
  }
}

import "reflect-metadata";
import { createParamDecorator, type ExecutionContext } from "@nestjs/common";
import type { FastifyRequest } from "fastify";
import type { z } from "zod";
import { ZodValidationPipe, type ValidationSource } from "./zod-validation.pipe.js";

export const INPUT_SCHEMAS = Symbol("app:input-schemas");
export type InputSchemas = Partial<Record<ValidationSource, z.ZodType>>;

const RawPart = createParamDecorator((source: ValidationSource, host: ExecutionContext): unknown => {
  const request = host.switchToHttp().getRequest<FastifyRequest>();
  return source === "body" ? request.body : source === "query" ? request.query : request.params;
});

/** The ONLY way business input enters a handler. The schema is also recorded on the handler so
 *  `npm run openapi:export` documents the validation that actually runs. */
export function Validated<T>(schema: z.ZodType<T>, source: ValidationSource = "body"): ParameterDecorator {
  const inject = RawPart(source, new ZodValidationPipe(schema, source));
  return (target, propertyKey, index) => {
    if (propertyKey !== undefined) {
      const existing = (Reflect.getMetadata(INPUT_SCHEMAS, target, propertyKey) as InputSchemas | undefined) ?? {};
      Reflect.defineMetadata(INPUT_SCHEMAS, { ...existing, [source]: schema }, target, propertyKey);
    }
    inject(target, propertyKey, index);
  };
}

import "reflect-metadata";
import type { ZodType } from "zod";

export const RESPONSE_SCHEMA = Symbol("app:response-schema");

export interface ResponseSchemaMeta {
  schema: ZodType | null;          // the `data` payload; null = 204 without a body
  list?: "page" | "cursor";        // absent = single value; page → paginated(), cursor → cursorPage()
  status: number; description?: string;
}

/** Declares the success `data` of the envelope. `npm run openapi:export` reads this metadata with
 *  the input schemas; a handler without `@Returns` fails the boot and the export (standards/openapi.md). */
export const Returns = (schema: ZodType | null, options: { status?: number; list?: "page" | "cursor"; description?: string } = {}) =>
  (target: object, propertyKey: string | symbol, descriptor: PropertyDescriptor): PropertyDescriptor => {
    const meta: ResponseSchemaMeta = { ...options, schema, status: options.status ?? (schema === null ? 204 : 200) };
    Reflect.defineMetadata(RESPONSE_SCHEMA, meta, target, propertyKey);
    return descriptor;
  };

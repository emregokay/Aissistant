# Core module — `@Validated`, `ZodValidationPipe` and the shared rules

Canonical for: `#core/validation` — the `@Validated(schema, source)` parameter decorator over the
one Zod pipe, `flattenIssues`, the NUL-strip hook, and the shared `z*` rule catalog including
`zListQuery` and `forUpdate`. Rules are normative in
[../../standards/validation.md](../../standards/validation.md) and
[../../standards/list-query-contract.md](../../standards/list-query-contract.md); this is the code.
There are no DTO classes and no `class-validator` anywhere in this repository.

## Request typing — `src/types/fastify.d.ts`

```ts
import "fastify";

declare module "fastify" {
  interface FastifyRequest {
    context: import("#core/context/request-context.js").RequestContext;   // built by the onRequest hook
    rawBody?: Buffer;                                            // NestFactory option `rawBody: true`
  }
}
```

Per-route typing flows from `z.infer<typeof schema>`; `as CreateOrderInput` assertions are a
defect.

## Zod locale — `src/core/validation/zod-locale.ts`

```ts
// The FIRST import of src/main.ts, before #config/env.js (whose schema parses at import time).
// Issue MESSAGES come in tr-TR; field paths stay machine keys. Custom messages in schemas are in
// that language too; a per-parse `error` map is never passed: it would override this. Several locales: architecture/nestjs-mapping.md.
import { z } from "zod";

z.config(z.locales.tr());
```

## `src/core/validation/zod-validation.pipe.ts`

```ts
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
```

## `src/core/validation/issues.ts` — the only way a `ZodError` becomes `details`

```ts
import type { z } from "zod";

// Keys fieldErrors by the FULL dotted path (`lines.2.quantity`): z.flattenError collapses
// nested issues into their first segment and the client could not point at the field.
export function flattenIssues(error: z.ZodError, prefix?: string): { formErrors: string[]; fieldErrors: Record<string, string[]> } {
  const formErrors: string[] = [];
  const fieldErrors: Record<string, string[]> = {};
  for (const issue of error.issues) {
    const path = [prefix, ...issue.path.map(String)].filter(Boolean).join(".");
    if (path === "") formErrors.push(issue.message);
    else (fieldErrors[path] ??= []).push(issue.message);
  }
  return { formErrors, fieldErrors };
}
```

## `src/core/validation/validated.decorator.ts`

```ts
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
```

HARD RULE: `@Body()`, `@Query()`, `@Param()`, `@Req()` and `@Res()` never appear in a domain
controller. `@Validated(schema, source)` for input, `@Ctx()` for the context — nothing else.

## NUL strip — `src/core/validation/strip-nul.hook.ts`

```ts
import type { FastifyInstance } from "fastify";

// PostgreSQL rejects U+0000 inside text; a NUL in a search term would turn into a 500 deep in
// the repository. Stripped once, before validation, on body, query and params — to a depth of 32
// (security/http-security.md): deeper values are left as they are, so a hostile nesting cannot turn
// the walk into a stack overflow, and no schema of this backend accepts that depth.
const MAX_DEPTH = 32;

export function stripNul(value: unknown, depth = 0): unknown {
  if (typeof value === "string") return value.includes("\u0000") ? value.replaceAll("\u0000", "") : value;
  if (depth >= MAX_DEPTH) return value;
  if (Array.isArray(value)) return value.map((v) => stripNul(v, depth + 1));
  if (value && typeof value === "object") {
    return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, stripNul(v, depth + 1)]));
  }
  return value;
}

export function registerStripNulHook(app: FastifyInstance): void {
  app.addHook("preValidation", (request, _reply, done) => {
    request.body = stripNul(request.body);
    request.query = stripNul(request.query);
    request.params = stripNul(request.params);
    done();
  });
}
```

## Shared rules — `src/core/validation/rules.ts`

The contract table is in [../../standards/validation.md](../../standards/validation.md). Add a
rule here as soon as a **second** module needs it; never copy one inline.

```ts
import { Cron } from "croner";
import { z } from "zod";
import { DEFAULT_PAGE_SIZE, MAX_PAGE_SIZE } from "#constants/pagination.js";

export const zId = z.uuid();                                       // uuid v7 ids, exposed as `id`
export const zIdParams = z.strictObject({ id: zId });
export type IdParams = z.infer<typeof zIdParams>;
export const zKeyParams = <const K extends readonly [string, ...string[]]>(keys: K) =>
  z.strictObject({ key: z.enum(keys) });                           // /jobs/:key, /settings/system/:key
export const zIds = z.array(zId).min(1).max(500);                  // bulk bodies
export const zVersion = z.number().int().min(0);                   // optimistic concurrency → STALE_VERSION
export const zText = (max: number) => z.string().trim().max(max);
// `""` → null clears the column; an ABSENT key stays undefined ("leave the column").
export const zOptionalText = (max: number) =>
  z.string().trim().max(max).nullish().transform((v) => (v === "" ? null : v));
export const zQueryBool = z.stringbool().optional();               // "true" / "1" → true
export const zEmail = z.email().trim().toLowerCase();
// Shape only: the SERVICE asserts the minimum length and throws REASON_TOO_SHORT (a dedicated client hint).
export const zReason = z.string().trim().max(500);
const parsesAsCron = (v: string) => { try { new Cron(v, { paused: true }).stop(); return true; } catch { return false; } };
export const zCron = z.string().trim().max(64)                     // the time zone is APP_TIMEZONE
  .refine((v) => v.split(/\s+/).length === 5 && parsesAsCron(v));

// Update bodies: every field optional, `.default()` wrappers removed — `.partial()` alone keeps the
// defaults, and a PATCH that omits `state` would reset it (`npm run check:update-defaults`).
export const forUpdate = <S extends z.ZodRawShape>(create: z.ZodObject<S>) =>
  z.strictObject(Object.fromEntries(Object.entries(create.shape).map(([key, field]) =>
    [key, z.optional(field instanceof z.ZodDefault ? field.unwrap() : field)])) as unknown as { [K in keyof S]: z.ZodOptional<S[K]> });

// Offset and cursor paging (standards/pagination.md): out-of-range limits are clamped, never rejected.
const zLimit = z.coerce.number().int().default(DEFAULT_PAGE_SIZE)
  .transform((v) => Math.min(Math.max(v, 1), MAX_PAGE_SIZE));
export const zCursorQuery = z.object({ cursor: z.string().max(512).optional(), limit: zLimit });

// The one list query (standards/list-query-contract.md). Resources extend it with equality filters;
// the resource's default sort is applied by buildOrder. `from` inclusive, `to` exclusive; a bare
// day is a whole APP_TIMEZONE day (buildDateRange in #db/query-utils).
const zInstantOrDay = z.union([z.iso.datetime({ offset: true }), z.iso.date()]);
export const zListQuery = <const T extends readonly [string, ...string[]]>(sortFields: T) =>
  z.object({
    page: z.coerce.number().int().min(1).default(1),
    limit: zLimit,
    q: z.string().trim().max(200).optional(),                      // ≤ 6 words, AND of per-word ORs
    sortBy: z.enum(sortFields).optional(),                         // allow-list only — a security boundary
    sortOrder: z.enum(["asc", "desc"]).default("desc"),
    includeDeleted: zQueryBool.default(false),                     // audited when true
    from: zInstantOrDay.optional(),
    to: zInstantOrDay.optional(),
  });
export type ListQuery = z.infer<ReturnType<typeof zListQuery>>;

```

## Schema file: `src/modules/orders/orders.schema.ts` (excerpt)

```ts
import { z } from "zod";
import { forUpdate, zListQuery, zQueryBool, zReason, zText, zVersion } from "#core/validation/rules.js";

export const createOrderSchema = z.strictObject({
  reference: zText(32),
  tags: z.array(zText(32)).min(1).max(8),
  priority: z.boolean().default(false),
  reason: zReason,
});
export const updateOrderSchema = forUpdate(createOrderSchema).extend({ version: zVersion });
export const listOrdersSchema = zListQuery(["reference", "state", "createdAt", "updatedAt"]).extend({
  state: z.enum(ORDER_STATES).optional(),
  priority: zQueryBool,
});

export type CreateOrderInput = z.infer<typeof createOrderSchema>;
export type UpdateOrderInput = z.infer<typeof updateOrderSchema>;
export type ListOrdersQuery = z.infer<typeof listOrdersSchema>;
```

Second-pass validation that needs the database (uniqueness, state machines, scope, the
reason length) happens in the service and throws
`Errors.duplicate` / `Errors.invalidTransition` / `Errors.notFound` / `Errors.reasonTooShort`.

## Controller usage — typed end to end

```ts
@Patch(":id")
@RequirePermission(PERMS.ORDER_WRITE)
@Returns(orderDetailSchema)
async update(
  @Validated(zIdParams, "params") params: IdParams,
  @Validated(updateOrderSchema) input: UpdateOrderInput,
  @Ctx() ctx: RequestContext,
) {
  return success(this.mapper.toDetail(await this.orders.update(params.id, input, ctx)));
}
```

## Anti-patterns (greppable)

- `z.object(` for a request body — `assertStrictBody` crashes the boot on purpose.
- `z.flattenError(` in new code; `createOrderSchema.partial()` as an update schema.
- A custom message outside tr-TR in a schema; a per-parse `error` map.
- `@Body(` / `@Query(` / `@Param(` / `@Req(` in `src/modules/**`.
- `class-validator`, `class-transformer`, `class .*Dto` with decorators.
- `request.body` read past the pipe; `as .*Input` assertions.
- A hand-written `sortBy: z.string()`; a per-screen `filter[...]` mini-language.
- `z.coerce.date()` for a business date.

See also: [../../standards/validation.md](../../standards/validation.md) ·
[../../standards/list-query-contract.md](../../standards/list-query-contract.md) ·
[../../standards/pagination.md](../../standards/pagination.md) ·
[../../backend/routing-and-validation.md](../../backend/routing-and-validation.md) ·
[errors-and-response.md](errors-and-response.md)

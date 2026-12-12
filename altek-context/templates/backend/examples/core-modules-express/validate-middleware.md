# Core Module: Validate Middleware and Shared Rules

Full reference implementation of `#core/middleware/validate` and the
`#validations/rules` starter catalog. Normative rules:
[standards/validation.md](standards/validation.md).

## Declaration merging — `src/types/express.d.ts`

One augmentation file types everything attached to the request:

```ts
import "express-serve-static-core";

declare module "express-serve-static-core" {
  interface Request {
    validated: { body: unknown; query: unknown; params: unknown };
    context: import("#core/context/index.js").RequestContext;
    authVia?: "cookie" | "bearer";
  }
  interface Locals { responseSchema?: import("zod").ZodType }
}
```

Per-route typing comes from the generic `ValidatedRequest<S>` below — controllers
never assert (`as CreateXInput` is a defect); types flow from `z.output`.

## `src/core/middleware/validate.ts`

```ts
import type { NextFunction, Request, RequestHandler, Response } from "express";
import { z } from "zod";
import { Errors } from "#core/errors/index.js";
import { flattenIssues } from "#validations/issues.js";

export interface ValidationSchema {
  body?: z.ZodType; query?: z.ZodType; params?: z.ZodType;
}

type PartOut<P> = P extends z.ZodType ? z.output<P> : undefined;
export type ValidatedParts<S extends ValidationSchema> = {
  body: PartOut<S["body"]>; query: PartOut<S["query"]>; params: PartOut<S["params"]>;
};
export type ValidatedRequest<S extends ValidationSchema> =
  Request & { validated: ValidatedParts<S> };

const PARTS = ["params", "query", "body"] as const;

export function validate<S extends ValidationSchema>(schema: S): RequestHandler {
  if (schema.body) assertStrictBody(schema.body);   // boot-time guard, not per request

  return (req: Request, _res: Response, next: NextFunction) => {
    const validated: Record<string, unknown> = {};
    for (const part of PARTS) {
      const partSchema = schema[part];
      if (!partSchema) continue;
      const result = partSchema.safeParse(stripNul(req[part]));
      if (!result.success) {
        return next(Errors.validation({ in: part, ...flattenIssues(result.error) }));
      }
      validated[part] = result.data;
    }
    // HARD RULE: never mutate req.body/req.query/req.params — Express 5 exposes
    // req.query via a getter. The parsed output lives ONLY on req.validated.
    req.validated = validated as ValidatedParts<S>;
    next();
  };
}

// U+0000 never reaches the parse: PostgreSQL text rejects it (500). Works on a COPY —
// req.body/req.query/req.params stay untouched (standards/validation.md).
function stripNul(v: unknown): unknown {
  if (typeof v === "string") return v.replaceAll("\u0000", "");
  if (Array.isArray(v)) return v.map(stripNul);
  if (v !== null && typeof v === "object")
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, stripNul(x)]));
  return v;
}

// strictObject enforcement: a plain z.object() body is the mass-assignment defect.
// Runs once at route registration; throws so the process fails at boot, not in prod traffic.
function assertStrictBody(schema: z.ZodType): void {
  const def = (schema as z.ZodObject).def;
  if (def?.type === "object" && (def.catchall as z.ZodType | undefined)?.def?.type !== "never") {
    throw new Error("VALIDATION_SCHEMA_NOT_STRICT: request bodies must use z.strictObject()");
  }
}
```

## Shared rules starter — `src/validations/rules/index.ts`

Contract table in [standards/validation.md](standards/validation.md).
Add a rule here as soon as a **second** route needs it.

```ts
import { z } from "zod";
import { DEFAULT_PAGE_SIZE, MAX_PAGE_SIZE } from "#core/constants/pagination.js";

export const zEmail = z.email().trim().toLowerCase();

export const zPassword = z.string().min(8).max(128)
  .regex(/[a-z]/, "Must contain a lowercase letter")
  .regex(/[A-Z]/, "Must contain an uppercase letter")
  .regex(/\d/, "Must contain a digit");

export const zUuidParam = z.strictObject({ {{PUBLIC_ID_FIELD}}: z.uuid() });

export const zSlugParam = z.strictObject({
  slug: z.string().regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/),
});

export const zPagination = z.object({
  page: z.coerce.number().int().min(1).default(1),
  limit: z.coerce.number().int().min(1).default(DEFAULT_PAGE_SIZE)
    .transform((v) => Math.min(v, MAX_PAGE_SIZE)),      // clamp, never reject
});

// enum allowlist — raw sort strings never reach the ORM (backend/repositories.md)
export const zSort = <const T extends readonly [string, ...string[]]>(allowlist: T) =>
  z.object({
    sortBy: z.enum(allowlist).default(allowlist[0]),
    sortOrder: z.enum(["asc", "desc"]).default("desc"),
  });

export const zBooleanish = z.stringbool();   // "true"/"1"/"yes" query flags

// Wire formats in — standards/api-standards.md §Wire formats
export const zDateOnly = z.iso.date();                 // "YYYY-MM-DD", stays a string
export const zDecimal = (scale: number) =>
  z.string().regex(new RegExp(`^-?\\d+(\\.\\d{1,${scale}})?$`), `At most ${scale} decimal places`);
export const zMoney = (scale: number) =>
  z.strictObject({ amount: zDecimal(scale), currency: z.string().regex(/^[A-Z]{3}$/) }); // ISO 4217

export const zDateRange = z.object({
  from: z.coerce.date().optional(),
  to: z.coerce.date().optional(),
}).refine((r) => !r.from || !r.to || r.from <= r.to,
  { message: "from must be before to", path: ["from"] });
```

## `src/validations/issues.ts` — the only ZodError → `details` converter

```ts
import type { z } from "zod";

// Keys are full dotted paths (`lines.2.quantity`), never the first segment only.
export function flattenIssues(error: z.ZodError, prefix?: string) {
  const formErrors: string[] = [];
  const fieldErrors: Record<string, string[]> = {};
  for (const issue of error.issues) {
    const path = prefix ? [prefix, ...issue.path] : issue.path;
    if (path.length === 0) { formErrors.push(issue.message); continue; }
    (fieldErrors[path.map(String).join(".")] ??= []).push(issue.message);
  }
  return { formErrors, fieldErrors };
}
```

## `src/validations/rules/for-update.ts` — update body from a create body

```ts
import { z } from "zod";

// Every field optional, `.default()` wrappers removed, each field's own checks kept.
export function forUpdate<S extends z.ZodRawShape>(schema: z.ZodObject<S>) {
  const shape: Record<string, z.ZodType> = {};
  for (const [key, field] of Object.entries(schema.shape) as [string, z.ZodType][]) {
    const inner = field.def.type === "default" ? (field as z.ZodDefault<z.ZodType>).def.innerType : field;
    shape[key] = inner.optional();
  }
  return z.strictObject(shape) as unknown as z.ZodObject<{
    [K in keyof S]: z.ZodOptional<z.ZodType<z.output<S[K]>, z.input<S[K]>>>;
  }>;
}
```

## Controller usage (typed end to end)

```ts
import { create{{RESOURCE_CLASS}}Schema } from "./{{RESOURCE}}.schema.js";
import type { ValidatedRequest } from "#core/middleware/validate.js";

async function create(req: ValidatedRequest<typeof create{{RESOURCE_CLASS}}Schema>, res: Response) {
  const input = req.validated.body;        // fully typed — no assertion, no z import
  const item = await {{RESOURCE}}Service.create(input, req.context);
  return created(res, {{RESOURCE}}Mapper.toResponse(item));
}
```

## Anti-patterns

- `req.body` / `req.query` read anywhere past `validate()` — only `req.validated`.
- `z.object()` for a body part — `assertStrictBody` crashes the boot on purpose.
- `as SomeInput` assertions — export `z.infer` types from the schema file instead.
- Inline email/password/pagination rules where a shared rule exists.
- `z.flattenError(` anywhere — nested paths collapse to their first segment.

See also: [standards/validation.md](standards/validation.md),
[backend/routing-and-validation.md](backend/routing-and-validation.md),
[standards/pagination.md](standards/pagination.md),
[examples/core-modules/errors-and-response.md](examples/core-modules/errors-and-response.md).

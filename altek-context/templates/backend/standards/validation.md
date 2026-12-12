# Validation Standard (Zod v4)

Every request is validated by `@Validated(schema, source)` over the one Zod pipe in `#core/validation`. Each input part, `body`, `query` or `params`, is its own decorated parameter with its own schema. Validation, coercion, defaulting, and normalization
all happen here — controllers and services never re-check input shape.

```ts
// #core/validation/validated.decorator: @Validated(schema, "body" | "query" | "params")
// A preValidation hook has already stripped U+0000 (PostgreSQL text rejects NUL → 500); the pipe parses.
// On success the parsed value is the handler parameter, typed by z.infer.
// On failure the pipe throws Errors.validation(flattenIssues(result.error)).
```

HARD RULE: `request.body`, `request.query` and `request.params` are never read past the pipe and never mutated. The parsed output exists only on the handler parameter.

## Schema structure and location

- One schema file per domain: `src/modules/<domain>/<domain>.schema.ts`, beside its controller.
- Naming: `createXSchema`, `listXSchema`, `updateXSchema`, `getXSchema`, `deleteXSchema`.
- Shared reusable rules live in `#core/validation/rules` (`src/validations/rules`) — **import, never redefine**.

HARD RULE: bodies use `z.strictObject()` — unknown keys are rejected. This is the
mass-assignment kill switch; a plain `z.object()` body is a defect.

Query numbers and dates use `z.coerce.*`, since query values arrive as strings; query booleans use `zBooleanish`, never `z.coerce.boolean()`, which reads `"false"` as `true`.

## Shared rules catalog — `#core/validation/rules`

| Rule | Definition (contract) |
|------|----------------------|
| `zEmail` | `z.email().trim().toLowerCase()` |
| `zPassword` | `z.string().min(8).max(128)` + upper/lower/digit regex checks |
| `zId`, `zIdParams` | `z.uuid()`; `z.strictObject({ id: zId })` |
| `zSlugParam` | `z.strictObject({ slug: z.string().regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/) })` |
| `zListQuery(sortFields)` | `page` coerced int `min(1).default(1)`; `limit` coerced, default `{{DEFAULT_PAGE_SIZE}}`, clamped to `1..{{MAX_PAGE_SIZE}}`; `q`; `sortBy: z.enum(sortFields)`, an allow-list, never a free string; `sortOrder`; `from`, `to`. A resource adds its filters with `.extend()` |
| `zQueryBool` | `z.stringbool().optional()`: `"true"/"1"` for query flags |
| `zDateRange` | `{ from?, to? }` as `z.coerce.date()` + `.refine(from <= to)` |
| `zDateOnly`, `zDecimal(scale)`, `zMoney(scale)` | incoming [standards/api-standards.md](standards/api-standards.md) §Wire formats: `z.iso.date()` (stays a `YYYY-MM-DD` string); a decimal string with ≤ `scale` fraction digits; `z.strictObject({ amount: zDecimal(scale), currency })`, `currency` a 3-letter ISO 4217 code. Never `z.coerce.date()` for a business date or `z.number()` for money |
| `forUpdate(schema)` | every field optional, `.default()` wrappers removed, each field's own checks (min, regex, enum) kept; returns a `z.strictObject` — the only way to derive an update body |

Add a rule to this catalog as soon as a **second** route needs it — never a one-off copy.

## Schema example with exported DTO types

```ts
// src/{{RESOURCES}}/{{RESOURCE}}.schema.ts
import { z } from "zod";
import { zListQuery } from "#core/validation/rules.js";

export const list{{RESOURCE_CLASS}}Schema = {
  query: zListQuery(["createdAt", "title"]).extend({
    status: z.enum(["DRAFT", "PUBLISHED"]).optional(),
  }),
};

export const create{{RESOURCE_CLASS}}Schema = {
  body: z.strictObject({
    title: z.string().trim().min(1).max(200),
    content: z.string().trim().min(1).max(2000),
    parentId: z.uuid().optional(),
  }),
};

// Input DTO types live NEXT TO the schema — services import these, never Zod itself.
export type Create{{RESOURCE_CLASS}}Input = z.infer<typeof create{{RESOURCE_CLASS}}Schema.body>;
export type List{{RESOURCE_CLASS}}Query = z.infer<typeof list{{RESOURCE_CLASS}}Schema.query>;
```

## Normalization lives in transforms

Schemas own normalization. Formatters are **pure functions** (no request, no side
effects) kept in `#validations/formatters` and imported into `.transform()`:

```ts
import { toTitleCase } from "#validations/formatters.js";

export const registerSchema = {
  body: z.strictObject({
    email: zEmail,                                   // trim + lowercase built in
    firstName: z.string().trim().transform(toTitleCase),
    lastName: z.string().trim().transform(toTitleCase),
  }),
};
```

There is no separate normalization step: a field that reaches the service is already normalized by its schema.

### Absent is not empty (update bodies)

An absent key in an update body parses to `undefined` ("leave the column"); only `""` / `null` clears.

HARD RULE: an optional-text rule maps `""` → `null` and keeps `undefined`. Zod 4 runs a field's
transform for an absent key, so `undefined → null` in a transform erases that column on every
partial update (a status change blanks a surname). Each hand-written update schema gets a test
that parses a one-field body and asserts the other keys are absent.

```ts
export const zOptionalText = (max: number) =>
  z.string().trim().max(max).nullish().transform((v) => (v === "" ? null : v));
```

HARD RULE: an update body is `forUpdate(create…Schema.body)`, never `create…Schema.body.partial()`. In Zod 4
a field with `.default()` is already optional, so `.partial()` leaves its default in force: a PATCH that omits
the field still parses to the create default and overwrites a column nobody sent (a one-field update resets
`status` to `DRAFT` and empties a JSON column that defaults to `{}`). The create schema keeps its defaults —
"no status means DRAFT" is right when a record is born, wrong when it is edited.

```ts
// src/validations/rules/for-update.ts — contract (see catalog row)
export function forUpdate<S extends z.ZodRawShape>(schema: z.ZodObject<S>):
  z.ZodObject<{ [K in keyof S]: z.ZodOptional<z.ZodType<z.output<S[K]>, z.input<S[K]>>> }>;
export const update{{RESOURCE_CLASS}}Schema = {
  params: zIdParams,
  body: forUpdate(create{{RESOURCE_CLASS}}Schema.body).extend({ version: z.int().min(0) }),
};
```

Gate: `npm run check:update-defaults` parses the `body` of every exported `update*Schema` with the minimal valid
body — `{}`, or `{ version: 0 }` when `version` is required. It fails when the output holds a key it did not send,
and when no minimal body parses (an unverifiable schema is a failure, never a skip). It asks the schema, not the
source: `.partial()` is harmless without defaults, and the same defect comes from a hand-written `.default()` or
an `undefined → value` transform. The one-field test above remains for transforms that depend on another field.

## Failure shape

`validate` throws `Errors.validation(flattenIssues(result.error))` (400 `VALIDATION_ERROR`); the global handler
converts an escaped `ZodError` the same way. `z.flattenError` keys `fieldErrors` by the FIRST path segment only:
an issue at `lines.2.quantity` or `address.city` lands under `lines` or `address`, which is not a form field, so
the message never reaches the input that caused it.

```ts
// src/validations/issues.ts (#core/validation/issues) — the ONLY ZodError → details converter
export function flattenIssues(error: z.ZodError, prefix?: string): {
  formErrors: string[];                   // issues with an empty path, when no prefix is given
  fieldErrors: Record<string, string[]>;  // key: (prefix ? [prefix, ...issue.path] : issue.path).join(".")
};
```

- Second-stage validation means a value that a service parses against a per-key schema after the request
  schema has passed, for example `PATCH /system-config/:key` or a typed JSON column. It passes the value's
  body path as `prefix` (`value` → key `value.recipients.0`), so the client gets one error shape.
- `fieldErrors` keys are wire field paths in dotted form, which is the path syntax React Hook Form's `setError`
  takes. When a key does not match the client field, fix the schema. Never add a key-translation map.

### Messages

Zod v4 picks an issue message in this order: the rule's own `error` > per-parse `error` > global `customError` >
global `localeError` > "Invalid input". Unconfigured, a rule without its own message reaches the form (`setError`)
as Zod's technical English ("Too small: expected string to have >=3 characters"). Configure messages ONCE per
process in `src/validations/messages.ts`; every process entry (API, worker, test setup) imports it right after
`#config/bootstrap-env`:

```ts
// src/validations/messages.ts — Zod locale = language subtag of {{PRIMARY_LOCALE}} (tr-TR → tr)
import { z } from "zod";
z.config(z.locales.en());   // generator: replace `en` with that subtag and delete this comment
// Optional plain-copy layer: z.config({ customError: plainMessage }); undefined falls through to the locale
```

<!-- IF:i18n.multi -->
- Per-request locale: export `validationLocale = new AsyncLocalStorage<string>()`; `customError` resolves
  `plainMessage(issue, loc) ?? zodLocales[lang(loc)]?.(issue)` (`zodLocales[l]` = `z.locales.<l>().localeError`)
  with `loc = validationLocale.getStore() ?? "{{PRIMARY_LOCALE}}"`. `@Validated` and a service's second-stage parse
  run inside `validationLocale.run(locale, () => schema.safeParse(input))` with `ctx.locale` / `ctx.locale`.
<!-- /IF -->

HARD RULE: never pass `{ error }` to `parse` / `safeParse` / `safeParseAsync`. A per-parse map outranks the
global `customError`, so the process-wide messages silently disappear.

## Route wiring

```ts
@Post()                                                    // guards and interceptors are global
@RequirePermission(PERMS.{{RESOURCE_UPPER}}_WRITE)
@HttpCode(201)
@Returns({{RESOURCE}}DetailSchema, { status: 201 })
async create(
  @Validated(create{{RESOURCE_CLASS}}Schema) body: Create{{RESOURCE_CLASS}}Input,   // validation owns normalization
  @Ctx() ctx: RequestContext,
) { /* … */ }
```

Decorator order: `backend/routing-and-validation.md`.

## Anti-patterns

- `z.object()` for a request body — must be `z.strictObject()`.
- `@Body()` or `@Query()` in a controller: only `@Validated`.
- Re-declaring email/password/pagination inline when a shared rule exists.
- Validating the same field differently in two routes without a documented reason.
- Type assertions (`as CreateXInput`) instead of `z.infer` exports.
- A transform or `.default()` in an update schema that fills an absent key — including defaults
  inherited through `create…Schema.body.partial()` or `.omit(…).partial()`.
- `z.flattenError(` in request-handling code — nested paths collapse to their first segment.
- `safeParse(input, { error: … })` — a per-parse map overrides the process-wide messages.

See also: [backend/routing-and-validation.md](backend/routing-and-validation.md), [standards/pagination.md](standards/pagination.md), [standards/error-handling.md](standards/error-handling.md),
[standards/openapi.md](standards/openapi.md), [examples/core-modules/README.md](examples/core-modules/README.md).

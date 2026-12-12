# OpenAPI

The spec is **generated from the Zod schemas the API actually enforces** — never
hand-written. `@asteasolutions/zod-to-openapi` walks the same schemas `validate()`
runs, so documentation cannot drift from behavior.

HARD RULE: a route without an OpenAPI registration does not exist — CI fails the build.

## Tooling

| Piece | Choice |
|---|---|
| Generator | `@asteasolutions/zod-to-openapi` v8+ (Zod v4 native — metadata via `.meta()`) |
| Spec version | OpenAPI 3.1 (`OpenApiGeneratorV31`) |
| Artifact | `openapi/openapi.json` — committed to the repo |
| Viewer | Swagger UI or Scalar mounted at `/docs` |

## Central registry

One `OpenAPIRegistry` instance lives in `src/docs/registry.ts`; every route file
imports it. Shared shapes are registered **once** in `src/docs/components.ts` as
reusable components — never re-declared per route:

```ts
// src/docs/registry.ts
import { OpenAPIRegistry } from "@asteasolutions/zod-to-openapi";
export const registry = new OpenAPIRegistry();
```

```ts
// src/docs/components.ts — envelope + error registered ONCE
import { z } from "zod";
import { registry } from "./registry.js";

export const errorResponseSchema = z
  .object({
    error: z.object({
      code: z.string().meta({ example: "NOT_FOUND" }), // UPPER_SNAKE — standards/error-handling.md
      message: z.string(),
      details: z.unknown().optional(),
    }),
  })
  .meta({ id: "ErrorResponse" });

// Security schemes: BOTH transports — dual transport is the primary auth model.
registry.registerComponent("securitySchemes", "bearerAuth", {
  type: "http", scheme: "bearer", bearerFormat: "JWT",
});
registry.registerComponent("securitySchemes", "cookieAuth", {
  type: "apiKey", in: "cookie", name: "access_token", // cookie name per security/auth.md
});
```

The success envelope (`{ data }`) and pagination meta (`standards/pagination.md`) are
registered here the same way and wrapped around each route's DTO schema.

## Registering a route

Registration is co-located with the route: small domains inline `registerPath` calls
in `<domain>.routes.ts`; larger domains split them into a `<domain>.docs.ts` sibling.
Either way the schemas passed in ARE the `validate()` schemas — imported, not copied.

```ts
// src/routes/items.docs.ts
import { registry } from "#core/docs/registry.js";
import { createItemSchema } from "#validations/items.schema.js";
import { itemResponseSchema } from "#mappers/items/item.mapper.js";

registry.registerPath({
  method: "post",
  path: "{{API_BASE}}{{API_VERSION_PREFIX}}/items",
  operationId: "items_create",
  tags: ["items"],
  summary: "Create item",
  security: [{ bearerAuth: [] }, { cookieAuth: [] }],
  request: { body: { content: { "application/json": { schema: createItemSchema.body } } } },
  responses: {
    201: { description: "Created", content: { "application/json": {
      schema: z.object({ data: itemResponseSchema }) } } },
    422: { description: "Validation failed", content: { "application/json": {
      schema: errorResponseSchema } } },
    default: { description: "Error", content: { "application/json": {
      schema: errorResponseSchema } } },
  },
});
```

Minimum documented per route: the enveloped success shape (a body-less route documents
`204`), `401`/`403` where auth applies, `422` where a body is validated, every domain
`error.code` a client branches on, and `default` → the shared `ErrorResponse`.

- Reusable response DTOs carry `.meta({ id: "PascalName" })` so they are hoisted to
  `components.schemas`; frontends alias the named type (`components["schemas"]["…"]`)
  instead of an anonymous inline shape.
- `operationId` is set explicitly as `<resource>_<action>` and never renamed casually:
  Orval (and any operationId-keyed generator) names client functions after it, so a
  rename breaks consumers like a removed path does.

## Artifact workflow

```
npm run openapi:gen        # scripts/openapi-gen.ts → openapi/openapi.json
```

```ts
// scripts/openapi-gen.ts (excerpt) — deterministic output, stable key order
const generator = new OpenApiGeneratorV31(registry.definitions);
const doc = generator.generateDocument({
  openapi: "3.1.0",
  info: { title: "{{PROJECT_NAME}} API", version: pkg.version },
  servers: [{ url: "{{API_BASE}}{{API_VERSION_PREFIX}}" }],
});
await writeFile("openapi/openapi.json", JSON.stringify(doc, null, 2) + "\n");
```

CI gate (see `../operations/ci-cd.md`):

1. `npm run openapi:gen`
2. `git diff --exit-code openapi/openapi.json` — uncommitted drift fails the build.
3. **Route coverage** — `tests/integration/openapi-coverage.test.ts` lists every mounted
   `METHOD path` (`:id` normalized to `{id}`) and fails on any one absent from
   `registry.definitions`. Express: `src/routes/v1/index.ts` mounts each feature router
   through `mountRouter(base, router)`, which records `base + layer.route.path` for every
   method in `layer.route.methods` of `router.stack`. This test, not the diff, is what
   makes the HARD RULE above machine-checked.
4. **Response coverage** — a `200`/`201` without `content` gives clients no generated
   type and leaves the dev-mode contract check
   ([standards/response-format.md](standards/response-format.md)) nothing to compare.
   This command must print nothing:
   ```bash
   node -e 'const d=require("./openapi/openapi.json");for(const[p,o]of Object.entries(d.paths))for(const[m,op]of Object.entries(o))for(const c of["200","201"])if(op.responses?.[c]&&!op.responses[c].content)console.log(c,m.toUpperCase(),p)'
   ```
5. Optional breaking-change gate: `oasdiff breaking openapi/openapi.json <head>` —
   fails on removed paths/fields or narrowed types unless the PR is explicitly
   labeled as breaking.

HARD RULE: `openapi/openapi.json` is generated output — never edit it by hand.

## Serving

| Environment | `/docs` behavior |
|---|---|
| dev / staging | open — Swagger UI/Scalar rendering the committed `openapi/openapi.json` |
| production | auth-gated (`requiredAuth` + `requireAdmin`) or fully disabled |

Serve the committed artifact, never a live regeneration — prod boot must not depend
on the docs toolchain.

## Anti-patterns

- Hand-written spec fragments or YAML files next to routes — the registry is the only source.
- Inline schema literals in `registerPath` duplicating a `validate()` schema — import it.
- `security: []` (or omitted) on a protected route — document both schemes.
- Documenting the raw entity instead of the mapper DTO (`../backend/mappers.md`).
- A JSON route documented with `z.unknown()` / `z.any()` as its response — declare the real DTO shape.
- Editing `openapi/openapi.json` to "fix" CI instead of fixing the registration.

See also: [standards/response-format.md](standards/response-format.md), [standards/error-handling.md](standards/error-handling.md),
[standards/validation.md](standards/validation.md), [standards/pagination.md](standards/pagination.md),
[backend/routing-and-validation.md](backend/routing-and-validation.md),
[operations/ci-cd.md](operations/ci-cd.md),
[development/feature-checklist.md](development/feature-checklist.md).

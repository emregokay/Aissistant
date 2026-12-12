# OpenAPI

The OpenAPI 3.1 document is GENERATED from what actually runs: Nest's route table, the Zod schema each `@Validated` parameter enforces, and the `@Returns` schema. Clients generate their types from it. A hand-written spec would drift; this one cannot drift from its inputs.

HARD RULE: a route without an OpenAPI registration does not exist: a handler without `@Returns` fails the export and the boot check.

## Pieces

| Piece | Where |
|---|---|
| Builder | `buildOpenApiDocument(app, { title, version, prefix })` in `src/core/http/openapi.ts`; schemas convert with Zod 4's `z.toJSONSchema()`; no `@nestjs/swagger` |
| Route list | `walkRoutes(app)` ([examples/core-modules/route-contract.md](examples/core-modules/route-contract.md)): the builder and the boot check read one walk |
| Input metadata | `@Validated(schema, source)`: body, query, params ([standards/validation.md](standards/validation.md)) |
| Output metadata | `@Returns(schema \| null, { status?, list?: "page" \| "cursor", description? })` from `#core/http` |
| Committed artifact | `openapi/openapi.json`, written by `npm run openapi:export` |
| Consumer | the frontend's `npm run api:types` (`openapi-typescript`) |

## What the builder derives

- Every controller method with an HTTP verb becomes an operation; the path is `{{API_BASE}}{{API_VERSION_PREFIX}}/<controller path>/<method path>`, or the route's own path when it is excluded from the prefix; `:id` → `{id}`.
- `operationId` = `<ControllerName without "Controller">_<methodName>`, never renamed casually: a client function is named after it, so a rename breaks consumers as a removed path does.
<!-- IF:auth.enabled -->
- Operations without `@Public()` get the security schemes of the transport: `cookieAuth`, `bearerAuth`, or both on a dual transport.
<!-- /IF -->
<!-- IF:auth.rbac -->
- An operation under `@RequirePermission` carries `x-permission: <key>`, so a contract test can read who may call it from the document.
<!-- IF:auth.admin_surface -->
<!-- IF:not auth.step_up_levels -->
- An operation under `@RequireReauth()` carries `x-reauth: true`, so a client knows before the first press that it must ask for the password.
<!-- /IF -->
<!-- /IF -->
<!-- /IF -->
- The success envelope (`{ data }`), the pagination meta ([standards/pagination.md](standards/pagination.md)) and `default` → the shared `ErrorResponse` are wrapped around each route's schema.

Minimum per route: the enveloped success shape (a body-less route documents `204`), `401`/`403` where auth applies, `400` where input is validated, every domain `error.code` a client branches on, and `default` → `ErrorResponse`.

Reusable response DTOs carry `.meta({ id: "PascalName" })`, so they are hoisted to `components.schemas` and clients alias the named type instead of an anonymous inline shape. A hoist that removes the meta name drops `id` only when its value is a string: one that dropped every `id` key removed the `id` field from all 44 schemas of a contract, and the first client to need a row's id found the type empty while the API still sent it.

## Artifact workflow

```bash
npm run openapi:export     # boots a fresh `api` app without listening, writes openapi/openapi.json
```

Output is deterministic, with a stable key order. It is exported from a FRESH boot: a long-running dev process may hold stale metadata.

CI gate ([operations/ci-cd.md](operations/ci-cd.md)):

1. `npm run openapi:export`, then `git diff --exit-code openapi/openapi.json`: uncommitted drift fails the build.
2. **Route coverage**: `walkRoutes(app)` lists every route; `tests/integration/openapi-coverage.test.ts` fails on any one absent from the document. This test, not the diff, is what makes the HARD RULE machine-checked.
3. **Response coverage**: a `200` or `201` without `content` gives clients no generated type: the same test fails on it.
4. Optional breaking-change gate: `oasdiff breaking openapi/openapi.json <head>` fails on removed paths or fields and narrowed types unless the merge request is labeled as breaking.

HARD RULE: `openapi/openapi.json` is generated output: never edit it by hand.

## Serving

| Environment | Behaviour |
|---|---|
| dev, staging | open: the committed `openapi/openapi.json` rendered by a viewer |
| production | behind `AuthGuard`, or fully disabled |

Serve the committed artifact, never a live regeneration: a production boot must not depend on the docs toolchain.

## Anti-patterns

- Hand-written spec fragments or YAML next to controllers: the decorators are the only source.
- A handler without `@Returns`; `@Returns(z.unknown())` on a JSON route: declare the real DTO shape.
- Documenting the raw entity instead of the mapper's DTO ([backend/mappers.md](backend/mappers.md)).
- Editing `openapi/openapi.json` to "fix" CI instead of fixing the decorator.
- Exporting from a long-running dev process.

See also: [standards/response-format.md](standards/response-format.md) · [standards/error-handling.md](standards/error-handling.md) · [standards/validation.md](standards/validation.md) · [standards/pagination.md](standards/pagination.md) · [backend/routing-and-validation.md](backend/routing-and-validation.md) · [operations/ci-cd.md](operations/ci-cd.md) · [development/feature-checklist.md](development/feature-checklist.md)

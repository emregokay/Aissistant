# Types, DTOs, and Codegen

Three layers, one direction. Data flows down; casing and shape convert exactly once.

| Layer | Lives in | Produced by | Consumed by |
|---|---|---|---|
| 1. API types (wire) | `src/lib/api/generated/` | `openapi-typescript` (CI) | mappers, `api.*` generics |
| 2. Domain / view models | `features/<domain>/types.ts` | hand-written + boundary mapper | components, query factories |
| 3. Form models | `features/<domain>/forms/*.schema.ts` | `z.infer<typeof schema>` | RHF forms |

HARD RULE: no `any` and no `as unknown as` casts to silence contract mismatches —
fix the spec, the codegen, or the mapper.
HARD RULE: components never consume wire DTOs (generated types, `snake_case` fields);
they consume view models mapped once at the boundary.

## Codegen default: openapi-typescript

Types only, zero runtime, zero bundle cost.

```jsonc
// package.json
"codegen": "openapi-typescript ./openapi.json -o src/lib/api/generated/schema.ts"
```

- HARD RULE: `src/lib/api/generated/` is read-only — never hand-edited. CI reruns
  codegen and fails on drift (`git diff --exit-code src/lib/api/generated/`).
- Extract wire types by alias, never import `components` deep in features:

```ts
// src/features/{{DOMAIN_A}}/types.ts
import type { components } from "@/lib/api/generated/schema";
export type RowDto = components["schemas"]["{{DOMAIN_A}}Row"];
export type DetailDto = components["schemas"]["{{DOMAIN_A}}Detail"];
```

- `openapi-fetch` (optional add-on): path-typed thin client over the same generated
  schema. If adopted, it is instantiated inside `src/lib/api/client.ts` only — the
  single-HTTP-layer rule of [standards/api-client.md](standards/api-client.md) stands.

## Orval variant (documented alternative)

Choose Orval when the team wants **generated TanStack Query hooks + Zod schemas**:

- Output into the same read-only `src/lib/api/generated/`, regenerated in CI.
- `mutator` option MUST point at the `request()` fn of `src/lib/api/client.ts` so
  every generated call inherits timeout/CSRF/request-id/envelope behavior.
- Generated hooks then own the query keys for those endpoints — do not hand-write a
  parallel `queryOptions()` factory for the same endpoint (one key source per endpoint).

## Envelope types (normative home for the shapes)

```ts
// src/lib/api/types.ts — the ONLY definition of these shapes
export interface Envelope<T> { data: T; meta?: Record<string, unknown> }   // wire body
export interface PaginationMeta { page: number; limit: number; total: number;
  totalPages: number; hasNext: boolean; hasPrev: boolean }
export interface Page<T> { rows: T[]; pagination: PaginationMeta }
export interface CursorPage<T> { rows: T[]; next: string | null; hasMore: boolean }

export interface ApiError {
  code: string; message: string; details?: Record<string, unknown>;
  status: number; requestId: string;
}
```

The client lifts `meta` into `Page`/`CursorPage` ([standards/api-client.md](standards/api-client.md)).
Pagination UIs read `page.pagination` and never re-derive `totalPages`.

## Branded id types

```ts
// src/lib/utils/brand.ts
export type Brand<T, B extends string> = T & { readonly __brand: B };

// features/users/types.ts — one branded id per domain entity
export type UserId = Brand<string, "UserId">;   // = string & { __brand: "UserId" }
export const asUserId = (v: string) => v as UserId;
```

- Zero runtime cost; the compiler rejects passing a `{{DOMAIN_A}}` id where a
  `{{DOMAIN_B}}` id is expected.
- Brand at the boundary only: the mapper and URL-param parsing (route loader) call
  `asUserId(...)`; deep components already receive branded ids.

## Boundary mapper (DTO → view model)

One mapper per domain — the ONLY place wire casing appears:

```ts
// src/features/{{DOMAIN_A}}/mappers.ts
import type { DetailDto } from "./types";

export function toDetail(dto: DetailDto) {
  return {
    id: asId(dto.id),                      // branded
    displayName: dto.display_name,         // snake_case dies here
    createdAt: new Date(dto.created_at),   // rich types: Date, unions, enums
    status: parseStatus(dto.status),       // unknown enum value → safe fallback + one log
  };
}
```

Applied inside the query factory (`queryFn(...).then(map)` or `select`) —
[standards/data-fetching.md](standards/data-fetching.md). Mappers are total functions: unexpected
input degrades to a safe fallback, never a render crash.

## Form models

Zod schema in `features/<domain>/forms/*.schema.ts`;
`type Values = z.infer<typeof schema>` is the form model. Submit maps
`Values → request DTO` in a reverse mapper next to the schema. Full contract:
[standards/forms-and-validation.md](standards/forms-and-validation.md).

## Zod at the boundary — only where static types end

Runtime-validate ONLY untyped/external JSON: webhooks, `postMessage`,
`localStorage` reads, third-party embeds<!-- IF:modules.realtime -->, WebSocket payloads
([standards/realtime.md](standards/realtime.md))<!-- /IF -->. Always `safeParse` +
handled failure branch — never `parse` throwing in a render path.

HARD RULE: do not runtime-validate responses already typed by codegen — the contract
is enforced by CI regeneration; per-request `z.parse` is wasted CPU on every fetch.

## Naming

- One wire suffix project-wide: `*Dto`. View models are plain nouns; form models
  `*FormValues`. Never mix `*Response`/`*Dto`/`*Payload` styles.
- `snake_case ↔ camelCase` conversion exists only inside mappers.
- URLs and UI state carry the public id (`{{PUBLIC_ID_FIELD}}`), never internal
  numeric ids.

## Anti-patterns

- Editing files under `src/lib/api/generated/`.
- `as any` / double casts to bridge API mismatches.
- The same interface re-declared in five components — lift to `features/<domain>/types.ts`.
- `snake_case` property access inside TSX.
- `schema.parse(response)` on every typed API call.
- Components importing `components["schemas"]...` directly from the generated file.
- `Envelope<` or `Paginated<` in a feature or page file — the client owns the unwrap
  ([standards/api-client.md](standards/api-client.md)).

See also: [standards/api-client.md](standards/api-client.md) ·
[standards/data-fetching.md](standards/data-fetching.md) ·
[standards/forms-and-validation.md](standards/forms-and-validation.md) ·
[standards/state-management.md](standards/state-management.md)

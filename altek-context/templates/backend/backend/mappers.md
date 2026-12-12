# Mappers

## Purpose

Mappers convert persistence/domain records into public API DTOs. Presentation concerns only (rename, omit, flatten, serialize) — never business rules.

HARD RULE: every mapper exports an explicit DTO interface (e.g. `ItemResponseDto`) next to its functions — the mapper file IS the output-DTO layer. Controllers and tests import the type from the mapper; nobody redeclares response shapes.

## Rules

1. **Expose `{{PUBLIC_ID_FIELD}}` as `id`** — the public identifier (UUID/slug) goes out as `id`; internal numeric/BigInt primary keys never leave the API.
2. **Strip secrets** — `passwordHash`, tokens, internal flags, and any PII outside the API contract are simply not mapped.
3. **Flatten relations** — reduce nested objects to the minimal public shape (e.g. `user: { id, displayName }`).
4. **Serialize non-JSON types** per [standards/api-standards.md §Wire formats](standards/api-standards.md) (`@db.Date` → `value.toISOString().slice(0, 10)`; `Prisma.Decimal` → `value.toFixed(scale)` — decimal.js `toString()` drops trailing zeros, so `1250.50` would leave as `"1250.5"`).

## Naming

| Case | Method |
|------|--------|
| Single/detail | `toResponse`, `toDetailResponse` |
| List row | `toListItem` (smaller payload, same id strategy) |
| Domain-specific | `toLoginResponse`, `toMeResponse` (auth) |

## Skeleton

```ts
// mappers/reviews/review.mapper.ts
import type { Review, User } from "@prisma/client";

type ReviewWithUser = Review & { user: Pick<User, "publicId" | "displayName"> | null };

export interface ReviewResponseDto {
  id: string;                 // = review.{{PUBLIC_ID_FIELD}}
  content: string;
  rating: number;
  createdAt: string;          // ISO 8601
  user: { id: string; displayName: string } | null;
}

export const reviewMapper = {
  toResponse(review: ReviewWithUser): ReviewResponseDto {
    return {
      id: review.{{PUBLIC_ID_FIELD}},
      content: review.content,
      rating: review.rating,
      createdAt: review.createdAt.toISOString(),
      user: review.user
        ? { id: review.user.{{PUBLIC_ID_FIELD}}, displayName: review.user.displayName }
        : null,
    };
  },

  toListItem(review: ReviewWithUser): ReviewResponseDto {
    return this.toResponse(review); // narrow further if the list payload must be smaller
  },
};
```

## Optional: co-declared Zod schema (OpenAPI reuse)

When a response shape is registered in OpenAPI, co-declare the Zod schema and derive the DTO via `z.infer` — one source, no drift ([standards/openapi.md](standards/openapi.md)):

```ts
export const reviewResponseSchema = z.object({
  id: z.uuid(), content: z.string(), rating: z.number().int(),
  createdAt: z.iso.datetime(), user: z.object({ id: z.uuid(), displayName: z.string() }).nullable(),
}).meta({ id: "ReviewResponse" });
export type ReviewResponseDto = z.infer<typeof reviewResponseSchema>;
```

## Usage in controllers (paginated envelope)

Mappers run in the **controller**; the service returns raw rows + total. The envelope is produced entirely by the `paginated()` helper ([standards/response-format.md](standards/response-format.md)):

```ts
const { rows, total, page, limit } = await this.reviews.listByItem(itemId, query, ctx);
return paginated({ data: rows.map((r) => reviewMapper.toListItem(r)), page, limit, total });
// → { data: [...], meta: { pagination: { page, limit, total, totalPages, hasNext, hasPrev } } }
```

The mapper only shapes the items inside `data[]`; it never builds the envelope.

## Service-layer mapping exceptions

By default mappers are controller-only. Cross-cutting payloads (auth login/refresh/me combining user + tokens + session) may be mapped inside the service — each case must be listed in the exceptions table in [backend/services.md](backend/services.md) before it is added.

## Integration mappers (colocated)

Mappers that translate an **external provider payload into a domain model** do not live under `mappers/`; they are colocated with the integration (e.g. `integrations/{{PROVIDER}}/{{PROVIDER}}.mapper.ts`). Their direction is reversed (provider → domain); the API response still goes through the regular `mappers/` modules.

## Resolver helper pattern

Field resolvers shared by several mappers are exported from the owning mapper and imported elsewhere, so the same field is never computed two different ways:

```ts
// mappers/items/item.mapper.ts — single source of truth
export function resolveItemImageUrl(item: { imageKey: string | null }): string | null { /* ... */ }

// mappers/search/global-search.mapper.ts
import { resolveItemImageUrl } from "#mappers/items/item.mapper.js";
```

## Testing

Mappers are pure functions — unit test edge cases (null relations, missing optional fields, BigInt/Date serialization) directly, no HTTP or DB needed ([development/testing.md](development/testing.md)).

## Anti-patterns

- `id: review.id` — leaking the internal PK instead of `{{PUBLIC_ID_FIELD}}`.
- `passwordHash`/token fields reachable in any DTO.
- Building `{ data, meta }` inside a mapper — that is `paginated()`'s job.
- A response interface declared in a controller or service file instead of imported from the mapper.

See also: [backend/services.md](backend/services.md), [backend/controllers.md](backend/controllers.md), [standards/response-format.md](standards/response-format.md), [standards/pagination.md](standards/pagination.md), [standards/openapi.md](standards/openapi.md), [development/testing.md](development/testing.md)

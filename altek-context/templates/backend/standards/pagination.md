# Pagination

Single pagination contract for every list endpoint. One shared validation rule, one
response envelope, one repository formula — never re-invent per feature.

## Query parameters

| Param | Type | Default | Constraint |
|-------|------|---------|------------|
| `page` | integer | 1 | `>= 1` |
| `limit` | integer | `{{DEFAULT_PAGE_SIZE}}` | clamped to `1..{{MAX_PAGE_SIZE}}` |

Defaults and max live in **one constants module**
(`src/constants/pagination.ts`) — never hardcoded per route.

## Shared validation rule — `zListQuery`

One reusable Zod rule (defined in `#core/validation/rules`, contract in
`standards/validation.md`) extended by every list schema:

```ts
// src/{{DOMAIN_A}}/{{DOMAIN_A}}.schema.ts
import { z } from "zod";
import { zListQuery } from "#core/validation/rules.js";

export const list{{RESOURCE_CLASS}}Schema = {
  query: zListQuery(["createdAt", "total"]).extend({
    status: z.enum(["PENDING", "SHIPPED"]).optional(),   // feature filters
  }),
};
```

`page` and `limit` are coerced integers; out-of-range `limit` is clamped, not rejected.

## Response envelope — `paginated()`

Controllers never assemble pagination JSON by hand. The helper from
`#core/http/response` produces the six-field contract (`standards/response-format.md`):

```json
{
  "data": [],
  "meta": {
    "pagination": {
      "page": 1, "limit": 20, "total": 137,
      "totalPages": 7, "hasNext": true, "hasPrev": false
    }
  }
}
```

Flow: service returns `{ rows, total }` (raw entities, no mapping) → controller maps
`rows.map(mapper.toListItem)` → `paginated()` derives `totalPages`/`hasNext`/`hasPrev`:

```ts
async list(@Validated(listOrdersSchema, "query") query: ListOrdersQuery, @Ctx() ctx: RequestContext) {
  const result = await this.orders.list(query, ctx);
  const data = result.rows.map(orderMapper.toListItem);
  return paginated({ data, page: query.page, limit: query.limit, total: result.total });
}
```

## Repository rules

- `skip = (page - 1) * limit`, `take = limit` — via the shared `buildPagination` helper
  (`backend/repositories.md`).
- `total` from a separate `count()` with the **same filter** as the list query.
- Sorting: `sortBy`/`sortOrder` come only from the `zListQuery` enum allowlist — never pass
  raw strings into ORM order clauses (`buildOrder` helper).

## Admin vs public

- Same `zListQuery` rule for both; admin lists add extra filters (status, date range, search).
- Export / bulk operations do NOT paginate — separate endpoint or background job.

## Cursor-based alternative

For infinite-scroll feeds or very large tables, cursor pagination may replace offset:

```json
{ "data": [], "meta": { "cursor": { "next": "opaque-token-or-null", "hasMore": true } } }
```

- Cursor is an opaque token (encoded sort key + id), never a raw offset.
- Do NOT mix offset and cursor on the same resource; if both models exist in the
  project, document which resources use which here.

See also: [standards/response-format.md](standards/response-format.md), [standards/validation.md](standards/validation.md),
[backend/repositories.md](backend/repositories.md),
[backend/mappers.md](backend/mappers.md).

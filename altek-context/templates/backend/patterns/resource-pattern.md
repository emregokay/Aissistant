# Resource pattern — generic CRUD from a definition

> Template note (delete on generation): emitted only when `backend.generic_crud` is true —
> see this template's `MANIFEST.md`.

A resource definition is DATA, not code. It tells the generic CRUD service and the
controller factory everything they need: which model, which fields are editable, which are
searchable, sortable or orderable, which permission guards it, what a write invalidates.
Catalog-like domains (lookups, content, registries, settings tables) use it; domains with
real business rules do not.

| Use `defineResource` | Write a service instead |
|---|---|
| rows = fields + optional translations + optional media + order + publish flag | state machines, cross-row invariants, side effects beyond cache invalidation, money or stock postings |

## Files

| File | Role |
|---|---|
| `src/core/crud/resource.ts` | `ResourceDefinition`, `defineResource`, schema builders |
| `src/core/crud/crud.service.ts` | the ONE generic implementation (list, get, create, update, remove, restore, bulk, reorder) |
| `src/core/crud/crud.controller.ts` | `createCrudController(def)` — routes + guards from the definition |
| `src/modules/<domain>/<domain>.resources.ts` | the domain's definitions + the exported array the app registers |

## Definition fields

| Field | Meaning |
|---|---|
| `key` | URL segment, kebab-case plural (`"units"`) |
| `entity`, `label` | audit entity type → actions `<entity>.create/update/delete/reorder`; noun used in messages |
| `delegate` | ORM delegate / table |
| `scopeEntity` | key into the scope column map; OMITTED means instance-wide — a decision, never an omission |
| `baseSchema` | editable fields as `z.object`; optional unless required on create |
| `translation` | `{ delegate, foreignKey, schema, slug? }` when rows are translatable |
| `mediaFields` | columns holding media ids; they also register in the media reference registry |
| `searchFields`, `sortFields`, `defaultSort` | the `q` columns, the `sortBy` allow-list ([standards/list-query-contract.md](standards/list-query-contract.md)), the default order |
| `filters` | Zod object of equality filters accepted on the list route |
| `orderable`, `softDelete` | exposes `PUT /order`; the table carries `deletedAt` |
| `uniqueBy` | columns whose conflict answers `409 DUPLICATE_KEY` |
| `permissions` | `{ read, write }` keys from the permission catalog |
| `invalidates` | cache namespaces or tags refreshed after every write |
| `prepare` | normalise values before write (derive slug, stamp `publishedAt`) — never business logic |

HARD RULE: no `.default()` in `baseSchema` — defaults live in the schema definition of the
database, so a `PATCH` that omits a field never resets it.
Hand-written update bodies: [standards/validation.md](standards/validation.md) §Absent is not empty.

## Generated routes

| Route | Permission | Result |
|---|---|---|
| `GET /<module>/<key>` | read | paginated list: common list params + `filters` |
| `GET /<module>/<key>/:id` | read | DTO |
| `POST /<module>/<key>` | write | 201 DTO |
| `PATCH /<module>/<key>/:id` | write | 200 DTO; `version` required; `409 STALE_VERSION` |
| `DELETE /<module>/<key>/:id` | write | 204 — soft delete when `softDelete`, else hard |
| `POST /<module>/<key>/:id/restore` | write | 200 DTO (soft-delete resources only) |
| `POST /<module>/<key>/bulk-delete` | write | per-id report ([standards/list-query-contract.md](standards/list-query-contract.md)) |
| `PUT /<module>/<key>/order` | write | 204 — `{ ids }`; only when `orderable` |

Routes with a sub-path (`/:id/move`, `/:id/post`) live in a hand-written controller
registered BEFORE the generic one, or the `/:id` route swallows them.

## What the generic service guarantees

- **Create** — undefined fields dropped, `prepare` applied, referenced ids must exist
  (`422 UNPROCESSABLE` with `details.missing`), one transaction with the audit row and the
  invalidation or outbox rows.
- **Update** — `updateMany({ where: { id, version } })` + `version: { increment: 1 }`; zero rows
  → 404 or `409 STALE_VERSION`. Translation writes are whole-object per locale.
- **Delete** — follows the schema's `onDelete`; a referenced row answers `409 IN_USE`
  (`assertNotReferenced`), never a cascade the caller did not see.
- **List** — scope filter in `WHERE`, soft-delete filter, equality filters, `q`, `id` tiebreaker,
  relations resolved in one query.
- **Audit stamps** — `createdAt`, `updatedAt`, `deletedAt`, `version`, `created/updated/deletedByUserId`
  written by the service; the mapper returns them as one block.

## Adding a resource

1. Model + migration (`id` uuid v7, `version Int @default(1)`, timestamps, `sortOrder`/`deletedAt`
   when needed) — [database/migrations.md](database/migrations.md).
2. `defineResource({...})` in `<domain>.resources.ts`, appended to the exported array.
3. Permission keys in the catalog ([security/rbac.md](security/rbac.md)); media columns in the
   media reference registry.
4. OpenAPI export, then the frontend regenerates its types.
5. Catalog row in the domain's doc.

## Example

```ts
export const unitResource = defineResource({
  key: "units", entity: "unit", label: "Unit", delegate: "unit",
  baseSchema: z.object({ code: zCode(16), name: zText(120), active: z.boolean().optional() }),
  searchFields: ["code", "name"], sortFields: ["code", "name", "createdAt"],
  defaultSort: { code: "asc" }, softDelete: true, uniqueBy: ["code"],
  filters: z.object({ active: z.boolean().optional() }),
  permissions: { read: PERMS.CATALOG_UNIT_READ, write: PERMS.CATALOG_UNIT_WRITE },
  invalidates: ["catalog:units"],
});
```

## Anti-patterns

- `.default(…)` in a `baseSchema`; business logic in `prepare`.
- Copying the generic service into a domain "to customise one thing" — extend the definition
  contract or write a real service.
- A media column missing from the reference registry (deletes orphan files silently).
- A resource `key` equal to a hand-written path.

See also: [backend/services.md](backend/services.md) · [standards/list-query-contract.md](standards/list-query-contract.md) ·
[database/transactions.md](database/transactions.md) · [examples/feature-example.md](examples/feature-example.md)

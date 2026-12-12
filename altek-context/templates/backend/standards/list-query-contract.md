# List query contract

Every management list speaks the same query language: one screen learned is every screen
learned, and the frontend serves every module with one table component. `page`/`limit` and
the response envelope are owned by [standards/pagination.md](standards/pagination.md); this
doc owns everything else a list accepts, and the rules that make sorting and scope safe.

## Common parameters — `zListQuery(sortFields)` in `#core/validation/rules`

| Param | Type | Default | Meaning |
|---|---|---|---|
| `page`, `limit` | — | — | [standards/pagination.md](standards/pagination.md) |
| `q` | string ≤ 200 | — | free-text search over the resource's `searchFields` |
| `sortBy` | from the allow-list | per resource | sort field |
| `sortOrder` | `asc` \| `desc` | `desc` | direction |
| `includeDeleted` | boolean | `false` | includes soft-deleted rows; the request is audited |
| `from` / `to` | ISO 8601 | — | half-open range on the resource's date field: `from` inclusive, `to` exclusive |

Each resource adds its own equality filters in its schema — `zListQuery([...]).extend({ status: z.enum([...]).optional() })` — never a `filter[...]` mini-language.

## Sorting is a security boundary

HARD RULE: `sortBy` accepts only values in the resource's `sortFields` allow-list; anything
else is `400 VALIDATION_ERROR`. A raw string reaching an `ORDER BY` lets a client sort by a
column it cannot read and leak its contents by binary search.

Sorting always ties on `id`, so rows with equal keys never repeat or vanish at a page boundary.

## Search

- `q` is split on whitespace (at most 6 words); EVERY word must match at least one searchable
  field (`AND` of per-word `OR`s). "first last" finds a person whose names live in two columns.
- Locale-aware folding (accents, case) lives in ONE helper (`buildSearch`); searched columns carry
  trigram indexes ([database/indexing-and-performance.md](database/indexing-and-performance.md)).
- A single word keeps the plain substring form; a relation field is written `relation.field`.

## Scope lives in WHERE

HARD RULE: a list restricts rows to the caller's reach inside the query — never by filtering
rows after they were fetched. A leaked row would already be counted in `total`.

An out-of-scope single record answers **404**, not 403: a 403 confirms that a record the
caller must not see exists.

## Cursor lists for ledgers

Append-only resources (ledger entries, audit rows, event logs) use the cursor envelope from
[standards/pagination.md](standards/pagination.md): `OFFSET 500000` makes the newest page the
slowest one, and a reviewer opens exactly that page. The cursor compares `(sort key, id)`.

## Soft delete in lists

`includeDeleted=1` opens the trash and writes an audit row. Live uniqueness indexes are
partial (`WHERE deleted_at IS NULL`) so a deleted record's code can be reused
([database/soft-delete-and-retention.md](database/soft-delete-and-retention.md)).

## Bulk operations

```http
POST /<module>/<resource>/bulk-delete   { "ids": ["…", "…"] }
```

```json
{ "requested": 2, "succeeded": 1, "failed": 1,
  "results": [ { "id": "…", "ok": true }, { "id": "…", "ok": false, "code": "IN_USE", "message": "…" } ] }
```

- Each id runs in its own transaction: rolling back 400 rows because of the 7th tells the
  caller nothing about rows 1–6.
- `ids` holds at most 500 entries, and there is NO `all: true` shortcut — an empty filter must
  never delete a table by accident.
- `bulk-restore` and `bulk-update` use the same shape.

## Optimistic concurrency

Update bodies carry the `version` the client read; a mismatch answers `409 STALE_VERSION`
with the current row, never a silent overwrite
([database/transactions.md](database/transactions.md)).

## Anti-patterns

- `sortBy` passed through to the ORM; a list that post-filters rows; 403 on an out-of-scope id.
- `all: true`, a per-screen filter DSL, `q` matched as one substring over concatenated columns.
- A second list helper next to `zListQuery` "because this screen is special".

See also: [standards/pagination.md](standards/pagination.md) · [standards/validation.md](standards/validation.md) ·
[backend/repositories.md](backend/repositories.md) ·
[database/soft-delete-and-retention.md](database/soft-delete-and-retention.md)
<!-- IF:auth.rbac -->
· [security/rbac.md](security/rbac.md)
<!-- /IF -->

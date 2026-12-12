# Import and export

Both are decisions on record. "Selected, matching, all" read as the same word to someone who does not count.

## Export

| Rule | Detail |
|---|---|
| Permission | Its own: reading a list does not imply exporting it |
| Scope | Written WITH A COUNT: "12 selected", "128 matching the filter", "all: 1,284". Respects scope, filters and visible columns |
| Hidden columns | Absent, not blank |
| Sensitive columns | OFF by default, absent without the permission; the dialog forgets its choices on every open |
| Delivery | A server download, never built from rendered rows: a client-built file from one page silently omits data. ≤ 5,000 rows returns the file; above returns a job |
| Label | The real format: "Excel" for `.xlsx`, never "CSV" |
| State | Disabled while the list is fetching or erroring |
| Header block | Entity, scope, filters, generated-at with timezone, requesting user |
| Audit | An export is an audit event |

CSV cells are formula-guarded and UTF-8 BOM prefixed where Excel opens them; a capped export says it is capped.

## Import

- The column mapping is keyed by column INDEX: two "Amount" columns and unheaded ones collide when keyed by header.
- Invalid rows are never skipped on their own: "Import" stays disabled with its reason until the user decides, and no code path defaults the skip flag.
- Columns that will not be imported are listed by name.
- The target scope is a non-dismissable banner on the first step and repeated in the last: the right file in the wrong warehouse is invisible afterwards.
- Changing the mapping makes the preview stale: skeleton returns, the error decision resets.
- An invalid cell carries tint, icon and reason text.
- A large import is a job with a Record; its Result page states counts and offers the skipped rows as a download.

## Anti-patterns

- `rows.map(toCsv)` in the browser.
- A column mapping keyed by header text.
- "Import" that silently drops bad rows.
- An export button with no count.

See also: [standards/table-behaviours.md](standards/table-behaviours.md) · [standards/critical-actions.md](standards/critical-actions.md) · [standards/personal-data-on-screen.md](standards/personal-data-on-screen.md)

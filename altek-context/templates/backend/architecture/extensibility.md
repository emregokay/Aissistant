# Extensibility: custom fields, field policy, profiles

> Template note (delete on generation): generate this doc when `backend.module_manifest` is true and customers add their own fields.

An unvalidated bag of JSON becomes a second schema; this is how it does not.

## Custom fields

A JSONB `ext` column on each business table belongs to the CUSTOMER only. The platform never writes there; anything the platform needs is a real column.

- The write path validates `ext` against the active definitions. An undefined key is 400: a typo such as `glnCode` beside `gln_code` otherwise splits the data silently.
- `requiredSince` makes a field mandatory without breaking older rows.
- `normalizeCustomFields` RETURNS the payload to store; a fence refuses a discarded result.
- Highly confidential values go to an encrypted side table, never `ext`.

## Filter and sort

One spelling only: `customFieldExpression()`. Mismatched expressions made the index unusable: 0.04 ms against 185 ms on 1M rows.

- Numeric cast only for number and decimal definitions.
- A raw id prefilter is capped at `EXT_PREFILTER_LIMIT` 5 000 while the ORM condition stays authoritative.
- Index jobs use `CREATE INDEX CONCURRENTLY` (B-tree plus trigram).

## Field policy

`HIDDEN`, `REQUIRED`, `READ_ONLY`, per system or company; the narrowest wins. `HIDDEN` hides from DTO, writes, reports and exports, and is reversible.

## Profiles

A sector profile is a JSON bundle: modules, definitions, policies.

- It only ADDS. It never overrides a customer's edit and never reopens a module the customer closed.
- Preview and apply run the same planning code.
- Each application is recorded with what was skipped and why.

## On screen

A definition list with an editor per field, its type and required-since date; a policy matrix per company; a profile preview listing what will be added and what will be skipped, before anything is written.

## Anti-patterns

- The platform writing a key into `ext`.
- A filter that casts differently from its index.
- A profile that overwrites.
- `ext` carrying a national id.

See also: [architecture/module-manifest.md](architecture/module-manifest.md) · [database/indexing-and-performance.md](database/indexing-and-performance.md)

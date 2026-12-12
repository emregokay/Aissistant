# Resource screens — one list page and one editor, driven by data

> Template note (delete on generation): emitted only when `frontend.generic_resources` is
> true — see this template's `MANIFEST.md`.

Catalog-like content (lookups, content items, registry rows) is edited by ONE list page and
ONE editor. Each resource is a `ResourceConfig` in `src/features/<area>/resources.ts` that
mirrors the backend's resource definition (`patterns/resource-pattern.md` in the backend
context).

HARD RULE: a new resource is one config entry appended to `RESOURCES` (+ a nav entry) —
never a new page. It mirrors the backend definition exactly: field names, required fields,
max lengths, list limits, number bounds, enum values, nullability, `translatable`,
`orderable`, the permission pair and what a delete takes with it (`deleteImpact`).

Which screens the config drives: lists always; an editor only for CMS-shaped content. A business record with dependent fields, relation pickers or money keeps a hand-written editor inside shared chrome: in one product the generic editor never got a consumer in ten resources. Pin the list config to the OpenAPI document with a contract test ([development/contract-tests.md](development/contract-tests.md)). Editor UX: [standards/content-editor.md](standards/content-editor.md).

## When NOT to use it

A screen with real business rules — state transitions, cross-record invariants, multi-step
flows, money — is a hand-written page of its type ([standards/page-types.md](standards/page-types.md)).
Bending the generic editor to carry one special case costs more than the page.

## `ResourceConfig`

| Field | Meaning |
|---|---|
| `key`, `label`, `singular`, `description?` | URL segment = API path; plural and singular nouns; one-line help |
| `permissions` | `{ read, write }` checked by the list and the editor |
| `translatable`, `orderable?` | per-locale field groups exist; reorder mode + `PUT /order` exist |
| `base`, `translation?` | `FieldGroup[]` (`title`, `description?`, `fields: FieldDef[]`); a group titled "Publishing" renders in the editor's aside |
| `title`, `subtitle?`, `thumbnail?` | how a record is named and pictured in lists, titles and relation pickers |
| `columns`, `filters?` | extra list columns (`kind`: text · badge · boolean · date · number) and quick filters |
| `defaults?`, `canDelete?` | new-record values; per-record delete guard |
| `deleteImpact?` | what else a delete removes or orphans — appended to both delete confirmations |

## `FieldDef`

`name`, `label`, `kind`, `required?`, `help?`, `placeholder?`, `options?`, `relation?: { resource, nullable? }`,
`span?`, `max?`, `min?`, `maxValue?`, `rows?`, `maxItems?`, `itemMax?` — plus four keys for
dependent fields, applied by the editor before render:

| Key | Effect |
|---|---|
| `showIf(base)` | hidden while false; a hidden field is not validated (`required` = "required when shown") and keeps its value |
| `choices(base)` | a `text` field becomes a pick list while it returns options; a stored value not on it shows as "… (not in list)" |
| `resets` | changing this field empties the listed ones (a link's type → its target) |
| `readOnly` | shown locked (a key the site finds the record by) |

## Field kinds (the control each maps to)

| Kind | Control | Draft → request value |
|---|---|---|
| `text` `textarea` `url` `email` | the kit's text fields | trimmed; `""` → `null` unless required |
| `slug` | text field, lower-case, spaces → `-` | `""` = "generate from the name" |
| `richtext` | rich text field, lazy-loaded | HTML string |
| `number` / `decimal` | numeric field with bounds shown / text with decimal input mode | number or `null` / decimal STRING |
| `boolean` | switch | `true` / `false` |
| `select` | select; clearable only with a placeholder | enum value or `null` |
| `relation` | combobox over `useRecordOptions(resource)` (first 100, filtered in the browser) | id or `null` |
| `media` | media field + picker | media id or `null` |
| `date` / `datetime` | date fields | `YYYY-MM-DD` / ISO instant |
| `list` | repeatable rows, `maxItems` × `itemMax` | trimmed strings, empties dropped |

A new kind is added to the control switch ONCE; a resource never renders its own control.

## Draft ↔ body

`draftFromRecord` turns an API record into input-ready `{ base, translations }`;
`bodyFromDraft` turns the draft back into the request body following the table above, sends
only changed fields on `PATCH`, and always carries `version` (`409 STALE_VERSION` → the
editor shows the conflict and reloads on request). Translation groups are sent whole per
locale — an omitted optional text becomes `null`.

## List and editor behaviour

- List: the ONE DataTable ([standards/data-table-standard.md](standards/data-table-standard.md)),
  `q` server-side, quick filters from `filters`, reorder mode when `orderable` (drag, then one
  `PUT /order`), row actions from `permissions.write`.
- Editor: opens as the surface [standards/crud-surfaces.md](standards/crud-surfaces.md) decides
  for the resource's field count; validation mirrors the backend limits so the first error
  arrives before the request; server errors bind to fields.
- Delete: a confirm dialog that names `deleteImpact`; a typed-name gate when the impact
  removes other records.

## Mirroring rules

- Every limit in the backend definition appears here with the same value; a deliberate gap
  is recorded in this doc with its reason.
- Backend definition changed → `resources.ts` changed in the same task
  ([MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md)).
- A contract test loads the OpenAPI document and asserts field names and required flags per
  resource against the config.

## Anti-patterns

- A hand-written page for a resource that fits the config.
- A control rendered inside a resource definition; a field kind added by copying the switch.
- Limits typed from memory instead of the backend definition.
- Sending the whole record on `PATCH`; omitting `version`.

See also: [standards/crud-surfaces.md](standards/crud-surfaces.md) ·
[standards/forms-and-validation.md](standards/forms-and-validation.md) ·
[standards/data-table-standard.md](standards/data-table-standard.md) ·
[standards/types-dtos-and-codegen.md](standards/types-dtos-and-codegen.md)

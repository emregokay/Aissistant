# Content editor

> Template note (delete on generation): generate this doc when `frontend.cms` is true.

One list and one editor served twenty content types in a live product: a new type is one config entry mirrored from the backend definition.

## Which screens are config-driven

| Shape of the data | Screen |
|---|---|
| CMS content: fixed field kinds, translations, no dependent logic | Config-driven list AND editor |
| Business record: dependent fields, relation pickers, money | Config-driven LIST, hand-written editor: `showIf`, `choices` and `resets` cost more than code |

Two form systems, chosen by that shape. Fields known at build time use React Hook Form. Fields described by a registry use one draft object `{ base, translations }` in component state, converted by `draftFromRecord` and `bodyFromDraft`, checked by `validateDraft` whose error keys equal the API's dotted paths. No third system.

## List

Title column: thumbnail, title as a real link, subtitle. Badge tones for publish state. A language chip per content locale. Relative "changed" time with the absolute value in `title`. Row menu: Edit, Publish/Unpublish (one PATCH with `version`), View on site, Delete (the confirmation appends `deleteImpact`).

Reorder is a MODE: "Sort", hidden inside the mode, opens a panel with its own Cancel and "Save order"; focus moves into it and back; saved as one request with every loaded id.

## Editor

- Base groups as cards; a publishing group and a one-line record note in the aside from `xl`.
- A sticky opaque save bar with `aria-live="polite"` status: "Unsaved changes", "All changes saved", "New record". Cancel shows only when dirty. Save may disable while clean, because the status text says why.
- ⌘S / Ctrl+S saves, for writers only.
- Local `validateDraft` before the round trip, with one info toast. Server errors land on fields, tabs and blocks.
- Read-only roles see locked fields and no save bar.
- Create does not seed a cache entry: navigate to the new id and fetch.
- A record with publish preconditions shows them in a side-column checklist read off the draft, each row a tick or a link to the tab that holds it, with the same keys the API answers in `details.unmet`. A refusal lists EVERY unmet rule at once with its subject named: one walk took 3 refusals, one rule each, for a minimal product. Publish lives only in the editor, whose checks it can show; a list row may unpublish, never publish.

## Mirroring rules

- An API field that is optional but not nullable is `required` in the config: a clearable control would send `null` and get 400.
- A `list` field declares the API's `maxItems × itemMax`; `errorAt` shows `details.3` under row 4.
- Any cascade or orphan relation is named in `deleteImpact`.
- The request body holds ONLY config field names: strict API schemas reject read-only outputs.
- A deliberate gap is recorded with its reason, and the omitted field is never sent.
- A contract-check script replays every config against a local API: it catches mirror drift `tsc` cannot.

## Registries

Key-value settings mirror the backend registry: one section is one versioned save `{ value, version }`; empty URLs and tracking ids go as `null`.

A landing-page composer lists sections in site order (drag with keyboard and handle, saved as ONE request, `sortOrder` 10, 20, …), a visibility switch per section, a drawer with per-locale copy plus shared settings. Every copy field is optional, and its help text states what the site shows when it is empty.

A section card shows what the visitor sees: it previews the stored heading and text as the site prints them (two lines each) and its picture, counts its child lists ("4 steps · 1 hidden") with a Manage link, and, where the API holds defaults, carries a "default text" badge while `version` is 0. A hidden card steps its text one ink down, never an opacity on words: 60 % opacity on muted ink measured 2.7:1. An owner could not read grey rows that only named the block.

Per-device sections are the same drawer under `?device=mobile`, drawing only the API's `mobileFields`: an emptied field follows desktop and never hides, a save sends only what differs, and a badge says which of order, visibility and content differs.

## Blocks

- The block union is mirrored one-to-one from the backend schema. At most 60 blocks; new ids `crypto.randomUUID()`.
- Each block is a collapsible card with a one-line summary, all open when there are 3 or fewer; drag handle, up and down buttons, a menu (duplicate, delete).
- Server errors arrive as `<index>.<field>` and mark the card even when collapsed.
- A retired type is hidden from the add menu but kept in the registry so stored content opens, under a warning banner.
- Rows without stable identity take React keys from `useRowKeys(length)`: index keys lose focus when a row above moves.

## Rich text

A link field mirrors the API's grammar for editor-typed links, pinned by a contract test. The toolbar offers only what the API sanitiser keeps: a button whose output is stripped on save is a lie. An empty document is `""`, not `<p></p>`. Rich text is stored by the server's sanitiser rules, and a site-path link is resolved against the site origin and refused on a backslash or control character.

## Anti-patterns

- A generic `FieldDef` editor forced onto a record with dependent fields.
- `key={index}` in a repeater.
- A publish toggle with no `version`.
- A toolbar with a heading level the sanitiser strips.

See also: [standards/resource-screens.md](standards/resource-screens.md) · [standards/content-languages.md](standards/content-languages.md) · [standards/media-library.md](standards/media-library.md) · [standards/versioned-writes.md](standards/versioned-writes.md)

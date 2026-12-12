# Content languages

> Template note (delete on generation): generate this doc when `frontend.cms` is true and content is translated.

This is the part of a CMS panel that is hardest to get right: a draft across six languages is expensive to lose.

## The list

The content-language list comes from the API: code, name, native name, direction, enabled, default, order. Default first. Record names in lists, titles, toasts, confirmations and relation options use the default language, never a literal locale; state seeded from it waits for the language list.

## The editor

| Rule | Detail |
|---|---|
| Tabs | One per language (`?lang=`, replace; default omitted), labelled "· missing" and "(disabled)", with an error count per tab. Switching tabs never trips the unsaved guard |
| Default language | Its translation is required on every save, even if the API checks only on create |
| Missing language | A dashed panel with "Copy from default language" and "Start empty" |
| Removing | A present non-default language can be removed; the confirmation states the consequence (texts deleted on save, page leaves the site in that language); sent as `null`; never for the default |
| RTL | Every text input of an RTL language gets `dir="rtl"`: text, textarea, rich text, lists, blocks. Slugs, URLs and e-mails stay LTR. A non-Latin slug gets a hint to write the address in Latin letters |
| Update | Sends every base field (a slug travels with its title) but ONLY the languages that changed; translation objects are whole; blank optional text is `null` |
| After a failed save | The first error opens its language tab and focuses the first `[aria-invalid="true"]` |

State the public fallback chain where editors see it: a missing translation falls back to the fallback language, not the default.

## Lists

A per-record chip row: present is brand-soft, missing is struck through.

## UI message overrides

When the public site ships its own UI copy, the panel offers an override editor per language, so native speakers fix site copy without a release.

- Shipped text beside the override, with the English reference under non-English.
- Search over key, shipped and override with locale-aware lowercasing; a namespace select; a "changed only" toggle (`aria-pressed`, stays secondary); 60 rows at a time; per-row revert.
- Save sends only changed keys: a value empty or equal to the shipped text is `null`, removing the override.
- `{token}` placeholders of the shipped text must remain; a missing one is flagged on the field.
- A new namespace needs a human label. The toast reports counts: updated, reverted.

## Anti-patterns

- `record.translations.tr.title` in a list.
- A language switch that discards unsaved text.
- Re-sending all languages on every save.
- A slug in `dir="rtl"`.

See also: [standards/content-editor.md](standards/content-editor.md) · [standards/i18n.md](standards/i18n.md) · [standards/resource-screens.md](standards/resource-screens.md)

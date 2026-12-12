# Media library

> Template note (delete on generation): generate this doc when `frontend.cms` is true.

Shared by every content type, and rebuilt by hand when the kit lacks it.

## Upload queue

One XHR per file with real progress; a `processing` state after 100 % until the server has stored and resized it; cancel (`AbortController`), retry (the `File` is kept), remove. The accept list mirrors the API. At most 20 files per selection. Multipart fields go BEFORE the file part.

## Picker

A 720 px modal browses one kind. Search via `useDeferredValue`. 24 items plus "Show more" up to 100: growth is explicit, no infinite scroll. Upload inside the modal pre-selects the new file; double-click selects and closes.

## Field

The media field shows the preview from the record's resolved media, else by id. Actions: Select, Replace, Remove.

## Detail

- Focal point: the preview is the control. Click sets it; arrow keys move 0.02, Shift 0.1; read-only without a handler. Three crop previews (phone 40×86, square 72×72, wide 128×72) and "Center".
- Alt text per locale.
- A usages list. Deleting a used file is refused (`IN_USE` with `{ count, liveCount, trashedCount }`), and the dialog warns. With `liveCount` 0 it says only trashed records hold the file and offers an explicit "detach and delete" (`?detachTrashed=true`), never an automatic release, since a trashed record can be restored: a soft-deleted record once left 4 files undeletable with no way out.
- A quota gauge, amber from 80 %, when the install has a quota.

## Sensitive files

Patient or personal uploads are not media: they stay private and follow [standards/personal-data-on-screen.md](standards/personal-data-on-screen.md).

## Anti-patterns

- An unbounded grid.
- An image with no alt field in a multi-language site.
- A delete that breaks a live page silently.

See also: [standards/content-editor.md](standards/content-editor.md) · [standards/widget-catalog.md](standards/widget-catalog.md)

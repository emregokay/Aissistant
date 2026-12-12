# Trash and restore

Destructive actions stay recoverable without an undo toast, and content never disappears into nowhere.

## Order of shipping

Ship in this order: (1) trash, archive and history views the user can open, (2) the legal-hold or exemption model, (3) the nightly purge, (4) default-on. Switching on auto-purge before the trash views existed would have made archived notes and deleted folders vanish unseen. Purge windows are settings, never silent.

## The view

Soft-delete resources carry a view switch bound to `?includeDeleted=1`.

- It is a view switch, not a filter: no chip, untouched by clear-all, and turning it drops `page`.
- It renders only with the resource's write permission, as a compact switch with its sentence in a tooltip.
- A deleted row reads "Deleted" beside its name and has no Record link, since its read answers 404.
- A "Restore" row action has a dialog saying the row alone comes back, and why a restore may be refused: parent deleted, a twin exists. Restore lives on the trash row only.
- The delete dialog counts the cascade first: "14 records go to trash".
- Reading the trash is itself audited server-side where the data asks for it, and the tooltip says so.

A view switch for active, archived and trash sits above the bar as a segmented control, and `isNarrowed()` decides no-results against no-data.

## Personal content

File names of personal content are personal data: admin lists mask them, and a support session sees none of it.

## Anti-patterns

- A delete that removes the row from every list with no way to see it.
- "Can be restored" with no restore screen.
- Restore offered on a row whose parent is gone, failing with a generic error.

See also: [standards/critical-actions.md](standards/critical-actions.md) · [standards/table-behaviours.md](standards/table-behaviours.md) · [standards/filters-and-search.md](standards/filters-and-search.md)

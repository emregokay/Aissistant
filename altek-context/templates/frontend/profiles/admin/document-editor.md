# Document editor

> Template note (delete on generation): generate this doc when `frontend.document_editor` is true.

Long free text written in the panel (notes, knowledge base), or documents and mail generated from templates. Each rule closed a lost-text or double-write path.

## Long text

1. A save is a person's act: a button and Cmd/Ctrl+S anywhere on the page, never a timer, a blur or a route change. Each save is a kept version; a size limit is repeated in the bar from 80 %. (A product that wants autosave follows [standards/versioned-writes.md](standards/versioned-writes.md) §Autosave instead; pick one and record it.)
2. The editor is NOT a `<form>`: Enter in a table cell must never save. Fields live in the form library, the document in one state hook beside it.
3. PATCH sends what moved against the version read. Nothing moved: nothing is sent, and the person is told.
4. Every failure keeps the text, and no field locks while saving. A refusal of the words (a 400) never offers "retry".
5. NOTHING typed is stored in the browser where the text may be sensitive; the leave guard says so plainly.
6. A stale version opens a conflict dialog: who wrote what, "open the new version in a new tab", "overwrite". It never merges and never drops.
7. The bar is sticky at the TOP: a phone's format bar takes the bottom.
8. A first save keeps the same component mounted across `/new` → `/:id/edit`, so caret, undo history and scroll stay.
9. An empty title takes the first line of the text.
10. Image and attachment actions are absent, not disabled, until the files slice.
11. A class or visibility change says who reads the note afterwards, in one sentence under the field, BEFORE the save.
12. Append-only ledgers: no control suggests an edit or delete, not even disabled.

A mutation whose body may carry sensitive words is `gcTime: 0`: the default 5-minute mutation cache kept a sealed note's text after the page said it was gone.

## Templates

A published document is evidence: a re-rendered old document destroys the record of what was actually sent.

HARD RULE: editing a template creates a new VERSION that applies only to documents created afterwards. A draft document resolves bound fields LIVE; a published one reads its frozen snapshot, and the screen says in words which one the reader sees.

- "Restore this version" creates a NEW version from old content.
- A template that has produced documents has no delete action: it is archived, and its documents keep working.
- The publish confirmation states the rule as a sentence.
- Rich text is a typed runs array, never an HTML string: diffable, no sanitising, no Word-paste font stack.
- A retired clause is visible but not insertable. Inserting a clause writes its ID, not only its text.
- Mail recipients are RULES ("customer contact", "Role: Finance"); a literal address is warned about in place.
- Preview a mail at desktop width, about 360 px AND plain text.
- Ship no PDF library in the preview: the archived file is the server's.

## Anti-patterns

- Autosave that also writes a version per keystroke.
- A `<form onSubmit>` around a table editor.
- A draft in `localStorage` for a sealed note.
- Regenerating an old document from today's template.

See also: [standards/versioned-writes.md](standards/versioned-writes.md) · [standards/widget-catalog.md](standards/widget-catalog.md) · [standards/critical-actions.md](standards/critical-actions.md)

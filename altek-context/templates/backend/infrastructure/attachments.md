# Attachments

Many files on one record. Ten subjects once let a mere reader attach and retire files, so every subject now decides both directions.

| Way | For | Table |
|---|---|---|
| **Generic link** | Ordinary attachments on any registered entity (`entity_type`, `entity_id`, `purpose`) | `file_links` |
| **Explicit FK** | Documents whose classification demands a typed relation (personal, medical, legal) | The domain's own table |

- A reference registry (`FILE_REFERENCES`: table + column pairs, plus JSON columns that may hold file ids) blocks deletion while a file is in use, and is the only place the question "where is this file used" is answered.
- Every file carries a classification. Downloads of the higher classes write a sensitive-access row; quotas are per owner (`quota_group`) and counted by purpose. A quota total is an indexed sum, never a counter column.
- Unlinking an attachment needs a reason when the record is posted or approved.
- A generic link caps a file's classification at `CONFIDENTIAL`. Special-category files stay behind an explicit FK, and a domain asks whether a file is FILED as special, not what the file's own column says.

## A file id is not a grant

HARD RULE: linking a file to a record, and accepting any request-body field that names a file id, requires `uploaded_by_user_id = actor` on top of the `status=READY` rule; otherwise 404. Without this, a colleague's file id copied from a URL links into one's own record and downloads through it.

- One helper (`assertLinkableFile(file, actor)`) enforces it. A server flow that already proved access on its own table passes `{ trusted: true }` explicitly; nothing else skips the check.
- One `assertFileUsable(file)` turns scan state into an answer for every consumer.
- Download reach: the uploader, OR at least one live `file_links` row whose subject the caller can see; otherwise 404.
- Reach is checked BEFORE the type, size and classification filters, so a refusal never reveals a file's MIME type or size ([security/http-security.md](security/http-security.md) §404 vs 403).

## Subject reach, decided for read AND write

HARD RULE: every linkable subject answers BOTH paths with one of: a scope entity, an owner column, a module hook, or an explicit `instanceWide: "read"` with a stated reason. An undecided path fails the boot, and answers 500 at runtime from the subject TYPE before any row is read.

- The read key never decides a write: writes ask the owning module's WRITE key through a `writable` hook.
- A subject created in the same transaction links through the caller's handle.
- Required evidence (`requiredWhen`) is checked by the owning service at the named transition.

## Anti-patterns

- A body file id that reaches `file_links` or a domain column without `assertLinkableFile`.
- A read permission deciding who may retire a file.
- A domain check on `SPECIAL` against the file's own column.
- A subject type registered with no reach.

See also: [infrastructure/file-storage.md](infrastructure/file-storage.md) · [backend/services.md](backend/services.md)

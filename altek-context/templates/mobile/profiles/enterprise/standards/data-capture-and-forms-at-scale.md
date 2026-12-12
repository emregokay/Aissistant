# Data Capture and Forms at Scale

Inspection, order-entry and survey forms are long, interrupted, filled in with gloves on and submitted from places with no signal. This doc ADDS enterprise capture rules on top of [standards/forms-and-validation.md](standards/forms-and-validation.md) (state ownership, validation timing, submit contract, drafts): sectioned forms, autosave, the attachment queue, capture devices, server-authoritative validation and audit fields.

## Sectioned long forms

A form with more than one topic or more than 10 fields is a `SectionedForm`: one core `XxxFormState` whose `sections` list drives a stepper.

| Rule | Value |
|---|---|
| Section size | one topic per section; ≤ 7 fields visible per section; a section taller than one screen at text scale 2.0 is split |
| Navigation | stepper header with per-section status (empty · in progress · complete · has errors); free jumping between sections; a section whose fields depend on another section's value is not built (core dependent-field rule), never disabled |
| Progress | "Section 2 of 5 · 60 % of required fields" computed from state, not from scroll |
| Required summary | before submit, "Missing: 3 required fields" with links; tapping opens the section and runs the core `revealFirstIssue` |
| Capture returns | photo, signature and scan actions return to the same section and field with focus restored |
| Keyboard | `textInputAction: .next` inside a section, `.done` on its last field; hardware Enter submits only on the review section |

```dart
// lib/features/{{RESOURCE}}/presentation/models/form_section.dart
final class FormSection {
  const FormSection({required this.id, required this.titleKey, required this.fieldIds});
  final String id, titleKey; final List<String> fieldIds;
}
enum SectionStatus { empty, inProgress, complete, hasErrors }

extension SectionProgress on {{RESOURCE_CLASS}}FormState {
  SectionStatus statusOf(FormSection s) => switch ((touchedAny(s.fieldIds), issueCount(s.fieldIds), requiredComplete(s.fieldIds))) {
    (false, _, _) => .empty,
    (_, > 0, _) => .hasErrors,
    (_, _, true) => .complete,
    _ => .inProgress,
  };
}
```

HARD RULE: a sectioned form has exactly one `XxxFormState` and one view model; per-section controllers, `Form` keys or widgets holding field values are forbidden.

## Autosave drafts

Long forms are autosave-mode (core: a form is explicit-submit or autosave, never both).

| Item | Rule |
|---|---|
| Trigger | every field change debounced 500 ms, plus on `hidden`/`paused` and on section change |
| Store | Drift `drafts` table `(formId, entityId?, tenantId, json, updatedAt, schemaVersion)` — not `PrefsStore`: long drafts exceed 1 KB and need queries |
| Restore | on open, a draft newer than the entity's `updatedAt` is restored silently with "Draft restored · Discard"; an older one is deleted |
| Schema | `schemaVersion` of the form; an older draft is migrated by `DraftMigrator` or discarded with a one-line notice |
| Lifetime | 30 d; deleted on successful submit; user-scoped, wiped on logout |
| Secrets | never in a draft (core rule) |

<!-- IF:mobile.offline=offline-first -->
Submitting a draft creates the entity locally and enqueues it; from then on it is a `pending` entity, not a draft — [standards/offline-first-sync.md](standards/offline-first-sync.md).
<!-- /IF -->

HARD RULE: a long form persists a draft on every change (≤ 500 ms debounce); an interrupted user loses at most the last keystroke.

## Attachment upload queue

| `attachments` column | Meaning |
|---|---|
| `id` UUID v7 · `parentEntity` · `parentId` · `fieldId` | where it belongs |
| `localPath` · `sha256` · `mime` · `bytes` · `width` · `height` | file facts; the row never holds the bytes |
| `status` `textEnum<AttachmentStatus>`: `captured` · `uploading` · `uploaded` · `failed` | UI marker |
| `remoteId` · `attempts` · `lastError` · `createdAt` · `uploadedAt` | upload bookkeeping |

- Capture pipeline: pick or capture → downscale to ≤ 1920 px, JPEG quality 80 (image_picker 1.2.3 (2026) `maxWidth`/`maxHeight`/`imageQuality`, `requestFullMetadata: false` strips GPS) → write `getApplicationSupportDirectory()/attachments/<id>.jpg` → SHA-256 → insert row `captured`; hashing and resizing of files > 1 MB run in `Isolate.run`.
- `AttachmentUploader` (`lib/core/sync/attachment_uploader.dart`, separate from the outbox; concurrency 2; "Upload on Wi-Fi only" switch in Settings) sends `PUT {{API_VERSION_PREFIX}}/attachments/<id>` with `Content-SHA256`; resumable chunks above 10 MB. The parent record's outbox op lists attachment ids and is deferred (`nextAttemptAt` bumped 30 s) until they are `uploaded`.
- Per-form limits `maxAttachments` (default 20) and `maxBytes` (default 50 MB) show an inline error when exceeded — never a silent drop.
- Thumbnails render through `AppImage.file` with `cacheWidth` ([standards/images-and-assets.md](standards/images-and-assets.md)); a list never decodes the full file.

HARD RULE: attachment bytes live on disk under the app support directory; a BLOB column > 1 MB, a `Uint8List` in form state or base64 inside an outbox payload is forbidden.

<!-- IF:mobile.device.camera -->
## Photos and signatures

| Capture | Rule |
|---|---|
| Photo | `image_picker` camera source by default; the `camera` plugin only when an overlay or annotation is required; a required photo field shows its count "2 / 3" |
| Signature | `SignaturePad` (`CustomPainter`, stroke 3 dp, ≥ 20 points to count as signed) → PNG via `toImage` at 2× → attachment with `fieldId: 'signature'`; "Clear" and "Done" ≥ 48 dp; the signer's name is a separate text field |
| Permission | prime → request on the field's tap — [standards/platform-integration.md](standards/platform-integration.md) |
<!-- /IF -->
<!-- IF:mobile.device.scanner -->
## Barcode and QR scanning

- mobile_scanner 7.4.2 (2026) inside a full-screen `ScanScreen` pushed from the field; it returns `ScanResult(format, value)` to the SAME field and section, validates against the field's format allow-list, ignores a repeat of the same value within 1.5 s and offers manual entry after 10 s without a hit.
- Hardware scanners (keyboard wedge) type into the focused field and fire `onSubmitted`, which runs the same validation path — no scanner-specific code in features.
<!-- /IF -->

## Validation: client and server

| Layer | Role |
|---|---|
| Client (core timing) | format, required, ranges, dependent-field rules — instant and offline |
| Server | authoritative: uniqueness, business rules, cross-record checks; `422` → `ValidationFailure.fields` mapped by the core rule and the section holding the first issue opens |
| Offline submit | client validation must pass before enqueue; a later server rejection marks the entity `failed` with field errors shown on reopen; saving re-queues it |

HARD RULE: the server validates every submitted record regardless of client validation; a client rule is never the only check for a business invariant (uniqueness, totals, authorisation).

## Audit fields

| Field | Set by | Notes |
|---|---|---|
| `createdAt` · `createdBy` · `updatedAt` · `updatedBy` | server; device values accepted only as `clientCreatedAt` / `clientUpdatedAt` | opaque user id, never email |
| `capturedAt` · `deviceId` · `appVersion` | data layer at local write time (`AuditStamp.apply` in the repository) | never typed by the user, never editable |
| `submittedAt` · `syncedAt` | server on receipt; engine on `2xx` | separates field time from server time |
<!-- IF:mobile.device.location -->
| `capturedLocation` (lat, lng, accuracy m) | data layer, only when the form declares `requiresLocation` and permission is granted | never read from EXIF |
<!-- /IF -->

HARD RULE: audit fields are stamped in the repository through `AuditStamp.apply`, never in a widget or form state; a form field bound to `createdBy` or `capturedAt` is a defect.

## Tests

- `{{RESOURCE}}_form_notifier_test.dart`: section status matrix, draft written after 500 ms, draft restored over an older entity, server `422` opens the right section.
- Widget: stepper header golden at text scale 1.0 and 2.0; attachment field with 3 statuses.
- Patrol: capture photo → kill app → reopen → draft and attachment row present.

## Anti-patterns

- `TextEditingController` per section held in a `StatefulWidget`; a `GlobalKey<FormState>` per step.
- `Timer(` autosave in a widget; a draft saved to `PrefsStore` for a sectioned form.
- `Uint8List` photo bytes in form state; `base64Encode(` inside an outbox payload; a BLOB column for images.
- A barcode scan that pops to the form root instead of the originating field.
- Uniqueness or total checks implemented only in `validators.dart`.
- `createdBy: currentUser.email` set in a screen.

See also: [standards/forms-and-validation.md](standards/forms-and-validation.md) · [standards/local-storage-and-offline.md](standards/local-storage-and-offline.md) · [standards/platform-integration.md](standards/platform-integration.md) · [standards/images-and-assets.md](standards/images-and-assets.md) · [examples/form-screen.md](examples/form-screen.md)
<!-- IF:mobile.offline=offline-first -->
· [standards/offline-first-sync.md](standards/offline-first-sync.md)
<!-- /IF -->

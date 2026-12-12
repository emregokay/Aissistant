# File Storage & Uploads

Two upload paths. Declared size decides — never mix them within one feature.

| | Path A — through the API | Path B — presigned direct-to-storage |
|---|---|---|
| File size | ≤ 5 MB | > 5 MB (video, archives, raw media) |
| Transport | multipart → API → storage | client PUT → S3-compatible bucket |
| Verification | inline, before persist | async, after upload completes |
| Use for | avatars, images, small documents | video, exports, bulk imports |

HARD RULE: files > 5 MB never stream through the API process — presigned direct upload only.

## Path A — small files through the API

### `@fastify/multipart` (buffered in memory)

```ts
// src/main.ts: registered once, limits fixed here
await app.register(multipart, { limits: { fileSize: 5 * 1024 * 1024, files: 1, fields: 20, parts: 30 } });
// A controller takes the part through one decorator, @MultipartFile(), never @Req(); toBuffer(), never disk temp files.
// Guards run first; the handler then verifies and runs the pipeline.
```

| Limit | Value | Why |
|---|---|---|
| `fileSize` | 5 MB | Path A ceiling |
| `files` | 1 (raise per endpoint for galleries) | one intent per request |
| `fields` | 20 | multipart field-flood guard |
| `parts` | 30 | parser abuse guard |

Uploads get their own rate-limit tier (`@RateLimit("upload")`, e.g. 10/min per user) — [security/rate-limit.md](security/rate-limit.md).

### Content verification — three signals must agree

```ts
import { fileTypeFromBuffer } from "file-type";
import { Errors } from "#core/errors/index.js";

const IMAGE_POLICY = {
  mimes: ["image/jpeg", "image/png", "image/webp"],
  exts: ["jpg", "jpeg", "png", "webp"],
} as const;

export async function verifyFile(file: { buffer: Buffer; originalname: string }, policy: FilePolicy) {
  const detected = await fileTypeFromBuffer(file.buffer);            // magic bytes
  const claimedExt = file.originalname.split(".").pop()?.toLowerCase() ?? "";
  const ok = detected
    && policy.mimes.includes(detected.mime)      // real content type on allowlist
    && policy.exts.includes(detected.ext)        // real extension on allowlist
    && policy.exts.includes(claimedExt)          // claimed extension agrees
    && policy.mimes.includes(file.mimetype);     // declared MIME agrees
  if (!ok) throw Errors.badRequest("Unsupported file type", { detected: detected?.mime, claimedExt });
  return detected;
}
```

HARD RULE: declared MIME, filename extension, AND magic bytes (`file-type`) must ALL
agree with the allowlist. Any disagreement → reject. Allowlist, never denylist.

SVG stays out of `IMAGE_POLICY`: it is executable markup. Admitting it needs its own policy plus an allow-list
sanitiser (no `<script>`, `foreignObject` or `on*` attributes; only `#fragment` hrefs); the sanitised file is stored.

### Image pipeline (sharp)

Every accepted image is **re-encoded** — the original client buffer is never stored:

```ts
import sharp from "sharp";

const base = sharp(file.buffer, { failOn: "error" }).rotate(); // apply EXIF orientation, then strip
const variants = {
  full:  await base.clone().webp({ quality: 82 }).toBuffer(),  // re-encode strips EXIF/GPS
  md:    await base.clone().resize(800, 800, { fit: "inside", withoutEnlargement: true }).webp().toBuffer(),
  thumb: await base.clone().resize(200, 200, { fit: "cover" }).webp().toBuffer(),
};
```

Re-encoding neutralizes polyglot/embedded-payload files and strips EXIF/GPS metadata. Prebuilt `sharp` has no HEVC decoder, so an accepted HEIC
cannot be re-encoded and keeps its EXIF and GPS: accept it only as a private file streamed through an audited route, and say so, or refuse it.
Never write "EXIF stripped" over every accepted type.
Each variant is stored under its own key.

## Path B — large files, presigned direct upload

Three steps; the file becomes referenceable ONLY after step 3 passes.

1. **`POST {{API_BASE}}{{API_VERSION_PREFIX}}/uploads/intents`** — auth required.
   Validates declared `{ domain, type, sizeBytes }` against policy. Server generates an
   `incoming/` key, creates an `Upload` row (`status=PENDING`), and returns a presigned PUT
   for THAT key (5–15 min expiry) with `Content-Type` and `Content-Length` conditions baked in.
2. **Client PUTs** the bytes directly to storage using the returned URL + headers.
3. **`POST /uploads/:id/complete`** — the uploader only (anyone else → 404). The server
   COPIES `incoming/…` to a new `quarantine/…` key that no client holds a URL for, and checks
   size and content-type against the intent ON THE COPY. Then ONE `withTx` makes a guarded
   update (`WHERE status = 'PENDING'`) to `status=UPLOADED` with the quarantine key, and writes
   the verification outbox event ([architecture/domain-events-and-outbox.md](architecture/domain-events-and-outbox.md)).
   After that the `incoming/` object is deleted. A concurrent `complete` that loses the guard
   deletes its own copy and answers 409 `STALE_VERSION`. The async verification job reads ONLY
   the quarantine copy: a magic-byte check on the first bytes, plus an optional AV scan.
   Pass → copy to the permanent key, set `status=READY` with that key, then delete the
   quarantine copy. Fail → set `status=REJECTED`, then delete the quarantine copy.
<!-- IF:modules.jobs -->
   See [jobs/background-jobs.md](jobs/background-jobs.md).
<!-- /IF -->

```ts
export const createIntentSchema = { body: z.strictObject({
  domain: z.enum(["{{DOMAIN_A}}", "{{DOMAIN_B}}"]),
  type: z.enum(["video/mp4", "application/zip"]),
  sizeBytes: z.number().int().positive().max(2 * 1024 ** 3),   // 2 GB cap
}) };
```

HARD RULE: verify and scan a server-side copy, never a key that a presigned PUT can still
write. The URL stays valid until it expires, so a second PUT can swap the bytes after the check.

HARD RULE: presigned PUTs target `incoming/` only — never a quarantine or permanent key.

HARD RULE: domain entities may reference only uploads with `status=READY`.

## Keys, buckets, serving

- Permanent keys: `{env}/{domain}/{entityPublicId}/{uuid}.{ext}` — e.g.
  `prod/{{DOMAIN_A}}/i_9f2kq81x/3f8c1b2e-....webp`. Transient keys start with their stage, so
  one bucket rule matches every env: `incoming/{env}/{domain}/{uuid}` and
  `quarantine/{env}/{domain}/{uuid}`. Every segment is server-generated; `{uuid}` is a random v4,
  never the row's time-ordered v7 id; `ext` comes from the DETECTED type, never the client filename.
- HARD RULE: the client filename never influences the storage key, URL, or
  `Content-Disposition` filename path — store `originalname` as display metadata only.
- Buckets are **private by default**; downloads via short-lived signed GET URLs
  (60–300 s). Truly public assets (avatars, published images) live in a public
  bucket/prefix served through the CDN — never signed-URL public content.
- Signed GETs for user-supplied non-image files set `Content-Disposition: attachment`.

## Orphan cleanup

- Bucket lifecycle rules are written by an idempotent `npm run bootstrap:storage` (supports
  `--dry-run`; leaves rules it did not write untouched). `incoming/` expires after 2 days: a PUT
  that lands after `complete` creates an object no row points at, so no row-driven job finds it.
  `quarantine/` expires after 30 days, as a backstop only. Permanent prefixes get NO rule —
  deleting them is retention's job.
- Hourly: delete `PENDING` and `REJECTED` rows older than 24 h, together with their objects.
- Weekly: bucket-list diff — delete objects older than 24 h that no `Upload` row points at. The
  first run in a new environment is report-only.
- Deleting a domain entity enqueues deletion of its file keys (soft-delete keeps them
  until retention purge — [database/soft-delete-and-retention.md](database/soft-delete-and-retention.md)).

<!-- IF:modules.jobs -->
See [jobs/scheduler.md](jobs/scheduler.md).

<!-- /IF -->
## Attachments

Many files on one record, file reach and subject decisions: [infrastructure/attachments.md](infrastructure/attachments.md).

## Anti-patterns

- Writing the multipart stream to a temp file: temp files leak on crash; memory + the 5 MB cap only.
- Trusting `file.mimetype` or the extension alone — both are client-declared; magic bytes decide.
- Storing the original image buffer — re-encode via sharp, always.
- Client-generated or filename-derived storage keys — enumerable and spoofable.
- Referencing an upload before `status=READY`.
- Streaming a > 5 MB upload through the API "just this once".
- A presigned PUT for a permanent or quarantine key — clients write only to `incoming/`.
- Verifying or scanning the `incoming/` key in place.

See also: [security/rate-limit.md](security/rate-limit.md), [standards/validation.md](standards/validation.md),
<!-- IF:modules.jobs -->
[jobs/background-jobs.md](jobs/background-jobs.md),
[jobs/scheduler.md](jobs/scheduler.md),
<!-- /IF -->
[standards/error-handling.md](standards/error-handling.md).

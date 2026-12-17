# Contracts — what crosses the backend ↔ mobile boundary

Normative home of every contract between `backend/` (TypeScript) and `mobile/` (Dart).
Package docs link here and never restate it. A change here changes both packages in the
same task. Status: **planned** = agreed, not implemented; **server live** = implemented in the backend only;
**live** = implemented on both sides.

## Transport
- Base: `{API_BASE_URL}/api/v1`; JSON; envelope and errors per backend
  `standards/response-format.md` and `standards/error-handling.md`.
- Auth: `Authorization: Bearer <access JWT>`; refresh via `POST /api/v1/auth/refresh`. Single user,
  username + password (owner's decision, 2026-12-12); no sign-up, no third-party sign-in.
- Dev flavor only: `X-Api-Key: <DEV_API_KEY>` authenticates as the owner (no token pair). The mobile
  dev flavor keeps the key in a gitignored config file; staging and production builds never send it,
  and the backend refuses to boot with the key in production. Key plus Bearer on one request → 400.
- Every write carries `Idempotency-Key` (UUID v4); for `POST /sync/push` one key per batch, reused on every retry
  of that same batch (§Sync).

## Endpoints

| Method · path | Purpose | Server | Client | Status |
|---|---|---|---|---|
| `POST /auth/login` | `{ username, password }` → `{ user, tokenDelivery: "json", accessToken, refreshToken, accessTokenExpiresAt }` | `identity` | `features/auth` | live |
| `POST /auth/refresh` | `{ refreshToken }` → rotated bundle (same shape) | `identity` | `core/auth` (token_refresher) | live |
| `DELETE /sessions` | sign out this device (revokes the access token's session) → 204 | `identity` | `core/auth` (from `features/settings`) | live |
| `GET /me` | `{ id, username, displayName, createdAt }` | `identity` | `features/settings` | server live |
| `PATCH /me/settings` | targets (gym days/week, protein, kcal, water, sleep, load step); table `UserSettings` exists, route not yet | `identity` | `features/settings` | planned |
| `GET /sync/pull?cursor=&limit=` | changes since cursor, all syncable entities, tombstones included (§Sync) | `sync` | `core/sync` | live |
| `POST /sync/push` | batch of outbox mutations, one result per item (§Sync) | `sync` | `core/sync` | live |

Domain CRUD goes through sync only; per-entity REST routes are added when a screen needs a server-side read model (progress, weekly summary).

## Syncable entities

Wire name (`entity` in sync) is lower_snake. Every record carries the system fields `id` (UUID v7, minted on
the device), `version` (1 on create, +1 per applied change), `createdAt`, `updatedAt` (server instants),
`deletedAt` (instant or `null`), then the fields below. `?` = nullable. Formats: date `YYYY-MM-DD`, instant
ISO 8601 (sent with any offset, returned UTC), time `HH:MM` (`end` may be `24:00`), measures are JSON numbers
with at most the shown fraction digits; money is a decimal string at scale 2 (`"1250.50"`, never a JSON
number), normalised on write (`"12.5"` → `"12.50"`). References must name a row of the same user (alive or deleted).

| Entity | Module | Fields (defaults on create in brackets) |
|---|---|---|
| `week` | planning | `startDate` (a Monday), `focus?`, `reviewGood?`, `reviewHard?`, `reviewChange?` |
| `time_block` | planning | `date`, `start`, `end` (> start), `category`, `title`, `doneTitle?` (what was done instead), `projectId?` → project, `status` [planned] |
| `daily_check_in` | planning | `date`, `sleepHours?` (0–24, 2), `waterLiters?` (0–20, 2), `energy?` (1–5), `mood?`, `nutritionRating?`, `note?` |
| `weekly_goal` | planning | `weekId` → week, `position` [0], `text`, `mark?` |
| `project` | tasks | `name`, `description?`, `people?`, `status` [active], `startDate?`, `targetDate?` (≥ start), `nextStep?`, `notes?` |
| `task` | tasks | `title`, `area`, `projectId?` → project, `priority` [medium], `dueDate?`, `status` [todo], `completedAt?` (instant), `note?` |
| `course_deadline` | course | `kind`, `title`, `date`, `weightPct?` (0–100, 2), `status` [pending], `score?` (0–100, 2), `note?` |
| `course_topic` | course | `position` [0], `topic`, `source?`, `plannedDate?`, `status` [not_started], `understanding?` (1–5), `studyHours?` (2), `note?` |
| `exercise` | workouts | `name`, `note?` |
| `program_item` | workouts | `day`, `position` [0], `exerciseId` → exercise, `sets` (1–20), `repMin`, `repMax` (≥ repMin), `startLoadKg?` (2), `restSec?`, `note?` |
| `workout_set` | workouts | `date`, `day`, `exerciseId` → exercise, `sets`, `reps`, `loadKg?` (2), `durationMin?`, `rpe?` (1–10), `note?` |
| `meal` | nutrition | `date`, `meal`, `text`, `proteinG?` (1), `kcal?`, `note?` |
| `body_measurement` | nutrition | `date`, `weightKg?` (2), `waistCm?` (1), `fatPct?` (1), `note?` |
| `note` | notes | `date`, `area`, `projectId?` → project, `title`, `body?`, `action?`, `tags` [[]] (≤ 20 × ≤ 50 chars) |
| `expense_category` | expenses | `name` (1–40), `position` [0] |
| `expense` | expenses | `date`, `amount` (money, > 0, ≤ 9999999999.99), `currency` [TRY], `categoryId` → expense_category, `note?` |

No uniqueness on `week.startDate` or `daily_check_in.date`: two offline devices can each create one; the
client shows the oldest (`createdAt`) and offers to merge. `npm run seed` adds seven default `expense_category`
rows (Yemek, Ulaşım, Şirket, Ders, Spor, Kişisel, Diğer, positions 0–6); the app adds more. Totals never mix
currencies: the client sums each currency apart (the monthly budget counts `TRY` only).

## Enums

Wire values are lower_snake strings; an unknown value is a `VALIDATION_ERROR`. (Added 2026-12-12 from the
backend Prisma schema, which already referenced this section.)

| Field | Values |
|---|---|
| `time_block.category` | `work` `course` `gym` `personal` `rest` |
| `time_block.status` | `planned` `done_as_planned` `done_other` `skipped` |
| `task.status` | `todo` `in_progress` `waiting` `done` |
| `task.priority` | `high` `medium` `low` |
| `task.area`, `note.area` | `work` `course` `gym` `nutrition` `personal` `meeting` `idea` |
| `project.status` | `active` `on_hold` `idea` `done` |
| `program_item.day`, `workout_set.day` | `a` `b` `c` `cardio` `other` |
| `weekly_goal.mark` | `done` `in_progress` `missed` |
| `daily_check_in.mood` | `great` `good` `normal` `bad` `awful` |
| `daily_check_in.nutritionRating` | `very_good` `good` `fair` `poor` |
| `meal.meal` | `breakfast` `snack` `lunch` `pre_workout` `post_workout` `dinner` `night` |
| `course_deadline.kind` | `midterm` `final` `quiz` `assignment` `project` `presentation` `other` |
| `course_deadline.status` | `pending` `preparing` `completed` |
| `course_topic.status` | `not_started` `studying` `done` `needs_review` |
| `note.action` | `required` `task_created` `none` |
| `expense.currency` | `TRY` `USD` `EUR` `GBP` (ISO 4217, upper case: the one exception to lower_snake) |

## Sync

`GET /sync/pull?cursor=<string>&limit=<int>` → `{ data: { changes: [{ entity, record }], cursor, hasMore } }`.
- `cursor` is opaque (today a decimal string); omit it for a first pull. `limit` defaults to 200, clamped
  to 1–500. Changes come oldest first, one per row in its latest state, tombstones included (`deletedAt` set).
- Store the answer's `cursor` and call again while `hasMore` is true. The cursor never skips a change:
  every write of one user takes the next value of that user's counter in its transaction and commits in order.
- An unchanged cursor with no changes is a normal answer. Pull after push, never before.

`POST /sync/push`, header `Idempotency-Key` (UUID v4, minted once per batch and reused on every retry of that
same batch), body `{ mutations: [{ entity, op, id, baseVersion?, data? }] }`, 1–100 mutations →
`200 { data: { results: [...] } }`, one result per mutation, same order.
- `op: "upsert"`: `data` holds the record's fields. No server row → create (`baseVersion` ignored; required
  fields must be present). Existing row → `baseVersion` must equal its `version`; `data`'s top-level keys
  are merged onto the server copy and the whole record is re-validated (absent key = unchanged, `null` clears).
- `op: "delete"`: soft delete; `baseVersion` must equal the row's `version`. Deleting a deleted row is applied.
- Items run in order, each in its own transaction; one refusal never touches another item.
- A malformed envelope (unknown `entity`, bad `op`, non-v7 `id`, unknown key, > 100 items) refuses the
  whole batch: 400 `VALIDATION_ERROR`, paths like `mutations.3.id`.

| Result | Shape | Client action |
|---|---|---|
| applied | `{ entity, id, status: "applied", version, record }` | store `record` (server copy), entity `synced` |
| `STALE_VERSION` | `{ …, status: "rejected", code, version, record }` | server wins: replace local with `record`, keep the local edit as a note |
| `VALIDATION_ERROR` | `{ …, status: "rejected", code, errors: { formErrors, fieldErrors } }` | `failed`, not retried; keys are `data.<field>` |
| `NOT_FOUND` | `{ …, status: "rejected", code }` | delete of an id the server never had, or an id owned by another user: drop the outbox row |

Server wins: a version mismatch or a server tombstone answers `STALE_VERSION` and changes nothing, except
when the request asks for exactly what the server already holds (a retried create, a re-sent edit): that is
`applied` with the current version. A replay with the same key and body returns the stored answer with
`Idempotency-Replayed: true`; same key, other body → 422 `IDEMPOTENCY_KEY_PAYLOAD_MISMATCH`; same key still
running → 409 `IDEMPOTENCY_KEY_IN_FLIGHT`; missing key → 400 `IDEMPOTENCY_KEY_REQUIRED`.

## Reject codes the client branches on
The closed vocabulary is backend `standards/error-handling.md`; the client maps at least
`TOKEN_EXPIRED` (refresh), `REFRESH_TOKEN_REUSED` / `SESSION_REVOKED` (sign out),
`INVALID_CREDENTIALS` / `USER_LOCKED` / `LOGIN_RATE_LIMITED` (sign-in form, never resent),
`VALIDATION_ERROR` (field errors), `IDEMPOTENCY_KEY_IN_FLIGHT` (retry later), `RATE_LIMITED`. Inside a
push result (not an error status): `STALE_VERSION`, `VALIDATION_ERROR`, `NOT_FOUND` (§Sync).

## Ids and conflicts
- Ids are UUID v7 strings created on the device; the server never reassigns them.
- Every entity carries `updatedAt` (server time) and `version`; push sends the base
  `version`, a mismatch answers `STALE_VERSION` for that item only.
- Deletes are soft (`deletedAt`) and travel through pull like any change.
- Seeded rows (`npm run seed`: exercise catalog, A/B/C program, default expense categories) are ordinary records with stable ids.

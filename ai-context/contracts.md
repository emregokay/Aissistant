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
- Every write carries `Idempotency-Key` (UUID v4, generated once per outbox entry, reused on retry).

## Endpoints

| Method · path | Purpose | Server | Client | Status |
|---|---|---|---|---|
| `POST /auth/login` | `{ username, password }` → `{ user, tokenDelivery: "json", accessToken, refreshToken, accessTokenExpiresAt }` | `identity` | `features/auth` | server live |
| `POST /auth/refresh` | `{ refreshToken }` → rotated bundle (same shape) | `identity` | `core/network` | server live |
| `DELETE /sessions` | sign out this device (revokes the access token's session) → 204 | `identity` | `features/settings` | server live |
| `GET /me` | `{ id, username, displayName, createdAt }` | `identity` | `features/settings` | server live |
| `PATCH /me/settings` | targets (gym days/week, protein, kcal, water, sleep, load step) | `identity` | `features/settings` | planned |
| `GET /sync/pull?cursor=` | changes since cursor, all syncable entities | `sync` | `core/sync` | planned |
| `POST /sync/push` | batch of outbox mutations | `sync` | `core/sync` | planned |

Domain CRUD goes through sync only; per-entity REST routes are added when a screen needs a server-side read model (progress, weekly summary).

## Syncable entities

| Entity | Owner module | Key fields |
|---|---|---|
| `Week` | planning | `id`, `startDate` (Monday), `focus`, `review{good,hard,change}` |
| `TimeBlock` | planning | `id`, `date`, `start`, `end`, `category`, `title`, `projectId?`, `status` |
| `DailyCheckIn` | planning | `id`, `date`, `sleepHours`, `waterLiters`, `energy`, `mood`, `nutritionRating`, `note` |
| `WeeklyGoal` | planning | `id`, `weekId`, `text`, `mark` |
| `Task` | tasks | `id`, `title`, `area`, `projectId?`, `priority`, `dueDate?`, `status`, `completedAt?`, `note` |
| `Project` | tasks | `id`, `name`, `description`, `people`, `status`, `startDate?`, `targetDate?`, `nextStep` |
| `CourseDeadline` · `CourseTopic` | course | kind, date, weight %, score; topic, source, status, understanding 1–5 |
| `Exercise` · `ProgramItem` | workouts | name; day A/B/C, sets, repMin, repMax, startLoadKg, restSec |
| `WorkoutSet` | workouts | `id`, `date`, `day`, `exerciseId`, `sets`, `reps`, `loadKg`, `durationMin?`, `rpe?` |
| `Meal` · `BodyMeasurement` | nutrition | date, meal, text, proteinG, kcal; date, weightKg, waistCm, fatPct |
| `Note` | notes | `id`, `date`, `area`, `projectId?`, `title`, `body`, `action`, `tags` |

## Enums (wire values are English, lower_snake; labels are tr-TR on the client)

| Enum | Wire values |
|---|---|
| `category` | `work`, `course`, `gym`, `personal`, `rest` |
| `time_block_status` | `planned`, `done_as_planned`, `done_other`, `skipped` |
| `task_status` | `todo`, `in_progress`, `waiting`, `done` |
| `priority` | `high`, `medium`, `low` |
| `area` | `work`, `course`, `gym`, `nutrition`, `personal`, `meeting`, `idea` |
| `project_status` | `active`, `on_hold`, `idea`, `done` |
| `workout_day` | `a`, `b`, `c`, `cardio`, `other` |
| `mark` | `done`, `in_progress`, `missed` |

## Reject codes the client branches on
The closed vocabulary is backend `standards/error-handling.md`; the client maps at least
`TOKEN_EXPIRED` (refresh), `REFRESH_TOKEN_REUSED` / `SESSION_REVOKED` (sign out),
`INVALID_CREDENTIALS` / `USER_LOCKED` / `LOGIN_RATE_LIMITED` (sign-in form, never resent),
`VALIDATION_ERROR` (field errors), `STALE_VERSION` (sync conflict → server wins, local copy
kept as a note), `IDEMPOTENCY_KEY_IN_FLIGHT` (retry later), `RATE_LIMITED`.

## Ids and conflicts
- Ids are UUID v7 strings created on the device; the server never reassigns them.
- Every entity carries `updatedAt` (server time) and `version`; push sends the base
  `version`, a mismatch answers `STALE_VERSION` for that item only.
- Deletes are soft (`deletedAt`) and travel through pull like any change.

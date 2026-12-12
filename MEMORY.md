# MEMORY — project state (keep ≤150 lines; prune, don't append forever)

Last updated: 2026-12-12

## Product
Personal weekly planner for the owner (founder with partners + one remaining university
course + gym 3×/week on varying days). Ported from the Google Sheets planner in
`docs/reference/Haftalik_Planlayici.xlsx`: Panel, weekly plan (time blocks plan vs done,
tags #iş #ders #spor #kişisel #dinlenme, "ok" = done as planned), tasks, projects, course
(deadlines + weighted grade + topic plan), workout program A/B/C + log + progress +
"today's card" (double progression), nutrition + body tracking, notes, settings/targets.

## Decisions
- 2026-12-12 — Client: Flutter (switched from SwiftUI so the kit's mobile template applies;
  iOS + Android). Monorepo: `backend/` (kit backend) + `mobile/` (kit mobile), root router
  CLAUDE.md + root `ai-context/contracts.md` (polyglot rule).
- 2026-12-12 — Backend: own backend, run locally first, deploy later. Built from the
  `altek-context` kit (`altek-context/`, v3.12.0): backend template = TypeScript, NestJS 12
  on Fastify 5, Prisma, PostgreSQL, Redis. Kit private folders (fleet/, knowledge/) are
  excluded by `git archive`; never copy them in.
- 2026-12-12 — Auth (owner, replaces Sign in with Apple): single user, username + password
  (`POST /auth/login`, owner seeded by `bootstrap:owner` from env). Dev-only `X-Api-Key`
  (`DEV_API_KEY`) logs in as the owner for simulator testing; env refuses it in production.
  Mobile dev flavor keeps the key in a gitignored config file.
- 2026-12-12 — Token-saving mode and agent model policy live in `CLAUDE.md`.

## Open questions (waiting on owner)
- D2 Deploy target/domain. D3 Deep-link domain
  (placeholder `planlayici.example.com`, deep links off). Tracked in backend MAINTENANCE_NOTES.

## State
- Remote: GitHub `emregokay/aissistant` (private), branch `main`, pushed 2026-12-12.
  Push after every task. Checkout: `/home/user/aissistant` (`/home/user/planlayici` is a
  symlink to it). Remote branch `wip/auth` is stale; the git proxy refuses deletes — the
  owner can delete it on GitHub.
- 2026-12-12 Interview confirmed; plan approved. `ai-context/` generated for `backend/` (75
  docs) and `mobile/` (58 docs) with `altek-context/tool/assemble.py`; answers in
  `docs/kit-answers.json` (re-run with `--force` to regenerate). 19 fill comments written by
  hand; error messages in tr-TR. Root router `CLAUDE.md`/`AGENTS.md` + root
  `ai-context/contracts.md` (endpoints, syncable entities, enums, ids/conflicts). Validator:
  all PASS both packages.
- Kit deltas: `mobile.ci=none` (no GitLab option for mobile); `mobile.deep_links=false`.
- Backend scaffolded and verified locally (2026-12-12): kit core modules via
  `altek-context/tool/lab/backend/prepare.py` + filtered lab overlay; Prisma 3 models (User,
  SystemConfig, OutboxEvent), migration `init`; `tsc` 0 errors; /health 200, /ready 200,
  unknown route → tr-TR NOT_FOUND envelope. Stand-ins DR1–DR4 in backend MAINTENANCE_NOTES.
  Start: `cd backend && docker compose -f compose.dev.yml up -d && npm run dev` (Node 26 PATH).
  Dev secrets: `backend/.env`, `backend/.dev-keys/` (both gitignored).
- Auth done and verified 2026-12-12: `POST /api/v1/auth/login`, `/auth/refresh`,
  `DELETE /sessions`, `GET /me`; `X-Api-Key: $DEV_API_KEY` = owner (dev only; prod refuses
  to boot with it). Owner via `npm run bootstrap:owner`; creds + key in `backend/.env`.
  Migration `auth` (Session, SecurityEvent, login fields). 16 vitest tests pass. Login rate
  limit 20/min/IP; 5 wrong passwords lock the account. DR1 partial (per-IP only), DR2 open.
- Domain + sync done and verified 2026-12-12: migration `domain` (14 syncable entities +
  UserSettings + SyncCounter), modules planning/tasks/course/workouts/nutrition/notes + sync.
  `GET /sync/pull?cursor=&limit=`, `POST /sync/push` (≤100 items, Idempotency-Key per batch,
  per-item applied | STALE_VERSION(+server copy) | VALIDATION_ERROR | NOT_FOUND; server wins).
  `npm run seed` loads exercise catalog + A/B/C program (idempotent). 31 tests pass.
  contracts.md is exact (shapes, enums). Open: DR5 tombstones never purged, DR6 no
  `PATCH /me/settings`. Client must merge duplicate week/day rows from two offline devices.
- Mobile scaffold done and verified 2026-12-12: Flutter app `mobile/` (planlayici, com.altek),
  flavors dev/prod, bloc/get_it, go_router, dio, drift (14 entities) + outbox + sync engine,
  login/refresh/sign-out, dev X-Api-Key from gitignored `config/dev.local.json`. Görevler
  end to end; other tabs placeholders. `flutter analyze` clean, 45 tests pass, live
  round-trip passed. l10n file `app_tr.arb`. Stand-ins MS1–MS15 in mobile MAINTENANCE_NOTES
  (biometric, background sync, conflict review, icons, Android release signing). Mac run
  steps: mobile/ai-context/development/dev-workflow.md §2 (Android emulator: API_BASE_URL
  http://10.0.2.2:3000 in dev.local.json).
- Simulator plan (2026-12-12): Remote Control is not in the owner's desktop settings, so the
  owner opens a LOCAL Code session on the Mac on a clone of this repo and asks it to read
  MEMORY.md, start the backend (Docker + Node 26 + backend/.env from .env.example, then
  bootstrap:owner, seed) and run the app in the iOS simulator (dev flavor, key in
  mobile/config/dev.local.json).
- Next: remaining screens (Hafta, Spor/Antrenman Kartı, Panel, Ders, Beslenme, Notlar) →
  read models if needed → deploy (after D2).

## Environment facts
- Cloud container, ephemeral: anything not pushed is lost. Push after every task once a
  remote exists.
- Node 26 at `/opt/node26/bin` (prepend to PATH; system node is 22). Docker daemon is not
  started by default: `nohup dockerd >/tmp/dockerd.log 2>&1 &` (root). Both are lost with
  the container; reinstall: nodejs.org/dist tarball.
- `.claude/agents/` loads only when a session starts inside `/home/user/aissistant`; this
  session started in `/home/user`, so spawn general-purpose with an explicit `model`.
- Never `git commit -a` or `git switch` while a subagent is writing: either one changes its
  working tree. Snapshot WIP with `git stash create` + push of that ref, or just wait. (1b306dc pushed
  half-done auth work under a "Memory" message; the auth commit completes it.) For the
  stop hook while an agent writes: snapshot via a temp GIT_INDEX_FILE + commit-tree, force-push
  to `wip/agent-snapshot` (reused; the proxy refuses branch deletes).
- Flutter 3.47.9 (Dart 3.13.7) at `/opt/flutter/bin` (sha256-verified tarball from
  storage.googleapis.com). No Android SDK / Xcode here: gates are `flutter analyze` + `flutter test`.
- Chromium + Playwright preinstalled. No macOS/Xcode here: iOS builds need the owner's Mac.

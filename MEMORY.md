# MEMORY — project state (keep ≤150 lines; prune, don't append forever)

Last updated: 2026-12-18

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
- 2026-12-15 — Scope: personal use by the owner only, for now (no multi-user, no store
  release planned yet).
- 2026-12-17 — Visual world "Pastel" replaces "Plaka" (owner: Plaka looked "8 years old"; pinned
  a soft finance-app reference image): warm off-white ground with painted peach/rose/blue blobs,
  translucent white glass cards (radius 28), one dark card per screen (Bugün's Sıradaki), grey labels
  over bold numbers, each area its own pastel (iş blue, ders amber, spor coral-orange kept apart
  from error red, beslenme green, kişisel lavender). System light/dark, iPhone only, SF font (owner
  declined bundling Archivo). Icons (2026-12-17, owner asked for self-made modern icons): own glyph
  set `AppGlyph` drawn in code (line idle, duotone selected/areas); Lucide only for small utility
  icons. Tab bar: white pill, icons only, frosted glass, grey glyphs, selected in a sliding faint-vermilion lens with a bloom + wiggle (2026-12-19); the orange raised Bugün button is gone (owner chose "like the image"); order Hafta ·
  Görevler · Bugün · Spor · Daha fazla. Areas stay grouped, never mixed (owner, 2026-12-16).
  Source: root `DESIGN.md` + `.impeccable/design.json`; product truth `PRODUCT.md`; code recipe
  `mobile/ai-context/standards/design-language.md`.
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
- Mac local run (2026-12-13, local Code session on the owner's Mac): clone at
  `~/development/aissistant`. Backend up (Docker compose, Node 26, migrations, owner, seed),
  /health + /ready 200, `/api/v1/me` 200 with the dev key, 31 backend tests pass on the Mac.
  Fixes found on first clone: `pino-pretty` was missing (dev logger uses it on a TTY) → added
  as devDependency; `npx prisma generate` is a required first step (client gitignored);
  `compose.dev.yml` host port now `${PG_HOST_PORT:-5432}` (tests read it too). Docs updated:
  backend environments/dev.md, mobile dev-workflow.md §2. Owner username `emre`, password and
  dev key only in `backend/.env` (gitignored); key also in `mobile/config/dev.local.json`.
  App runs in the iOS simulator (dev flavor, dev key). Mobile fixes found there: pubspec lacked
  `uses-material-design: true` (all Icons.* rendered as tofu); `SessionManagerImpl._set`
  published Authenticated before enabling SyncEngine, so the first sync after start/sign-in
  was dropped ("Duraklatıldı") → engine enabled first + regression test (46 tests pass).
  Doc drift: dev-workflow names `tool/check_imports.dart`, which does not exist.
- docs/APP_BRIEF.md (2026-12-13): Turkish product brief for page planning (sheet tabs,
  formulas, data model, gaps: daily 3 priorities, week template, course info, settings edit).
- Bugün redesigned and verified 2026-12-16 (Plaka): `features/panel` rebuilt (TodayBoard read
  model from drift, one AreaStack per LifeArea, Sıradaki hero with one-tap ok + undo, task
  done + undo, double progression + next A/B/C, protein/kcal vs targets). New core:
  `LifeArea`, `AreaColors` + `ChromeColors` in AppTokens, floating `AppTabBar` (screens end
  with `AppBottomInset`), Lucide icons (phosphor_flutter 2.1.0 does not compile on 3.47). Checked in the
  simulator light/dark/XXL; impeccable finish review fixes applied. 58 tests pass. Targets are
  constants until settings sync (MS16 ↔ backend DR6). Local dev DB holds 26 demo records dated
  2026-12-16 (project "Tohum turu", blocks, tasks, deadlines, meals, sets) for screenshots;
  owner chose to keep them.
- Pastel redesign done 2026-12-17: new theme (style_pack, tokens, typography), core `AppBackdrop`,
  `AppCard`, `AppAreaIcon`, `AppProgressBar`, `AppCircleButton`, `AppCheckCircle`; Bugün rebuilt
  (greeting + date + "+" new task, dark Sıradaki card with day segments and ok pill, Alanlar card
  with a row per area that opens in place); Görevler/Ayarlar/form inherit. Checked in the simulator
  light/dark/XXL; impeccable finish review fixes applied. 58 tests pass. Local dev DB also holds 6
  demo records dated 2026-12-17 (5 blocks + 1 meal; ids in the session scratchpad only).
- Bugün goal charts done 2026-12-17 (owner sent a finance-app "Spending Insights" reference; chose
  every goal its own card, under Sıradaki): Hedefler = Haftalık plan gauge (ok blocks by area) +
  day columns, Spor segment ring + week dots | Kilo latest + 90-day line (card logs today's weight,
  the only weight entry until the Beslenme screen), Beslenme rings + 7-day protein columns. Core
  `app_charts.dart` + `showAppNumberPrompt`; read model `TodayGoals`. 64 tests pass. Checked in
  the simulator light/dark/accessibility-medium with temporary local-only demo weights (removed).
  Harcamalar (expense entity + chart) runs in a separate session, sharing this checkout.
- Alanlar tiles done 2026-12-18 (owner: the row list looked "old generation"; chose 2-up tiles + a
  sheet, and colour badges with white line glyphs): `AreaTiles` (`area_tiles.dart`) replaces
  `AreasCard`; `AppAreaIcon` is now a gradient rounded-square badge, new `AppProgressRing`,
  `showAppSheet` (own snack bar layer so undo shows above the barrier), `AppGlyphIcon.weight`.
  Cubit `openArea`/`toggle` removed. Card shadow strengthened (3 layers) in style_pack. Checked
  in the simulator light/dark/accessibility-medium; 77 tests pass. Harcamalar work from another
  session was still uncommitted in this checkout and stayed out of this commit.
- Theme choice done 2026-12-18 (owner asked for a light/dark button on Daha fazla): Görünüm section
  first on Daha fazla, `AppSegmentedControl` Sistem · Açık · Koyu; `ThemeController` (core/theme,
  ValueNotifier) saved in prefs `app.theme_mode` (kept across sign-out), registered in
  `configureDependencies(theme:)`, App root's `themeMode` follows it, `SettingsCubit` mirrors it.
  Checked in the simulator (switch is instant, survives restart); 79 tests pass.
- Demo blocks 2026-12-18 (owner wanted to see Sıradaki filled): two time_blocks for 2026-12-18 pushed
  through `/sync/push` with the dev key (09:00–10:30 iş "Yatırımcı sunumu provası" in Tohum turu,
  14:00–15:30 ders "Ödev 2 kaynakçası"); local dev data only; owner chose to keep them.
- Brand mark done 2026-12-18 (first logo ink serif "P" + peach dot; same day the owner swapped in a
  geometric coral "P" on black, 1024 px, current; then "remove the black": in-app mark is transparent
  and trimmed, no tile; app icon = the P on warm ground #F4F2F0, iOS icons can't be transparent;
  Pillow script unmixes coral from black): app icon iOS + Android from the source (sips), `assets/images/brand/logo.png` 1/2/3×, `AppAssets`,
  core `AppLogo` (rounded tile, card shadow) beside Bugün's greeting and heading a redesigned
  sign-in screen (centred logo, form card). Checked in the simulator (home icon, Bugün, sign-in);
  79 tests pass. Harcamalar WIP stayed out of the commit.
- Mock sign-in 2026-12-18 (owner: the sign-in UI should be a mock, "Giriş yap" must just let me in):
  dev builds (dev key set) sign in through the key on the button, fields unread
  (`devSignInAvailable` / `signInWithDevKey`); prod keeps the real `/auth/login`. Checked in the
  simulator after a sign-out (data synced back).
- Backdrop glow 2026-12-18 (owner: orange-to-black gradient from the altekcs.com orange): the three
  pastel blobs are gone; `AppBackdrop` paints one radial glow of Altek vermilion #FF4B32 from the
  top-right corner into the ground (`chrome.glow`, dark 95% / light 50%). Checked in the simulator
  (dark); light not looked at yet.
- Tab bar 2026-12-19: first all-vermilion glyphs + solid circle; owner found it too loud ("cırtlak"), asked
  for a modern look → frosted glass pill (BackdropFilter), grey idle glyphs, selected = faint vermilion
  stadium lens with a bloom that slides with a stretch (`AppMotion.slide`), vermilion duotone glyph,
  wiggle (`AppMotion.shake`), press sink; reduced motion skips slide + wiggle. Checked in the simulator
  (dark); light not looked at. Test `test/core/widgets/app_tab_bar_test.dart`.
- Next: remaining screens (Hafta, Spor/Antrenman Kartı, Ders, Beslenme, Notlar) in the Pastel world →
  read models if needed → deploy (after D2).

## Environment facts
- Owner's Mac (local sessions): Xcode 27, simulators iOS 26/27 (used iPhone 18 Pro, iOS 27).
  Node 26 from Homebrew (`/opt/homebrew/bin` is before the old v20 in `/usr/local/bin`).
  Docker Desktop: `open -a Docker`. Port 5432 is taken by another project's container
  (`shakerly-postgres`, auto-starts) → `PG_HOST_PORT=5433` in `backend/.env`, DATABASE_URL on
  5433. Flutter: global git SDK `~/development/flutter`, fast-forwarded 3.47.8 → 3.47.9 on
  `stable`; do NOT `flutter upgrade` (latest stable 3.50.3, pubspec pins 3.47.9). Run both
  servers in Terminal panel tabs: backend `set -a && . ./.env && set +a && npm run dev`, app
  `flutter run --flavor dev ... -d <sim id>`.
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

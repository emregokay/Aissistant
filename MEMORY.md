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
- 2026-12-12 — Token-saving mode and agent model policy live in `CLAUDE.md`.

## Open questions (waiting on owner)
- Remote git repo for persistence (container is ephemeral). → asked 2026-12-12.
- Interview Summary (backend Q0–Q9 + mobile M0–M9) awaiting one confirmation. Proposed:
  backend modular-monolith, JWT dual transport, Sign in with Apple, tr-TR single, CI gitlab;
  mobile enterprise profile (for offline-first sync docs; SSO off), bloc, cupertino-native,
  drift offline-first, rest `/api/v1`, sentry, flavors dev,prod. → asked 2026-12-12.

## State
- Repo initialised at `/home/user/planlayici` (local git, no remote yet).
- Next: interview → Interview Summary → file list → INDEX draft → approval → generate
  `ai-context/` → VALIDATION report → scaffold backend → run locally (Docker Postgres/Redis).

## Environment facts
- Cloud container, ephemeral: anything not pushed is lost. Push after every task once a
  remote exists.
- Chromium + Playwright preinstalled. No macOS/Xcode here: iOS builds need the owner's Mac.

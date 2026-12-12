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
- Plan approval (file list + INDEX drafts in `docs/drafts/`). → asked 2026-12-12.
- Deep-link host unknown: token set to `planlayici.example.com`, deep links off for now.

## State
- 2026-12-12 Interview Summary confirmed (backend modular-monolith, JWT dual, Apple sign-in,
  tr-TR, CI gitlab; mobile enterprise profile, bloc, cupertino-native, drift offline-first,
  rest /api/v1, sentry, flavors dev,prod, brand #2E7D7A).
- Kit deltas: `mobile.ci=none` (kit offers no GitLab option for mobile; follow-up);
  `mobile.deep_links=false` until a domain exists.
- Dry run with `altek-context/tool/assemble.py` OK: backend 75 docs, mobile 58 docs,
  19 GENERATOR/fill comments to write by hand (PROJECT_MAP, MAINTENANCE_NOTES,
  architecture, session-variants, folder-structure, tr-TR error strings). Answers file:
  `docs/drafts/answers.json`.
- Next after approval: write fills → generate into repo → root router CLAUDE.md (keep
  memory/token/model sections) + root `ai-context/contracts.md` → validate-generated.py →
  delete `docs/drafts/` → scaffold backend → Docker Postgres/Redis → run locally.

## Environment facts
- Cloud container, ephemeral: anything not pushed is lost. Push after every task once a
  remote exists.
- Chromium + Playwright preinstalled. No macOS/Xcode here: iOS builds need the owner's Mac.

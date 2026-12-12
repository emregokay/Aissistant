<!-- Mirror of CLAUDE.md — keep both in sync -->
# Planlayıcı — monorepo router

Read the INDEX of the package you touch before generating code; read only the docs its
routing table names for the task.

| Folder | What | Start at |
|---|---|---|
| `backend/` | NestJS 12 API (Fastify 5, Prisma, PostgreSQL, Redis) | `backend/ai-context/INDEX.md` |
| `mobile/` | Flutter 3.47 app (iOS + Android, bloc, offline-first) | `mobile/ai-context/INDEX.md` |
| root | What crosses the boundary: endpoints, DTOs, enums, error codes | `ai-context/contracts.md` |

Maintenance: architecture or contract changed → update the relevant `ai-context` doc in the
same task; a contract change updates `ai-context/contracts.md` and both packages' docs.

@MEMORY.md

## Session start (every session, before any work)
1. Read `MEMORY.md` (imported above): decisions and state.
2. After a task, in the same turn: update `MEMORY.md`, commit, push when a remote exists.

## Token-saving mode (always on)
- Reply in Turkish, short: outcome first, no restating, no recap of tool output.
- Grep/Glob first, then read with offset/limit; never re-read an unchanged file; never `cat` a large file.
- Trim output (`| tail -n 30`, quiet flags); run the targeted test, the full suite only before commit.
- Batch independent tool calls; no diffs pasted into chat; small edits over rewrites.
- Suggest `/compact` at a chapter boundary when the context is long.

## Agent model policy (pass `model` on every spawn; agents in `.claude/agents/`)
| Difficulty | Model | Examples |
|---|---|---|
| Mechanical / search | `haiku` | find files, usages, rename, format, logs, doc touch-ups |
| Standard build | `sonnet` | CRUD module, Flutter screen, tests, migration, routine review |
| Hard / risky | `opus` | architecture, data model and sync, auth/security, concurrency, pre-deploy review |
Subagents get a tight prompt and return ≤200 words; small tasks stay in the main session.

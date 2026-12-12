# Planlayıcı — agent rules (bootstrap)

Bootstrap file. After `altek-context` generation this becomes the root router
(folder → `ai-context/INDEX.md`); keep the three sections below when it does.

@MEMORY.md

## Session start (every session, before any work)
1. Read `MEMORY.md` (imported above). It is the source of truth for decisions and state.
2. Before a task: read `ai-context/INDEX.md` of the package you touch, then only the docs
   its routing table names for that task. Never read the whole kit or tree.
3. After a task, in the same turn: update `MEMORY.md` (state, decisions, next steps).

## Token-saving mode (always on)
- Reply in Turkish, short: outcome first, no restating the question, no recap of tool output.
- Search before reading: Grep/Glob, then read with offset/limit. Never re-read a file
  already in context unless it changed. Never `cat` a large file.
- Trim command output: `| tail -n 30`, `| head`, `grep`; quiet flags (`npm -s`, `git -q`,
  `--reporter=dot`, `-q`). Run the targeted test; the full suite only before commit.
- Batch independent tool calls in one message. No diffs pasted into chat.
- Prefer `edit_version`-style small edits over rewriting whole files.
- Suggest `/compact` to the user at a chapter boundary when the context is long.

## Agent model policy (choose per task; pass `model` on every spawn)
| Difficulty | Model | Examples |
|---|---|---|
| Mechanical / search | `haiku` | find files, list usages, rename, format, scan logs, doc touch-ups |
| Standard build | `sonnet` | CRUD module, SwiftUI screen, tests, migration, routine review |
| Hard / risky | `opus` | architecture, data model and sync, auth/security, concurrency bugs, pre-deploy review |
Subagents get a tight prompt and return ≤200 words. Spawn only for broad fan-out or
parallel work; small tasks stay in the main session. Ready-made agents: `.claude/agents/`.

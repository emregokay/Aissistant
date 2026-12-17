# Operations & scripts

Catalog of operational scripts and the safety rules they follow. Scripts are TypeScript,
executed through the SWC register (`node --conditions=development --import @swc-node/register/esm-register scripts/<category>/<name>.ts`), never `tsx`, wrapped in npm scripts. A script that needs only the database imports `#db` without booting the Nest app, and exits explicitly: open clients keep the event loop alive. The full
per-script inventory lives in **`scripts/README.md`** — keep that file authoritative and
this doc as the categorized map.

## Categories

| Category | Folder / prefix | Purpose | Examples |
|----------|-----------------|---------|----------|
| **Bootstrap** | `scripts/bootstrap/`, `npm run bootstrap:*` | Idempotent first-time setup: RBAC seed, config defaults, admin user | `bootstrap:owner` (the one user, from `OWNER_USERNAME` / `OWNER_PASSWORD`, argon2id via `#core/hash`) |
| **Seed** | `scripts/seed/`, `npm run seed` | Owner's starting data — NEVER part of bootstrap | `seed` (`scripts/seed/domain.ts`): the exercise catalog and the A/B/C program of the planner sheet, and the default expense categories, after `bootstrap:owner` |
| **Maintenance** | `scripts/maintenance/`, `npm run maintenance:*` | One-shot fixes, backfills, retention prunes, status reports | `maintenance:db-status`, `maintenance:backfill-*` |
| **Sync** | `scripts/sync/`, `npm run sync:*` | Long-running external-provider synchronization (separate process) | `sync:apple:full` |
| **Ops** | `scripts/ops/` | Server-side cron shells, data refresh, log rotation helpers | refresh + restart wrappers |

## Safety rules

1. **Dry-run by default.** Every mutating maintenance/backfill script defaults to a
   report-only mode; writing requires an explicit flag or `:apply` npm script:

```bash
npm run maintenance:backfill-order-totals        # dry-run, prints what WOULD change
npm run maintenance:backfill-order-totals:apply  # same script with --apply
```

2. **Prod guards.** Destructive scripts check `NODE_ENV` and refuse to run against
   production without an explicit `--force`/env acknowledgment. Demo seeds hard-refuse prod.
3. **Batching.** Backfills process in chunks with progress logging — never one giant
   transaction (`withRetry` from `#db/tx` for flaky chunks).
4. **Idempotency.** Bootstrap and seed scripts are re-runnable (`onlyIfMissing` upserts).
5. **A smoke script that writes is a mutating script.** It is in the catalog, refuses production without `--force`, uses a
   run-scoped user it deletes at the end, and skips any step with cross-user effect (global setting, kill switch, broadcast)
   unless `--local`. One run against a shared server left a test user behind, flipped a global setting and stopped everyone.
6. **Demo data names no real author.** Never a real company, person or source as its author, and apart from bootstrap data.
   Every demo row carries `demo: true`, the API returns it, every derived pipeline (AI, notification, statistics) filters it
   out, and a test over seeded data selects no demo row.

## Seed (`npm run seed`)

- Builds a Nest application context of `DbModule` + `SyncModule` and pushes the rows through `SyncService.push`
  as the owner: the same validation, change sequence and conflict rules as a device.
- Ids are stable (`uuidv7From("seed:<ownerId>:<key>")`, `#core/ids`): a re-run answers `applied` for rows it
  already wrote and changes nothing; a row the owner edited or deleted since answers `STALE_VERSION` and stays.
- Also ensures the owner's `UserSettings` row (defaults of the sheet's "Ayarlar" targets). Data:
  `scripts/seed/workout-program.ts`, transcribed from `docs/reference/Haftalik_Planlayici.xlsx`; the seven default
  `expense_category` rows (Yemek, Ulaşım, Şirket, Ders, Spor, Kişisel, Diğer; owner 2026-12-17) are in `domain.ts`.
- Every run takes counter values, so a re-run leaves cursor gaps: harmless.

## Admin script-runner registry

Maintenance scripts that operators need without SSH are exposed through a **whitelist
registry** (`src/admin/scripts/registry.ts`):

- Only registered scripts can be triggered via `POST /api/admin/scripts/run`;
  the server spawns them as child processes.
- Each entry declares: key, title, npm script / path, allowed args, `reauthRequired: true`
  for dangerous ones.
- Every run persists a `ScriptRun` row (who, when, args, exit code, output tail) and
  streams output to the admin panel if realtime exists.
- Adding a script to the registry is a security decision — treat like adding an admin
  endpoint (permission + reauth + audit — `../security/audit-and-reauth.md`).

## Scheduler interplay

- Recurring work belongs in the job registry (`../jobs/scheduler.md`), not in a script
  someone must remember to run.
- Scripts and jobs may share the same underlying service function — CLI mirror pattern:
  `npm run job:<key>` calls the same handler the cron runs.

## Keep-in-sync rule

New script → add to `scripts/README.md` + the right category row here + the script-runner
registry if admin-triggerable.

[../database/migrations.md](../database/migrations.md) (backfill pattern).

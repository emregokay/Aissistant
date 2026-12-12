# Database backups

One backup routine, two callers: the nightly `db.backup` job and the manual
`npm run backup:db` (`scripts/ops/backup-db.ts`). Both run the same function, so one
rehearsed restore proves both. Dumps cover {{DB_ENGINE}} only — uploaded files and object
storage need their own copy.

## Configuration (env — names only)

| Key | Default | Meaning |
|---|---|---|
| `BACKUP_ENABLED` | `false` | registers the nightly `db.backup` job; production sets `true` |
| `BACKUP_CRON` | `0 3 * * *` | schedule, evaluated in `APP_TIMEZONE` |
| `BACKUP_DIR` | `./backups` | output directory — gitignored, created if missing |
| `BACKUP_RETENTION_DAYS` | `14` | dumps older than this (by mtime) are deleted after each run |
| `BACKUP_PG_DUMP` | `pg_dump` | dump binary; its major version must match the server |
| `BACKUP_DOCKER_CONTAINER` | empty | when set, the dump runs INSIDE this container via `docker exec` |

## What a run does

1. Builds `<project>-<ISO timestamp>.dump` in `BACKUP_DIR` with file mode `0600`.
2. Reads user, password and database name from `DATABASE_URL` (any `schema` query parameter is dropped).
3. Runs `pg_dump --format=custom --no-owner` — on the host with `--dbname <url>`, or through
   `docker exec -e PGPASSWORD=… <container> pg_dump …` when `BACKUP_DOCKER_CONTAINER` is set.
4. Streams stdout into the file; a non-zero exit fails the run with the first 500 characters of stderr.
5. Prunes old dumps and logs `DB_BACKUP_DONE { file, sizeBytes, pruned }`; the manual script exits 0 on
   that line and 1 on `DB_BACKUP_FAILED`.
<!-- IF:modules.jobs -->
6. The job returns `{ file, sizeBytes, pruned }` as its `JobRun.summary`; its cron fires in `APP_TIMEZONE`
   ([jobs/scheduler.md](jobs/scheduler.md) §Time zone and the business day).
<!-- /IF -->

## Restore — into an EMPTY database

```bash
pg_restore --clean --if-exists --no-owner --dbname "$DATABASE_URL" backups/<file>.dump
```

Then run the migration deploy step (applies anything newer than the dump) and restart every
process. Rehearse a restore before go-live and after every major database upgrade; record
date, operator and duration in the ops log.

## Rules

- HARD RULE: `npm run backup:db` runs before every production migration ([database/migrations.md](database/migrations.md)).
- HARD RULE: production keeps a copy OFF the database host (object storage, storage box, second
  server) under a credential that cannot delete or overwrite older copies. The job does not
  upload — the off-host copy is a separate, monitored step.
- Freshness: the newest successful run older than 26 h, a `FAILED` run, or no run at all each
  raise an alert. "No run" means the scheduler is not executing the job — check that a process
  with `BACKUP_ENABLED=true` runs it.
<!-- IF:integrations.healthchecks -->
- Nothing inside a dead scheduler can raise that alert: `db.backup` has a dead-man check ([integrations/healthchecks.md](integrations/healthchecks.md)).
<!-- /IF -->
- Dumps contain personal data: `BACKUP_DIR` lives on encrypted, access-controlled storage; `0600`
  is the minimum, not the policy.
- Several processes with `BACKUP_ENABLED=true` are safe only when the scheduler claims each run
  cross-process AND they share one `BACKUP_DIR`; otherwise enable backups on one process.
- Point-in-time recovery (WAL archiving) is required when the agreed RPO is under 24 h — decide
  per project and record the decision here.

## Verified copies

A dump that was never read back is a hope. Where the data is personal or the files matter:

- Files are in scope: the database and the stored files each get a bundle; the newest bundle of each kind is never pruned.
- Encrypted, not only `0600`: a fresh HKDF key per bundle, chunked AES-256-GCM with the header as associated data, a key ring
  separate from field keys, so a truncated or reordered bundle fails on read.
- Write `<name>.partial` and rename after exit 0, so a half dump never looks like a backup.
- The off-host copy is read back and compared by size and SHA-256 before its rename.
- A drill restores that copy into a throwaway database, compares row counts with the bundle's manifest and opens up to 5 stored
  files with the field keys. Its state is `DONE`, `DUE` or `OVERDUE` per month, and `OVERDUE` alerts.

## Anti-patterns

- A dump client older than the server (`server version mismatch`).
- Backups kept only on the database host, or under the same credential the application uses.
- Restoring into the live database while the API runs — restore into a fresh database, verify,
  then switch `DATABASE_URL`.
- A restore that was never rehearsed; a "backup" that is a schema-less CSV export.

See also: [operations/scripts.md](operations/scripts.md) ·
[environments/prod.md](environments/prod.md) ·
[database/soft-delete-and-retention.md](database/soft-delete-and-retention.md) ·
[operations/security-operations.md](operations/security-operations.md)
<!-- IF:modules.jobs -->
· [jobs/background-jobs.md](jobs/background-jobs.md)
<!-- /IF -->

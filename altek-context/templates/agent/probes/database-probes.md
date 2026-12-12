# Database probes

A database probe answers which databases a host holds, how large they are, how many sessions they have and when their last dump was written. It runs `SELECT` and reads file metadata. It creates nothing and never reads a dump: a dump is the whole database.

HARD RULE: a password never appears on a command line. `/proc/<pid>/cmdline` is readable by every user, and the server logs it too. It reaches the one `psql` process through that process's environment.

## Credentials

| Rule | Why |
|---|---|
| Read a credential file the host already holds, mode `0400`; never generate one | A probe does not create a secret |
| Derive the role name from the file name and pass it through a whitelist: `[a-z][a-z0-9_]*` | Text inside a file name must not become an argument |
| Try at most 6 candidates | Unlimited tries with wrong passwords trip the host's own lockout and slow the round |
| An unreadable file prints `pg.secret_denied` | "No password" and "not allowed to look" are different |
| A local socket under the `postgres` user needs no secret: try it first | Fewer secrets touched |
| No credential usable: print `pg.query_status=unavailable`, `db.count=unknown`, no list | An empty list would read "no databases" |

```bash
printf '%s\n' "$sql" | PGPASSWORD="$pg_secret" PGOPTIONS="$PG_SESSION_OPTIONS" \
  timeout "$SQL_TIMEOUT_SECONDS" psql -X -q -A -t -F '|' -w -v ON_ERROR_STOP=1 \
  -h 127.0.0.1 -U "$role" -d postgres 2>/dev/null
```

SQL goes in on stdin, away from `argv`. `-X` ignores a `.psqlrc`, `-w` never prompts, and `ON_ERROR_STOP` keeps a half result from reading as a whole.

## Session limits

```bash
readonly PG_SESSION_OPTIONS="-c statement_timeout=20000 -c idle_in_transaction_session_timeout=30000 -c lock_timeout=5000 -c default_transaction_read_only=on"
```

An inventory must not wait on a lock or hold a session. `default_transaction_read_only` is a seat belt against this script's own mistake and not a security boundary: a session can turn it off. The boundary is a role that has no write.

## The queries

| Question | Rule |
|---|---|
| Sizes | `pg_database_size` needs CONNECT and errors without it, which would lose the whole list. Ask first: `CASE WHEN has_database_privilege(d.datname, 'CONNECT') THEN pg_database_size(d.datname)::text ELSE 'denied' END` |
| A database that cannot be read | Stays in the list with `unreadable` and a reason. A missing row reads "does not exist" |
| Connections | A role without `pg_read_all_stats` sees part of `pg_stat_activity`, so a half count looks whole. Print the number only with the role or superuser, otherwise `pg.connection_counts=limited` and `unknown`. With full sight, no row for a database is a measured 0 |
| Matching a row | Whole field: `awk -F'\|' -v name="$db" '$1 == name'`, so `app` does not match `app_dev` |
| Templates | `WHERE NOT d.datistemplate` |

Every value goes through `san`: a database name holding `|` shifts the columns.

## Listeners

Which port and which address, from `ss -ltn` split by `awk` on the field, because "does the database listen publicly" is a security question and a pattern search that misses a line would write a clean report. `0.0.0.0:5432` and `127.0.0.1:5432` differ by exactly what matters: print the address. Judging it is the reader's job.

A database with no tool in this probe reports its port and states that nothing more was read.

## Dumps

Metadata only: `find -xdev -type f -printf '%T@|%s\n'`, with the exit code of `find` beside the numbers ([standards/shell-traps.md](standards/shell-traps.md)). Not "does a dump exist" but how old and how large. A zero-byte dump and a 4 GB dump look the same in a list, and a person with a broken backup takes no precautions.

A copy on the same machine is not a backup, and this probe cannot see another: it prints `report.offsite_copy=unknown` and says so. It does not imply clean.

## Under this repository's runner

<!-- IF:agent.runner=rootless -->
A rootless runner reads a credential only if its user was given one. Where it was not, the probe reports the `unavailable` above, and that is a correct measurement.
<!-- /IF -->
<!-- IF:agent.runner=root-owned -->
A root-owned runner still starts this probe under `{{AGENT_USER}}`: being able to read a credential is not a reason to run everything as root. Give the agent user read access to the one credential this probe needs.
<!-- /IF -->

## Anti-patterns

- `psql -c "..." "postgres://user:password@..."`, `PGPASSWORD=x` in a logged command.
- A `SELECT *` on anything a person wrote.
- `pg_dump` in a catalog probe.
- `sudo -u postgres`.
- A database removed from the list because it could not be read.

See also: [standards/output-contract.md](standards/output-contract.md) · [security/masking.md](security/masking.md) · [standards/parameters.md](standards/parameters.md)

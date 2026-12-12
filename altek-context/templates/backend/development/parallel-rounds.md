# Parallel rounds

Several agents working at once, in one checkout or beside one shared database. One agent's URL rewrite with BSD `sed` silently left `DATABASE_URL` on the shared database: migrations applied twice, the demo seed cleared every domain table, and the logins file was rewritten. Every rule here comes from a round like that one.

## The round table

Before the first agent starts, a table in the repo gives each agent its own of everything that collides:

| Agent | API port | Panel port | Redis DB | Database | Migration timestamp slot | Files it owns |
|---|---|---|---|---|---|---|

- A panel opens as `http://<agent>.localhost:<port>`: cookies are per host, so two sessions on `localhost` overwrite each other.
- Briefs and notes live in the repo, so an interrupted agent is relaunched from them.
- Every file has one owner. A shared file takes the smallest additive edit, and only by its owner or with its owner's word.

## Databases

HARD RULE: a database URL is written literally with the agent's own database name, never derived with `sed` or a regex, and `SELECT current_database()` runs before any migrate, seed or server start.

- A seed writes its logins to a path the agent names, never to the shared file.
- No agent resets, drops or truncates a database that is not its own.

## Processes

- The user's own system runs from a separate clone. In the shared checkout every saved file restarts their API, and code that expects a new column fails against their database.
- Nobody stops a process they did not start. An agent stops its own by exact PID.
- Tests keep their files out of the shared store ([development/testing.md](development/testing.md) §Rules from incidents), and a shared database's connection limit decides `--maxWorkers`.

## Commits

Only the coordinator commits: one part at a time, with explicit paths, after typecheck, lint and the part's tests pass on an export of the index. The export catches what a working tree hides: a folder an ignore rule kept out of git passed every check until a clean checkout failed to compile.

## Anti-patterns

- `DATABASE_URL=$(echo … | sed …)`.
- `git add -A` by an agent; `git stash`, `git reset` or a branch switch in a shared checkout.
- A second agent "just restarting" a server it found running.

See also: [development/testing.md](development/testing.md) · [development/fence-tests.md](development/fence-tests.md) · [database/migrations.md](database/migrations.md)

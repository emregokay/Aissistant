# Exit truth

How a job ended is written once, by the service manager's own hook, into one file. Everything else is a claim.

HARD RULE: the exit file a finish hook writes is the single truth of a job's outcome. `systemctl show`, a line of output, a marker or a timing never overrides it.

The table below was measured on systemd 257 in a container, with no real host involved. Re-measure when a host's major version differs.

## How a job starts

```bash
<!-- IF:agent.runner=root-owned -->
systemd-run --quiet --unit="$unit" --collect \
  -p User={{AGENT_USER}} -p Group={{AGENT_USER}} \
<!-- /IF -->
<!-- IF:agent.runner=rootless -->
systemd-run --user --quiet --unit="$unit" --collect \
<!-- /IF -->
  -p NoNewPrivileges=yes -p ProtectSystem=strict -p ProtectHome=read-only -p PrivateTmp=yes \
  -p "RuntimeMaxSec=$runtime" \
  -p "StandardOutput=append:/run/{{AGENT_NAME}}/$unit.out" -p "StandardError=append:/run/{{AGENT_NAME}}/$unit.out" \
  -p "ExecStopPost=+/srv/{{AGENT_NAME}}/runner/finish-hook.sh $unit" \
  /bin/bash "$script" "$@"
```

| Part | Why |
|---|---|
| `--collect` | A failed unit that stays loaded refuses its name: `Unit x.service was already loaded`. With it, the name is free once the unit ends |
| The unit name in `ExecStopPost` | systemd sets no variable that names the unit. A hook reading `$SYSTEMD_UNIT` gets nothing and writes nothing, silently. `%N` in a transient property arrives unexpanded, as the two characters |
| `+` on the hook | The hook otherwise inherits the job's user and its sandbox: under `ProtectSystem=strict` it can write nowhere, and no exit file appears. The job stays inside: a probe trying to write its own exit file gets `Read-only file system` |
| `RuntimeMaxSec` | Ends the job from outside. It is the envelope's `runtimeMaxSec`, or the entry's |
| A file, not stdin | A transient unit inherits no stdin: `bash -s` reads nothing and exits 0 |

Do not set `RemainAfterExit=yes`. A job that exits 0 then stays `active (exited)`, its hook does not run until someone stops the unit, and no exit file appears: only a failing job writes one. `RuntimeMaxSec` does not end that state either.

## What the exit file says

| How the job ended | `EXIT_CODE` | `EXIT_STATUS` | `SERVICE_RESULT` | Report |
|---|---|---|---|---|
| Exit 0 | `exited` | `0` | `success` | `exitCode: 0` |
| Exit 3 | `exited` | `3` | `exit-code` | `exitCode: 3` |
| `RuntimeMaxSec` reached | `killed` | `TERM` | `timeout` | `timedOut: true`, `exitCode: null` |
| `systemctl stop` | `killed` | `TERM` | `success` | `exitCode: null` |
| `SIGKILL` | `killed` | `KILL` | `signal` | `exitCode: null` |
| No file | | | | `exitCode: null`, `exitSource` not `exit_file`: never success |

Read `SERVICE_RESULT` for `timeout` first, then `EXIT_CODE`. `SERVICE_RESULT` alone calls a stopped job a success. A timeout is neither a success nor a plain failure: it says the work did not finish. Any other word systemd may write, such as `oom-kill` or `core-dump`, reads as `exitCode: null`.

## Why `systemctl show` loses

After `--collect`, `systemctl show` answers `LoadState=not-found`, `Result=success`, `ExecMainStatus=0` for every unit, including one that exited 3. An absent unit reads as a clean one. A running unit reads `Result=success` too. The file exists because this answer cannot be told from the truth.

Under `set -e` in a probe, a call killed by its own inner `timeout` is not a unit failure: the probe caught it, printed `unavailable` and exited 0, and the exit file says `success`. That is right: the job ran. What it could not measure is in its output.

## The hook

| Rule | Failure it prevents |
|---|---|
| Write a temp file in the same directory, then `mv` | A half-written file parses as nothing and makes a good run look uncertain |
| Exit 0 on every path | A failing `ExecStopPost` turns a good run into a failed unit: a missing hook reads `status=203/EXEC`, `Failed with result 'exit-code'` |
| Refuse a name holding `/` or `..` | The name becomes a path |
| Group `{{AGENT_USER}}`, mode `0640` | The file is root's; the loop only reads it |

Code: [examples/finish-hook.md](examples/finish-hook.md).

## Waiting for the file

The loop waits for the file, not for the unit: `runtimeMaxSec` plus a 15 s grace, then it reports with no file. It never treats silence as a result: a probe may print nothing for a long time, and how long the output has been quiet says nothing about the job.

The loop deletes nothing: `tmpfiles.d` ages exit and output files out after a day ([operations/systemd-units.md](operations/systemd-units.md)), and the list of seen ids stops a second report.

## Environment under a transient unit

| Variable | Without `User=` | With `User=` |
|---|---|---|
| `HOME` | empty | the account's home, whether or not it exists |
| `PATH` | `/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin` | the same |

So a default built on `$HOME` differs from a login shell, and a per-user setting is not there: `git config --global` does not apply, use `--system`. A tool's per-user daemon is found by its own home variable, set on purpose in the unit.

`StandardOutput=append:` sends nothing to the journal: `journalctl -u` is empty and following it shows a job that looks idle. Read the file.

## Markers are claims

A probe may print a marker line, a stage or a claimed result. Parse it as hostile input:

- A marker begins the line after trimming: a sentinel inside a line of output is not a marker.
- It carries a version. An unknown version is counted as malformed and applied to nothing.
- A field twice, an unknown event, an oversized line or a bad name is malformed: counted, reported, not applied.
- Control and ANSI characters are stripped before parsing, so a name cannot clear a screen.
- A later claim cannot erase an earlier one: a second `ok` does not undo a `fail`.
- Markers are capped, and the overflow is reported.

A marker that contradicts the exit file goes into `claimedVsActual` and is shown. Nothing else changes: the exit code wins in both directions.

<!-- IF:agent.runner=rootless -->
## Rootless

A plain user asking the system manager gets `Failed to start transient service unit: Access denied`. So a rootless runner uses the user's own manager: `loginctl enable-linger {{AGENT_USER}}` once at install, then `systemd-run --user`. The caller exports `XDG_RUNTIME_DIR="/run/user/$(id -u)"` itself: a unit file's `%U` is the manager's uid, so under the system manager it reads 0, and `systemd-run` fails with `Failed to connect to user scope bus`. The exit table above held under this shape, every row, and so did the hardening flags, started from a hardened system unit with `User=`.
<!-- /IF -->

## Anti-patterns

- `RemainAfterExit=yes` on a job, or a verdict read from `systemctl show` after `--collect`.
- A hook with no argument, or one reading `$SYSTEMD_UNIT`.
- `SERVICE_RESULT=success` read as success without `EXIT_CODE`.
- `grep ok "$output"` as a result.
- `> "$exit_file"` written in place.

See also: [operations/systemd-units.md](operations/systemd-units.md) · [standards/output-contract.md](standards/output-contract.md) · [protocol/results-and-measurements.md](protocol/results-and-measurements.md)

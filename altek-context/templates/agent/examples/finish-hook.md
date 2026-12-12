# Example: the finish hook and starting a job

How a job's ending reaches a file, and how the loop reads it. Rules and the measured table: [architecture/exit-truth.md](architecture/exit-truth.md). Ran under systemd 257 in a container, for every ending in that table, under both a system manager with `User=` and a user's own manager. Not yet on a host.

`runner/finish-hook.sh`:

```bash
#!/bin/bash
# runner/finish-hook.sh -- writes how one transient unit ended, as <unit>.exit.
#
# ExecStopPost with the unit name as its only argument: systemd sets no variable that
# names the unit, and a hook without the argument writes nothing, silently.
# Written atomically: a half-written file reads as unparsable and makes a good run look
# uncertain. Exits 0 on every path: a failing hook turns a good run into a failed unit.
set -u

readonly EXIT_DIR="${FINISH_HOOK_EXIT_DIR:-/run/{{AGENT_NAME}}/exit}"
readonly AGENT_GROUP="${FINISH_HOOK_GROUP:-{{AGENT_USER}}}"
unit_name="${1:-}"

# The name becomes a path: no separator, no parent directory.
case "$unit_name" in
  "" | */* | *..*)
    logger -t finish-hook "refused unit name" 2>/dev/null || true
    exit 0
    ;;
esac

tmp_file="$(mktemp "$EXIT_DIR/.exit.XXXXXX" 2>/dev/null)" || exit 0
{
  printf 'EXIT_CODE=%s\n' "${EXIT_CODE:-}"
  printf 'EXIT_STATUS=%s\n' "${EXIT_STATUS:-}"
  printf 'SERVICE_RESULT=%s\n' "${SERVICE_RESULT:-}"
} > "$tmp_file"
chgrp "$AGENT_GROUP" "$tmp_file" 2>/dev/null || true
chmod 0640 "$tmp_file" 2>/dev/null || true
mv -f "$tmp_file" "$EXIT_DIR/$unit_name.exit" 2>/dev/null || rm -f "$tmp_file"
exit 0
```

`runner/run-job.sh`:

```bash
#!/bin/bash
# runner/run-job.sh -- starts one verified probe as a transient unit and reads how it ended.
# Sourced by the agent loop. run_job prints three lines: exit code or null, timedOut, exitSource.
readonly HOOK="/srv/{{AGENT_NAME}}/runner/finish-hook.sh"
readonly RUN_DIR="/run/{{AGENT_NAME}}"
readonly GRACE_SECONDS=15

start_job() { # <unit> <runtime_max_sec> <script_path> [k=v ...]
  local unit="$1" runtime="$2" script="$3"
  shift 3
<!-- IF:agent.runner=root-owned -->
  systemd-run --quiet --unit="$unit" --collect \
    -p User={{AGENT_USER}} -p Group={{AGENT_USER}} \
<!-- /IF -->
<!-- IF:agent.runner=rootless -->
  systemd-run --user --quiet --unit="$unit" --collect \
<!-- /IF -->
    -p NoNewPrivileges=yes -p ProtectSystem=strict -p ProtectHome=read-only -p PrivateTmp=yes \
    -p "RuntimeMaxSec=$runtime" \
    -p "StandardOutput=append:$RUN_DIR/$unit.out" -p "StandardError=append:$RUN_DIR/$unit.out" \
    -p "ExecStopPost=+$HOOK $unit" \
    /bin/bash "$script" "$@"
}
# The exit file decides. EXIT_STATUS alone misreads a stop: systemctl stop writes
# killed, TERM and SERVICE_RESULT=success.
read_exit() { # <unit>
  local unit="$1"
  local file="$RUN_DIR/exit/$unit.exit" code="" status="" result="" key value
  if [ ! -f "$file" ]; then
    printf 'null\nfalse\nrunner\n'
    return 0
  fi
  while IFS='=' read -r key value; do
    case "$key" in
      EXIT_CODE) code="$value" ;;
      EXIT_STATUS) status="$value" ;;
      SERVICE_RESULT) result="$value" ;;
    esac
  done < "$file"
  case "$result:$code:$status" in
    timeout:*) printf 'null\ntrue\nexit_file\n' ;;
    *:exited:[0-9] | *:exited:[0-9][0-9] | *:exited:[0-9][0-9][0-9]) printf '%s\nfalse\nexit_file\n' "$status" ;;
    *) printf 'null\nfalse\nexit_file\n' ;;
  esac
}

wait_job() { # <unit> <runtime_max_sec>; 0 once the exit file exists, 1 at the deadline
  local unit="$1" now deadline
  now="$(date +%s)"
  deadline=$((now + $2 + GRACE_SECONDS))
  while [ ! -f "$RUN_DIR/exit/$unit.exit" ]; do
    now="$(date +%s)"
    [ "$now" -lt "$deadline" ] || return 1
    sleep 1
  done
}
```

`read_exit` prints what a result body needs:

| Exit file | Line 1, `exitCode` | Line 2, `timedOut` | Line 3, `exitSource` |
|---|---|---|---|
| `exited`, `0`, `success` | `0` | `false` | `exit_file` |
| `exited`, `3`, `exit-code` | `3` | `false` | `exit_file` |
| `killed`, `TERM`, `timeout` | `null` | `true` | `exit_file` |
| `killed`, `TERM`, `success` (a stop) | `null` | `false` | `exit_file` |
| `killed`, `KILL`, `signal` | `null` | `false` | `exit_file` |
| No file | `null` | `false` | `runner` |

A script path under `PrivateTmp=yes` is another trap: `/tmp` and `/var/tmp` are private to the unit, so a script placed there exits 127. The catalog lives under `/srv`.

A test without systemd feeds the hook the three variables directly, with `FINISH_HOOK_EXIT_DIR` set to a temp directory:

```python
env = {"PATH": "/usr/bin:/bin", "EXIT_CODE": "killed", "EXIT_STATUS": "TERM", "SERVICE_RESULT": "timeout",
       "FINISH_HOOK_EXIT_DIR": str(tmp_path), "FINISH_HOOK_GROUP": "nogroup"}
subprocess.run(["bash", str(HOOK), "unit-1"], env=env, check=True)
assert (tmp_path / "unit-1.exit").read_text() == "EXIT_CODE=killed\nEXIT_STATUS=TERM\nSERVICE_RESULT=timeout\n"
assert not list(tmp_path.glob(".exit.*")), "no temp file is left behind"
for bad in ("", "../x", "a/b"):
    assert subprocess.run(["bash", str(HOOK), bad], env=env).returncode == 0, "a failing hook fails the unit"
```

# Script standard

Every file in `scripts/probe/` is one Bash script, verifiable on its own, that runs with no privilege it did not start with. A complete one: [examples/probe-skeleton.md](examples/probe-skeleton.md).

HARD RULE: a catalog probe writes nothing. No file, no temp file, no service state, no firewall rule, no package. [development/safety-scanner.md](development/safety-scanner.md) turns a violation red, comments included.

## The head

```bash
#!/usr/bin/env bash
# probe/<name>.sh -- what it measures. READ-ONLY.
#
# Why it is safe, what it never reads, what it reports when it may not read something.
# Usage: <name>.sh [key=value ...]

set -euo pipefail
set -f
export LC_ALL=C
export LANG=C

readonly SCHEMA_VERSION=1
readonly SCRIPT_ID="probe/<name>.sh"
readonly CMD_TIMEOUT_SECONDS=8
```

| Line | Failure it prevents |
|---|---|
| `READ-ONLY` in the first 40 lines | A script that does not say what it is. The scanner checks it |
| `set -euo pipefail` | A failed command skipped silently, whose missing output reads as "no data" |
| `set -f` | A unit list expanded unquoted: `*` opened to the file names of the working directory, the asked unit vanished, and made-up `service=bin\|active` rows took its place |
| `LC_ALL=C`, `LANG=C` | A locale that changes the columns of `df`, `ps` and `date`, and a parser that breaks silently |
| `SCHEMA_VERSION` | A reader of an older output format guessing |

A probe that needs a file glob leaves `set -f` on and opens it around that one line:

```bash
set +f
cron_files=(/etc/crontab /etc/cron.d/*)
set -f
for cron_file in "${cron_files[@]}"; do
```

## A ceiling on every external call

HARD RULE: every external command runs under `timeout`. A call with no ceiling can hold the whole round.

```bash
if have timeout; then HAVE_TIMEOUT=1; else HAVE_TIMEOUT=0; fi
readonly HAVE_TIMEOUT
limited() {
  if [ "$HAVE_TIMEOUT" -eq 1 ]; then timeout "$@"; else return 127; fi
}
```

No `timeout` binary means no call, and the field reads `unavailable`: a missing number beats an unbounded one. `host.timeout_wrapper` says which it was.

| Call | Ceiling |
|---|---|
| `df`, `ss`, `ps`, `systemctl show`, `openssl x509`: cheap, healthy under 100 ms | 6–8 s |
| One `systemctl` question per unit | 4–5 s |
| `find` and `du` on a tree, `git status` | 20–45 s |
| `apt-get -s`, which alone takes 10–25 s | 25 s |
| `journalctl` over a window | 20–45 s |

A ceiling reached is never success: the field reads `unavailable`, or `partial` if something was read first. It is not a failure of the host either.

## Helpers repeat on purpose

Every probe carries its own `kv`, `have`, `san`, `limited` and whichever arithmetic helper it uses.

```bash
kv() {
  local key="$1"
  local val="${2-}"
  [ -n "$val" ] || val="$UNKNOWN"
  printf '%s=%s\n' "$key" "$val"
}
have() { command -v "$1" >/dev/null 2>&1; }
san() {
  local v="${1-}"
  v="${v//|/ }"
  printf '%s' "$v" | tr -d '\r\n'
}
```

A shared `lib.sh` is refused for three reasons: the manifest verifies one file per entry and a sourced file escapes that hash; a probe streamed to a host as one body has no other file to read; and a helper's change would change every probe's hash at once. What repeats is the helper, never a measurement: a reading belongs to one script.

## One script per cadence

A single probe with one interval fights every layer's real cost. A round that is meant to take seconds holds only what is cheap: `/proc`, `df`, one `systemctl` per unit. What costs more moves to a slower script, and the same field is not read in both, because two values from two moments on one screen read as a change that did not happen. A test holds the split: [development/testing.md](development/testing.md).

## Lists are bounded

A list carries a `MAX_*` ceiling. Keep counting past it, stop printing, and say so:

```bash
truncated_kv() { if [ "$2" -le "$3" ]; then kv "$1" no; else kv "$1" yes; fi; }

count=$((count + 1))
if [ "$count" -le "$MAX_REPORTED_ITEMS" ]; then kv item "$(san "$name")"; fi
...
kv item.count "$count"
truncated_kv item.truncated "$count" "$MAX_REPORTED_ITEMS"
```

A scan reads a capped number of lines too (`journalctl --lines=20000`): a counter that hit the ceiling is a lower bound, marked `capped`, because a saturated counter hides the rise it exists to show.

## Privilege

A probe never escalates: no `sudo`, no `su`, no setuid helper. What it may not read reads `permission_denied` or `unavailable` with a reason, and the scan goes on. It reports who it ran as (`probe.user`), because the same `0` means different things for different users.

A probe that needs a separate root helper measures whether the helper exists and reports it. It never installs one.

## Exit code

Once `result=begin` is out, the only exit is `exit 0` after `result=end`. A non-zero exit, or output with no end marker, means the script itself broke. What could not be measured is in the fields. Rejected parameters are no exception: [standards/parameters.md](standards/parameters.md).

## Dependencies

A probe assumes Bash, coreutils, `awk`, `tr`, `date`, `hostname`, `id` and nothing else. Every other tool is asked for with `have` and missing is a reported state.

| Tool | Rule |
|---|---|
| `jq` | Never assumed. Parse a tool's own JSON with `jq`, then `python3`, or report `parser_unavailable`. Never by hand: a wrong count is worse than none |
| `awk` | Debian's default is `mawk`. Stay inside POSIX awk, and test on the hosts' real one |
| `df`, `find -printf`, `stat -c`, `date -d` | GNU forms. A host without them reports `unavailable` |

## Anti-patterns

- `set -e` alone, or a probe with no `LC_ALL`.
- `source ./lib.sh`, `. "$DIR/common.sh"`.
- A call with no `timeout`, a `sleep` in a probe, a retry loop.
- `mktemp`, even under `/tmp`: a temp file is a write, and its content sits where others may read it.
- `exit 1` on a missing tool.

See also: [standards/output-contract.md](standards/output-contract.md) · [standards/shell-traps.md](standards/shell-traps.md) · [standards/probe-traps.md](standards/probe-traps.md)

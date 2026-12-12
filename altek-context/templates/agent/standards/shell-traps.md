# Shell traps

Bash under `set -euo pipefail` still produces false data if the fallback is written carelessly. Each row produced a wrong value in a real probe, or would have, and a test now holds it. What a tool's answer means is [standards/probe-traps.md](standards/probe-traps.md).

## Fallbacks that corrupt

| Written | Happens | Write |
|---|---|---|
| `x="$(tool \|\| printf unknown)"` for a tool that prints its answer with a failing exit | Both print: `inactiveunknown` | `x="$(tool \|\| true)"`, then `[ -n "$x" ] \|\| x=unknown` |
| `x="$(du -sb d \| awk '{print $1}' \|\| printf unknown)"` | Under `pipefail`, `du` exits 1 on one unreadable subdirectory and still prints the total: `12345\nunknown`, and the newline breaks the key=value line | The same: `\|\| true`, then fill only when empty |
| `count="$(tool \| awk 'END {print NR}')"` | `tool` failed and `awk` still prints `0`. A `git status` refused for dubious ownership read as "no modified files", the exact lie the probe exists to stop | Capture first, keep the exit code, count after: `raw="$(tool)" \|\| rc=$?` |
| `printf '%s' "$(tool)" \| wc -l` | One blank line counts as 1, so zero errors read as one | `printf '%s\n' "$raw" \| awk 'NF { n++ } END { print n + 0 }'` |
| `printf "$NA"` | A value used as a format: any `%` in it corrupts silently | `printf '%s' "$NA"` |
| `awk '{ print $1 + 0 }'` over nothing | Prints `0` | Test for empty before computing |

## Exit codes in a pipeline

Inside a command substitution, turn the flags off and print the producer's code beside the result. Without that, `pipefail` ends the subshell before the line that reports it:

```bash
summary="$(
  set +e
  set +o pipefail
  timeout "$SCAN_TIMEOUT_SECONDS" find "$dir" -xdev -type f -printf '%T@|%s\n' 2>/dev/null \
    | awk -F'|' 'NF { n++ } END { printf "%d", n + 0 }'
  printf '|%d\n' "${PIPESTATUS[0]}"
)"
```

`124` means the ceiling, anything else non-zero means incomplete. An incomplete scan prints `unknown`, not the number.

Keep the partial output of a scan and report it apart: `raw="$(timeout ... find ...)" || rc=$?` still holds the lines found so far, and those lines are `partial_*`, never the total.

## Variables that do not come back

| Written | Happens | Write |
|---|---|---|
| A choice made inside `$(...)`: `parser=jq` in a function called from a substitution | The assignment dies with the subshell: the field that names the parser was always empty | Choose in the main shell, before the substitution |
| `tool \| while read -r x; do n=$((n + 1)); done` | The loop runs in a subshell, and `n` stays 0 | A here-document: `while read -r x; do ...; done <<EOF_NAME` then `$raw` |
| `local x="$(tool)"` | `local` succeeds, so `set -e` sees no failure | `local x`, then `x="$(tool)"` |
| `local unit="$1" file="$DIR/$unit.exit"` | `$unit` expands before `local` runs, so it reads the caller's variable: a second job reported the first job's result | Two lines: `local unit="$1"`, then `local file=...` |

## Values that become code or rows

| Written | Happens | Write |
|---|---|---|
| `for unit in $units` with globbing on | `*` opens to file names | `set -f` |
| A process, file or database name printed raw | A `\|` shifts the columns, and a newline adds a forged key whose value overwrites a real one | `san` on every free-text value. A row's separators stay outside: `"$(san "$a")\|$(san "$b")"`, never `san "$a\|$b"` |
| `awk "... $value ..."` | The value is program text | `awk -v v="$value"` |
| `[ "$x" -gt 1 ]` on unchecked input | Ends the script, or takes the wrong side | `case "$x" in '' \| *[!0-9]*)` first |
| A `|| printf` beside `cut` on a row | The empty field shifts | Read fields with `cut -d'\|' -fN` into named variables and test each |

## The scanner shapes the code

| Written | Scanner says | Write |
|---|---|---|
| `awk '$3 > t'` | A `>` that is not `/dev/null` or a descriptor is a redirect | Reverse the comparison: `t < $3`. `NR != 1` for a header, `1 < NR` beside it |
| `# never run rm here` | The word `rm`, comment or not | Say it without the word: `# deletes nothing` |
| `cmd 2>&1 >/dev/null` | Allowed; it means what it says, so read it twice | `cmd >/dev/null 2>&1` |

Fix the wording, not the scanner. If a real read-only form is caught, add it to the quiet samples of [development/safety-scanner.md](development/safety-scanner.md) in the same commit.

## Portability

- `declare -a x=()` then `${x[@]+"${x[@]}"}`: an empty array under `set -u` stops Bash before 4.4.
- `mapfile` and `read -d` are Bash 4 forms: a tool run on a workstation may meet 3.2 on macOS, a host never should.
- `awk`: stay inside POSIX. Debian's default is `mawk`; `[[:space:]]` and `printf "%d"` on values above 2^31 work on mawk 1.3.4 (measured) and not on 1.3.3.
- `sed -E` is on both GNU and BSD; the `I` flag and the `c\` one-liner are GNU only. A sed that runs only on hosts may use them, and its test must run on GNU.
- `date -d`, `stat -c`, `find -printf`, `df -B1` are GNU: a test on macOS stubs them.

## Anti-patterns

- `2>/dev/null || echo 0`.
- A `| wc -l` anywhere in a probe.
- A value printed with `echo`: some values start with `-n`.
- `set +e` for the whole script, to stop it from failing.

See also: [standards/script-standard.md](standards/script-standard.md) · [standards/coding-style.md](standards/coding-style.md) · [development/testing.md](development/testing.md)

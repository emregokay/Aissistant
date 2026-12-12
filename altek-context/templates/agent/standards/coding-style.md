# Coding style

Bash for what runs on a host; Python with pytest for tests, on CI and the workstation only.

## Names

| Thing | Form | Example |
|---|---|---|
| A probe file | lower-case, hyphens, `.sh` | `disk-report.sh` |
| A constant | `readonly UPPER_SNAKE` | `CMD_TIMEOUT_SECONDS` |
| A variable | `lower_snake`, English | `disk_max_pct` |
| A function | `lower_snake` verb, or the short helpers `kv`, `have`, `san`, `limited` | `usage_pct` |
| An output key | dotted lower-case, the unit in the name | `disk.max_used_pct`, `backup.age_seconds` |
| A here-document delimiter | `EOF_<SECTION>` | `EOF_DISK` |
| A `read` field not used | a leading `_` | `_cap` |
| A test override | `PROBE_<THING>`: a read-only path only | `PROBE_PROC_DIR` |

## Layout of a probe

Head comment, options, constants, helpers, parameters, `result=begin`, identity, one block per section in the order it is printed, `result=end`, `exit 0`. A section is headed by a one-line comment and is self-contained: it reads its own tool and prints its own `.status`.

```bash
# --- inodes ----------------------------------------------------------------
# Free bytes and no inodes: the host cannot create a file.
if inode_raw="$(limited "$CMD_TIMEOUT_SECONDS" df -PiB1 2>/dev/null)"; then
```

Two-space indent. `case` patterns align under `case`. One statement per line except a guard: `[ -n "$x" ] || continue`.

## Quoting and tests

- Quote every expansion, except a list split on purpose under `set -f`, and say so in the line above.
- `[ ]` in probes, `[[ =~ ]]` only where a regex is the point, outside the probes.
- `printf`, never `echo`.
- `$(...)`, never backticks.
- Numbers in `$(( ))`, decimals in `awk`.
- `local` on its own line when the value comes from a command.
- `readonly` for what never changes; a test override is the one non-`readonly` root.

## Comments

A comment gives the reason, and most of them name the failure: "Bytes, never -h: 12G/40G holds no percent". Where the same reason applies to several lines, say it once at the block. A probe's comments carry its history of what went wrong, because the next author will otherwise simplify the fix away.

- English only, ASCII only: a probe's bytes are hashed and read on hosts.
- No host name, no address, no customer, no person, no ticket number.
- No forbidden word from the scanner: it scans comments on purpose.
- No `TODO` without an owner in [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md).

## shellcheck

CI runs it with no exclusion file. A suppression sits on the line above, with its reason:

```bash
# shellcheck disable=SC2086  # DF_EXCLUDES is a constant list of flags
if df_raw="$(limited "$CMD_TIMEOUT_SECONDS" df -PB1 $DF_EXCLUDES 2>/dev/null)"; then
```

## Tests

One file per concern: `test_script_safety.py`, `test_probe_behaviour.py`, and `test_contract.py` where a client exists. A test's name states the failure it prevents, and its docstring says what went wrong without it. Real addresses never appear: use the documentation blocks of RFC 5737 (`192.0.2.0/24`) and names like `host-a`.

## Anti-patterns

- A clever one-liner where a named variable would explain the value.
- A comment restating the command.
- `function foo {`, `[ x$a = xb ]`, `let`, `expr`.
- Color, `tput`, progress output, anything meant for a terminal.
- A non-ASCII character in a shell file.

See also: [standards/script-standard.md](standards/script-standard.md) · [standards/shell-traps.md](standards/shell-traps.md) · [development/safety-scanner.md](development/safety-scanner.md)

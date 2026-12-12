# Output contract

What a probe prints is the only thing it hands over. The contract has two forms, both between the same markers, and one rule: what was not measured never looks measured.

HARD RULE: a value that was not measured is `NA` or `unknown` with a reason, never `0`. A zero reads as "nothing wrong": a chart draws it, a threshold passes it, a person believes it.

## Markers

```
result=begin
...
result=end
```

A session cut short leaves half an output, and a half reads as a whole whose last fields are absent, which is unmeasured reading as measured. So:

| Reader sees | Means |
|---|---|
| Lines before `result=begin` | Noise from a login banner or a shell warning: ignored |
| No `result=end` | Truncated. The whole output is unusable, its layer reads unknown |
| Lines after `result=end` | Ignored |
| Non-zero exit with a complete output | The exit wins, and the output is kept for reading |

## Key=value form

The default. It needs no tool on the host, a partial output still parses, and splitting a line is one line of code. Hand-written JSON breaks on a quote in a process name, and the reader then misreads it silently.

```
schema=1
script=probe/system-fast.sh
collected_at_epoch=1793778656
host.name=example
host.timeout_wrapper=available
disk=/|/dev/vda1|62671097856|11217428480|48236953600|18.9
disk=/data|/dev/vdb1|1000|896|104|89.6
disk.count=2
disk.max_used_pct=89.6
disk.status=ok
```

| Rule | Why |
|---|---|
| The five head keys above come first, always | The reader knows the shape, the age and the host before anything else |
| A dotted lower-case key per fact; `<section>.status` and `<section>.reason` per section | A section can fail alone |
| A repeated key is a row list; a row's fields split on `\|` | Rows stay greppable |
| Every free-text value goes through `san`, also in `jq` and `python3` branches | The reader keeps the last value of a key: a process named `api\nreboot.required=no` would overwrite a real reading |
| `collected_at_epoch` is the host's clock, printed | Ages of what the host reports are computed from it, and a skew is visible |

## One JSON form

For a probe answering several questions in one call, whose reader wants types and has no rows: `result=begin`, one object, `result=end`. One such probe: [probes/deploy-gates.md](probes/deploy-gates.md).

```bash
FIELDS=()
jesc() {
  local v="${1-}"
  v="${v//\\/\\\\}"
  v="${v//\"/\\\"}"
  printf '"%s"' "$(printf '%s' "$v" | tr -d '\000-\037')"
}
adds() { FIELDS+=("$(jesc "$1"): $(jesc "${2-}")"); }
addn() { FIELDS+=("$(jesc "$1"): ${2:-0}"); }
```

Fields gather in an array and print once at the end, so a half never escapes. Escape backslash and quote, drop control characters: a bare one makes the JSON invalid. The reader checks `schema` and refuses a version it does not know.

## Words instead of numbers

| Word | Meaning | Reader does |
|---|---|---|
| `NA` | A number that could not be computed | `None` |
| `unknown` | A text value that could not be read; `kv` writes it for an empty value | `None` |
| `<section>.status=ok` | Measured, whole | Uses the values |
| `partial` | Some sources read, some not | Treats counts as a lower bound, never as a total |
| `capped`, `truncated=yes` | A ceiling was reached | The same |
| `unavailable` + `.reason` | Tried, no answer: a timeout, a missing tool, an unreadable file | Unknown |
| `permission_denied`, `denied` | Not allowed | Unknown, never "empty" |
| `skipped` + `.reason` | Not run on purpose, such as a check only root may run | Unknown, never a failed check |
| `not_installed` | The tool is absent: a fact | No reading, no alarm |
| `not_asked` | The caller did not ask | No reading, and not "unknown" either |

`.reason` is one English lower-snake word: `ss_failed_or_timeout`, `socket_missing`. A reader may show it; nothing parses free text.

A state word comes from the reader's vocabulary. An invented word reads as unknown there, and something measured then looks unmeasured: a gates script once printed `measured` and `skipped` to a reader that knew neither, and every such gate stayed unknown. A test pins the list on both sides.

## When zero is the truth

A real zero is printed as a number. Say why in a comment, because the next reader will doubt it.

| Reading | Value | Why |
|---|---|---|
| Swap not configured | `swap.used_pct=0.0` | Printing `NA` on every host would be noise |
| `/var/run/reboot-required.pkgs` absent | `reboot.pkg_count=0` | The file exists only when something is pending |
| The same file present but unreadable | `unknown` | Writing 0 would overwrite what is true |
| No row for this database in the activity view | `0` connections | The view was read, and it has no row |

## What a number means

- Print raw values beside the rate: `disk=<mount>|<fs>|<total>|<used>|<avail>|<pct>`. A rate alone cannot be rechecked.
- Keep the tenth: `89.6`. Rounded to 89 it silently misses a threshold of 90. Compare in the script on tenths or in `awk`, print the text.
- Name the unit in the key: `.bytes`, `.seconds`, `.pct`, `_kb`, `.age_seconds`.
- A measurement's scope is part of it. A count of root-owned runtimes prints the list it watched: `root_app.watched_runtimes`. A binary outside the list is outside the measurement, and outside is not clean.
- Say what was not run, in a field: `audit.state=not_run`, `report.offsite_copy=unknown`. An absent key reads as passed.

## The host measures, it does not decide

No output key holds a verdict. `disk.status=ok` says the measurement worked and nothing about the disk. A flag worked out from a threshold is allowed only when the threshold came as a parameter and is printed beside the raw value, so the reader can decide again: `backup=<dir>|...|<age>|...|<stale>` with `report.stale_hours=48`.

## Schema version

`schema=1` counts the meaning of the keys. Renaming a key, changing a unit, or changing a row's field order raises it, in the same commit as the reader. Adding a key does not.

## Anti-patterns

- `used=${used:-0}`, `awk '{ print $1 + 0 }'` over an empty input, `${count:-0}` printed as a count.
- A status line reading `ok` after a command that timed out.
- A row with a free-text field that skipped `san`.
- A list cut at its ceiling with no `truncated` key.
- `echo '{"disk": '$pct'}'`, or any JSON built by concatenation outside `adds` and `addn`.

See also: [standards/script-standard.md](standards/script-standard.md) · [standards/probe-traps.md](standards/probe-traps.md) · [development/testing.md](development/testing.md)

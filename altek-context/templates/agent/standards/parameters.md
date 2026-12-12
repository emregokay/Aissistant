# Parameters

A probe takes `key=value` arguments and nothing else. They arrive as a list, never as shell text, and the probe validates them again even though the sender already did: a check that lives on one side is absent the day that side is skipped.

HARD RULE: a rejected argument measures nothing. The probe prints `probe.state=rejected`, `probe.reason=<word>` and `result=end`, and exits 0. Half a set of measurements reads as a partial pass.

## Parsing

```bash
units="$DEFAULT_UNITS"
arg_error=""
for arg in "$@"; do
  case "$arg" in
    units=*) units="${arg#units=}" ;;
    *) arg_error="unknown_argument" ;;
  esac
done
```

An unknown key is refused, never ignored: a typo must not produce a measurement of something else. A value out of range is refused too, never replaced by a default: someone who asked for 48 hours must not receive the answer for 24 labelled as an answer.

| Case | `probe.reason`, or the field's state |
|---|---|
| A key the script does not declare | `unknown_argument` |
| A value failing the value rule | `invalid_value` |
| A path that is not absolute, or outside its root | `invalid_path`, `outside_root` |
| A number that is not one, or out of range | `rejected_not_numeric`, `rejected_out_of_range` |

## The value rule

```bash
safe_value() {
  case "${1-}" in
    "" | -* | *..* | *[!A-Za-z0-9._/:=-]*) return 1 ;;
  esac
  return 0
}
```

| Refused | Why |
|---|---|
| A leading `-` | The value reaches a tool as an argument, and `getopt` permutes: `systemctl is-active --host=other` connects to another machine. Quoting does not help, because the shell is not the one parsing it |
| `..` | A path escaping its root |
| Anything outside the set | The one set a sender and this script both hold, so a value that passes there passes here |

Add `--` before the value on every call that takes one: `systemctl is-active -- "$unit"`, `sha256sum -- "$file"`. Both defences stay: `--` is not honoured by every tool, and the value rule does not cover a path read from a file a stranger wrote.

## Paths

A path parameter is absolute and is checked against a constant root with its trailing slash, because `/srv/x/scripts/deploy` as a prefix accepts `/srv/x/scripts/deploy-evil/`:

```bash
readonly SCRIPT_ROOT="/srv/{{AGENT_NAME}}/scripts/deploy/"
case "$deploy_script" in
  "$SCRIPT_ROOT"*) : ;;
  *) arg_error="outside_root" ;;
esac
```

## Lists

A list value uses `:`, because the set has no space and no comma: `units=ssh:nginx`. Split it only under `set -f`:

```bash
for unit in ${units//:/ }; do
```

## Numbers

Check digits first, then the range. A non-numeric value handed to `[ "$x" -gt 1 ]` either stops the script under `set -e` or takes the wrong branch.

```bash
case "$1" in
  '' | *[!0-9]*) window_status="rejected_not_numeric" ;;
  *) if [ "$1" -lt 1 ] || [ "$1" -gt "$MAX_WINDOW_HOURS" ]; then window_status="rejected_out_of_range"; else window_hours="$1"; window_status="ok"; fi ;;
esac
```

<!-- IF:agent.manifest -->
## In the manifest

Each entry declares its parameters ([catalog/script-catalog.md](catalog/script-catalog.md)), and the runner validates against them before starting the probe. The regex is matched against the whole value and is written once for two engines, the backend's ECMAScript and Bash's POSIX ERE, so keep to what both read the same: character classes, `+`, `*`, `{m,n}`, `|`, groups. `\d`, `\w`, `\b`, `(?:` and lookaround are refused by a test: in Bash they mean something else or nothing. Not yet run on a host.

`mode` is reserved for the runner. Never declare it.
<!-- /IF -->

## Anti-patterns

- `"$1"` as a positional meaning: a shifted argument silently measures something else.
- `eval`, `$(...)` over a parameter, or a parameter inside an `awk` program text: pass it with `-v`.
- A silent fallback to the default on a bad value.
- Validating only on the sender's side.
- `--` without the value rule, or the value rule without `--`.

See also: [standards/script-standard.md](standards/script-standard.md) · [examples/probe-skeleton.md](examples/probe-skeleton.md)

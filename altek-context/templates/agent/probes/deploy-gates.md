# Deploy gates probe

One read-only call that answers what must be known before a deploy starts: prerequisites, identity, repository, disk, backup, service. It measures, and the reader decides. This probe starts nothing: a deploy is a write and is out of scope here ([MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Out of scope).

HARD RULE: this probe never decides. The thresholds and the per-environment rules (a block in production, a warning in development) live with the reader: text a host wrote cannot be where a gate passes.

## Why one call, one object

Six calls are six moments and six chances of a half answer. One call gives one moment and one JSON object between the markers ([standards/output-contract.md](standards/output-contract.md) §One JSON form). A cut session leaves no end marker, and every gate reads unknown.

## The three values

Each gate carries whether it was measured, apart from what it found. "The gate could not run" and "the gate passed" look alike, and the second would be a lie:

| On the host | Reader |
|---|---|
| A state word and raw values | `pass`, `fail` or `unknown`, each `unknown` with a reason |
| `not_asked`: the caller did not ask | Not a failure, and not measured |
| `unknown`, `denied`, `timeout`, `incomplete`: tried and got no answer | `unknown`: blocks production, warns in development |

An unknown state word reads `unknown` on the reader's side, so a guessed word turns something measured into something unmeasured. Words come from one list, pinned on both sides by a test.

## Rejected parameters

```bash
if [ -n "$arg_error" ]; then
  adds gates.state "rejected"
  adds gates.reason "$arg_error"
  emit_json
  printf '%s\n' "result=end"
  exit 0
fi
```

A rejected argument measures nothing. A half set of gates would show some as passed, the most dangerous output there is. `gates.state=rejected` reads as a failed prerequisite.

The deploy script's path is checked against a constant root with its trailing slash ([standards/parameters.md](standards/parameters.md) §Paths): a value written into a pipeline definition cannot name a program elsewhere. `service` also goes through the value rule, and a bad one reads `service.state=invalid_name` and is a failure: `--host=other` is not a name.

## The gates

| Gate | Reads | Rules |
|---|---|---|
| Prerequisites | The script present and executable, a tool list, tool versions | `script_present=no` and `unknown` are different. Missing tools are named |
| Identity | Host name and the host key's fingerprint, `ssh-keygen -l -f` on the public file | A cloned image shares a name, so read both. The reader compares: the expected value is not on this host. A missing expected value is `unknown`, a mismatch a failure |
| Repository | `git rev-parse HEAD`, branch, dirty COUNT | See below |
| Disk | `df -PB1 <path>`: total and free bytes | The threshold is the reader's. A missing path is `missing_path` |
| Backup | Newest file's age and bytes, file count | Measured even when the gate is off: a rollback's honesty needs the age visible. `empty`, `denied`, `dir_missing`, `timeout`, `incomplete`, `clock_skew` are all different words |
| Service | `systemctl is-active -- <unit>`, or the process manager's table | The manager's table, `pm2 list --no-color`, and never `jlist`: it carries environments. Only a recognised state word is reported; anything else is `unknown` |

## Git

- `git --no-optional-locks`: without it even `status` writes an index refresh.
- Read the state in steps: tool missing, `missing_dir`, `denied`, `not_a_repo`, then values. A step failing midway is `partial`, not `ok`.
- `dubious ownership`: git refuses a tree another user owns and prints nothing, and an empty answer reads "no branches" or "clean". Report `safe.directory` from `git config --system --get-all safe.directory`. `--global` is not read under a transient unit, which has no usable `HOME`.
- Print how many files are dirty, never which: names carry secrets too (`.env.production`), and a count answers the question.
- No network: `fetch` is a write and a delay. What the remote holds is the reader's question.

## What it reports as not run

A dependency audit takes 10–60 s and reaches the network, so it is a separate call. Its absence is stated: `audit.state=not_run`, `audit.reason=separate_call`. If the key were missing, a parser could read the gate as passed.

## Tests

Run the script for real on the rejected paths, because those need no GNU tool: a path outside the root reads `rejected`; `service=--host=other` reads `invalid_name`; the output parses as one object. The reader's tests cover truncated output, a `schema` it does not know, a text where a number belongs and every state word.

## Anti-patterns

- Any key holding `pass`, `fail` or `blocked`.
- A default value for a gate that did not run.
- A second call for a gate that belongs in this one.
- `git status | wc -l`.

See also: [standards/output-contract.md](standards/output-contract.md) · [standards/parameters.md](standards/parameters.md) · [standards/probe-traps.md](standards/probe-traps.md)

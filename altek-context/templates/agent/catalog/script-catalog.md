# Script catalog

Everything that runs on a host is one entry of this catalog: a key, a file, its hash and its typed parameters. The platform chooses an entry and validated values; the host verifies and runs. No command text exists anywhere on the path.

The structure rules of the manifest belong to the backend, which imports it: its `domain/scripts-and-command-policy.md` and `contracts/script-manifest.schema.json`. This doc is what a producer must do to pass them.

## Source

`catalog/entries.json` is written by hand, one object per script. `path` and `sha256` are absent: the build computes them, because a typed hash is a hash nobody checked.

```json
{
  "key": "probe.system_fast",
  "kind": "probe",
  "file": "system-fast.sh",
  "privilege": "none",
  "writes": false,
  "description": "Uptime, memory, disk and unit states.",
  "runtimeMaxSec": 60,
  "params": [
    { "name": "units", "description": "Units to ask about, colon-separated.", "required": false, "regex": "[A-Za-z0-9._:@-]{1,180}" }
  ]
}
```

| Field | Rule for a producer |
|---|---|
| `key` | Dotted lower-case words, at least one dot. It never changes and is never reused: another script takes a new key |
| `kind` | `probe` is the only kind this rulebook produces. A kind is a directory under `scripts/` and a root on the host |
| `file` | Flat, lower-case first character, `.sh`: the envelope's `scriptPath` pattern admits nothing else, and the backend's import refuses a name it cannot carry |
| `privilege` | `none`: read-only probes run under `{{AGENT_USER}}` |
| `writes` | `false` |
| `runtimeMaxSec` | 30 to 21600, and the probe's real worst case: the sum of its ceilings. A probe that needs less still declares at least 30 |
| `dryRun` | Absent on a read kind |
| `params` | Every argument the script parses, no more. `mode` is reserved. The regex: [standards/parameters.md](standards/parameters.md) §In the manifest |
| `description` | What it measures, in the language the panel shows |

Do not list an entry that names anything a script will not run. The backend's policy classifies each key, path and literal value, so a forbidden host named in a catalog refuses the whole import.

## Adding a probe

1. Write `scripts/probe/<name>.sh` from [examples/probe-skeleton.md](examples/probe-skeleton.md).
2. Add its behaviour tests with stub commands, then run the scanner: [development/testing.md](development/testing.md).
3. Add the entry. A script with no entry and an entry with no script both fail the suite.
<!-- IF:agent.gateway -->
4. Add its metric rows if a timer runs it: [protocol/results-and-measurements.md](protocol/results-and-measurements.md).
<!-- /IF -->
5. Build and sign: [catalog/manifest-signing.md](catalog/manifest-signing.md).

## Changing or retiring one

Changing a script changes its hash, so it needs a new manifest. A changed output key raises `schema` in the same commit as its reader. Retiring deletes the entry; the backend keeps the old row as retired, and the key stays spent.

## Cadence is not in the catalog

An entry says what can run. When it runs is a timer, in `units/` ([operations/systemd-units.md](operations/systemd-units.md)), or an operator's request.

## What a catalog script never contains

The scanner's list, comments included. For deletion the rule goes further: no `rm`, `rmdir`, `unlink`, `shred` or `truncate` in any catalog script of any kind. [development/safety-scanner.md](development/safety-scanner.md).

## Anti-patterns

- A catalog entry that takes a free-text argument or a whole command as a value.
- `regex: ".*"`.
- A hash typed by hand, or a script edited after the build.
- `systemctl stop <unit>` as a parameter: a write is a separate kind, and this rulebook has none.
- One script behind two keys.

See also: [catalog/manifest-signing.md](catalog/manifest-signing.md) · [standards/parameters.md](standards/parameters.md) · [architecture/pull-model.md](architecture/pull-model.md)

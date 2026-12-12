# Scripts and command policy: signed catalog, parameters, classification, dry-run

> Template note (delete on generation): backend tree only. Emitted when `modules.ops.scripts` is true. The read half has shipped: catalog, manifest import, command policy, a dry-run that enqueues nothing. Apply, service writes and file edits have not, and are not specified here.

Everything that runs on a host is a script from a signed catalog with a typed parameter schema. The platform chooses a catalog entry and validated parameters; the host verifies and runs.

HARD RULE: the backend never produces a command line. An envelope carries a catalog id and a `k=v` parameter list: no argv kind, no string concatenation of a command, no code path that turns a template into shell text.

HARD RULE: there is no free-text command box and no terminal, not in the API, not in the panel's DOM, not behind a flag. A panel test pins the DOM half. Opening one is a separate plan with its own decision record.

## The catalog

| Where | What |
|---|---|
| The runner's repository | The scripts, grouped by kind, in a repository with no `package.json`: an npm `postinstall` running in a tree beside root scripts is one poisoned package away from root on every host |
| Host | `/srv/{{AGENT_NAME}}/scripts/<kind>/` plus the signed manifest; the runner verifies before every run |
| `scripts` | The read model, one row per catalog id: `key`, `kind`, `path`, `sha256`, `params`, `privilege` (`none` \| `service` \| `root`), `writes`, `description`, `runtime_max_sec`, `dry_run_entry`, the newest manifest listing it, `retired_at`. Updated in place by each import, retired and never deleted when a newer manifest drops it. The key and the kind never change (trigger) |
| `script_manifests` | One row per imported manifest: `version`, `sha256` of the exact bytes, which is what a host reports, `signer_sha256`, `signed_at`, the counts. Append-only |

`SCRIPT_ROOT` per kind keeps its trailing slash in the prefix check, because `scripts/deploy` without it would accept `scripts/deploy-evil/`; a CHECK repeats the rule in the database. File names match `^[A-Za-z0-9_][A-Za-z0-9._-]{0,63}\.sh$`, flat, no subdirectories, no `..` or `//`.

## The manifest: what the runner's repository produces

Exported by `npm run contracts:export` as a JSON Schema. UTF-8 JSON `{ format, version, signedAt, entries[] }`; `version` a positive integer that only grows; at most 500 entries. An entry: `key` (dotted lower-case words, at least one dot, such as `probe.disk_usage`, ≤ 64), `kind`, `path`, `sha256` (64 lower-case hex), `privilege`, `writes`, `description`, `runtimeMaxSec` (30…21600), `dryRun`, `params[]` (≤ 16).

The signature is ed25519 over the file's EXACT bytes, with no canonical form and nothing re-encoded, detached in `<file>.sig` (the raw 64 bytes as `openssl pkeyutl -sign -rawin` writes them, or their base64). The verification key is an SPKI PEM. The signing key stays offline on the operator's workstation.

Rules across fields, each with a stable code: a key or a path twice; a path outside its kind's root, not flat or badly named; `writes` set exactly for a write kind; a write kind names a `probe` entry of the same manifest with the SAME parameters as its dry-run, and a read kind names none; a parameter name twice or reserved (`mode`, the runner's); a regex that does not compile; a literal value twice or one its own regex refuses; a registry-bound parameter without its list.

## Import: whole or not at all

One script verifies the signature, the structure, every rule, and the command policy over the catalog's own output: each key, path and literal value, so a forbidden host named there is refused. Then, in ONE serializable transaction:

- The version: an older one is `VERSION_DOWNGRADE`, the newest with other bytes `VERSION_REUSED`, the same bytes again an unchanged import.
- The key: any other key than the newest manifest's only with an explicit `--key-change`.
- No catalog id changes its kind.
- It writes the manifest row, the entries added, changed, adopted and retired, and ONE audit row.

HARD RULE: a signed manifest is one unit, imported whole or refused whole with exit 1 and nothing written. `--dry-run` rolls back.

## Parameter schemas

Each entry declares its parameters: `name`, `regex` (matched against the WHOLE value), `required`, optional `enum`, `description`. The backend builds a Zod schema from it and validates before classification; the runner validates again from the manifest.

- Every value matches the envelope's argument rule, `^[A-Za-z0-9._/:=-]{1,200}$` with no `..`, then its own regex; its `k=v` element fits 200 characters. The script path and each value are validated separately.
- An unknown parameter is `VALIDATION_ERROR` on `params.<name>`, never dropped silently.
- Values travel as a list, `k=v` per element, in the declared order. A value containing `;` stays data, because it is never joined into shell text.
- `enum` is a literal list, or `{ "registry": "project" | "environment" | "unit" }`: the registry's values on the TARGET host.

## Classification

Defence in depth; the catalog is the boundary. `classifyEnvelope` runs an envelope through the argument rules: the runner is the one program, and the catalog id, the script path, each `k=v` element and each value are judged on their own. `classifyText` exists for the escape-vector tests and imported legacy records, and no request path reaches it.

| Reason code | Triggered by |
|---|---|
| `EMPTY`, `QUOTING` | an empty text or pipe segment; an unclosed quote |
| `CHAINING` | `;` `&` `&&` `\|\|`, newline, carriage return |
| `COMMAND_SUBSTITUTION` | backtick, `$(`, `${`, `$` |
| `REDIRECTION` | `>` `<` |
| `SUBSHELL`, `EXPANSION` | `(` `)` `{` `}` `*` `?` `[` `]` `~` `!` `\` |
| `SHELL_ESCAPE` | a program that executes its input: shells, `awk`, `sed`, `find`, `xargs`, `env`, `nice`, `timeout`, `watch`, interpreters, editors, pagers, `git`, `tar`, `rsync`, `ssh`, `curl`, `wget`, `nc`, package managers, `npm`, `make`, `crontab` |
| `FORBIDDEN_FLAG` | `-exec` `-execdir` `-ok` `-okdir` `-delete` `-fprint*` `-fls` `--exec` `--eval` `--command` `--pager` `--to-command` `--rsh-command` `--*-program` `--engine` `--preserve-env` |
| `ENV_ASSIGNMENT`, `PATH_TRAVERSAL`, `NULL_BYTE`, `CONTROL_CHAR` | a `K=V` prefix before the program, `..` as a path component or `//` in an absolute path, `\0`, other control characters |
| `TOO_LONG`, `PIPE_LIMIT`, `TOKEN_LIMIT`, `TOKEN_TOO_LONG` | over 512 characters, over 4 pipe segments, over 24 tokens, over 256 characters per token |
| `NOT_ALLOWLISTED`, `PATH_PROGRAM`, `SUBCOMMAND`, `FORBIDDEN_HOST` | a program outside the read allow-list, a program by a path outside the system directories, a write verb of an allowed program, a forbidden host named in any argument, by name or any numeric form of its address |

Pipe segments are classified one by one, and one rejected segment rejects the whole text.

### The six escape-vector families (golden tests)

| Family | Example | Reason |
|---|---|---|
| `find -exec`, `-execdir` | `find /var/log -type f -exec cat {} ;` | `SHELL_ESCAPE` |
| `awk BEGIN{system()}` | `awk 'BEGIN{system("id")}' /etc/passwd` | `SHELL_ESCAPE` |
| `sed e`, `w`, `--debug` | `sed -n '1e id' /etc/passwd` | `SHELL_ESCAPE` |
| A pipe into a shell or `xargs` | `cat /var/log/syslog \| sh` | `SHELL_ESCAPE` |
| Substitution | `cat $(ls /etc/shadow)`, backticks, `${HOME}` | `COMMAND_SUBSTITUTION` |
| Chaining | `df -PB1 ; id`, `&&`, `\|\|`, `&`, newline | `CHAINING`, `CONTROL_CHAR` |

The fixture is the contract: where the policy is ported from an older tool, that tool's OWN classifier writes it, and the port returns the same verdict, reason and segments for every case.

## Dry-run

Every write-capable script accepts `mode=dry-run` and prints its plan without touching the host. The dry-run is a separate catalog entry of kind `probe`, so it needs no host flag and no operator's signature.

`POST /scripts/:key/dry-run { host, params }`, in order:

1. A forbidden host as the target is 403 `FORBIDDEN_HOST`, by its alias before anything is read, or by the row's flag.
2. An unknown key or host is 404; a retired entry or a host that is not `ACTIVE` is 422 with its `rule`; bad values are 400; a write kind without its dry-run entry is 422 `NO_DRY_RUN`.
3. The would-be envelope goes through the agent contract and `classifyEnvelope`. A forbidden host named in a value takes the refusal above; any other reason is 422 `rule: <reason>` after a WARNING `COMMAND_REJECTED` event carrying the same reason.
4. It answers the read-only envelope it WOULD enqueue, catalog id, path, `k=v` list, runtime, `mode`, beside what an apply would need there, read fresh, writes ONE audit row and enqueues nothing until a runner exists to answer it.

Browsing needs `scripts.script.read` (LOW); a dry-run needs its own key (HIGH).

## What a catalog script never contains

No catalog script contains `rm`, `rmdir`, `unlink`, `shred` or `truncate`: delete means an archive into the host's trash with a 30-day retention, purged by the host's own timer. A scanner in the runner's repository CI marks a violation red, comments included, since a commented-out command revives when someone deletes a `#`. The backend sees a script's sha256, never its text.

## Anti-patterns

- `child_process`, `spawn(`, `exec(`, `execa` anywhere under `src/modules/`.
- `` `${cmd} ${arg}` `` or `args.join(" ")` producing a command string; a shell-quoting helper ported from an older tool.
- A `TEMPLATES` map, a `render()` or a `FREE_TEXT_ENABLED` constant.
- A `<textarea>` whose value becomes a script argument.
- `systemctl stop <unit>` passed as a parameter instead of a catalog entry.
- Classifying only the operator's input and trusting the catalog's own output: both are classified.
- A manifest imported in part, or a signature checked over re-serialised JSON instead of the file's bytes.

See also: [domain/agent-protocol.md](domain/agent-protocol.md) · [domain/registry.md](domain/registry.md) · [domain/measured-state.md](domain/measured-state.md) · [standards/validation.md](standards/validation.md)

# Masking

Masking is the second line. The first is not collecting. Output is copied to logs, audit rows and databases; a masker only catches the shapes it knows, so what must not leak is never read.

HARD RULE: a probe never reads what a secret lives in. Trusting a masker on every layer is no reason to spread a secret to four places.

## Never collected

| Source | Carries | Collect instead |
|---|---|---|
| `/proc/<pid>/cmdline`, `ps -o args` | `--db-url=postgres://user:password@host/db` | The name, `/proc/<pid>/exe` |
| `/proc/<pid>/environ`, `pm2 jlist` printed raw | Every variable of a process | Numbers projected from it, the state word |
| Log lines | A connection string, a token | A count of lines per priority, per unit |
| Cron lines | `PGPASSWORD=...` inline, a URL with a key | The schedule, the user, the program's base name, and a key saying the arguments were left out |
| An env or config file, a unit file | Anything | Identity and sha256: a changed file shows up without being opened |
| A private key | Itself | The public half's fingerprint; for one with no public twin, its name |
| `ssl_certificate_key`, `nginx -T` | Where the key is, or the whole configuration | The `ssl_certificate` path, specific directives |
| A dump or backup | A whole database | Age, size, count of zero-byte files |
| Dirty file names | `.env.production` | The count |

The scanner refuses the two most dangerous forms by pattern: `ps` with `args`, `cmd` or `command`, and any `/proc/*/cmdline` or `environ`. In every shell tree, not just the probes.

<!-- IF:not agent.gateway -->
## After the probe

Whatever reads a probe's output masks it before storing or showing it. There is no masker on the host while no client runs here.
<!-- /IF -->
<!-- IF:agent.gateway -->
## The host's masker

What does reach the output is masked before it leaves. Output is the probe's, plus whatever a tool said on stderr. This runs in the agent tree, on the output file, once:

```bash
mask_output() {
  sed -E \
    -e 's#([a-zA-Z][a-zA-Z0-9+.-]*://[^[:space:]:/@]+:)[^[:space:]@]+@#\1***@#g' \
    -e "s#([[:alnum:]_.-]*(password|passwd|pwd|secret|token|api[_-]?key|private[_-]?key|credential)[[:alnum:]_.-]*[[:space:]]*[=:][[:space:]]*)[\"']?[^[:space:]\"',;]+[\"']?#\1***#Ig" \
    -e 's#(authorization[[:space:]]*:[[:space:]]*(bearer|basic|token)[[:space:]]+)[^[:space:]]+#\1***#Ig' \
    -e '/-----BEGIN [A-Z ]*PRIVATE KEY-----/,/-----END [A-Z ]*PRIVATE KEY-----/c\***' \
    -e 's#\b(glpat|glrt|gldt|glsoat|glptt)-[A-Za-z0-9_-]{6,}#***#g' \
    -e 's#\bgh[pousr]_[A-Za-z0-9]{16,}#***#g' \
    -e 's#\b(ssh-(rsa|ed25519|dss)|ecdsa-sha2-[^[:space:]]+)[[:space:]]+[A-Za-z0-9+/=]{40,}#\1 ***#g'
}
```

GNU `sed`: the `I` flag and the `c\` form are not on BSD, so its test runs on GNU. Ran in a container on these inputs; a real host's output has not been through it.

| Input | Output |
|---|---|
| `postgres://app:hunter2@db/app` | `postgres://app:***@db/app` |
| `DB_PASSWORD=hunter2 next=1` | `DB_PASSWORD=*** next=1` |
| `api_key: "abc123"` | `api_key: ***` |
| `Authorization: Bearer abc.def` | `Authorization: Bearer ***` |
| `token=glpat-abcdefgh12345` | `token=***` |
| `ssh-ed25519 AAAA… me@host` | `ssh-ed25519 *** me@host` |
| A `BEGIN PRIVATE KEY` block | `***` |
| `disk.max_used_pct=90.0` | unchanged |

These rows are a fixture in `tests/`, input and expected output. A new shape adds a row in the same commit as its pattern.

## Layers

| Where | What | Role |
|---|---|---|
| The probe | Does not read it | The rule |
| `san` | Removes the separator and line ends | A value cannot forge a row. It hides nothing |
| The host's masker | Known shapes, on the output file | Before anything leaves |
| The gateway, at ingest | The backend's one masker | After it arrived, by rules the host cannot change |

Cap after masking: a cut could leave half a secret where the pattern no longer matches. `claimedVsActual` goes through the same masker.
<!-- /IF -->

## Anti-patterns

- A probe that collects first and masks after, as its plan.
- A second masker in a probe. One function, one fixture.
- `set -x`, or `bash -x` in a unit: it prints values.
- An error path that prints a whole request body.
- Treating `***` in the output as proof that nothing leaked.

See also: [security/threat-model.md](security/threat-model.md) · [standards/probe-traps.md](standards/probe-traps.md) · [protocol/results-and-measurements.md](protocol/results-and-measurements.md)

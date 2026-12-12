# Testing

Tests run probes for real, in a sham world. They never reach a server, and never read this machine's own disk or services. Code: [examples/probe-test-harness.md](examples/probe-test-harness.md).

HARD RULE: no test connects to a real host, and no test holds a real address or name. Addresses come from the documentation blocks of RFC 5737, and names are like `host-a`.

## Three layers

| Layer | File | Proves |
|---|---|---|
| Form | `tests/test_script_safety.py` | Read-only, the script standard, the detector itself: [development/safety-scanner.md](development/safety-scanner.md) |
| Behaviour | `tests/test_probe_behaviour.py` | What a probe prints when tools answer, fail, lie or are absent |
<!-- IF:agent.gateway -->
| Contract | `tests/test_contract.py` | The client against the golden hash and the JSON Schemas |
<!-- /IF -->

## The sham environment

| Part | How | Why |
|---|---|---|
| `PATH` | One temporary directory: generated stubs, plus symlinks to a short list of real tools (`awk`, `tr`, `date`, `hostname`, `id`, `sh`) | Adding a tool to the list admits that the script assumes it |
| `/proc` | `PROBE_PROC_DIR` points at a sample tree | Values chosen so the arithmetic shows: 8000000 kB total and 2000000 available is 75.0 % |
| `timeout` | A stub that drops the first argument and `exec`s the rest | The script takes its usual path; time is not what this tests |
| A unix socket | A real one bound under `/tmp` | `-S` needs a socket, and `sun_path` holds 104 bytes on macOS, which a pytest temp path can exceed |
| The reader | The same `parse_kv` the consumer uses | The script and its reader are one contract: a key renamed on one side fails here |

A stub answers like the real tool: its exit codes and its stdout both. Copy its output from the tool's real output, captured in a container or on a test machine with its names replaced: what a hand-written stub holds is only what the author believed. A `systemctl` stub that answered only `is-active` once let a test pass while the case it meant to prove, installed but stopped, never occurred.

## What every probe's tests cover

| Case | Asserts |
|---|---|
| A full, healthy answer | Rates are computed, with values chosen so a wrong column gives another number |
| A bare machine: no tools, no `/proc` | Exit 0, both markers, every section `unavailable`, no number invented |
| No `timeout` binary | The external call was not made (a stub that leaves a file proves it) |
| One tool failing, one answering | The answering section still reports |
| An empty answer from a daemon | The dedicated state, and no count |
| A truncated output | `complete` is false, and no consumer reads it |
| A rejected argument | `probe.state=rejected`, no measurement |
| A hostile name: a newline, a `\|` | No forged key, and the columns hold |
| `*` as a value | No expansion |

## Regression tests carry their failure

When a probe lied on a live host, its fix gets a test whose docstring says what the host showed: "swap fields missing printed 0.0 beside swap.total_kb=unknown". Otherwise the next simplification reintroduces it, and the test reads as pedantry.

## Keeping cadences apart

A test asserts that the fast probe holds no `apt-get`, `docker ps`, `journalctl` or `list-units`, and the slow one no `df -PB1` or `meminfo`. This protects the interval and avoids showing two moments as one.

<!-- IF:agent.gateway -->
## The contract

| Test | Against |
|---|---|
| `canonical_envelope` reproduces `canonical` for the fixture's read-only case | `contracts/fixtures/envelope-hash.json` |
| The fixture still has a case with a payload, and the `kind` check refuses that shape | The same |
| A poll, a result and a measurement body validate | `contracts/agent-*.schema.json`, through `jsonschema` |
| Every state word and refusal is covered, each with a tampered envelope | `check_envelope` |
| Each mapped key is printed by some probe, and each metric's name matches the schema's pattern | `agent/metrics.tsv` |

`jq` and OpenSSL 3 are test requirements. A contract test that cannot run fails: it is not skipped.

For the whole step, run a stand-in gateway: Python's `http.server` behind `ssl`, `CERT_OPTIONAL`, signing with a test key, recording bodies. It is a double in a test: green here says nothing about a real gateway.
<!-- /IF -->
<!-- IF:agent.manifest -->
## The manifest

The built file validates against `contracts/script-manifest.schema.json`. A script with no entry and an entry with no script both fail. A version not above `catalog/VERSION` is refused. In a container with OpenSSL 3: a signature verifies, and fails after one byte is added. Each parameter regex is compiled under Python's `re` and passed to `grep -E`, on values it should match and should not.
<!-- /IF -->

<!-- IF:agent.systemd -->
## systemd in a container

The suite stubs `systemctl`, so it cannot show what systemd does. For the exit file and the units, boot an image that has systemd, with it as PID 1, and run the real thing:

```bash
docker run -d --name agent-lab --user root --privileged --cgroupns=host \
  -v /sys/fs/cgroup:/sys/fs/cgroup:rw --tmpfs /run --tmpfs /run/lock --tmpfs /tmp \
  --entrypoint /lib/systemd/systemd <an image with systemd>
```

Files reach it through stdin, since `docker cp` writes under the `tmpfs`. It reports `degraded` and has no `ssh`: a container is not a host. It settled how every ending writes the exit file, `%N`, `+`, `RemainAfterExit`, the `0644` output and the hardening, each by measurement: [architecture/exit-truth.md](architecture/exit-truth.md). Run it again when a host's systemd major version changes. Delete the container afterwards.
<!-- /IF -->

## What a green suite does not say

Nothing here has met a real host's kernel, a real daemon, a real reader or real load. Stubs are what the author believed about a tool. So a probe's first run on a host is a measurement to be read by a person, and a claim moves to [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Proven only after it.

## Anti-patterns

- `subprocess.run(["bash", script])` with the real `PATH`.
- A stub that only returns success.
- A test whose real `/proc` or `df` makes it pass today and fail elsewhere.
- A fixture from a production host with its names left in.
- A skip for a missing tool on CI.

See also: [development/safety-scanner.md](development/safety-scanner.md) · [operations/ci.md](operations/ci.md) · [standards/output-contract.md](standards/output-contract.md)

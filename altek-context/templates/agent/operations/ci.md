# CI

CI proves what can be proven away from a host: every shell file parses and lints, the probes are read-only, they behave under stub commands, and the client agrees with the contract's files.

HARD RULE: CI never deploys and holds no key. It cannot sign a manifest, reach a host or touch a server. The hosts pull, and an operator signs on a workstation.

## Jobs

| Job | Runs | Fails on |
|---|---|---|
| `shellcheck` | Every `.sh` in `scripts/`, `agent/`, `runner/`, `tools/`, with no exclusion file | Any finding. A suppression sits on the line above, with its reason |
| `tests` | `python -m pytest -q tests`: the scanner, its self-tests, the behaviour harness and, where a client exists, the contract tests | Any test. A skip is listed in the job's output, and a skip on a contract test is a failure |

`bash -n` runs inside the suite, on every shell file. Both run on every push. There is no `allow_failure`, and no job runs only on a schedule: a check that can stay red stops being a check.

The `tests` image is Debian-based, so its `awk` is `mawk`, the same default hosts have. A probe tested only on macOS's `awk` has not been tested.

<!-- IF:ops.ci=gitlab -->
## `.gitlab-ci.yml`

```yaml
stages: [check]

shellcheck:
  stage: check
  image: koalaman/shellcheck-alpine:v0.10.0 # pin by digest
  script:
    - find scripts agent runner tools -name '*.sh' -print0 | xargs -0 shellcheck

tests:
  stage: check
  image: python:3.13-slim # pin by digest
  before_script:
    - apt-get update -qq
    - apt-get install -y -qq jq openssl curl >/dev/null
    - pip install --quiet --require-hashes -r tests/requirements.txt
  script:
    - python -m pytest -q tests
```
<!-- /IF -->
<!-- IF:ops.ci=github -->
## `.github/workflows/ci.yml`

```yaml
name: ci
on: [push, pull_request]
permissions:
  contents: read
jobs:
  shellcheck:
    runs-on: ubuntu-latest
    container: koalaman/shellcheck-alpine:v0.10.0 # pin by digest
    steps:
      - uses: actions/checkout@v6 # pin by commit sha
      - run: find scripts agent runner tools -name '*.sh' -print0 | xargs -0 shellcheck
  tests:
    runs-on: ubuntu-latest
    container: python:3.13-slim # pin by digest
    steps:
      - uses: actions/checkout@v6 # pin by commit sha
      - run: apt-get update -qq && apt-get install -y -qq jq openssl curl >/dev/null
      - run: pip install --quiet --require-hashes -r tests/requirements.txt
      - run: python -m pytest -q tests
```
<!-- /IF -->

Image tags above are illustrative `(unverified)`: the first run pins the digests it actually used. `tests/requirements.txt` holds `pytest` and `jsonschema`, by hash. It is read on CI and the workstation only.

## Not in CI

| Check | Where it runs | Why |
|---|---|---|
<!-- IF:agent.manifest -->
| Signing the manifest | The operator's workstation | The key is offline |
| The backend's import of the manifest | With `--dry-run`, on the signed bytes, before shipping | It needs the backend |
<!-- /IF -->
<!-- IF:agent.systemd -->
| systemd behaviour of the exit file and the units | A container with systemd as PID 1, by hand or on a privileged runner | Shared runners rarely allow it |
<!-- /IF -->
| A real host | Nowhere here | [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Out of scope |

## Secrets in the repository

A test for real addresses and names runs in the suite: no IPv4 address outside the documentation blocks of RFC 5737, and nothing from the local forbidden-targets list. That list is git-ignored: a name of a forbidden host is itself not something this repository should hold.

## Anti-patterns

- `|| true` on a job's command.
- A `.shellcheckrc` that disables a rule for every file.
- `pip install` on a host, or a test dependency in anything delivered to one.
- A deploy stage. `rsync`, `scp` or `ssh` in a job.
- A pipeline variable holding a signing key.

See also: [development/testing.md](development/testing.md) · [development/safety-scanner.md](development/safety-scanner.md) · [catalog/manifest-signing.md](catalog/manifest-signing.md)

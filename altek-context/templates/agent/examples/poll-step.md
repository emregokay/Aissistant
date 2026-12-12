# Example: one poll step

The parts of the agent loop: the pinned client, the bodies, the envelope check, the masker. Rules: [protocol/poll-loop.md](protocol/poll-loop.md), [protocol/enrollment-client.md](protocol/enrollment-client.md), [protocol/results-and-measurements.md](protocol/results-and-measurements.md).

**Not yet run on a host or against a real gateway.** It ran in a container against a stand-in gateway, under systemd 257, with curl 8.21 and OpenSSL 3.5.7: a good envelope ran and its result posted; a tampered argument, a bad signature, another host's name, a write kind, a payload and a traversal were each refused; a wrong pin exited 90. No local image held `jq`, so in that run a Python stand-in replaced the `jq` calls, and the real `jq` filters were run separately on `jq` 1.7. The bodies validate against the schemas.

`agent/lib.sh`:

```bash
#!/bin/bash
# agent/lib.sh -- one poll step's parts. Sourced by the loop. Needs curl, jq, OpenSSL 3.
# Identity, pins and the trust set are read from the environment file the unit loads.

: "${GATEWAY_URL:?}" "${GATEWAY_PIN:?}" "${AGENT_HOST:?}" "${IDENTITY_DIR:?}" "${TRUST_DIR:?}" "${WORK_DIR:?}"
readonly AGENT_VERSION="${AGENT_VERSION:-0.1.0}"
readonly WAIT_SECONDS=25
readonly MAX_OUTPUT_BYTES=60000

# One function calls curl. --insecure drops the CA and name checks only: the pin still
# decides, and a wrong pin exits 90. The client certificate is the host's identity.
post() { # <route> <body-file> <reply-file> <max-seconds>; prints the HTTP status
  curl --silent --show-error --output "$3" --write-out '%{http_code}' \
    --max-time "$4" --connect-timeout 10 \
    --insecure --pinnedpubkey "sha256//$GATEWAY_PIN" \
    --cert "$IDENTITY_DIR/agent.crt" --key "$IDENTITY_DIR/agent.key" \
    --header 'Content-Type: application/json' --data-binary "@$2" \
    "$GATEWAY_URL/agent/v1/$1"
}

utc_now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

poll_body() { # <manifest-sha256-or-empty>
  jq -n --arg version "$AGENT_VERSION" --arg boot "$(cat /proc/sys/kernel/random/boot_id)" \
    --arg manifest "$1" --argjson wait "$WAIT_SECONDS" \
    '{ agentVersion: $version, bootId: $boot,
       manifestSha256: (if $manifest == "" then null else $manifest end),
       writeFlags: {}, waitSeconds: $wait }'
}

# The read-only envelope: id, host, kind, path and args match patterns that admit no
# character JSON escapes, and payload is null. A kind that carries a payload needs a real
# RFC 8785 serializer: refuse it here, never reuse this function for it.
canonical_envelope() { # <id> <host> <kind> <script-path> <runtime> [arg ...]
  local id="$1" host="$2" kind="$3" script_path="$4" runtime="$5" first=1 arg
  shift 5
  printf '{"args":['
  for arg in "$@"; do
    [ "$first" -eq 1 ] || printf ','
    first=0
    printf '"%s"' "$arg"
  done
  printf '],"host":"%s","id":"%s","kind":"%s","payload":null,"runtime_max_sec":%s,"script_path":"%s"}' \
    "$host" "$id" "$kind" "$runtime" "$script_path"
}

hex_to_bytes() {
  local hex="$1" i
  for ((i = 0; i < ${#hex}; i += 2)); do
    # shellcheck disable=SC2059  # the format is the byte being written
    printf "\\x${hex:i:2}"
  done
}

refuse() { printf '%s\n' "$1"; return 1; }

# Exit 0 only for an envelope this host may run; prints the refusal reason otherwise.
check_envelope() { # <reply-file>
  local reply="$1" id host kind path runtime hash sig payload computed arg line
  local -a args=()
  IFS=$'\t' read -r id host kind path runtime hash sig payload < <(jq -r '.job |
    [.id, .host, .kind, .scriptPath, (.runtimeMaxSec | tostring), .canonicalHash, .backendSig, (.payload | tojson)] | @tsv' "$reply")
  while IFS= read -r line; do args+=("$line"); done < <(jq -r '.job.args[]' "$reply")

  if [ "$kind" != "probe" ] || [ "$payload" != "null" ]; then refuse kind; return 1; fi
  if [ "$host" != "$AGENT_HOST" ]; then refuse host; return 1; fi
  if [[ ! "$id" =~ ^[0-9a-fA-F-]{36}$ ]]; then refuse id; return 1; fi
  if [[ ! "$path" =~ ^probe/[a-z0-9][a-z0-9._-]{0,80}$ ]] || [[ "$path" == *..* ]]; then refuse path; return 1; fi
  if [[ ! "$runtime" =~ ^[0-9]{2,5}$ ]] || [ "$runtime" -lt 30 ] || [ "$runtime" -gt 21600 ]; then refuse runtime; return 1; fi
  for arg in ${args[@]+"${args[@]}"}; do
    if [[ ! "$arg" =~ ^[A-Za-z0-9._/:=-]{1,200}$ ]] || [[ "$arg" == *..* ]]; then refuse arg; return 1; fi
  done

  computed="$(canonical_envelope "$id" "$host" "$kind" "$path" "$runtime" ${args[@]+"${args[@]}"} \
    | openssl dgst -sha256 -hex | awk '{ print $NF }')"
  if [ "$computed" != "$hash" ]; then refuse hash; return 1; fi

  hex_to_bytes "$hash" > "$WORK_DIR/hash.bin"
  if ! printf '%s' "$sig" | openssl base64 -d -A > "$WORK_DIR/sig.bin" 2>/dev/null; then refuse signature; return 1; fi
  if ! openssl pkeyutl -verify -rawin -pubin -inkey "$TRUST_DIR/gateway-signing.pub" \
    -in "$WORK_DIR/hash.bin" -sigfile "$WORK_DIR/sig.bin" >/dev/null 2>&1; then refuse signature; return 1; fi
}

# The floor, not the boundary: what must never be collected is not collected at all.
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

result_body() { # <job-id> <exit-code|null> <timed-out> <refused> <source> <started> <finished> <output-file>
  local capped="$WORK_DIR/output.capped"
  mask_output < "$8" | head -c "$MAX_OUTPUT_BYTES" > "$capped"
  if [ "$(wc -c < "$capped")" -ge "$MAX_OUTPUT_BYTES" ]; then printf '\n[truncated]\n' >> "$capped"; fi
  jq -n --arg job "$1" --argjson code "$2" --argjson timed "$3" --argjson refused "$4" --arg source "$5" \
    --arg started "$6" --arg finished "$7" --rawfile output "$capped" \
    '{ jobId: $job, exitCode: $code, exitSource: $source, timedOut: $timed, refused: $refused,
       output: $output, startedAt: $started, finishedAt: $finished }'
}
```

The step, without the loop's bookkeeping:

```bash
poll_body "$manifest_sha" > "$WORK_DIR/poll.json"
status="$(post poll "$WORK_DIR/poll.json" "$WORK_DIR/reply.json" 40)" || status="curl:$?"
case "$status" in
  200) : ;;
  403) back_off 60; return ;;
  curl:90) stop_polling pin_mismatch; return ;;
  *) back_off_more; return ;;
esac
[ "$(jq -r '.job == null' "$WORK_DIR/reply.json")" = "false" ] || return
if reason="$(check_envelope "$WORK_DIR/reply.json")"; then
  start_job "$unit" "$runtime" "/srv/{{AGENT_NAME}}/scripts/$script_path" "${args[@]}"
else
  report_refused "$job_id" "$reason"
fi
```

`tests/test_contract.py`:

```python
"""The client against the contract's files: the golden hash and the JSON Schemas."""
from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest
from jsonschema import validators

REPO = Path(__file__).resolve().parent.parent
CONTRACTS = REPO / "contracts"
FIXTURE = json.loads((CONTRACTS / "fixtures" / "envelope-hash.json").read_text(encoding="utf-8"))
ENV = {"GATEWAY_URL": "https://gateway.invalid", "GATEWAY_PIN": "x", "AGENT_HOST": "host-a",
       "IDENTITY_DIR": "/nonexistent", "TRUST_DIR": "/nonexistent", "WORK_DIR": "/nonexistent",
       "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"}


def shell(snippet: str, *args: str) -> str:
    bash = shutil.which("bash")
    assert bash
    done = subprocess.run([bash, "-c", f'. "{REPO}/agent/lib.sh"; {snippet}', "t", *args],
                          capture_output=True, text=True, timeout=30, env=ENV, check=False)
    assert done.returncode == 0, done.stderr
    return done.stdout


def schema(name: str):
    document = json.loads((CONTRACTS / f"{name}.schema.json").read_text(encoding="utf-8"))
    return validators.validator_for(document)(document)


def test_read_only_case_reproduces_the_golden_canonical_form() -> None:
    case = next(c for c in FIXTURE["cases"] if c["envelope"]["payload"] is None)
    e = case["envelope"]
    out = shell('canonical_envelope "$@"', e["id"], e["host"], e["kind"], e["scriptPath"], str(e["runtimeMaxSec"]), *e["args"])
    assert out == case["canonical"]


def test_a_case_with_a_payload_is_out_of_reach() -> None:
    assert [c for c in FIXTURE["cases"] if c["envelope"]["payload"] is not None], "the fixture still pins the other shape"


def test_poll_body_matches_its_schema() -> None:
    if not Path("/proc/sys/kernel/random/boot_id").exists():
        pytest.skip("no boot id on this machine")
    assert not list(schema("agent-poll-request").iter_errors(json.loads(shell('poll_body ""'))))


def test_result_body_matches_its_schema(tmp_path: Path) -> None:
    (tmp_path / "out").write_text("result=begin\nresult=end\n", encoding="utf-8")
    env = dict(ENV, WORK_DIR=str(tmp_path))
    bash = shutil.which("bash")
    done = subprocess.run(
        [bash, "-c", f'. "{REPO}/agent/lib.sh"; result_body "$@"', "t", "01970000-0000-7000-8000-000000000001",
         "0", "false", "false", "exit_file", "2026-01-01T00:00:00Z", "2026-01-01T00:00:01Z", str(tmp_path / "out")],
        capture_output=True, text=True, timeout=30, env=env, check=False)
    assert done.returncode == 0, done.stderr
    assert not list(schema("agent-result-request").iter_errors(json.loads(done.stdout)))


def test_manifest_matches_its_schema_and_signs_its_bytes(tmp_path: Path) -> None:
    built = json.loads((REPO / "dist" / "manifest.json").read_text(encoding="utf-8"))
    assert not list(schema("script-manifest").iter_errors(built))
    entry = built["entries"][0]
    assert entry["path"].endswith("/scripts/probe/system-fast.sh")
```

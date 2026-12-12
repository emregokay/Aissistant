# Poll loop

The agent loop asks the gateway for work, verifies what it gets, starts it, and reports. It holds no decision of its own beyond refusing what it cannot verify.

Status: **not yet run on a host.** One poll step ran in a container against a stand-in gateway: a good envelope ran, and a tampered argument, a bad signature, another host's name, a write kind, a payload and a path traversal were each refused. Bodies validate against the schemas. The backend's half is its `domain/agent-protocol.md`.

## The contract files

`contracts/` holds the backend's exported JSON Schemas and golden fixtures, copied unchanged from `{{CONTRACTS_SOURCE}}`. They are the contract: this doc says how to fill a field, never what shape it has. An agent reads them with `jq`; it cannot read the backend's source.

| Route | Request schema | Answer schema |
|---|---|---|
| `POST /agent/v1/enroll` | `agent-enroll-request` | `agent-enroll-ack` |
| `POST /agent/v1/poll` | `agent-poll-request` | `agent-poll-response` |
| `POST /agent/v1/results` | `agent-result-request` | `agent-result-ack` |
| `POST /agent/v1/measurements` | `agent-measurement-batch` | `agent-measurement-ack` |

A copy is refreshed in its own commit, with the source commit in `contracts/SOURCE`, and the suite re-run against it. A failing test means the backend moved: change the client in the same commit.

## Filling a poll

| Field | Source |
|---|---|
| `agentVersion` | A constant in the repository, set at release |
| `bootId` | `/proc/sys/kernel/random/boot_id`, read each poll: the backend stamps a change |
| `manifestSha256` | sha256 of the manifest's exact bytes; `null` when none is present |
| `writeFlags` | `{}`. Required by the schema. This rulebook has no write flag: [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Out of scope |
| `waitSeconds` | 25, the long poll's ceiling |

`curl --max-time` on a poll is `waitSeconds` plus 15. A shorter one turns a quiet minute into a stream of false failures.

## The loop

```
poll → job?
  no  → sleep nextPollSeconds → poll
  yes → verify → refused? → post result (refused)
               → start the unit → record the job → poll again at once
any finished unit → read its exit file → post the result → record the ack
```

A job never blocks the poll. A missed poll is how the backend learns an agent is gone, and its alarm counts in rounds of 60 s (its `domain/monitoring-and-outcomes.md`). A probe of 10 minutes held in the foreground would page someone about a healthy host. So a job starts as a transient unit and the loop keeps polling; it posts each result when its exit file appears.

Run one job at a time unless a probe's cost says otherwise, and say so in [PROJECT_MAP.md](PROJECT_MAP.md).

<!-- IF:not agent.systemd -->
This repository's hosts have no systemd: a job is a background child under `timeout "$runtime"`, its output in a file, its status from `wait`. There is no exit file, so `exitSource` is `runner`. A restart of the loop loses the child, and a lost job reports `exitCode: null`.
<!-- /IF -->

## Verifying an envelope

Nothing runs until every check passes. In this order, cheapest first, code in [examples/poll-step.md](examples/poll-step.md):

| Check | Refusal reason |
|---|---|
| `kind` is `probe` and `payload` is `null` | `kind` |
| `host` equals this host's alias | `host` |
| `id` has the uuid shape and has not been seen | `id`, `replay` |
| `scriptPath` matches the schema's pattern, no `..` | `path` |
| `runtimeMaxSec` is 30…21600 | `runtime` |
| Each `args` element matches the schema's pattern, no `..` | `arg` |
| The recomputed canonical hash equals `canonicalHash` | `hash` |
| `backendSig` verifies against `gateway-signing.pub` | `signature` |
<!-- IF:agent.manifest -->
| The manifest, the entry and the file's hash; each argument against the entry | [catalog/manifest-signing.md](catalog/manifest-signing.md) §On the host |
<!-- /IF -->

A refused envelope posts a result with `refused: true`, `exitCode: null`, `exitSource: agent`, and the reason in `output`. Never just drop it: a dropped job stays `running` on the backend forever.

`backendSig` proves the envelope left the backend; it proves nothing about who asked for it. That is why a read-only agent still checks everything else.

### The canonical hash

`sha256` over RFC 8785 canonical JSON of `{ id, host, kind, script_path, args, payload, runtime_max_sec }`. Note the names: the wire says `scriptPath` and `runtimeMaxSec`, the hash says `script_path` and `runtime_max_sec`. The signature is over the 32 bytes of the hash, not over its hex, and `backendSig` is its base64.

`contracts/fixtures/envelope-hash.json` pins it. For a read-only envelope `printf` is enough, because every field matches a pattern that admits no character JSON would escape and `payload` is `null`. The fixture's other case carries a nested payload with non-ASCII text: that shape needs a real RFC 8785 serializer, and the `kind` check refuses it first.

## Answers and failures

| Answer | Means | Do |
|---|---|---|
| `200`, `job: null` | Nothing queued | Sleep `nextPollSeconds` |
| `200`, a job | `nextPollSeconds` is 0 | Verify, start, poll again |
| `403` | This pin is not an active host: not approved, quarantined or re-keyed | Back off to 60 s, keep the state, print once per change. Each refusal writes one security event at most per minute: never faster than that |
| `curl` exit 90 | The gateway's key is not the pinned one | Stop polling, log it, alarm locally. Never unpin. Delivering a new pin is out of band |
| `curl` exit 60 or 35, `5xx`, a timeout | Transport | Back off: 5, 15, 30, 60 s, with jitter, and keep pending results on disk |
| `400`, `422` on a poll | The client is out of step with the contract | Log the body's field names, stop sending that shape |

## Restart

The loop may restart at any point. State lives on disk under `/var/lib/{{AGENT_NAME}}/`: seen ids, pending jobs, the spool.

| Found on start | Do |
|---|---|
| A pending job with an exit file | Post its result |
| A pending job whose unit is still running | Keep waiting |
| A pending job with neither | Post `exitCode: null`, `exitSource: agent`: the job was lost and that is what happened |
| A posted result with no ack | Post again: a `409` means it is already stored, and that is success |

## Clock

`serverTime` comes with every poll. The gateway refuses a measurement older than 24 h or more than 5 min ahead, so a host with a wrong clock cannot report. Compare, and print the skew as a local measurement. Never correct a timestamp with it: a host's clock is one of the things being measured.

## Anti-patterns

- A job run inside the loop's own process, or a wait for a job that blocks the next poll.
- A signature check skipped because the channel is pinned: they prove different things.
- A hand-written JSON parser: `jq` is a hard requirement of this tree, and without it the loop refuses to start.
- A shape typed into a doc or a client instead of read from `contracts/`.
- An envelope retried on `refused`.

See also: [protocol/enrollment-client.md](protocol/enrollment-client.md) · [protocol/results-and-measurements.md](protocol/results-and-measurements.md) · [architecture/exit-truth.md](architecture/exit-truth.md)

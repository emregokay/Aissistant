# Agent protocol: enrollment, identity, poll, the read-only envelope

> Template note (delete on generation): backend tree only. Emitted when `modules.ops.agent` is true. The gateway half has shipped and runs against a fake agent; no host-side agent has shipped, so this doc holds the backend's half of the contract and the read-only path only. Writes are not specified here: nothing has proven them.

Every managed host runs an outbound-only pull agent. The platform never opens a connection to a host, opens no inbound port on one and holds no SSH key. The agent talks to the `agent-gateway` role only, behind the reverse proxy on the private network. Everything it reports is the host's claim ([domain/monitoring-and-outcomes.md](domain/monitoring-and-outcomes.md) §The independent view).

## The contract is a file

The wire shapes live in the backend's contract module and are exported as JSON Schema, next to golden fixtures, by `npm run contracts:export`; a unit test fails a stale export. The agent cannot read Zod and needs no Node: it reads the schemas. The gateway's routes stay out of the panel's OpenAPI document.

## Enrollment ceremony

1. An operator creates the `servers` row, `PENDING` with a null pin ([domain/registry.md](domain/registry.md)), and issues a single-use token: `POST /servers/:id/enrollment-token` → 201 `{ serverId, hostName, token, expiresAt }`, shown once, one hour; hash and expiry on the row. A new token drops the old one and any pending fingerprint.
2. The operator delivers the package out of band, over a pinned SSH session or the provider's console: the token, the gateway certificate's SPKI pin, the expected host name.
3. On the host, under its own user, the agent generates an ed25519 key and a self-signed X.509 certificate. The key never leaves the host, and no CA exists. It trusts the gateway only through the delivered pin, never the system CA bundle.
4. The agent calls `POST /agent/v1/enroll` over mTLS with the token. The gateway records the presented SPKI's SHA-256 as the pending fingerprint and burns the token in the same UPDATE: 202 `{ serverId, fingerprint, status: PENDING_APPROVAL }`. A trigger lets the gateway's DB role change nothing else of the agent columns.
5. The operator compares the fingerprint printed on the host's console with the pending one and approves: `POST /servers/:id/enrollment/approve { fingerprint }`. Approval is a write of the `api` role; the gateway never writes `state` or the pin. The pin becomes the single truth of that host's identity. None pending is 422 `INVALID_STATE_TRANSITION`, a mismatch 422 with `rule: FINGERPRINT_MISMATCH`.

An unknown, spent or expired token, a wrong host name or a state that may not enroll is 403 and a CRITICAL `PIN_MISMATCH` with its `reason`. A forbidden alias is 403 `FORBIDDEN_HOST`. A re-key is the same ceremony: the old pin stops matching at approval, and the state stays.

## Transport and identity

The reverse proxy terminates TLS on the private-network listener and hands the client certificate to the gateway in exactly one header:

```nginx
ssl_verify_client optional_no_ca;                          # requested, never CA-verified: no CA exists
proxy_set_header  X-Client-Cert $ssl_client_escaped_cert;  # overwrites anything the client sent
```

The gateway chain is `RateLimitGuard → PinGuard`. `PinGuard` URL-decodes and parses the PEM, computes SHA-256 over its SubjectPublicKeyInfo and requires one `servers` row whose pin equals it and whose `state` is `ACTIVE`, read per request and never cached. Success sets the agent identity controllers read.

- The header is read only when the socket peer is loopback, the proxy; any other peer is 403 before parsing.
- A request carrying `Origin` is refused: no browser belongs here.
- nginx's `$ssl_client_fingerprint` is SHA-1 of the whole certificate: never an identity, never forwarded.

HARD RULE: a request whose SPKI pin does not match an `ACTIVE`, non-forbidden server is refused with 403 and writes a `PIN_MISMATCH` security event, in `PinGuard`, before validation or any handler reads the body.

At most one such row per presented pin per minute (`SET NX EX 60`, a process-local fallback when Redis is down), its `details.reason` one of `NO_CERTIFICATE`, `BAD_CERTIFICATE`, `UNKNOWN_PIN`, `NOT_ACTIVE`, `NOT_LOOPBACK`, `ORIGIN` and the ceremony's `TOKEN_*`.

Host security events: `PIN_MISMATCH`, `FORBIDDEN_HOST_ATTEMPT`, `SERVER_ENROLLED`, `SERVER_QUARANTINED`, `SERVER_REACTIVATED`, `COMMAND_REJECTED`, `WRITE_FLAG_CHANGED` (a mirrored host flag changed).

## Routes

| Route | Body | Response | Notes |
|---|---|---|---|
| `POST /agent/v1/enroll` → 202 | token, host name, agent version | pending fingerprint | `@Public()`: its service checks the token instead of the pin; the chain stays |
| `POST /agent/v1/poll` → 200 | agent version, `bootId`, manifest sha256, flag states, `waitSeconds` | `{ job \| null, serverTime, nextPollSeconds }` | long poll ≤ 25 s, rechecking every 2 s; sets the last poll, version, manifest and boot change; a live hint only when the poll changes what the screen shows, never per poll |
| `POST /agent/v1/results` → 200 | job id, `exitCode`, `exitSource`, `timedOut`, `refused`, output ≤ 64 KiB, timings | the decided state and outcome | one result per job, a second is 409 `DUPLICATE_KEY`; the envelope must be this host's and `running` |
| `POST /agent/v1/measurements` → 202 | `{ batchId, jobId?, measuredAt, items[1..200] }`: layer, dotted metric, value or null, outcome, reason | `{ batchId, accepted }` | a repeated `batchId` 409; older than 24 h or more than 5 min ahead 422; outbox `measurement.ingested`; `ext.*` and `tls.*` refused |

A `QUARANTINED` host gets 403 on every pinned route.

## Job envelope

| Field | Rule |
|---|---|
| `id` | uuid v7; the replay key on both sides |
| `server_id` | the one host that may claim it; never trusted from a request body |
| `kind` | a CHECK admits `probe` alone until a write path ships |
| `script_path` | under the `SCRIPT_ROOT` of its kind ([domain/scripts-and-command-policy.md](domain/scripts-and-command-policy.md)) |
| `args[]` | each `^[A-Za-z0-9._/:=-]{1,200}$`, no `..`; a `k=v` list, never a string |
| `payload` | JSON, nullable, inside the hash; a read-only probe carries none |
| `runtime_max_sec` | 30 … 21600; exceeding it is `timed_out`, never `failed` |
| `backend_sig` | ed25519 over the canonical hash, signed by the gateway as it hands the envelope out, with a `0400` key file only the gateway's OS user reads |
| `claimed_at`, `exit_source`, `state`, `outcome` | the lifecycle; result columns live on the same row, there is no results table |

Canonical hash: `sha256` over RFC 8785 canonical JSON of `{ id, host, kind, script_path, args, payload, runtime_max_sec }`, `host` the alias and `payload` `null` when absent. The contract module exports the function, and a golden fixture pins it. `backend_sig` proves the envelope left the backend; it proves nothing about who asked.

A write kind needs what [domain/measured-state.md](domain/measured-state.md) §Host writes names, and a design proven on a real host before it enters this table.

## Outcome reporting

| Event | `outcome` | `state` |
|---|---|---|
| Exit 0 | `ok` | `succeeded` |
| Non-zero | `bad_output`, the exit code kept | `failed` |
| Runtime limit reached | `timeout` | `timed_out` |
| Refused by the host | `forbidden` | `failed` |
| No poll for 2 rounds | `agent_unreachable` | none: layer `l1_agent` |
| Pin changed | `identity_mismatch` | every job of the host blocked |

HARD RULE: the exit file a finish hook writes is the single truth of a job's outcome. `systemctl show` knows nothing once a collected unit is gone; stdout markers, timings and the backend's expectation never override the file, and a marker that contradicts it is stored as `claimed_vs_actual` and shown.

The hook writes atomically, a temp file then `mv`: a half-written file reads "unparsable" and makes a good run look uncertain. Output is masked on the host and again at ingest; lines cap at 8 KiB and the total at a byte ceiling, with the truncation marked.

## Quarantine

`servers.state = QUARANTINED` is one DB write by the `api` role: no CRL, no OCSP, no proxy reload. The same transaction cancels the host's pending envelopes, `PinGuard` refuses the next poll, the ladder reads `unknown` with the quarantine's reason, and the missed rounds alarm from the second minute. A changed fingerprint has the same effect. Forbidden hosts never have an agent.

## What the gateway role never does

Write `servers.state`, read a credential reference, produce `args[]`, open an outbound connection, or enqueue any outbox topic but `measurement.ingested`. A trigger refuses every other topic from its DB role, so a compromised gateway cannot fan out mail or alerts. It updates only the poll, pending-enrollment and flag-mirror columns, by column grants plus a trigger, and INSERTs ids it minted with no `RETURNING`, since it may read neither the outbox nor the measurements. Each proof is a refused statement ([database/roles-and-probes.md](database/roles-and-probes.md)); it runs as its own OS user and process role ([architecture/process-roles.md](architecture/process-roles.md)).

## The fake agent

`npm run dev:fake-agent` and one test helper hold an ed25519 key, a self-signed certificate, the URL-escaped PEM the proxy would forward, the protocol's bodies and synthetic readings. Loopback only. An integration suite boots the gateway role as its own DB role and drives enrollment, poll, measurement, result and quarantine. It is not the host-side agent, and green here says nothing about a real host.

## The honest limit

The pin stops a client with no identity. It does not stop a compromised backend from inventing a host in its own records, and it does not stop a compromised host from lying about itself. Those are caught from outside: the independent view ([domain/monitoring-and-outcomes.md](domain/monitoring-and-outcomes.md)) and an audit chain anchored where the backend cannot rewrite it ([security/audit-chain.md](security/audit-chain.md)).

## Anti-patterns

- `ssh`, `scp` or `child_process` reaching a host from any process role.
- A pin compared against the certificate hash instead of the SPKI hash; identity read from any header but `X-Client-Cert`, or from a cached pin.
- `state` or `server_id` trusted from the request body: the pinned row decides.
- A `payload` left outside the hash.
- A poll that writes an event per poll.

See also: [domain/registry.md](domain/registry.md) · [domain/scripts-and-command-policy.md](domain/scripts-and-command-policy.md) · [domain/monitoring-and-outcomes.md](domain/monitoring-and-outcomes.md) · [security/internal-controls.md](security/internal-controls.md)

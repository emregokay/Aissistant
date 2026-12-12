# Enrollment client

How a host obtains its identity. The ceremony's server side, its refusals and what an operator approves belong to the backend: its `domain/agent-protocol.md`. This doc is the host's half.

Status: **not yet run on a host.** The commands and the pinned client ran in a container against a stand-in gateway, and the request bodies validate against the schemas. The real gateway has only met its own fake agent. Move this line to [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Proven once a real host has enrolled.

HARD RULE: the host's private key is generated on the host and never leaves it. There is no CA. Identity is the SHA-256 of the certificate's SubjectPublicKeyInfo, which the operator approves by comparing it by eye.

## What the operator delivers

Out of band, over a session the operator trusts or the provider's console:

| Item | Becomes |
|---|---|
| The single-use token | `/var/lib/{{AGENT_NAME}}/enroll-token`, mode `0600`, deleted after use. It expires in an hour |
| The gateway certificate's SPKI pin, base64 | `GATEWAY_PIN` in `/etc/{{AGENT_NAME}}/agent.env` |
| The gateway's URL on the private network | `GATEWAY_URL`, same file |
| The expected host name | `AGENT_HOST`, same file |
| The envelope-signing public key | `/etc/{{AGENT_NAME}}/gateway-signing.pub` |
<!-- IF:agent.manifest -->
| The manifest-signing public key | `/etc/{{AGENT_NAME}}/manifest-signing.pub` |
<!-- /IF -->

A host missing any item refuses to enroll and says which.

## The steps

Run as `{{AGENT_USER}}`, with `umask 077`.

```bash
# 1. Key and self-signed certificate. A pin survives a re-issue as long as the key stays.
openssl req -x509 -newkey ed25519 -keyout "$STATE/agent.key" -out "$STATE/agent.crt" \
  -nodes -days 3650 -subj "/CN=$AGENT_HOST" 2>/dev/null

# 2. The fingerprint the operator compares, the way the gateway computes it.
fingerprint="$(openssl x509 -in "$STATE/agent.crt" -noout -pubkey \
  | openssl pkey -pubin -outform DER | openssl dgst -sha256 -hex | awk '{ print $NF }')"
printf 'fingerprint %s\n' "$fingerprint"

# 3. The body. The token enters from a file: argv is world-readable in /proc.
jq -n --rawfile token "$STATE/enroll-token" --arg host "$AGENT_HOST" --arg version "$AGENT_VERSION" \
  '{ token: ($token | rtrimstr("\n")), hostName: $host, agentVersion: $version }' > "$WORK_DIR/enroll.json"

# 4. Post it through the one pinned function, then remove the token and the body.
status="$(post enroll "$WORK_DIR/enroll.json" "$WORK_DIR/ack.json" 30)"
```

| Answer | Do |
|---|---|
| `202` | Compare the ack's `fingerprint` with the local one. A mismatch means something stands in the middle: stop and tell the operator. Print the value on the console, then wait |
| `403` | The token is unknown, spent or expired, or the name is wrong. The server wrote a CRITICAL event. Do not retry: the operator issues a new token |
| Exit 90 from `curl` | The gateway is not the one that was pinned: stop. Never fall back to anything |
| A timeout or `5xx` | Retry a few times at 30 s. The token burns only on success |

Body and ack shapes: `contracts/agent-enroll-request.schema.json`, `agent-enroll-ack.schema.json`.

## After the ack

The agent does not poll until the operator has approved. A pinned request from an unapproved key is refused, and each refusal writes a security event: polling while waiting fills the evidence with noise. The operator approves, then enables the loop's unit.

```bash
systemctl enable --now {{AGENT_NAME}}-loop.service
```

## The pinned client

One function calls `curl`: [examples/poll-step.md](examples/poll-step.md).

| Flag | Why (measured) |
|---|---|
| `--pinnedpubkey "sha256//$GATEWAY_PIN"` | The only thing the agent trusts. A wrong pin exits 90 and sends nothing |
| `--insecure` | Drops the CA and name checks, which would need a CA that does not exist. The pin still decides, so the system's CA bundle is never consulted |
| `--cert`, `--key` | ed25519 works on curl 8.21 with OpenSSL 3.5. The gateway reads the certificate's public key |
| `--max-time`, `--connect-timeout` | A ceiling on every call, as on any other external one |

The base64 pin is `openssl x509 -in gw.crt -noout -pubkey | openssl pkey -pubin -outform DER | openssl dgst -sha256 -binary | openssl base64 -A`. The hex form of the same hash is the identity format. They are the same 32 bytes in two encodings, so do not compare across them.

## Re-key and recovery

A re-key is the same ceremony with a new token and a new key: the old pin stops matching at approval. A lost key is a re-key. A quarantined host gets `403` on everything: the loop backs off and reports nothing it cannot post: [protocol/poll-loop.md](protocol/poll-loop.md).

## Anti-patterns

- `curl ... -d "{\"token\":\"$TOKEN\"}"`: the token is on the command line.
- `--insecure` with no `--pinnedpubkey`, or a second `curl` call anywhere.
- A key copied from another host, or a certificate from a CA.
- `$ssl_client_fingerprint`-style SHA-1 of the whole certificate used as the identity.
- A loop running before approval.

See also: [protocol/poll-loop.md](protocol/poll-loop.md) · [security/threat-model.md](security/threat-model.md) · [examples/poll-step.md](examples/poll-step.md)

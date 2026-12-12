# Threat model

An agent runs on every host. A mistake here is on all of them at once. Each row names who is assumed hostile, what they can do, what stops it and where it stops being stopped.

This rulebook covers the read path. Nothing here can change a host even if every check below fails, because no write kind exists.

## What each check claims

| Mechanism | Proves | Does not prove |
|---|---|---|
<!-- IF:agent.gateway -->
| The certificate's SPKI pin, per host | This request comes from the host that was approved | That what the host says is true |
| `backendSig`, by the gateway | This envelope left the backend unchanged | That a person asked for it, or that the backend is honest |
<!-- /IF -->
<!-- IF:agent.manifest -->
| The manifest signature, by an offline key | This script is one an operator released | That the script is safe: that is the scanner and the review |
<!-- /IF -->
| The scanner and a review | No destructive pattern reached this tree | What a script reads, and whether that is wise |

<!-- IF:agent.gateway -->
No check stands in for another: a pinned channel does not replace the envelope signature, and a valid signature does not replace the catalog lookup.
<!-- /IF -->

## Who, and what stops them

| Assumed hostile | Could try | Stopped by | Where it stops |
|---|---|---|---|
| A process on the same host, not root | Read the token or key; forge a result | Modes `0600`, `0700`; the token never on argv | Root reads anything |
| A host's root | Report anything; read this host's key | Nothing on that host | The outside view and a baseline elsewhere catch the lie. Its key identifies only itself |
<!-- IF:agent.gateway -->
| A compromised gateway | Hand out an envelope for any catalog entry; flood results | The envelope is checked on the host: catalog, hash, arguments. The gateway holds the signing key but not the manifest key | It can run any read-only probe, with any valid parameters. That is why a probe reads nothing secret |
| A compromised backend | The same, and invent a host in its own records | The same; the manifest key is offline | Its own records lie until the outside view disagrees |
| A person between host and gateway | Read or change traffic; impersonate the gateway | TLS with the pin: a wrong key exits 90 before anything is sent | The private network and TLS, not more |
| A stolen enrollment token | Enroll a false host | Single use, an hour, and an operator compares the fingerprint by eye | An operator who approves without comparing |
<!-- /IF -->
| A poisoned dependency | Run code at install | No package manager on a host, no `package.json`. Test tools stay on CI | CI holds no key and reaches no host |
| A person with commit access | Add a destructive line, or a comment that a later edit revives | The scanner, comments included; review; where a manifest exists, a signature that person does not hold | Whoever holds the offline key is the root of trust |
| An attacker's file name, process name or log line | Forge an output key; inject an option | `san`, `--`, the value rule; a reader that keeps only known keys | A masker only knows shapes it knows, so sensitive places are not read at all |

## What the agent must not be able to do

| Capability | Why it is absent |
|---|---|
| An inbound port | An unpatched listener on every host is a fleet-wide door |
| Free-text commands | A catalog id and validated values only: no code path builds shell text |
<!-- IF:agent.gateway or agent.manifest -->
| Writing the trust set | `/etc/{{AGENT_NAME}}/` is out of band: a backend must not choose what the host trusts |
<!-- /IF -->
| Reading argv, environments, dumps, key files, log lines | What is not collected cannot leak: [security/masking.md](security/masking.md) |
| Touching a forbidden target | The backend refuses it, and no name of one appears in this repository: a test holds the local list |

## The runner's position

<!-- IF:agent.runner=rootless -->
The runner has no privilege to lose: the cost is that a field needing root reads `unavailable`. Probes ran this way on live hosts.
<!-- /IF -->
<!-- IF:agent.runner=root-owned -->
A root-owned runner exists so a fixed signed list can read what only root reads. It is the one place in this repository where a flaw is worth root on every host, so: root-owned and immutable, one sudoers line by digest, it takes a catalog id and `k=v` values and nothing else, it verifies before it starts anything, and the probe itself still runs under `{{AGENT_USER}}` with the unit's hardening. It has not run on a host. A runner's write path is a separate design that needs what this rulebook does not specify: [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Out of scope.
<!-- /IF -->

## When a finding is real

A probe reports and stops. A compromised host is not repaired by the agent, and evidence is taken before anything changes. [probes/security-probes.md](probes/security-probes.md).

## Anti-patterns

- A check removed because another check exists.
- A "temporary" debug flag that accepts an unsigned envelope.
- A secret in the repository "just for a test": tests use generated keys and documentation addresses.
- Any path that lets the gateway choose a file on the host outside the catalog root.

See also: [architecture/pull-model.md](architecture/pull-model.md) · [security/masking.md](security/masking.md) · [catalog/manifest-signing.md](catalog/manifest-signing.md)

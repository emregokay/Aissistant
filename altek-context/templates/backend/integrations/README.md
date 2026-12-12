# Integrations

One doc per external provider or integration cluster. This folder is the answer to
"what third parties does this backend talk to, and how".

## Discovery instruction

Scan `src/integrations/` (or the project equivalent — `src/clients/`,
`src/lib/external/`) and the dependency list for outbound clients: payment providers,
email/SMS/push, object storage, AI APIs, geo/IP lookup, analytics sinks, data-provider
APIs. Emit **one doc per cluster** — group tightly-coupled providers into a single doc
(e.g. `media-and-storage.md` for upload pipeline + S3 + CDN) rather than one doc per
npm package.

Name files after the capability, not the vendor, when the vendor is swappable:
`email.md`, `payments.md`, `geo.md`. Use the vendor name when the integration is
vendor-specific (`stripe.md` is fine if Stripe-specific webhooks/semantics dominate).

## Required doc skeleton

Every integration doc follows this shape:

```markdown
# <Capability> (<Provider>)

One-paragraph purpose: what the integration does and which request/job paths touch it.

## Auth & config keys
| Key | Layer (.env / runtime config) | Note |
|-----|-------------------------------|------|
| `PROVIDER_API_KEY` | .env | secret |
| `integrations.providerEnabled` | runtime config | kill switch |

## Client location
`src/integrations/<name>/` (`#integrations/<name>`) — entry module, retry/timeout
wrapper, response normalization. All calls go through this client; no raw fetch/SDK
calls from services.

## Rate limits & budget
Provider ceilings (RPM/RPS/monthly quota), how the client throttles (limiter, 429
cooldown), and cost controls (per-day budget caps, concurrency envs).

## Sync / background jobs
Which registry jobs call this provider (keys + crons) — cross-link ../jobs/background-jobs.md.

## Failure modes
What happens when the provider is down or misconfigured: graceful degradation path,
fallback provider, error codes surfaced to clients, alerts emitted.

## Admin endpoints
Status/trigger/config endpoints under {{API_BASE}}{{ADMIN_PREFIX}}/* related to this integration.
```

## Cross-cutting rules

- **One client contract:** timeouts, circuit breaker, typed outcomes, fixtures and the live gate: [integrations/outbound-client.md](integrations/outbound-client.md).
- **Kill switch:** every outbound integration has a runtime flag; the client no-ops
  (with a log) when disabled.
- **Isolation:** provider SDK types never leak past the client module — normalize to
  internal shapes at the boundary.
- **Secrets:** keys live in `.env` only (../security/secrets-management.md); never in
  runtime DB config or logs. Docs name env vars, never values.
- **Observability:** wrap calls in `timeAsync` with `INTEGRATION:<name>.<op>` op names;
  log provider errors with enough context to debug without re-calling.
<!-- IF:integrations.llm -->
- **Language models:** the answer is untrusted, spend runs on a ledger, and the folder has no authority:
  [integrations/llm-calls.md](integrations/llm-calls.md).
<!-- /IF -->
<!-- IF:integrations.webhooks_inbound -->
- **Webhooks in:** if the provider calls us, the transport rules (raw-body mounting,
  signature verification, replay defense, async-ack) are standardized in
  [integrations/webhooks-inbound.md](integrations/webhooks-inbound.md) — the provider doc documents only its
  event types, secret env key names, and handler locations, and links there.
<!-- /IF -->
<!-- IF:modules.ops -->
- **Polled, never called back:** a control plane has no inbound surface for a provider. Its events are polled, and a webhook route is refused until the decision log says otherwise.
- **Read-only unless the decision log names the write:** the client's verb set is `{GET}`, asserted by a fence test.
<!-- /IF -->

## Keep-in-sync rule

New provider → new doc from the skeleton above + a row in the project INDEX. Removing a
provider → delete the doc; don't leave zombie docs describing dead clients.

See also: [standards/configuration-and-env.md](standards/configuration-and-env.md),
<!-- IF:integrations.webhooks_inbound -->
[integrations/webhooks-inbound.md](integrations/webhooks-inbound.md),
<!-- /IF -->
<!-- IF:modules.jobs -->
[jobs/background-jobs.md](jobs/background-jobs.md),
<!-- /IF -->
[security/secrets-management.md](security/secrets-management.md).

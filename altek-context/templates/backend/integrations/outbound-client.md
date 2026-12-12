# Outbound client

Every call that leaves the process goes through one client contract. Legacy clients had no timeout and hung; returned booleans callers ignored; logged raw
responses carrying national ids; and called a real identity service from demo because "production" was spelled three ways.

## The contract

| Item | Rule |
|---|---|
| Timeout | `AbortSignal.timeout` per request: 10 000 ms default, 5 000 ms for pings |
| Circuit breaker | Per integration: opens after 5 consecutive failures, 60 s, one half-open probe |
| Op name | `INTEGRATION:<name>.<op>` |
| Result | A typed outcome: `ok`, `timeout`, `auth_error`, `bad_output`, `forbidden`. Never a boolean, never the provider's thrown error |
| Shapes | Provider types stop at the client; lint bans provider types and `fetch(` outside `src/infra/` |
| Logs | Event names and ids, never payloads. A provider error keeps status, request id and the first 500 characters after the masker |
| Status | One endpoint answers configured? measured? outcome, age, without a single value |

## Fixtures

Each client has anonymised recorded fixtures and a replay suite. CI never calls a live provider, and a client without fixtures does not merge.

A parser of a command-line tool's output takes its fixture from that tool's real output too. OpenSSH's `sftp` prints `?` in the link-count column; a parser expected `\d+`, the hand-written fixture said `2`, and every real server's file list came back empty under green tests.

## The live gate

HARD RULE: SMS, e-mail, identity lookups and payments leave the process only when `INTEGRATIONS_LIVE=true` AND `APP_ENV=production`. Any other value, including a typo or nothing, resolves to a deterministic mock and opens no socket.

- The decision lives in one function. Never branch on `NODE_ENV` inside a client.
- A mock returns the same fixture row for the same identifier, so demo screenshots stay stable.
- No fixture contains a real person, address, company or credential.
- Check: with `APP_ENV=demo` the boot log has no client "initialized" line, and the process holds zero non-loopback sockets.

## Provider hygiene

- A gateway with sessions refreshes before use and retries once on an expiry code; a send returns `sent`, `rejected` or `unavailable`.
- Provider DTO shapes are mapped in one service and nowhere else. A registry lookup replaces user-typed identity fields.
- Raw provider responses are never logged: they carry national ids and addresses.
- A credential ever committed to a repository is rotated, not just moved.
- A provider token that can write is refused at registration when only reads are needed. Where the provider has no route that reports a token's permission, the person registering states it and the reference records who said so.

## Anti-patterns

- `fetch` inside a service; a provider SDK type in a DTO.
- `if (NODE_ENV === "production")` in a client.
- A retry on a non-idempotent call without a provider idempotency key.
- A catch that logs `error.response.data`.

See also: [security/secrets-management.md](security/secrets-management.md) · [logging/logger.md](logging/logger.md)

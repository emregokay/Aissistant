# Secrets management

Where secrets live, how they rotate, and what gets encrypted at rest. The only code
that reads them is `#config/env` ([standards/configuration-and-env.md](standards/configuration-and-env.md)).

## Layers

| Environment | Source of truth | Rules |
|---|---|---|
| Local dev | `.env` (gitignored) | `.env.example` is committed with variable NAMES + comments, never values |
| CI | CI provider secret store → injected as env | never echoed in logs; masked by the runner |
| Production | Platform secret store (AWS Secrets Manager / Vault / Doppler / Infisical) → injected as env at process start | the app never calls a secrets SDK at runtime |

HARD RULE: app code is store-agnostic (12-factor) — secrets arrive as environment
variables, are parsed once by `#config/env`, and `process.env` is read nowhere else.

## Rotation

### JWT secrets — `kid` + dual-verify window

- Tokens are signed with the CURRENT key and carry its `kid` in the JWT header.
- Verification dispatches on `kid` over a key map, so old-key tokens stay valid
  during the window:

```ts
// #config/env supplies: JWT_KID, JWT_ACCESS_SECRET, JWT_KID_PREVIOUS?, JWT_ACCESS_SECRET_PREVIOUS?
const jwtKeys: Record<string, string> = {
  [env.JWT_KID]: env.JWT_ACCESS_SECRET,
  ...(env.JWT_KID_PREVIOUS && env.JWT_ACCESS_SECRET_PREVIOUS
    ? { [env.JWT_KID_PREVIOUS]: env.JWT_ACCESS_SECRET_PREVIOUS } : {}),
};
```

- Window: at least the access TTL (`{{JWT_ACCESS_TTL}}`) for the access secret; for the
  refresh secret either keep the previous key for `{{JWT_REFRESH_TTL}}` or accept a
  forced re-login. Drop `*_PREVIOUS` after the window.

### DB credential rotation (runbook)

1. Create the new role/password in the DB and store it in the secret store.
2. Rolling deploy — new instances connect with the new credential.
3. Verify no connections remain on the old role (`pg_stat_activity`).
4. Revoke and drop the old role. Two valid credentials during the deploy window = zero downtime.

## Field-level encryption

`#core/crypto/field` — AES-256-GCM with a versioned wire format:

```ts
export function encryptField(plain: string): string;   // "v1:<iv_b64>:<tag_b64>:<ct_b64>"
export function decryptField(stored: string): string;  // dispatches on the version prefix
```

- Key: `FIELD_ENCRYPTION_KEY` (32-byte base64) — or a KMS-issued data key where available.
- The `v1:` prefix makes key rotation a data migration: introduce `v2:`, re-encrypt
  lazily on read or via a backfill job, keep both keys until `v1:` rows hit zero.
- AES-GCM output is non-deterministic — encrypted columns are NOT queryable. If lookup
  is required, add a separate HMAC-SHA-256 blind-index column under a different key with a
  purpose prefix; never downgrade to ECB or a static IV to make ciphertext searchable.
- Bind a value to its row: associated data is `<entity>.<field>:<rowId>`, so the service mints the id
  before the insert. Without it, a ciphertext copied to another row decrypts as that person's value; a
  test moves one and asserts `DECRYPT_FAILED`.
- An archived copy of a sealed value is re-sealed under its own kind in the associated data. Copied as it stood, it
  keeps the live row's binding, and anyone who can write the table brings a revoked password back by moving it. A test
  tries archive to live, live to archive, and one archive part to another.
- A masked sibling column is written in the same statement and is all that lists, exports, logs and DTOs
  carry. Only the owning service reads the encrypted column, through `…WithSecrets` methods; a decrypt
  failure answers 500, never the mask in place of the value.

<!-- IF:auth.enabled -->
Password hashing: [security/auth.md](security/auth.md).
<!-- /IF -->
Encrypt at rest (beyond passwords, which are argon2id-hashed, not encrypted):

| Data | Why |
|---|---|
| TOTP secrets + backup codes | account-takeover keys if the DB leaks |
| OAuth provider access/refresh tokens | third-party account access |
| Sensitive PII (national ID, IBAN, health data — per GDPR/KVKK classification) | regulatory + breach-impact reduction |

## CI secret scanning + incident response

- `gitleaks` runs on every PR and blocks on findings (wired in [operations/ci-cd.md](operations/ci-cd.md));
  optional pre-commit hook for earlier feedback.
- A secret was committed (e.g. a real `.env`):
  1. ROTATE the secret immediately — history rewriting is cleanup, never remediation;
     assume the value is compromised the moment it was pushed.
  2. Purge history (`git filter-repo`) + force-push + invalidate forks/caches.
  3. Audit access logs of the exposed system for the exposure window.
  4. Record the incident and add the missed pattern to the gitleaks config.

## Never-list

HARD RULE: secrets never appear in — the runtime DB config table (`configRegistry`
holds tunables, not credentials), log output (redaction list:
[logging/logger.md](logging/logger.md)), `package.json` scripts, `Dockerfile`
`ENV`/`ARG` layers (use runtime injection or BuildKit `--mount=type=secret` —
[operations/docker.md](operations/docker.md)), client-visible error `details`,
or code comments "temporarily".

See also: [standards/configuration-and-env.md](standards/configuration-and-env.md),
[logging/logger.md](logging/logger.md), [operations/ci-cd.md](operations/ci-cd.md),
<!-- IF:auth.enabled -->
[security/auth.md](security/auth.md),
<!-- /IF -->
[operations/docker.md](operations/docker.md).

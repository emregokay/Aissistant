# Audit chain

Someone with database access can still edit a row. The chain does not prevent that; it prevents it from being **invisible**.

## Format

- Every audit row carries `prev_hash` and `row_hash` over a FIXED, versioned field list (`hash_version`): `sha256(occurredAt | actor | action | entity | entityId | result | before | after | reason | prev_hash)`. Adding a column never breaks old rows; hashing an object with variable key order would.
- Keyed variant: `hmac_sha256(K_audit, …)` with `key_id` for rotation, the key readable only by the writing process, computed in the writer and never in SQL.
- Gapless `seq` under a transaction advisory lock. An insert whose `prev_hmac` is not the head is refused by a trigger.
- Hash exactly the bytes you store: convert Decimal and BigInt to plain JSON BEFORE hashing and storing. A Decimal-bearing row was born broken and the nightly verify stayed red for a month.

## Database level

The table is append-only at the DATABASE level: a trigger refuses `UPDATE` and `DELETE`, and the application role has only `SELECT` and `INSERT`. Application discipline is not a control ([database/roles-and-probes.md](database/roles-and-probes.md)).

## Verification

HARD RULE: chain scope equals verify scope. Rows that chain per tenant are verified per tenant, inside that tenant; a whole-table walk reported every second tenant's rows as a fork.

- A nightly job walks the chain and returns a three-state result: `VALID`, `BROKEN`, `UNVERIFIED`, with an owner and a dead-man ping. "Did not run" and "could not write its finding" are failures, not silence.
- The walk continues past a break and returns every break.
- A broken chain is a P1 signal ([operations/security-operations.md](operations/security-operations.md)).
- The authoritative verifier runs outside the backend with a read-only role, against a write-only anchor target that cannot delete: a periodic hash pushed there lets it detect a rewritten chain.

## A break

A break is documented by an appended checkpoint row, never by an edit: reason 10 to 500 characters, named row ids and hashes, step-up, one transaction that also resolves the findings. Diagnose legacy encoding against unexplained.

## Anti-patterns

- A trigger nobody has asked to refuse.
- `JSON.stringify` of an object with variable key order in the hash input.
- Rewriting a row to "repair" the chain.
- A verify job with no alert when it stops running.

See also: [security/audit-and-reauth.md](security/audit-and-reauth.md) · [database/roles-and-probes.md](database/roles-and-probes.md)

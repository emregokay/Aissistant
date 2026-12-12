# Data classification and credential references

> Template note (delete on generation): generate this doc when `modules.data_classification` or `modules.secrets_ref` is true.

## Classes

Four classes are stamped on every row that is a file, record or secret.

| Class | Examples | Rule |
|---|---|---|
| `PUBLIC` | Published content | Free |
| `INTERNAL` | Ordinary business records | Logged in, in reach |
| `CONFIDENTIAL` | Contracts, salaries, firewall rules | Permission plus field masking; reads of the sensitive subset are logged |
| `RESTRICTED` | National ids, special-category data (health), credentials | Inventory entry required; every read logged; never in the generic resource pattern |

"Special category" under a data law is a `RESTRICTED` label, not a fifth class: `dataLawCategory: "special"` on the inventory entry.

## One masker

Mappers mask by class through one masker, which also runs on logs, realtime frames, notifications and AI payloads. AI gets only a masked summary downgraded to `INTERNAL`.

HARD RULE: a column marked `RESTRICTED` has an inventory entry, and the reverse. A fence compares them.

## Credentials as references

- `credential_refs` has no value column.
- A `*_REF` environment variable names a reference or a `0400` key file. It never holds a value.
- A reveal needs a reason, step-up and a sensitive-access row, and the value appears in exactly one response body, once.
- No credential is a runtime-config value.

## On screen

A secret row never renders its value: it shows name, owner, age and rotation date. Reveal is a dialog with a reason; a masked field reads `•••• (permission required)` and is never a blank cell.

## Anti-patterns

- A second masking helper in one module.
- Logging a request body "for now".
- A restricted file in a generic attachment table.
- An API key in a settings table.

See also: [security/secrets-management.md](security/secrets-management.md) · [backend/mappers.md](backend/mappers.md)

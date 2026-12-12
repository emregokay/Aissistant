# Manifest signing

The manifest is one file that names every script a host may run, with its hash. An operator signs it on a workstation with a key that never touches a server. Hosts verify it before every run, and the backend verifies it at import. What a compromised backend or gateway cannot do is change this file.

HARD RULE: the signature covers the file's exact bytes. Nothing re-encodes, reformats or re-serialises the file after it is built. One extra byte fails verification (measured), and that is the point.

The commands were run against this repository's example catalog in a container with OpenSSL 3.5.7, and the output validated against the schema. No host has verified a manifest yet.

## Build

`tools/build-manifest.sh <version>`: code in [examples/manifest-build-and-sign.md](examples/manifest-build-and-sign.md).

| Step | Rule |
|---|---|
| `format` | Read from the schema's `const`, never typed: it names the contract |
| `version` | A positive integer that only grows, held in `catalog/VERSION`. A second build at the same version is refused here, because the backend refuses it too: other bytes at the newest version are a reuse, an older one a downgrade |
| `signedAt` | UTC, seconds, `Z` |
| Each `path` | `/srv/{{AGENT_NAME}}/scripts/<kind>/<file>`: absolute, under its kind's root |
| Each `sha256` | Computed from the file being shipped |
| At most 500 entries | The schema's ceiling |

## Sign

```bash
openssl pkeyutl -sign -rawin -inkey "$KEY" -in dist/manifest.json -out dist/manifest.json.sig
```

- ed25519, 64 raw bytes, detached in `<file>.sig`.
- OpenSSL 3.0 or newer. 1.1.1 has no `-rawin` (measured on 1.1.1k), and LibreSSL does not either: a host or workstation below it cannot verify and must refuse, not skip.
- The private key stays offline on the operator's workstation, not in CI, not in the repository, not on a host. CI builds nothing it could sign.
- The public half goes out as an SPKI PEM: `openssl pkey -in "$KEY" -pubout -out manifest-signing.pub`.

## Before shipping

| Check | Where |
|---|---|
| The JSON matches `contracts/script-manifest.schema.json` | `tests/`, on every change |
| Every entry's file exists, and every script has an entry | `tests/` |
| The rules across fields: duplicates, kinds and roots, write-kind links, parameters | The backend's import with `--dry-run`, on the signed bytes |

A manifest is one unit: the backend imports it whole or refuses it whole. Fix and rebuild at a new version; never edit a file that was signed.

## On the host

Delivery places `manifest.json`, `manifest.json.sig` and the scripts under `/srv/{{AGENT_NAME}}/`. The public key is in `/etc/{{AGENT_NAME}}/`, placed out of band.

The runner, before every run:

```bash
openssl pkeyutl -verify -rawin -pubin -inkey "$TRUST/manifest-signing.pub" \
  -in "$MANIFEST" -sigfile "$MANIFEST.sig" >/dev/null 2>&1 || refuse manifest_signature
entry="$(jq -c --arg path "$path" '.entries[] | select(.path == $path)' "$MANIFEST")"
[ -n "$entry" ] || refuse not_in_manifest
[ "$(sha256sum -- "$path" | awk '{ print $1 }')" = "$(printf '%s' "$entry" | jq -r '.sha256')" ] || refuse hash_mismatch
```

Then each argument: its name is declared, its value passes the value rule and the entry's regex. A refusal starts nothing and reports `refused: true`.

Verifying every run, not once at delivery, is what catches a script changed after it arrived. It costs a few milliseconds.

<!-- IF:agent.gateway -->
The sha256 of the manifest's bytes goes in every poll as `manifestSha256`, and `null` while there is none. The backend compares it with what it imported, so a host on a stale catalog is visible: [protocol/poll-loop.md](protocol/poll-loop.md).
<!-- /IF -->

## Rotating the signing key

Generate a new pair offline, add the new public half to every host's trust set out of band, sign the next manifest with the new key, import it with the backend's explicit key-change flag, then remove the old public half. An import under a new key without that flag is refused on purpose: nobody changes the signer by accident.

## Anti-patterns

- `jq . manifest.json > manifest.json`, or `json.dump` of the parsed file before verifying.
- A signature checked over a re-serialised copy.
- A signing key in CI or a pipeline variable.
- `-rawin` missing, or a fallback to `dgst -sign`, which signs a different thing.
- Skipping verification when `openssl` is too old.
- `sha256sum -c` over a path taken from the envelope without the entry lookup first.

See also: [catalog/script-catalog.md](catalog/script-catalog.md) · [security/threat-model.md](security/threat-model.md) · [examples/manifest-build-and-sign.md](examples/manifest-build-and-sign.md)

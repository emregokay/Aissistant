# Example: building and signing the manifest

From `catalog/entries.json` to a signed file. Rules: [catalog/manifest-signing.md](catalog/manifest-signing.md). Built with `jq` 1.7 on macOS, validated against the schema, signed and verified with OpenSSL 3.5.7 in a container. A byte added afterwards fails verification. No host has verified one.

`catalog/entries.json`:

```json
[
  {
    "key": "probe.system_fast",
    "kind": "probe",
    "file": "system-fast.sh",
    "privilege": "none",
    "writes": false,
    "description": "Uptime, memory, disk and unit states.",
    "runtimeMaxSec": 60,
    "params": [
      {
        "name": "units",
        "description": "Units to ask about, colon-separated.",
        "required": false,
        "regex": "[A-Za-z0-9._:@-]{1,180}"
      }
    ]
  }
]
```

`tools/build-manifest.sh`:

```bash
#!/usr/bin/env bash
# tools/build-manifest.sh <version> -- builds dist/manifest.json from catalog/entries.json.
# Runs on the operator's workstation, never on a host. The signature covers the bytes
# this writes: nothing may re-encode the file after it (see tools/sign-manifest.sh).
set -euo pipefail
export LC_ALL=C

readonly ROOT="/srv/{{AGENT_NAME}}/scripts"
version="${1:?usage: build-manifest.sh <version>}"
last="$(cat catalog/VERSION 2>/dev/null || printf '0')"
case "$version" in
  '' | *[!0-9]*) printf 'version must be a positive integer\n' >&2; exit 2 ;;
esac
[ "$version" -gt "$last" ] || { printf 'version %s does not exceed %s\n' "$version" "$last" >&2; exit 2; }

sha256_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum -- "$1"; else shasum -a 256 -- "$1"; fi | awk '{ print $1 }'; }

# catalog/entries.json holds everything but path and sha256: those are computed, never typed.
entries='[]'
count="$(jq 'length' catalog/entries.json)"
i=0
while [ "$i" -lt "$count" ]; do
  entry="$(jq -c --argjson i "$i" '.[$i]' catalog/entries.json)"
  kind="$(printf '%s' "$entry" | jq -r '.kind')"
  file="$(printf '%s' "$entry" | jq -r '.file')"
  source_file="scripts/$kind/$file"
  [ -f "$source_file" ] || { printf 'missing %s\n' "$source_file" >&2; exit 2; }
  sum="$(sha256_of "$source_file")"
  entries="$(printf '%s' "$entries" | jq -c --argjson e "$entry" --arg path "$ROOT/$kind/$file" --arg sum "$sum" \
    '. + [($e | del(.file)) + { path: $path, sha256: $sum }]')"
  i=$((i + 1))
done

mkdir -p dist
format="$(jq -r '."$defs".ScriptManifest.properties.format.const' contracts/script-manifest.schema.json)"
jq -n --arg format "$format" --argjson version "$version" \
  --arg signedAt "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson entries "$entries" \
  '{ format: $format, version: $version, signedAt: $signedAt, entries: $entries }' > dist/manifest.json
printf '%s\n' "$version" > catalog/VERSION
printf 'dist/manifest.json: version %s, %s entries\n' "$version" "$count"
```

`tools/sign-manifest.sh`:

```bash
#!/usr/bin/env bash
# tools/sign-manifest.sh <offline-key.pem> -- signs the exact bytes of dist/manifest.json.
# OpenSSL 3.0 or newer: 1.1.1 has no -rawin.
set -euo pipefail
key="${1:?usage: sign-manifest.sh <offline-key.pem>}"
openssl pkeyutl -sign -rawin -inkey "$key" -in dist/manifest.json -out dist/manifest.json.sig
```

Creating the key, once, on the operator's workstation:

```bash
openssl genpkey -algorithm ed25519 -out manifest-signing.key
openssl pkey -in manifest-signing.key -pubout -out manifest-signing.pub
```

The private half goes to offline storage. The public half goes to each host's `/etc/{{AGENT_NAME}}/` and to the backend's import.

Checking by hand:

```bash
openssl pkeyutl -verify -rawin -pubin -inkey manifest-signing.pub -in dist/manifest.json -sigfile dist/manifest.json.sig
sha256sum dist/manifest.json   # what a host reports as manifestSha256
```

`build-manifest.sh` runs on a workstation, so it allows for `shasum` on macOS. The host-side runner uses `sha256sum` only.

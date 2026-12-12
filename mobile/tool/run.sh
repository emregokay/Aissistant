#!/usr/bin/env bash
# Usage: tool/run.sh <dev|prod> [extra flutter run args]
# Adds config/dev.local.json (gitignored, holds DEV_API_KEY) when it exists.
set -euo pipefail
cd "$(dirname "$0")/.."
flavor="${1:-dev}"; shift || true
args=(--flavor "$flavor" "--dart-define-from-file=config/$flavor.json")
if [[ "$flavor" == "dev" && -f config/dev.local.json ]]; then
  args+=("--dart-define-from-file=config/dev.local.json")
fi
exec flutter run "${args[@]}" "$@"

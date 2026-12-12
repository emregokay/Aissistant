#!/bin/bash
# The altek-ui lane's example pages: compiled, built and clicked through in Chromium against a fake API.
#
#   tool/lab/run-frontend.sh [--keep]
#
# Needs Node 26 on PATH, network for npm, and access to the kit's git tag; Chromium comes from `npx playwright install chromium`
# if this machine has none. It serves on a free local port and stops it at the end. README.md beside it.
set -u
HERE=$(cd "$(dirname "$0")" && pwd); KIT=$(cd "$HERE/../.." && pwd); KEEP=0; [ "${1:-}" = "--keep" ] && KEEP=1
WORK=${KIT_LAB_DIR:-$(mktemp -d)}; APP=$WORK/app; PORT=$((3300 + $$ % 300)); SERVER=""; FAILS=0
cleanup() { [ -n "$SERVER" ] && kill "$SERVER" 2>/dev/null; [ "$KEEP" = 1 ] && echo "kept: $WORK" || rm -rf "$WORK"; }
trap cleanup EXIT
mkdir -p "$APP"; cp "$HERE/frontend/package.json" "$HERE/frontend/tsconfig.json" "$HERE/frontend/vite.config.ts" "$HERE/frontend/index.html" "$APP/"
cp -R "$HERE/frontend/overlay/src" "$APP/src"; cp -R "$HERE/frontend/e2e" "$APP/e2e"
(cd "$APP" && npm install --no-audit --no-fund --loglevel=error) || exit 1
PYTHONDONTWRITEBYTECODE=1 python3 "$HERE/frontend/extract.py" "$KIT/catalog/lanes/altek-ui/examples" "$APP" || exit 1
echo "stack: node $(node -v), $(cd "$APP" && npx tsc --version), kit $(cd "$APP" && node -p "require('@altek/ui/package.json').version")"
(cd "$APP" && npx tsc --noEmit) > "$WORK/tsc.txt" 2>&1; N=$(awk '/error TS/{n++} END{print n+0}' "$WORK/tsc.txt"); echo "compile: $N errors"; awk '/error TS/' "$WORK/tsc.txt" | cut -c1-220 | head -20; [ "$N" = 0 ] || FAILS=$((FAILS+1))
(cd "$APP" && npx vite build) > "$WORK/build.txt" 2>&1 && echo "build: pass" || { echo "build: FAIL"; tail -12 "$WORK/build.txt" | cut -c1-200; FAILS=$((FAILS+1)); }
(cd "$APP" && exec npx vite preview --port "$PORT" --strictPort) > "$WORK/preview.txt" 2>&1 &
SERVER=$!
for _ in $(seq 1 60); do curl -sf "http://localhost:$PORT/" >/dev/null 2>&1 && break; sleep 0.5; done
(cd "$APP" && LAB_BASE=http://localhost:$PORT node e2e/run.mjs) > "$WORK/run.txt" 2>&1; code=$?
awk '/^FAIL/' "$WORK/run.txt" | sort -u | cut -c1-300 | head -30; awk '/ checks, /' "$WORK/run.txt"; [ "$code" = 0 ] || { FAILS=$((FAILS+1)); tail -3 "$WORK/run.txt" | cut -c1-240; }
echo; [ "$FAILS" = 0 ] && echo "RESULT: PASS" || echo "RESULT: FAIL, $FAILS stage(s)"
exit $((FAILS > 0))

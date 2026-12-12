#!/bin/bash
# Compile the backend core modules of a generated tree on the pinned stack and run them against real PostgreSQL and Redis.
#
#   tool/lab/run-backend.sh [--nest 11] [--ts 7.0.2] [--variants] [--tree <ai-context>] [--keep]
#
# Needs Node 26 on PATH, Docker, and network for npm. It starts two containers of its own and removes them at the end;
# it touches nothing else, and every run gets a new database, so nothing is ever reset. Not a CI job yet. README.md beside it.
set -u
HERE=$(cd "$(dirname "$0")" && pwd); KIT=$(cd "$HERE/../.." && pwd)
NEST=""; TSV=""; TREE=""; VARIANTS=0; KEEP=0
while [ $# -gt 0 ]; do case "$1" in --nest) NEST=$2; shift 2;; --ts) TSV=$2; shift 2;; --tree) TREE=$(cd "$2" && pwd); shift 2;; --variants) VARIANTS=1; shift;; --keep) KEEP=1; shift;; *) echo "unknown: $1"; exit 2;; esac; done
WORK=${KIT_LAB_DIR:-$(mktemp -d)}; APP=$WORK/app; PG=kit-lab-pg-$$; RD=kit-lab-redis-$$; PGPORT=$((55000 + $$ % 900)); RDPORT=$((56000 + $$ % 900)); FAILS=0
cleanup() { docker rm -f "$PG" "$RD" >/dev/null 2>&1; [ "$KEEP" = 1 ] && echo "kept: $WORK" || rm -rf "$WORK"; }
trap cleanup EXIT
mkdir -p "$APP"; cp "$HERE/backend/package.json" "$HERE/backend/tsconfig.json" "$APP/"
(cd "$APP" && python3 - "$NEST" "$TSV" <<'PY2'
import json, sys
nest, ts = sys.argv[1:3]
j = json.load(open('package.json'))
if nest:
    for k in ('@nestjs/common', '@nestjs/core', '@nestjs/platform-fastify'): j['dependencies'][k] = f'^{nest}'
    j['devDependencies']['@nestjs/testing'] = f'^{nest}'
if ts:                 # the dev runner refuses TypeScript 7 by its peer range: that stage is skipped
    j['devDependencies']['typescript'] = ts
    j['devDependencies'].pop('@swc-node/register'); j['devDependencies'].pop('@swc/core')
json.dump(j, open('package.json', 'w'), indent=2)
PY2
)
(cd "$APP" && npm install --no-audit --no-fund --loglevel=error) || exit 1
echo "stack: node $(node -v), $(cd "$APP" && npx tsc --version), nest $(cd "$APP" && node -p "require('@nestjs/core/package.json').version")"
build() {   # <answers> <out>: generate, copy the code, generate the client, compile
  local tree=$TREE
  if [ -z "$tree" ]; then (cd "$HERE/backend" && PYTHONDONTWRITEBYTECODE=1 python3 "$KIT/tool/assemble.py" --answers "$1" --out "$2" --force >/dev/null) || return 1; tree=$2/kit-lab-backend/ai-context; fi
  (cd "$APP" && rm -rf src scripts prisma dist prisma.config.ts && PYTHONDONTWRITEBYTECODE=1 python3 "$HERE/backend/prepare.py" "$tree" "$APP" "$HERE/backend/overlay" && DATABASE_URL=postgresql://lab:lab@localhost:1/lab npx prisma generate >/dev/null 2>&1)
}
labexec() { exec env -i PATH="$PATH" HOME="$HOME" NODE_ENV=development LOG_LEVEL=warn PROCESS_ROLE=api DATABASE_URL="${LAB_DB_URL:-}" REDIS_URL=redis://127.0.0.1:$RDPORT PANEL_ORIGIN=http://localhost:3091 TRUSTED_PROXY_HOPS=1 \
  JWT_ACCESS_SECRET=lab-access-secret-lab-access-secret-1 JWT_REFRESH_SECRET=lab-refresh-secret-lab-refresh-secret-1 ADMIN_REAUTH_SECRET=lab-reauth-secret-lab-reauth-secret-1 CSRF_SECRET=lab-csrf-secret-lab-csrf-secret-lab-1 AUDIT_CHAIN_KEY_FILE=/tmp/nope KEK_FILE=/tmp/nope "$@"; }
labenv() { (labexec "$@"); }

build "$HERE/backend/answers.json" "$WORK/tree" || exit 1
(cd "$APP" && npx tsc -p . --noEmit false > "$WORK/tsc.txt" 2>&1); N=$(awk '/error TS/{n++} END{print n+0}' "$WORK/tsc.txt"); echo "compile: $N errors"; awk '/error TS/' "$WORK/tsc.txt" | cut -c1-220 | head -20; [ "$N" = 0 ] || FAILS=$((FAILS+1))
docker run -d --rm --name "$PG" -e POSTGRES_PASSWORD=lab -e POSTGRES_USER=lab -e POSTGRES_DB=lab -p 127.0.0.1:$PGPORT:5432 postgres:18-alpine >/dev/null || exit 1
docker run -d --rm --name "$RD" -p 127.0.0.1:$RDPORT:6379 redis:7-alpine >/dev/null || exit 1
until docker exec "$PG" pg_isready -q -U lab -d lab 2>/dev/null; do sleep 0.5; done; sleep 1
fresh() { local db=lab_$(date +%s)_$RANDOM; docker exec "$PG" psql -q -U lab -d lab -c "CREATE DATABASE $db" >/dev/null; LAB_DB_URL=postgresql://lab:lab@127.0.0.1:$PGPORT/$db; (cd "$APP" && DATABASE_URL=$LAB_DB_URL npx prisma db push >/dev/null 2>&1) || echo "db push failed"; docker exec "$RD" redis-cli flushall >/dev/null; }
behaviour() { (cd "$APP" && labenv node dist/lab/behaviour.js) > "$WORK/run.txt" 2>&1; local code=$?; awk '/^FAIL|^[0-9]+ passed/' "$WORK/run.txt" | cut -c1-400 | head -30; echo "signals: N_PLUS_ONE $(awk '/N_PLUS_ONE_SUSPECT/{n++} END{print n+0}' "$WORK/run.txt"), SLOW_QUERY $(awk '/SLOW_QUERY/{n++} END{print n+0}' "$WORK/run.txt")"; [ $code = 0 ] || FAILS=$((FAILS+1)); }
fresh; echo "--- behaviour"; behaviour
echo "--- each module alone"; n=0; bad=0; for f in $(cd "$APP" && find dist -name '*.js' -not -path 'dist/generated/*' -not -path 'dist/lab/*' -not -path 'dist/main.js' | sort); do n=$((n+1)); out=$(cd "$APP" && labenv node -e "import('./$f').then(()=>process.exit(0)).catch(e=>{console.error(e.name+': '+e.message);process.exit(1)})" 2>&1) || { bad=$((bad+1)); echo "BROKEN $f: $(echo "$out" | tail -1 | cut -c1-160)"; }; done; echo "$n modules, $bad broken"; [ "$bad" = 0 ] || FAILS=$((FAILS+1))
modes() { (cd "$APP" && "$@") 2>&1 | awk '/^FAIL|\] [0-9]+ passed|ENV_INVALID/' | cut -c1-400; [ "${PIPESTATUS[0]}" = 0 ] || FAILS=$((FAILS+1)); }
entry() {   # <name> <refuses|serves> <word in its output> [VAR=value ...]: the real entry, `node dist/main.js`; a refusal must exit non-zero and never listen
  local name=$1 expect=$2 word=$3 port=$((57000 + RANDOM % 900)) pid got code=0 answer=000 guard=000; shift 3
  (cd "$APP" && labexec env LOG_LEVEL=error PORT=$port "$@" node dist/main.js) > "$WORK/entry.txt" 2>&1 &
  pid=$!
  for _ in $(seq 1 240); do
    kill -0 "$pid" 2>/dev/null || break
    answer=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/api/v1/nope" 2>/dev/null); [ "$answer" != 000 ] && break
    sleep 0.25
  done
  if kill -0 "$pid" 2>/dev/null; then
    got=serves; guard=$(curl -s -o /dev/null -w '%{http_code}' -X POST -H 'content-type: application/json' -d '{"content":"x"}' "http://127.0.0.1:$port/api/v1/contacts/00000000-0000-7000-8000-000000000000/comments" 2>/dev/null)
    kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  else wait "$pid"; code=$?; got=refuses; fi
  local pass=0
  if [ "$got" = "$expect" ]; then
    if [ "$got" = serves ]; then [ "$answer" = 404 ] && [ "$guard" = 401 ] && pass=1
    else [ "$code" != 0 ] && awk -v w="$word" 'index($0, w) { f = 1 } END { exit !f }' "$WORK/entry.txt" && pass=1; fi
  fi
  if [ "$pass" = 1 ]; then echo "pass: $name ($got)"
  else echo "FAIL: $name: $got, exit $code, 404 route $answer, guarded route $guard"; cut -c1-300 "$WORK/entry.txt" | head -8; FAILS=$((FAILS+1)); fi
}
echo "--- the route contract"
if [ -f "$APP/dist/lab/contract.js" ]; then
  modes labenv env LOG_LEVEL=error node dist/lab/contract.js
  entry "the entry over a route with no marker" refuses "/api/v1/lab/unmarked"
  entry "the entry over a clean app" serves "" LAB_CONTRACT_CLEAN=1
  entry "a role with no start" refuses "no start for role" PROCESS_ROLE=worker JWT_ACCESS_SECRET= JWT_REFRESH_SECRET= ADMIN_REAUTH_SECRET= CSRF_SECRET=
else echo "skipped: this tree has no route contract"; fi
echo "--- attempts"
if [ -f "$APP/dist/lab/attempts.js" ]; then
  modes labenv env LOG_LEVEL=error node dist/lab/attempts.js redis
  modes labenv env REDIS_URL=redis://127.0.0.1:1 LOG_LEVEL=error node dist/lab/attempts.js redis-down
else echo "skipped: this tree has no attempt counters"; fi
echo "--- Redis down"; modes labenv env REDIS_URL=redis://127.0.0.1:1 LOG_LEVEL=error node dist/lab/failmodes.js redis-down
echo "--- Postgres down"; modes labenv env DATABASE_URL=postgresql://lab:lab@127.0.0.1:1/lab LOG_LEVEL=error node dist/lab/failmodes.js pg-down
K1=$(mktemp); K2=$(mktemp); chmod 400 "$K1" "$K2"
echo "--- production"; modes labenv env NODE_ENV=production LOG_LEVEL=error PANEL_ORIGIN=https://panel.example.test AUDIT_CHAIN_KEY_FILE=$K1 KEK_FILE=$K2 node dist/lab/failmodes.js prod
echo "--- a bad environment refuses to boot"; refuse() { local name=$1; shift; if out=$(cd "$APP" && labenv env "$@" node -e "import('./dist/config/env.js').then(()=>process.exit(0))" 2>&1); then echo "OPENED: $name"; FAILS=$((FAILS+1)); else echo "refused: $name ($(echo "$out" | awk '/→ at/{print $NF}' | head -2 | tr '\n' ' '))"; fi; }
refuse "no REDIS_URL" REDIS_URL=
refuse "a session secret in a worker" PROCESS_ROLE=worker
refuse "production, a key file not 0400" NODE_ENV=production PANEL_ORIGIN=https://x.test AUDIT_CHAIN_KEY_FILE=/etc/hosts KEK_FILE=$K2
refuse "production, an http origin" NODE_ENV=production PANEL_ORIGIN=http://x.test AUDIT_CHAIN_KEY_FILE=$K1 KEK_FILE=$K2
refuse "production, the example secret" NODE_ENV=production PANEL_ORIGIN=https://x.test AUDIT_CHAIN_KEY_FILE=$K1 KEK_FILE=$K2 CSRF_SECRET=dev-only-replace-with-32-random-bytes
rm -f "$K1" "$K2"
echo "--- dev runner and Vitest"
if [ -z "$TSV" ]; then
  cat > "$APP/.dev-probe.ts" <<'TS'
import { createApp } from "./src/main.js";
const app = await createApp();
const f = app.getHttpAdapter().getInstance();
const a = await f.inject({ method: "POST", url: "/api/v1/lab/echo", payload: { name: "dev" } });
const b = await f.inject({ method: "GET", url: "/api/v1/lab/auth-only" });
console.log(a.statusCode === 200 && b.statusCode === 401 ? "DEV OK" : `DEV FAIL ${a.statusCode} ${b.statusCode}`);
process.exit(0);
TS
  out=$(cd "$APP" && labenv node --conditions=development --import @swc-node/register/esm-register .dev-probe.ts 2>&1 | awk '/^DEV/'); echo "swc-node: ${out:-no answer}"; [ "$out" = "DEV OK" ] || FAILS=$((FAILS+1)); rm -f "$APP/.dev-probe.ts"
  if [ -f "$APP/scripts/check/endpoint-coverage.ts" ]; then
    script() { (cd "$APP" && labenv env LOG_LEVEL=error "$@" node --conditions=development --import @swc-node/register/esm-register scripts/check/endpoint-coverage.ts) >/dev/null 2>&1; }
    if script; then echo "FAIL: check:endpoint-coverage passes a route with no marker"; FAILS=$((FAILS+1)); elif ! script LAB_CONTRACT_CLEAN=1; then echo "FAIL: check:endpoint-coverage refuses a clean app"; FAILS=$((FAILS+1)); else echo "check:endpoint-coverage: refuses the lab's routes, passes a clean app"; fi
  fi
fi
mkdir -p "$APP/tests"; cat > "$APP/tests/di.test.ts" <<'TS'
import "reflect-metadata";
import { describe, expect, it } from "vitest";
import { Injectable } from "@nestjs/common";
import { Test } from "@nestjs/testing";
@Injectable() class D { value() { return 2; } }
@Injectable() class C { constructor(readonly d: D) {} }
describe("constructor injection", () => {
  it("resolves a class decorated in a test file", async () => {
    const mod = await Test.createTestingModule({ providers: [C, D] }).compile();
    expect(mod.get(C).d.value()).toBe(2);
  });
});
TS
cat > "$APP/vitest.config.ts" <<'TS'
import { defineConfig } from "vitest/config";
export default defineConfig({ test: { include: ["tests/**/*.test.ts"], environment: "node" }, oxc: { decorator: { legacy: true, emitDecoratorMetadata: true } } } as never);
TS
if (cd "$APP" && NO_COLOR=1 labenv npx vitest run > "$WORK/vitest.txt" 2>&1); then echo "vitest: pass"; else echo "vitest: FAIL"; tail -12 "$WORK/vitest.txt" | cut -c1-200; FAILS=$((FAILS+1)); fi; rm -rf "$APP/tests" "$APP/vitest.config.ts"
if [ "$VARIANTS" = 1 ]; then
  variant() {   # <name> key=value ...: generate with the keys changed, compile the kernel
    local name=$1; shift
    python3 - "$HERE/backend/answers.json" "$WORK/$name.json" "$@" <<'PY'
import json, sys
j = json.load(open(sys.argv[1])); keys = j['packages'][0]['keys']
for pair in sys.argv[3:]:
    k, v = pair.split('=', 1)
    if v == 'DEL': keys.pop(k, None)
    else: keys[k] = {'true': True, 'false': False}.get(v, v)
json.dump(j, open(sys.argv[2], 'w'))
PY
    build "$WORK/$name.json" "$WORK/tree-$name" || { echo "$name: generation failed"; FAILS=$((FAILS+1)); return; }
    if [ "$name" = "no-tenancy" ]; then
      (cd "$APP" && npx tsc -p . --noEmit false > "$WORK/tsc.txt" 2>&1); echo "--- $name: compile $(awk '/error TS/{n++} END{print n+0}' "$WORK/tsc.txt") errors"; fresh; behaviour
    else
      (cd "$APP" && rm -rf src/lab src/roles src/modules/comments && mkdir -p src/roles && printf 'import { Module } from "@nestjs/common";\n@Module({})\nexport class ApiModule {}\n' > src/roles/api.module.ts && npx tsc --noEmit -p . > "$WORK/tsc.txt" 2>&1); N=$(awk '/error TS/{n++} END{print n+0}' "$WORK/tsc.txt"); echo "--- $name: kernel compile $N errors"; awk '/error TS/' "$WORK/tsc.txt" | cut -c1-200 | head -8; [ "$N" = 0 ] || FAILS=$((FAILS+1))
    fi
  }
  variant no-tenancy modules.multi_tenancy=false
  variant server-session auth.session_model=server_session auth.transport=cookie
  variant step-up auth.step_up_levels=true auth.two_factor=true
  variant no-rbac auth.rbac=false auth.admin_surface=false
  variant bearer auth.transport=bearer
  variant cookie auth.transport=cookie
  variant no-db-config backend.runtime_db_config=false
fi
echo; [ "$FAILS" = 0 ] && echo "RESULT: PASS" || echo "RESULT: FAIL, $FAILS stage(s)"
exit $((FAILS > 0))

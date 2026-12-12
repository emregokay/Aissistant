#!/usr/bin/env bash
# altek-context harvest — what has each project's context learned since its last harvest?
# The mechanical first step of SYNC.md: it reads catalog/registry.json and the repos, changes nothing.
#
#   tool/harvest.sh                   # every registry project, one line per package
#   tool/harvest.sh altek-erp         # one project in detail: changed docs, docs the kit lacks, docs that grew
#   tool/harvest.sh --root ~/work ... # workspace root (default: the registry's workspaceRoot, then the kit's parent)
#
# Needs jq (macOS ships it; `apk add jq` on Alpine). Portable otherwise: bash 3.2, BSD or GNU awk/sed/git.
set -u
cd "$(dirname "$0")/.." || exit 2
KIT=$(pwd)
REG=catalog/registry.json
command -v jq >/dev/null 2>&1 || { echo "harvest: jq is required" >&2; exit 2; }
[ -f "$REG" ] || { echo "harvest: $REG missing" >&2; exit 2; }

ROOT=""; ONLY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --root) ROOT=$2; shift 2;;
    -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
    *) ONLY=$1; shift;;
  esac
done
if [ -z "$ROOT" ]; then
  r=$(jq -r '.workspaceRoot // empty' "$REG")
  case "$r" in
    "") ROOT=$(dirname "$KIT");;
    /*) ROOT=$r;;
    *) ROOT="$KIT/$r";;
  esac
fi

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

# Normalized lines of every doc of one template: the set a project line is compared against.
template_lines(){
  [ -s "$TMP/lines-$1" ] && return 0
  find "templates/$1" -name '*.md' -print0 | xargs -0 cat \
    | awk '{ gsub(/^[ \t]+|[ \t]+$/, ""); gsub(/[ \t]+/, " "); l = tolower($0); if (length(l) > 12) print l }' \
    | sort -u > "$TMP/lines-$1"
}
# Generated paths of one template's MANIFEST.
manifest_paths(){
  awk -F'|' '/^\| [^|*]+\.md \|/ { g = $2; gsub(/^ +| +$/, "", g); print g }' "templates/$1/MANIFEST.md" | sort -u
}
# Lines of a doc the template set does not hold.
new_lines(){ # <file> <template>
  awk 'NR == FNR { seen[$0] = 1; next }
       { gsub(/^[ \t]+|[ \t]+$/, ""); gsub(/[ \t]+/, " "); l = tolower($0); if (length(l) > 12 && !(l in seen)) n++ }
       END { print n + 0 }' "$TMP/lines-$2" "$1"
}

report_package(){ # <project> <lastSha> <lastDate> <repoRel> <contextRel> <template> <detail>
  local project=$1 sha=$2 date=$3 repo=$4 ctx=$5 tpl=$6 detail=$7
  local dir="$ROOT/$repo" c="$ROOT/$repo/$ctx"
  if [ ! -d "$c" ]; then printf '%-22s %-34s no context at %s\n' "$project" "$repo" "$ctx"; return; fi
  local changed="-" stamp
  stamp=$(jq -r '.kitVersion // empty' "$c/context.stamp.json" 2>/dev/null)
  [ -z "$stamp" ] && stamp=$(grep -hoE 'altek-context v[0-9.]+' "$c/INDEX.md" 2>/dev/null | head -1 | sed 's/altek-context v//')
  [ -z "$stamp" ] && stamp="unstamped"
  if git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
    # the context path relative to the repo's own top level, so a monorepo package works too
    local top rel
    top=$(git -C "$dir" rev-parse --show-toplevel); rel=${c#"$top"/}
    if [ -n "$sha" ] && git -C "$dir" cat-file -e "$sha^{commit}" 2>/dev/null; then
      git -C "$top" log "$sha..HEAD" --name-only --format= -- "$rel" | grep '\.md$' | sort -u > "$TMP/changed"
    elif [ -n "$date" ]; then
      git -C "$top" log --since="$date" --name-only --format= -- "$rel" | grep '\.md$' | sort -u > "$TMP/changed"
    else
      : > "$TMP/changed"; echo "never-harvested" >> "$TMP/changed"
    fi
    changed=$(wc -l < "$TMP/changed" | tr -d ' ')
    grep -qx 'never-harvested' "$TMP/changed" && changed=never
  fi
  printf '%-22s %-40s kit %-10s docs %4s  changed since harvest %s\n' "$project" "$repo" "$stamp" "$(find "$c" -name '*.md' | wc -l | tr -d ' ')" "$changed"
  [ "$detail" = 1 ] || return
  if [ "$changed" != "-" ] && [ "$changed" != "0" ]; then
    echo "  -- changed since the last harvest"; sed 's/^/     /' "$TMP/changed" | cut -c1-120 | head -60
  fi
  case "$tpl" in frontend|backend|mobile|dotnet|lowlevel|unity-game) ;; *) return;; esac
  template_lines "$tpl"; manifest_paths "$tpl" > "$TMP/paths"
  ( cd "$c" && find . -name '*.md' | sed 's|^\./||' | sort ) > "$TMP/docs"
  echo "  -- docs with no template counterpart (the strongest candidates; history/ and reference/ left out)"
  comm -23 "$TMP/docs" "$TMP/paths" | grep -vE '^(history|reference)/' | while read -r f; do
    printf '     %5s  %s\n' "$(wc -l < "$c/$f" | tr -d ' ')" "$f"
  done
  echo "  -- docs with a template counterpart that grew most (new lines / total)"
  comm -12 "$TMP/docs" "$TMP/paths" | while read -r f; do
    printf '%6s %6s  %s\n' "$(new_lines "$c/$f" "$tpl")" "$(wc -l < "$c/$f" | tr -d ' ')" "$f"
  done | sort -rn | head -14 | awk '{ printf "     %5s / %-5s %s\n", $1, $2, $3 }'
}

n=$(jq '.projects | length' "$REG"); i=0; matched=0
while [ "$i" -lt "$n" ]; do
  key=$(jq -r ".projects[$i].key" "$REG")
  if [ -z "$ONLY" ] || [ "$ONLY" = "$key" ]; then
    matched=1
    sha=$(jq -r ".projects[$i].lastHarvest.sha // empty" "$REG")
    date=$(jq -r ".projects[$i].lastHarvest.date // empty" "$REG")
    m=$(jq ".projects[$i].packages | length" "$REG"); j=0
    [ "$m" = 0 ] && printf '%-22s %s\n' "$key" "$(jq -r ".projects[$i].status" "$REG"): no package yet"
    while [ "$j" -lt "$m" ]; do
      repo=$(jq -r ".projects[$i].packages[$j].path" "$REG")
      ctx=$(jq -r ".projects[$i].packages[$j].context // \"ai-context\"" "$REG")
      tpl=$(jq -r ".projects[$i].packages[$j].template // \"none\"" "$REG")
      report_package "$key" "$sha" "$date" "$repo" "$ctx" "$tpl" "$([ -n "$ONLY" ] && echo 1 || echo 0)"
      j=$((j+1))
    done
  fi
  i=$((i+1))
done
[ "$matched" = 1 ] || { echo "harvest: no registry project named $ONLY" >&2; exit 1; }

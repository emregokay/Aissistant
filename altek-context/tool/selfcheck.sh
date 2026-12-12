#!/usr/bin/env bash
# altek-context kit self-check — runs the VALIDATION.md "Kit self-checks" for the root files and
# every template under templates/ (or the templates named as arguments).
#
#   tool/selfcheck.sh            # all templates, full report
#   tool/selfcheck.sh mobile     # one template
#   tool/selfcheck.sh -q         # failures only
#
# Exit status 1 when any FAIL is reported; WARN lines never fail the run.
# Portable: bash 3.2 (macOS), BSD or GNU grep/sed/awk; no Python.
set -u
cd "$(dirname "$0")/.." || exit 2
QUIET=0; ARGS=()
for a in "$@"; do case "$a" in -q|--quiet) QUIET=1;; *) ARGS+=("$a");; esac; done
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
FAILS=0; WARNS=0
fail(){ FAILS=$((FAILS+1)); printf 'FAIL  %s\n' "$1"; }
warn(){ WARNS=$((WARNS+1)); [ "$QUIET" = 1 ] || printf 'warn  %s\n' "$1"; }
ok(){ [ "$QUIET" = 1 ] || printf 'ok    %s\n' "$1"; }
sec(){ [ "$QUIET" = 1 ] || printf '\n== %s ==\n' "$1"; }

# Markdown helpers -----------------------------------------------------------------------------
# strip fenced code blocks and inline code spans so links/markers inside examples are ignored
prose(){ awk 'BEGIN{f=0} /^[[:space:]]*```/{f=!f; next} !f{print}' "$1" | sed -E 's/`[^`]*`//g'; }
# link targets of a file (prose only), one per line: path part before any #anchor
links(){ prose "$1" | grep -oE '\]\([^) ]+\)' | sed -E 's/^\]\(//; s/\)$//; s/#.*$//' | grep -vE '^(https?:|mailto:|$)' | sort -u; }
# IF condition keys used in a file, one per line (key only, "=value" stripped)
ifkeys(){ grep -oE '<!-- IF:[^>]+-->' "$1" | sed -E 's/<!-- IF:(.*)-->/\1/' | tr ' ,()' '\n\n\n\n' | grep -vE '^(or|and|in|not)$' | grep -E '^[a-z]' | sed -E 's/=.*$//' | sort -u; }
is_kit_doc(){ case "$1" in README.md|MANIFEST.md|design-styles/_catalog.md) return 0;; esac; return 1; }
cap_for(){ # absolute length cap by document class (META_RULES §2)
  case "$1" in
    INDEX.md) echo 200;; PROJECT_MAP.md) echo 180;; README.md|MANIFEST.md) echo 400;;
    */examples/*|examples/*) echo 320;;
    design-styles/*|*-styles.md) echo 130;;
    *) echo 200;;
  esac; }

# Root checks ----------------------------------------------------------------------------------
sec "root files"
n=0
for f in *.md; do
  links "$f" | while read -r l; do [ -e "$l" ] || echo "$f -> $l"; done
done > "$TMP/rootlinks"
if [ -s "$TMP/rootlinks" ]; then while read -r x; do fail "root link does not resolve: $x"; done < "$TMP/rootlinks"; else ok "root cross-links resolve"; fi

grep -rhoE '\{\{[A-Z0-9_]+\}\}' templates/ catalog/ | sort -u > "$TMP/tokens"
while read -r t; do grep -qF "$t" PLACEHOLDERS.md || fail "token without PLACEHOLDERS.md row: $t ($(grep -rlF "$t" templates/ catalog/ | head -2 | tr '\n' ' '))"; done < "$TMP/tokens"
ok "$(wc -l < "$TMP/tokens" | tr -d ' ') tokens checked against PLACEHOLDERS.md"

grep -rlE '^> ?(Generate this doc|Generate when|Emitted as|Emitted only|Instantiated as|Conditional doc)' templates catalog --include='*.md' > "$TMP/legacy_notes"
if [ -s "$TMP/legacy_notes" ]; then while read -r x; do fail "template note not in its one form (> Template note (delete on generation): ...): $x"; done < "$TMP/legacy_notes"; else ok "template notes in their one form"; fi

find templates catalog -name '*.md' -print0 | xargs -0 cat | grep -oE '<!-- IF:[^>]+-->' | sed -E 's/<!-- IF:(.*)-->/\1/' | tr ' ,()' '\n\n\n\n' | grep -vE '^(or|and|in|not)$' | grep -E '^[a-z]' | sed -E 's/=.*$//' | sort -u > "$TMP/keys"
while read -r k; do
  if grep -qF "\`$k\`" DISCOVERY.md || grep -qF "$k" DISCOVERY.md; then continue; fi
  fam=$(echo "$k" | sed -E 's/^([a-z_]+\.[a-z_]+)\.[a-z0-9_-]+$/\1.</')   # a.b.c → family "a.b.<"
  [ "$fam" != "$k" ] && grep -qF "$fam" DISCOVERY.md && continue
  fail "IF key not in DISCOVERY.md vocabulary: $k ($(grep -rlF "IF:$k" templates/ | head -2 | tr '\n' ' '))"
done < "$TMP/keys"
ok "$(wc -l < "$TMP/keys" | tr -d ' ') condition keys checked against DISCOVERY.md"

# MANIFEST Condition columns use the same vocabulary; a note in parentheses and an `in (...)` value list are not keys
find templates catalog -name MANIFEST.md -print0 | xargs -0 cat | awk -F'|' '/^\| [^|]+\.md \|/ { print $5 }' \
  | grep -vE '&lt;|<' | sed -E 's/ in \([^)]*\)//g; s/\([^)]*\)//g; s/=[^ ]*//g' \
  | tr ' ,' '\n\n' | grep -E '^[a-z_]+\.[a-z_]+$' | sort -u > "$TMP/mkeys"
while read -r k; do
  grep -qF "$k" DISCOVERY.md || fail "MANIFEST condition key not in DISCOVERY.md vocabulary: $k"
done < "$TMP/mkeys"
ok "$(wc -l < "$TMP/mkeys" | tr -d ' ') MANIFEST condition keys checked against DISCOVERY.md"

tr_hits=$(grep -rnE '\b(ve|için|yasak|zorunlu|kural|değil|olarak|ile)\b' templates/ catalog/ | wc -l | tr -d ' ')
[ "$tr_hits" = 0 ] && ok "no Turkish words under templates/ and catalog/" || { fail "Turkish words under templates/ or catalog/ ($tr_hits hits): $(grep -rnE '\b(ve|için|yasak|zorunlu|kural|değil|olarak|ile)\b' templates/ catalog/ | head -3 | cut -c1-100 | tr '\n' ' ')"; }
leak=$(grep -rniE 'footmex|footlab|valtek|\bfdl\b' templates/ catalog/ | wc -l | tr -d ' ')
[ "$leak" = 0 ] && ok "no private names under templates/ and catalog/" || fail "private names under templates/ or catalog/ ($leak hits): $(grep -rniE 'footmex|footlab|valtek|\bfdl\b' templates/ catalog/ | head -3 | cut -c1-100 | tr '\n' ' ')"
# customer and people names are never written into the repo: an optional, gitignored file holds them, one regex per line
if [ -f tool/private-names.local ]; then
  grep -rniEf tool/private-names.local templates/ catalog/ > "$TMP/customers" 2>/dev/null
  if [ -s "$TMP/customers" ]; then fail "customer names under templates/ or catalog/ ($(wc -l < "$TMP/customers" | tr -d ' ') hits): $(head -3 "$TMP/customers" | cut -c1-100 | tr '\n' ' ')"; else ok "no customer names (tool/private-names.local)"; fi
fi
# {{PROJECT_NAME}} is a display name and may hold a space: a command, path, process, service or host name takes {{PROJECT_SLUG}}
grep -rnE '\{\{PROJECT_NAME\}\}([-/_@]|\.[A-Za-z0-9])|([-/_@]|[A-Za-z0-9]\.)\{\{PROJECT_NAME\}\}' templates/ catalog/ > "$TMP/display_ids"
if [ -s "$TMP/display_ids" ]; then while read -r x; do fail "display name inside a command, path or process name, use {{PROJECT_SLUG}}: ${x:0:120}"; done < "$TMP/display_ids"; else ok "no {{PROJECT_NAME}} inside a command, path or process name"; fi

# Template checks ------------------------------------------------------------------------------
if [ ${#ARGS[@]} -gt 0 ]; then TEMPLATES=("${ARGS[@]}"); else TEMPLATES=($(ls -d templates/*/ | xargs -n1 basename)); fi
for T in "${TEMPLATES[@]}"; do
  D="templates/$T"; sec "template $T"
  [ -d "$D" ] || { fail "$T: no such template directory"; continue; }
  M="$D/MANIFEST.md"; I="$D/INDEX.md"
  [ -f "$M" ] || { fail "$T: MANIFEST.md missing"; continue; }
  [ -f "$I" ] || { fail "$T: INDEX.md missing"; continue; }

  # MANIFEST rows: generated path <TAB> template source
  grep -E '^\| [^|]+\.md \|' "$M" | awk -F'|' '{g=$2; s=$3; gsub(/^ +| +$/,"",g); gsub(/^ +| +$/,"",s); print g"\t"s}' > "$TMP/rows"
  # concrete generated paths; glob rows (dir/*.md) expand to the matching template files; placeholder
  # rows (<chosen>.md, <provider>.md) are per-generation and take part in no path check
  : > "$TMP/gen"; : > "$TMP/globs"
  while IFS=$'\t' read -r g s; do
    case "$g" in *'<'*|*'&lt;'*) continue;; esac
    case "$g" in
      *'*'*) echo "$g" >> "$TMP/globs"; gd=$(dirname "$g"); sd=$(dirname "$s")
             for f in "$D/$sd"/*.md; do [ -f "$f" ] && echo "$gd/$(basename "$f")"; done >> "$TMP/gen";;
      *) echo "$g" >> "$TMP/gen";;
    esac
  done < "$TMP/rows"
  sort -u -o "$TMP/gen" "$TMP/gen"
  while IFS=$'\t' read -r g s; do
    case "$s" in *'<'*|*'&lt;'*|*'*'*|*' '*) continue;; esac   # catalog, glob or prose source cells
    [ -f "$D/$s" ] || fail "$T: MANIFEST source missing: $s (row $g)"
  done < "$TMP/rows"
  ok "$T: $(wc -l < "$TMP/rows" | tr -d ' ') MANIFEST rows, sources exist"

  # every template doc has a MANIFEST row (or is a documented template-only / kit file)
  find "$D" -name '*.md' | sed "s|^$D/||" | sort | while read -r f; do
    is_kit_doc "$f" && continue
    case "$f" in INDEX.md|PROJECT_MAP.md|design-styles/*) continue;; esac
    grep -qF "| $f |" "$M" && continue
    grep -qF "$f" "$M" && continue                      # named in a glob row or in Notes
    dir=$(dirname "$f"); grep -qF "| $dir/*.md |" "$M" && continue
    echo "$f"
  done > "$TMP/norow"
  while read -r f; do warn "$T: template doc without MANIFEST row (template-only? say so in MANIFEST Notes): $f"; done < "$TMP/norow"

  # INDEX ↔ MANIFEST, numbering, contract sections, footer
  links "$I" | grep -E '\.md$' | sort -u > "$TMP/idx"
  comm -23 "$TMP/idx" "$TMP/gen" | while read -r x; do echo "$x"; done > "$TMP/idx_only"
  comm -13 "$TMP/idx" "$TMP/gen" | grep -v '^INDEX.md$' | while read -r x; do
    d=$(dirname "$x"); grep -qxF "$d/*.md" "$TMP/globs" && grep -q "^$d/" "$TMP/idx" && continue; echo "$x"
  done > "$TMP/gen_only"
  while read -r x; do fail "$T: INDEX links a path with no MANIFEST row: $x"; done < "$TMP/idx_only"
  while read -r x; do fail "$T: MANIFEST row not linked from INDEX: $x"; done < "$TMP/gen_only"
  nums=$(grep -oE '^[0-9]+\. ' "$I" | tr -d '. ' | tr '\n' ' ')
  exp=$(seq 1 "$(echo "$nums" | wc -w | tr -d ' ')" | tr '\n' ' ')
  [ "$nums" = "$exp" ] && ok "$T: INDEX numbering 1..$(echo "$nums" | wc -w | tr -d ' ') sequential" || fail "$T: INDEX numbering not sequential: $nums"
  grep -qF 'Generated with altek-context v{{KIT_VERSION}} on {{GENERATED_DATE}}' "$I" && ok "$T: INDEX footer present" || fail "$T: INDEX footer missing or wrong format"
  for s in 'Rules' 'routing'; do grep -qi "$s" "$I" || fail "$T: INDEX section missing: $s"; done

  # per-file checks
  find "$D" -name '*.md' | sed "s|^$D/||" | sort | while read -r f; do
    p="$D/$f"; n=$(wc -l < "$p" | tr -d ' '); cap=$(cap_for "$f")
    [ "$n" -gt "$cap" ] && echo "FAIL|$T: over length cap ($n > $cap): $f"
    if ! is_kit_doc "$f"; then
      o=$(grep -cE '^[[:space:]]*<!-- IF:' "$p"); c=$(grep -cE '^[[:space:]]*<!-- /IF' "$p")
      oi=$(grep -cE '<!-- IF:' "$p"); ci=$(grep -cE '<!-- /IF' "$p")
      [ "$oi" != "$ci" ] && echo "FAIL|$T: IF markers unbalanced (open=$oi close=$ci): $f"
      [ "$o" != "$oi" ] || [ "$c" != "$ci" ] && echo "WARN|$T: IF marker not on its own line: $f"
      links "$p" | while read -r l; do
        case "$l" in ../*|./*) echo "FAIL|$T: link must be relative to the generated ai-context/ root, not file-relative: $f -> $l"; continue;; esac
        case "$l" in *.md) grep -qxF "$l" "$TMP/gen" || echo "FAIL|$T: link target is not a generated path (MANIFEST): $f -> $l";; esac
      done
    else
      links "$p" | while read -r l; do [ -e "$(dirname "$p")/$l" ] || echo "FAIL|$T: kit-doc link does not resolve: $f -> $l"; done
    fi
  done > "$TMP/perfile"
  while IFS='|' read -r kind msg; do case "$kind" in FAIL) fail "$msg";; WARN) warn "$msg";; esac; done < "$TMP/perfile"
  grep -q '^FAIL' "$TMP/perfile" || ok "$T: length caps, IF balance and link targets clean"

  # duplicated HARD RULE lines across files (single normative home)
  grep -rhE '^HARD RULE:' "$D" | sort | uniq -d > "$TMP/dups"
  while read -r x; do warn "$T: HARD RULE duplicated in two files: ${x:0:90}…"; done < "$TMP/dups"
  # altek-context named outside the INDEX footer and kit docs
  grep -rnE '\baltek-context\b' "$D" --include='*.md' | grep -vF 'Generated with altek-context v{{KIT_VERSION}}' | grep -vE "^$D/(README|MANIFEST)\.md:|_catalog\.md:" | while read -r x; do fail "$T: kit name must not appear in generated docs: ${x:0:120}"; done
done

# Catalog checks -------------------------------------------------------------------------------
# Overlay docs (FAMILY.md, LANE.md, domain and kit docs) link relative to the generated ai-context/ root, like templates;
# kit-side docs (README, looks, PLATFORM_LINK, _catalog, MANIFEST) link file-relative, resolved on disk.
catalog_generated_paths(){ # every path a base template can generate, for overlay link checks
  for t in frontend backend; do
    awk -F'|' '/^\| [^|*]+\.md \|/ { g = $2; gsub(/^ +| +$/, "", g); print g }' "templates/$t/MANIFEST.md"
  done | grep -v '&lt;' | sort -u
}
check_overlay_dir(){ # <kind: family|lane> <dir>
  local kind=$1 dir=$2 slug spec prefix
  slug=$(basename "$dir")
  if [ "$kind" = family ]; then spec=FAMILY.md; prefix='domain/'; else spec=LANE.md; prefix='standards/kit-'; fi
  [ -f "$dir/$spec" ] || { fail "$kind $slug: $spec missing"; return; }
  [ -f "$dir/MANIFEST.md" ] || { fail "$kind $slug: MANIFEST.md missing"; return; }
  # rows: generated <TAB> source
  grep -E '^\| [^|]+\.md \|' "$dir/MANIFEST.md" | awk -F'|' '{g=$2; s=$3; gsub(/^ +| +$/,"",g); gsub(/^ +| +$/,"",s); print g"\t"s}' > "$TMP/ov"
  while IFS=$'\t' read -r g s; do
    [ -f "$dir/$s" ] || fail "$kind $slug: MANIFEST source missing: $s"
    case "$g" in "$prefix"*) ;; standards/design-language.md) [ "$kind" = lane ] || fail "$kind $slug: generated path must start with $prefix: $g";; examples/*) { [ "$kind" = lane ] && grep -qxF "$g" "$TMP/base_gen"; } || fail "$kind $slug: only a lane replaces an examples/ doc, and only one the template has: $g";; *) fail "$kind $slug: generated path must start with $prefix: $g";; esac
  done < "$TMP/ov"
  cut -f1 "$TMP/ov" | sort -u > "$TMP/ov_gen"
  sort -u "$TMP/base_gen" "$TMP/ov_gen" > "$TMP/ov_ok"
  if [ "$kind" = family ]; then
    grep -qF '| domain/product-family.md | FAMILY.md |' "$dir/MANIFEST.md" || fail "family $slug: no row instantiating FAMILY.md as domain/product-family.md"
    for h in '## Identity' '## When to pick this family' '## First decisions' '## Surfaces' '## Core model' '## Screens' '## UX rules of this family' '## Integrations and compliance' '## Build order' '## Anti-patterns'; do
      grep -qxF "$h" "$dir/FAMILY.md" || fail "family $slug: FAMILY.md lacks section: $h"
    done
    grep -qE 'Status \*\*(proven|in-build|planned)\*\*' "$dir/FAMILY.md" || fail "family $slug: FAMILY.md template note states no status"
  fi
  for p in "$dir"/*.md "$dir"/examples/*.md; do
    [ -f "$p" ] || continue
    f=${p#"$dir"/}
    [ "$f" = MANIFEST.md ] && continue
    grep -qF "| $f |" "$dir/MANIFEST.md" || fail "$kind $slug: doc without a MANIFEST row: $f"
    cap=200; case "$f" in examples/*) cap=320;; esac
    n=$(wc -l < "$p" | tr -d ' '); [ "$n" -gt "$cap" ] && fail "$kind $slug: over length cap ($n > $cap): $f"
    links "$p" | while read -r l; do
      case "$l" in ../*|./*) echo "$kind $slug: link must be relative to the generated ai-context/ root: $f -> $l"; continue;; esac
      case "$l" in *.md) grep -qxF "$l" "$TMP/ov_ok" || echo "$kind $slug: link target is not a generated path: $f -> $l";; esac
    done
    o=$(grep -cE '<!-- IF:' "$p"); c=$(grep -cE '<!-- /IF' "$p"); [ "$o" = "$c" ] || fail "$kind $slug: IF markers unbalanced: $f"
    if grep -qE '\baltek-context\b' "$p"; then fail "$kind $slug: kit name must not appear in an emitted doc: $f"; fi
  done > "$TMP/ov_links"
  while read -r x; do fail "$x"; done < "$TMP/ov_links"
}
sec "catalog"
if [ ! -d catalog ]; then fail "catalog/ missing"; else
  catalog_generated_paths > "$TMP/base_gen"
  for f in catalog/README.md catalog/looks.md catalog/PLATFORM_LINK.md catalog/families/_catalog.md catalog/lanes/_catalog.md; do
    [ -f "$f" ] || { fail "catalog: missing $f"; continue; }
    n=$(wc -l < "$f" | tr -d ' '); [ "$n" -gt 200 ] && fail "catalog: over length cap ($n > 200): $f"
    links "$f" | while read -r l; do [ -e "$(dirname "$f")/$l" ] || echo "catalog: link does not resolve: $f -> $l"; done > "$TMP/cat_links"
    while read -r x; do fail "$x"; done < "$TMP/cat_links"
  done
  for d in catalog/families/*/; do
    d=${d%/}; check_overlay_dir family "$d"
    links "$d/MANIFEST.md" | while read -r l; do [ -e "$d/$l" ] || echo "family $(basename "$d"): MANIFEST link does not resolve: $l"; done > "$TMP/cat_links"
    while read -r x; do fail "$x"; done < "$TMP/cat_links"
    grep -qF "\`$(basename "$d")\`" catalog/families/_catalog.md || fail "family $(basename "$d"): no row in families/_catalog.md"
  done
  for d in catalog/lanes/*/; do
    d=${d%/}; check_overlay_dir lane "$d"
    grep -qF "\`$(basename "$d")\`" catalog/lanes/_catalog.md || fail "lane $(basename "$d"): no row in lanes/_catalog.md"
  done
  grep -rhE '^HARD RULE:' catalog/families catalog/lanes | sort | uniq -d | while read -r x; do echo "$x"; done > "$TMP/cat_dups"
  while read -r x; do warn "catalog: HARD RULE duplicated in two files: ${x:0:90}…"; done < "$TMP/cat_dups"
  if command -v jq >/dev/null 2>&1; then
    for j in catalog/catalog.json catalog/registry.json; do jq -e . "$j" >/dev/null 2>&1 || fail "catalog: $j does not parse"; done
    top=$(grep -m1 -oE '^## [0-9]+\.[0-9]+\.[0-9]+' CHANGELOG.md | sed 's/^## //')
    cj=$(jq -r '.kitVersion // empty' catalog/catalog.json)
    [ "$top" = "$cj" ] || fail "catalog: catalog.json kitVersion '$cj' differs from the CHANGELOG top entry '$top'"
    grep -qF "**v$top**" README.md || fail "README.md does not state **v$top**"
    ls -d catalog/families/*/ | xargs -n1 basename | sort > "$TMP/fam_dirs"
    jq -r '.families[].slug' catalog/catalog.json | sort > "$TMP/fam_json"
    [ "$(cat "$TMP/fam_dirs")" = "$(cat "$TMP/fam_json")" ] || fail "catalog: catalog.json families differ from catalog/families/: $(comm -3 "$TMP/fam_dirs" "$TMP/fam_json" | tr -d '\t' | tr '\n' ' ')"
    ls -d catalog/lanes/*/ | xargs -n1 basename | sort > "$TMP/lane_dirs"
    jq -r '.lanes[].slug' catalog/catalog.json | sort > "$TMP/lane_json"
    [ "$(cat "$TMP/lane_dirs")" = "$(cat "$TMP/lane_json")" ] || fail "catalog: catalog.json lanes differ from catalog/lanes/: $(comm -3 "$TMP/lane_dirs" "$TMP/lane_json" | tr -d '\t' | tr '\n' ' ')"
    grep -E '^## [a-z-]+$' catalog/looks.md | sed 's/^## //' | sort > "$TMP/look_docs"
    jq -r '.looks[].slug' catalog/catalog.json | sort > "$TMP/look_json"
    [ "$(cat "$TMP/look_docs")" = "$(cat "$TMP/look_json")" ] || fail "catalog: catalog.json looks differ from looks.md: $(comm -3 "$TMP/look_docs" "$TMP/look_json" | tr -d '\t' | tr '\n' ' ')"
    # every value the registry names exists
    jq -r '.projects[] | .key as $k | (.family // empty) | "\($k)\t\(.)"' catalog/registry.json | while IFS=$'\t' read -r k v; do grep -qxF "$v" "$TMP/fam_json" || echo "catalog: registry $k names an unknown family: $v"; done > "$TMP/reg"
    jq -r '.projects[] | .key as $k | .packages[]? | (.lane // empty) | "\($k)\t\(.)"' catalog/registry.json | while IFS=$'\t' read -r k v; do grep -qxF "$v" "$TMP/lane_json" || echo "catalog: registry $k names an unknown lane: $v"; done >> "$TMP/reg"
    jq -r '.projects[] | .key as $k | .packages[]? | (.look // empty) | "\($k)\t\(.)"' catalog/registry.json | while IFS=$'\t' read -r k v; do grep -qxF "$v" "$TMP/look_json" || echo "catalog: registry $k names an unknown look: $v"; done >> "$TMP/reg"
    jq -r '.projects[] | .key as $k | .packages[]? | (.template // empty) | "\($k)\t\(.)"' catalog/registry.json | while IFS=$'\t' read -r k v; do [ "$v" = none ] || [ -d "templates/$v" ] || echo "catalog: registry $k names an unknown template: $v"; done >> "$TMP/reg"
    jq -r '.families[] | .slug as $k | .lanes[]? | "\($k)\t\(.)"' catalog/catalog.json | while IFS=$'\t' read -r k v; do grep -qxF "$v" "$TMP/lane_json" || echo "catalog: family $k names an unknown lane: $v"; done >> "$TMP/reg"
    jq -r '.families[] | .slug as $k | .looks[]? | "\($k)\t\(.)"' catalog/catalog.json | while IFS=$'\t' read -r k v; do grep -qxF "$v" "$TMP/look_json" || echo "catalog: family $k names an unknown look: $v"; done >> "$TMP/reg"
    while read -r x; do fail "$x"; done < "$TMP/reg"
    ok "catalog: $(wc -l < "$TMP/fam_dirs" | tr -d ' ') families, $(wc -l < "$TMP/lane_dirs" | tr -d ' ') lanes, $(wc -l < "$TMP/look_docs" | tr -d ' ') looks, $(jq '.projects | length' catalog/registry.json) registry projects"
  else
    warn "jq not installed: catalog.json and registry.json not checked"
  fi
fi

# Kit-side folders -----------------------------------------------------------------------------
# knowledge/ (sourced research) and fleet/ (our own hosts) are never a generation source and never leave with the kit
# (META_RULES §7). A check runs only when its folder exists.
sec "kit-side folders"
for d in fleet knowledge; do
  [ -d "$d" ] || continue
  if grep -qE "^$d[[:space:]]+export-ignore[[:space:]]*$" .gitattributes 2>/dev/null; then ok "$d/: export-ignore set in .gitattributes"
  else fail "$d/ exists and .gitattributes has no '$d export-ignore' line: a git archive of the kit would carry it"; fi
  [ -f "$d/README.md" ] || fail "$d/: README.md missing"
done
grep -rnE '(^|[^A-Za-z0-9_./-])(fleet|knowledge)/' templates/ catalog/ tool/ --exclude=selfcheck.sh > "$TMP/kitside_refs" 2>/dev/null
if [ -s "$TMP/kitside_refs" ]; then fail "a template, catalog doc or tool names fleet/ or knowledge/ ($(wc -l < "$TMP/kitside_refs" | tr -d ' ') hits): $(head -3 "$TMP/kitside_refs" | cut -c1-100 | tr '\n' ' ')"
else ok "no template, catalog doc or tool names fleet/ or knowledge/"; fi

if [ -d knowledge ]; then
  NOTE_SECTIONS='## Why this matters here|## What is settled|## Numbers to use|## Decisions it forces|## Traps and failures|## Open questions|## Sources'
  BRIEF_SECTIONS='## What is being decided|## What the evidence says|## A shape that fits the evidence|## Decisions a person must make|## What goes wrong if this is done badly|## What a reviewer or auditor will ask|## Not now'
  find knowledge -name '*.md' ! -path 'knowledge/README.md' | sort > "$TMP/notes"
  while read -r f; do
    n=$(wc -l < "$f" | tr -d ' ')
    case "$f" in
      knowledge/briefs/*)
        cap=260; want=$BRIEF_SECTIONS
        grep -qE '^> Design brief: inferences for our stack drawn from the knowledge notes\. Not a decision and not a rule\. Written on [0-9]{4}-[0-9]{2}-[0-9]{2}\.' "$f" || echo "knowledge: brief lacks its dated header line: $f";;
      *)
        cap=300; want=$NOTE_SECTIONS
        grep -qE '^> Knowledge note: research, not a rule\. Checked on [0-9]{4}-[0-9]{2}-[0-9]{2}\.' "$f" || echo "knowledge: note lacks its dated header line: $f";;
    esac
    [ "$n" -gt "$cap" ] && echo "knowledge: over length cap ($n > $cap): $f"
    got=$(awk 'BEGIN{f=0} /^[[:space:]]*```/{f=!f; next} !f && /^## /{print}' "$f" | sed -E 's/[[:space:]]+$//' | tr '\n' '|' | sed 's/|$//')
    [ "$got" = "$want" ] || echo "knowledge: sections differ from the contract, order included: $f"
    grep -qF "(${f#knowledge/})" knowledge/README.md || echo "knowledge: not linked from knowledge/README.md: $f"
    links "$f" | while read -r l; do [ -e "$(dirname "$f")/$l" ] || echo "knowledge: link does not resolve: $f -> $l"; done
  done < "$TMP/notes" > "$TMP/note_fails"
  if [ -f knowledge/README.md ]; then
    links knowledge/README.md | while read -r l; do [ -e "knowledge/$l" ] || echo "knowledge: README link does not resolve: $l"; done >> "$TMP/note_fails"
  fi
  # a note names no host and no private name; the kit name and our own repo slugs are not hosts
  grep -rniE 'footmex|footlab|valtek|\bfdl\b|\b(altekdev|altekprod|altekproxy)\b|altekcs\.com' knowledge/ | cut -d: -f1,2 | sed 's/^/knowledge: host or private name: /' >> "$TMP/note_fails"
  if [ -f tool/private-names.local ]; then
    grep -rniEf tool/private-names.local knowledge/ 2>/dev/null | cut -d: -f1,2 | sed 's/^/knowledge: customer or person name: /' >> "$TMP/note_fails"
  fi
  if [ -s "$TMP/note_fails" ]; then while read -r x; do fail "$x"; done < "$TMP/note_fails"
  else ok "knowledge: $(wc -l < "$TMP/notes" | tr -d ' ') notes and briefs follow the contract, are indexed and name no host"; fi
fi

if [ -d fleet ]; then
  # every routable address written under fleet/ (private, loopback, documentation ranges and public resolvers aside)
  grep -rhoE '\b[0-9]{1,3}(\.[0-9]{1,3}){3}\b' fleet/ 2>/dev/null | sort -u \
    | grep -vE '^(0\.|10\.|127\.|169\.254\.|172\.(1[6-9]|2[0-9]|3[01])\.|192\.168\.|192\.0\.2\.|198\.51\.100\.|203\.0\.113\.|255\.)|^(1\.1\.1\.1|1\.0\.0\.1|8\.8\.8\.8|8\.8\.4\.4|9\.9\.9\.9)$' > "$TMP/fleet_addrs"
  if [ -s "$TMP/fleet_addrs" ]; then
    SCAN="templates/ catalog/"; [ -d knowledge ] && SCAN="$SCAN knowledge/"
    grep -rnFf "$TMP/fleet_addrs" $SCAN 2>/dev/null | cut -d: -f1,2 > "$TMP/addr_leaks"
    if [ -s "$TMP/addr_leaks" ]; then fail "an address written under fleet/ appears outside it ($(wc -l < "$TMP/addr_leaks" | tr -d ' ') hits): $(head -3 "$TMP/addr_leaks" | tr '\n' ' ')"
    else ok "fleet: $(wc -l < "$TMP/fleet_addrs" | tr -d ' ') addresses, none outside fleet/"; fi
  fi
  # the shape of a secret, reported by place only: the line itself is never printed
  grep -rnE 'BEGIN [A-Z ]*PRIVATE KEY|glpat-[A-Za-z0-9_-]{10}|ghp_[A-Za-z0-9]{20}|AKIA[0-9A-Z]{16}|(postgres(ql)?|mysql|mongodb(\+srv)?|redis|amqp)://[^ /:@]+:[^ /@]+@' fleet/ 2>/dev/null | cut -d: -f1,2 > "$TMP/fleet_secrets"
  if [ -s "$TMP/fleet_secrets" ]; then fail "fleet: a secret-shaped string ($(wc -l < "$TMP/fleet_secrets" | tr -d ' ') places): $(head -3 "$TMP/fleet_secrets" | tr '\n' ' ')"
  else ok "fleet: no secret-shaped string"; fi
fi

# Summary --------------------------------------------------------------------------------------
printf '\n%s\n' "RESULT: $([ "$FAILS" = 0 ] && echo PASS || echo FAIL) — $FAILS fail, $WARNS warn"
[ "$FAILS" = 0 ]

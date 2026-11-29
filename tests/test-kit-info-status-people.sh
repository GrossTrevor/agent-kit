#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and literal backticks
# core-status-people T2 (R1, R6, R9, R16-R20; D-1 A): the interface for who answered and the workspace checks.
# - KA_KEYS has USER_LABEL (default user) and CHECK_WORKSPACE_REPOS (default off), once each, kind s. With no adapter,
#   kit-info get, --json and the table give the defaults.
# - The web mock reads back USER_LABEL=user from the adapter (plan.md, Settled: demo-user would change a locked test).
#   A scratch copy with USER_LABEL=demo-user appended reads that back; a scratch copy of the workspace mock with
#   CHECK_WORKSPACE_REPOS=on reads back on.
# - kit-info health FAILs for a USER_LABEL outside ^[A-Za-z][A-Za-z0-9._-]{0,31}$ (R1) and for a
#   CHECK_WORKSPACE_REPOS other than off or on (R9), and has no FAIL for the good values.
# - Both mocks as committed are health-clean: no FAIL line, and no WARN or FAIL naming either key.
# - MIGRATION.md and ADAPTER.md document both keys (ADAPTER.md: the label is written into decisions.md, and there's no
#   opt-out key, D-1 A); the spec's release-notes.md has the CHANGELOG lines (skipped where docs/specs/ isn't shipped).
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset USER_LABEL CHECK_WORKSPACE_REPOS HAWTHORNE_DECIDE_FLOOR

KI="$CORE/bin/kit-info"
NEW=(USER_LABEL CHECK_WORKSPACE_REPOS)
declare -A DEF=([USER_LABEL]=user [CHECK_WORKSPACE_REPOS]=off)
NONE="$WORK/none/adapter.conf"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
[[ -f "$WEB_A" && -f "$WS_A" ]] || { out=""; bad "both mock adapters exist"; finish; exit 1; }
# Stubs for the mocks' REQUIRED_TOOLS and the core's claude, so health never depends on this box.
for t in node make claude; do printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; done
mkdir -p "$WORK/scratch"
cd "$WORK/scratch" || exit 2

# A child bash with lib/adapter.sh sourced against <adapter>; it runs <body> with the remaining arguments.
adapter_bash() {  # adapter_bash <adapter> <body> [args...]
  local a=$1 body=$2; shift 2
  env -u CORE_HOME KIT_ADAPTER="$a" CORE_LIB="$CORE/lib/adapter.sh" bash -c 'set -uo pipefail; . "$CORE_LIB" || exit 9; '"$body" _ "$@"
}
# A scratch adapter: a fresh copy of <base>'s kit/ with the given lines appended (the last line of a key wins).
# It runs in $(...), so each copy gets its own directory from mktemp, not from a counter.
scratch_adapter() {  # scratch_adapter <base adapter.conf> [lines...]: prints the copy's adapter.conf
  local base=$1 d; shift
  d=$(mktemp -d "$WORK/copy-XXXXXX") || exit 2
  mkdir -p "$d/kit"
  cp -R "${base%/*}/." "$d/kit/" || exit 2
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}

# ---- KA_KEYS ---------------------------------------------------------------------------------------------------------
run adapter_bash "$NONE" 'printf "%s\n" "${KA_ORDER[@]}"'
order=$out
for k in "${NEW[@]}"; do
  out=$(grep -cx -- "$k" <<<"$order")
  eq "$k is in KA_KEYS once" "$out" 1
  run adapter_bash "$NONE" '[[ -n "${KA_KIND[$1]:-}" ]] || { echo "no such key $1"; exit 1; }
    printf "kind=%s\ndefault=[%s]\n" "${KA_KIND[$1]}" "${KA_DEFAULT[$1]}"; [[ -n "${KA_DOC[$1]//[[:space:]]/}" ]] && echo doc=yes' "$k"
  code "$k is a key" 0
  has "$k is kind s (one value; the last line wins)" '^kind=s$'
  has "$k's default in KA_KEYS is '${DEF[$k]}'" "^default=\\[${DEF[$k]}\\]\$"
  has "$k has a description" '^doc=yes$'
done
out=$(grep -cx HAWTHORNE_DECIDE_FLOOR <<<"$order")
eq "KA_KEYS has no HAWTHORNE_DECIDE_FLOOR (D-1 A: no opt-out)" "$out" 0

# ---- No adapter: the defaults through kit-info -----------------------------------------------------------------------
export KIT_ADAPTER="$NONE"
json=$("$KI" --json 2>&1); jrc=$?
out=$json; rc=$jrc; code "kit-info --json works with no adapter" 0
run "$KI"; table=$out
for k in "${NEW[@]}"; do
  run "$KI" get "$k"; code "kit-info get $k with no adapter exits 0" 0
  eq "kit-info get $k with no adapter" "$out" "${DEF[$k]}"
  out=$(jq -r --arg k "$k" '.keys[$k] | if type == "string" then "string:" + . else "not a string: " + tojson end' <<<"$json" 2>&1)
  eq "kit-info --json's $k with no adapter" "$out" "string:${DEF[$k]}"
  out=$table; has "kit-info's table shows $k as default" "^$k +default( +${DEF[$k]})? *\$"
done

# ---- The mocks' values -----------------------------------------------------------------------------------------------
check_value() {  # check_value <label> <adapter> <KEY> <wanted value> <source in the table>
  local label=$1 a=$2 k=$3 want=$4 src=$5 table
  run env KIT_ADAPTER="$a" "$KI"; table=$out
  run env KIT_ADAPTER="$a" "$KI" get "$k"; code "$label: kit-info get $k exits 0" 0
  eq "$label: kit-info get $k" "$out" "$want"
  out=$table; has "$label: the table shows $k from the $src" "^$k +$src( |\$)"
}
check_value "web mock" "$WEB_A" USER_LABEL user adapter
check_value "web mock copy with USER_LABEL=demo-user" "$(scratch_adapter "$WEB_A" USER_LABEL=demo-user)" USER_LABEL demo-user adapter
check_value "workspace mock copy with CHECK_WORKSPACE_REPOS=on" "$(scratch_adapter "$WS_A" CHECK_WORKSPACE_REPOS=on)" \
  CHECK_WORKSPACE_REPOS on adapter

# ---- Health: USER_LABEL (R1) and CHECK_WORKSPACE_REPOS (R9) ----------------------------------------------------------
L32="A"; while (( ${#L32} < 32 )); do L32+="b"; done
L33="${L32}c"
eq "the 32-character name is 32 characters" "${#L32}" 32
eq "the 33-character name is 33 characters" "${#L33}" 33

health_of() {  # health_of <base adapter> <adapter line>: kit-info health on a scratch copy with the line appended
  run env KIT_ADAPTER="$(scratch_adapter "$1" "$2")" "$KI" health --no-verify
}
want_fail() {  # want_fail <base adapter> <KEY> <line as written> <value as read>
  local base=$1 k=$2 line=$3 val=$4 a
  a=$(scratch_adapter "$base" "$line")
  run env KIT_ADAPTER="$a" "$KI" get "$k"
  eq "$line: kit-info get $k reads back [$val] (the value health is judging)" "$out" "$val"
  run env KIT_ADAPTER="$a" "$KI" health --no-verify
  has "$line: kit-info health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
  has "$line: kit-info health FAILs, naming $k" "^FAIL adapter .*$k"
  hasnt "$line: it isn't only an unknown key" "^WARN adapter unknown key $k( |\$)"
}
want_clean() {  # want_clean <base adapter> <KEY> <line as written>
  local base=$1 k=$2 line=$3
  health_of "$base" "$line"
  has "$line: kit-info health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
  hasnt "$line: kit-info health has no FAIL line" '^FAIL'
  hasnt "$line: and no WARN naming $k" "^WARN .*$k"
}

for v in 'a b' 'Pat, 2026-11-29' 9lives -x "$L33"; do
  want_fail "$WEB_A" USER_LABEL "USER_LABEL=$v" "$v"
done
want_fail "$WEB_A" USER_LABEL 'USER_LABEL=""' ""
for v in user demo-user Pat.Q_1 "$L32"; do
  want_clean "$WEB_A" USER_LABEL "USER_LABEL=$v"
done
want_fail "$WS_A" CHECK_WORKSPACE_REPOS CHECK_WORKSPACE_REPOS=yes yes
for v in off on; do
  want_clean "$WS_A" CHECK_WORKSPACE_REPOS "CHECK_WORKSPACE_REPOS=$v"
done

# ---- Both mocks as committed are health-clean ------------------------------------------------------------------------
for a in "$WEB_A" "$WS_A"; do
  m=${a#"$CORE/tests/mocks/"}; m=${m%%/*}
  run env KIT_ADAPTER="$a" "$KI" health --no-verify
  has "$m mock: kit-info health ran" '^PASS adapter '
  hasnt "$m mock: kit-info health --no-verify has no FAIL line" '^FAIL'
  hasnt "$m mock: no unknown key" '^WARN adapter unknown key'
  hasnt "$m mock: no WARN or FAIL naming USER_LABEL or CHECK_WORKSPACE_REPOS" '^(WARN|FAIL) .*(USER_LABEL|CHECK_WORKSPACE_REPOS)'
done
unset KIT_ADAPTER

# ---- Reading the docs ------------------------------------------------------------------------------------------------
md_section() {  # md_section <file> <heading line>: the lines after it, up to the next heading of its level or above
  awk -v h="$2" '
    BEGIN { lvl = h; sub(/ .*/, "", lvl); n = length(lvl) }
    { line = $0; sub(/[ \t]+$/, "", line); isfence = (line ~ /^```/) }
    !fence && !isfence && line ~ /^#+ / { m = line; sub(/ .*/, "", m); if (f && length(m) <= n) exit; if (line == h) { f = 1; next } }
    isfence { fence = !fence }
    f { print }' "$1"
}
cells() {  # cells <row>: the row's cells, one a line, trimmed, with \| kept as a bar inside a cell
  local line=$1
  line=${line//\\|/$'\001'}
  CELLS_ROW=$line awk 'BEGIN { s = ENVIRON["CELLS_ROW"]; sub(/^[ \t]*\|/, "", s); sub(/\|[ \t]*$/, "", s); m = split(s, c, "|")
    for (i = 1; i <= m; i++) { gsub(/\001/, "|", c[i]); gsub(/^[ \t]+|[ \t]+$/, "", c[i]); print c[i] } }'
}
unquote() { local c=$1; if [[ "$c" == \`*\` && ${#c} -ge 2 ]]; then c=${c:1:${#c}-2}; fi; printf '%s' "$c"; }
key_rows() {  # key_rows <table lines> <KEY>: the rows whose first cell is the key, with an optional (note)
  local r first
  while IFS= read -r r; do
    [[ "$r" =~ ^[[:space:]]*\| ]] || continue
    first=$(cells "$r" | sed -n 1p)
    [[ "$first" =~ ^(.*[^[:space:]])[[:space:]]+\(.*\)$ ]] && first=${BASH_REMATCH[1]}
    [[ "$(unquote "$first")" == "$2" ]] && printf '%s\n' "$r"
  done <<<"$1"
}
word() { printf '(^|[^A-Za-z0-9_])%s([^A-Za-z0-9_]|$)' "$1"; }

# ---- MIGRATION.md (R16) ----------------------------------------------------------------------------------------------
MD="$CORE/MIGRATION.md"
keys_tbl=$(md_section "$MD" "## New adapter keys")
for k in "${NEW[@]}"; do
  rows=$(key_rows "$keys_tbl" "$k")
  out=$rows
  eq "MIGRATION.md's New adapter keys has one row for $k" "$(grep -c . <<<"$rows")" 1
  r=$(head -n1 <<<"$rows")
  mapfile -t c < <(cells "$r")
  out="row: $r"
  if [[ "${c[0]:-}" =~ ^\`?$k\`?[[:space:]]+\(0\.5\.0\)$ ]]; then ok; else bad "$k's row is marked (0.5.0)"; fi
  eq "$k's MIGRATION.md default is ${DEF[$k]}" "$(unquote "${c[1]:-}")" "${DEF[$k]}"
  if [[ -n "${c[2]:-}" && -n "${c[3]:-}" ]]; then ok; else bad "$k's row names its layer and what a kit does"; fi
done

# ---- ADAPTER.md (R16, D-1 A) -----------------------------------------------------------------------------------------
AD="$CORE/ADAPTER.md"
adoc=$(cat "$AD")
out=""
for k in "${NEW[@]}"; do
  if grep -qE -- "$(word "$k")" <<<"$adoc"; then ok; else bad "ADAPTER.md names $k"; fi
done
out=$(grep -F 'decisions.md' <<<"$adoc" | grep -iE 'label')
if [[ -n "$out" ]]; then ok; else bad "ADAPTER.md says the label is written into decisions.md (a line naming both)"; fi
out=$adoc
hasnt "ADAPTER.md doesn't name HAWTHORNE_DECIDE_FLOOR (D-1 A)" 'HAWTHORNE_DECIDE_FLOOR'
out=$(grep -iE 'opt[- ]?out' <<<"$adoc")
eq "ADAPTER.md names no opt-out (D-1 A)" "$out" ""

# ---- Release notes (R18) ---------------------------------------------------------------------------------------------
RN="$CORE/docs/specs/core-status-people/release-notes.md"
if [[ -d "$CORE/docs/specs" ]]; then  # docs/specs/ isn't shipped (export-ignore): a vendored copy skips this
  out=$(ls -l "$RN" 2>&1)
  if [[ -f "$RN" && -s "$RN" ]]; then ok; else bad "docs/specs/core-status-people/release-notes.md exists and isn't empty"; fi
  notes=$(cat "$RN" 2>/dev/null)
  out=$notes
  for k in "${NEW[@]}"; do has "the release notes name $k" "$(word "$k")"; done
  if grep -qF -- '[ask: <who>]' <<<"$notes"; then ok; else bad "the release notes name the [ask: <who>] tag"; fi
  has "the release notes are marked 0.5.0" '0\.5\.0'
  # C-19's item: a list item (or paragraph) naming C-19, its wrapped lines joined.
  out=$(awk -v re="$(word C-19)" '
    function flush() { if (item ~ re) print item; item = "" }
    /^[ \t]*([-*]|[0-9]+\.)[ \t]/ || /^#/ || /^[ \t]*$/ { flush() }
    { item = item " " $0 }
    END { flush() }' <<<"$notes")
  has "the release notes have a C-19 line" "$(word C-19)"
  has "C-19's line calls the floor a tightening" '[Tt]ighten'
  has "C-19's line says it's for every kit" '[Ee]very kit'
  hasnt "the release notes name no opt-out key (D-1 A)" 'HAWTHORNE_DECIDE_FLOOR'
else
  echo "# SKIP the release notes: docs/specs/ isn't shipped, so a vendored copy has none"
fi

finish

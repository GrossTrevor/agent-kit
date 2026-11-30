#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, literal $(...) and backticks
# core-enable-personal T2 (R1, R3, R5, R10, R11, R12): the interface for enabling without touching a team's files.
# - KA_KEYS has ENABLE_CORE_FILES (on), ENABLE_PRECOMMIT (hookspath) and PROJECT_NOTES_FILE (AGENTS.md), each once,
#   kind s, with a description; NOTES_IN_AGENTS is a derived name, not a key. With no adapter, kit-info get and --json
#   give the defaults. The web mock writes the three defaults out (plan.md, Settled: any other value changes a locked
#   result) and reads them back from the adapter; the workspace mock sets none. Scratch copies of either with off,
#   gitdir and CLAUDE.local.md appended read those back.
# - kit-info health FAILs (an adapter line naming the key) for ENABLE_CORE_FILES=yes, ENABLE_PRECOMMIT=core, either
#   written out empty, and PROJECT_NOTES_FILE empty, absolute or holding a .. segment; it has no FAIL for off, gitdir,
#   AGENTS.md, CLAUDE.local.md, docs/NOTES.md or ..notes.md. Both mocks as committed are health-clean.
# - kit-info render: a {{?NOTES_IN_AGENTS}} line is kept only with the notes file AGENTS.md (the default), a
#   {{!NOTES_IN_AGENTS}} line only with another; {{PROJECT_NOTES_FILE}} renders the value. An adapter line
#   NOTES_IN_AGENTS=yes is an unknown key (health WARN) and sets nothing.
# - MIGRATION.md has the three (0.6.0) rows with their defaults; ADAPTER.md's "Install, tools and enable" documents the
#   keys, both modes, R6's line, the pre-commit FAIL and the by-hand move from hookspath to gitdir, and its derived-names
#   paragraph names NOTES_IN_AGENTS; the spec's release-notes.md has the CHANGELOG lines (skipped where docs/specs/
#   isn't shipped).
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key or the derived name.
unset ENABLE_CORE_FILES ENABLE_PRECOMMIT PROJECT_NOTES_FILE NOTES_IN_AGENTS
export GIT_CEILING_DIRECTORIES="$WORK"

KI="$CORE/bin/kit-info"
KEYS=(ENABLE_CORE_FILES ENABLE_PRECOMMIT PROJECT_NOTES_FILE)
declare -A DEF=([ENABLE_CORE_FILES]=on [ENABLE_PRECOMMIT]=hookspath [PROJECT_NOTES_FILE]=AGENTS.md)
declare -A OTHER=([ENABLE_CORE_FILES]=off [ENABLE_PRECOMMIT]=gitdir [PROJECT_NOTES_FILE]=CLAUDE.local.md)
DERIVED=NOTES_IN_AGENTS
NONE="$WORK/none/adapter.conf"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
[[ -f "$WEB_A" && -f "$WS_A" ]] || { out=""; bad "both mock adapters exist"; finish; exit 1; }
# Stubs for the mocks' REQUIRED_TOOLS and the core's claude, so health never depends on this box.
for t in node make claude; do printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; done
# Health runs outside any kit root, so no repo check can add a line of its own.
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
mock_name() { local m=${1#"$CORE/tests/mocks/"}; printf '%s' "${m%%/*}"; }

# ---- KA_KEYS (R1, R3, R5, R10, R11) ------------------------------------------------------------------------------------
run adapter_bash "$NONE" 'printf "%s\n" "${KA_ORDER[@]}"'
order=$out
for k in "${KEYS[@]}"; do
  out=$(grep -cx -- "$k" <<<"$order")
  eq "$k is in KA_KEYS once" "$out" 1
  run adapter_bash "$NONE" '[[ -n "${KA_KIND[$1]:-}" ]] || { echo "no such key $1"; exit 1; }
    printf "kind=%s\ndefault=[%s]\n" "${KA_KIND[$1]}" "${KA_DEFAULT[$1]}"; [[ -n "${KA_DOC[$1]//[[:space:]]/}" ]] && echo doc=yes' "$k"
  code "$k is a key" 0
  has "$k is kind s (one value; the last line wins)" '^kind=s$'
  has "$k's default in KA_KEYS is ${DEF[$k]} (0.5.0's behaviour)" "^default=\\[${DEF[$k]//./\\.}\\]\$"
  has "$k has a description" '^doc=yes$'
done
out=$(grep -cx -- "$DERIVED" <<<"$order")
eq "KA_KEYS has no $DERIVED (it's a derived name, R11)" "$out" 0

# ---- No adapter: the defaults through kit-info -------------------------------------------------------------------------
export KIT_ADAPTER="$NONE"
json=$("$KI" --json 2>&1); jrc=$?
out=$json; rc=$jrc; code "kit-info --json works with no adapter" 0
run "$KI"; table=$out
for k in "${KEYS[@]}"; do
  out=$(jq -r --arg k "$k" '.keys[$k] | if type == "string" then "string:" + . else "not a string: " + tojson end' <<<"$json" 2>&1)
  eq "kit-info --json's $k with no adapter" "$out" "string:${DEF[$k]}"
  run "$KI" get "$k"; code "kit-info get $k with no adapter exits 0" 0
  eq "kit-info get $k with no adapter" "$out" "${DEF[$k]}"
  out=$table; has "kit-info's table shows $k as default" "^$k +default( |\$)"
done
unset KIT_ADAPTER

# ---- The mocks' values (R10, Settled "Mock values") ---------------------------------------------------------------------
check_value() {  # check_value <label> <adapter> <key> <wanted value> [adapter]: get, --json and (with adapter) the table
  local label=$1 a=$2 k=$3 want=$4 from=${5:-} j
  run env KIT_ADAPTER="$a" "$KI" get "$k"; code "$label: kit-info get $k exits 0" 0
  eq "$label: kit-info get $k" "$out" "$want"
  j=$(env KIT_ADAPTER="$a" "$KI" --json 2>&1)
  out=$(jq -r --arg k "$k" '.keys[$k] // "missing"' <<<"$j" 2>&1)
  eq "$label: kit-info --json's $k" "$out" "$want"
  if [[ "$from" == adapter ]]; then
    run env KIT_ADAPTER="$a" "$KI"
    has "$label: the table shows $k from the adapter" "^$k +adapter( |\$)"
  fi
}
for k in "${KEYS[@]}"; do
  out=$(grep -c -- "^$k=" "$WEB_A")
  eq "the web mock writes $k out once (at its default)" "$out" 1
  out=$(grep -c -- "^$k=" "$WS_A")
  eq "the workspace mock sets no $k" "$out" 0
  check_value "web mock as committed" "$WEB_A" "$k" "${DEF[$k]}" adapter
  check_value "workspace mock as committed" "$WS_A" "$k" "${DEF[$k]}"
done
for a in "$WEB_A" "$WS_A"; do
  m=$(mock_name "$a")
  c=$(scratch_adapter "$a" "ENABLE_CORE_FILES=off" "ENABLE_PRECOMMIT=gitdir" "PROJECT_NOTES_FILE=CLAUDE.local.md")
  for k in "${KEYS[@]}"; do check_value "$m mock copy with the other values appended" "$c" "$k" "${OTHER[$k]}" adapter; done
done

# ---- Health (R1, R3, R5) -----------------------------------------------------------------------------------------------
want_fail() {  # want_fail <base adapter> <key> <line as written> <value as read>
  local base=$1 k=$2 line=$3 val=$4 a
  a=$(scratch_adapter "$base" "$line")
  line="$(mock_name "$base") mock, $line"
  run env KIT_ADAPTER="$a" "$KI" get "$k"
  eq "$line: kit-info get $k reads back [$val] (the value health is judging)" "$out" "$val"
  run env KIT_ADAPTER="$a" "$KI" health --no-verify
  has "$line: kit-info health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
  has "$line: kit-info health FAILs on an adapter line naming $k" "^FAIL adapter .*$k"
  hasnt "$line: it isn't only an unknown key" "^WARN adapter unknown key $k( |\$)"
}
want_clean() {  # want_clean <base adapter> <key> <line as written>
  local base=$1 k=$2 line=$3
  run env KIT_ADAPTER="$(scratch_adapter "$base" "$line")" "$KI" health --no-verify
  line="$(mock_name "$base") mock, $line"
  has "$line: kit-info health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
  hasnt "$line: kit-info health has no FAIL line" '^FAIL'
  hasnt "$line: and no WARN naming $k" "^WARN .*$k"
}
for a in "$WEB_A" "$WS_A"; do
  want_fail "$a" ENABLE_CORE_FILES "ENABLE_CORE_FILES=yes" yes
  want_fail "$a" ENABLE_CORE_FILES 'ENABLE_CORE_FILES=""' ""
  want_fail "$a" ENABLE_PRECOMMIT "ENABLE_PRECOMMIT=core" core
  want_fail "$a" ENABLE_PRECOMMIT 'ENABLE_PRECOMMIT=""' ""
  want_fail "$a" PROJECT_NOTES_FILE 'PROJECT_NOTES_FILE=""' ""
  for v in /abs/notes.md .. ../x.md docs/../x.md docs/..; do want_fail "$a" PROJECT_NOTES_FILE "PROJECT_NOTES_FILE=$v" "$v"; done
  for v in off on; do want_clean "$a" ENABLE_CORE_FILES "ENABLE_CORE_FILES=$v"; done
  for v in gitdir hookspath; do want_clean "$a" ENABLE_PRECOMMIT "ENABLE_PRECOMMIT=$v"; done
  for v in AGENTS.md CLAUDE.local.md docs/NOTES.md ..notes.md; do want_clean "$a" PROJECT_NOTES_FILE "PROJECT_NOTES_FILE=$v"; done
done

# Both mocks as committed are health-clean: no FAIL, no unknown key, nothing naming the new keys or the derived name.
for a in "$WEB_A" "$WS_A"; do
  m=$(mock_name "$a")
  run env KIT_ADAPTER="$a" "$KI" health --no-verify
  has "$m mock: kit-info health ran" '^PASS adapter '
  hasnt "$m mock: kit-info health --no-verify has no FAIL line" '^FAIL'
  hasnt "$m mock: no unknown key" '^WARN adapter unknown key'
  hasnt "$m mock: no WARN or FAIL naming the new keys or $DERIVED" "^(WARN|FAIL) .*(ENABLE_CORE_FILES|ENABLE_PRECOMMIT|PROJECT_NOTES_FILE|$DERIVED)"
  hasnt "$m mock: no pre-commit check line with the default hookspath" '^(PASS|WARN|FAIL) pre-commit '
done

# ---- kit-info render and the derived name (R11) ------------------------------------------------------------------------
T="$WORK/tpl/notes.md"; mkdir -p "${T%/*}"
printf '%s\n' 'top' '{{?NOTES_IN_AGENTS}}kept-if NOTES_IN_AGENTS' '{{!NOTES_IN_AGENTS}}kept-unless NOTES_IN_AGENTS' \
  'facts go in {{PROJECT_NOTES_FILE}}' 'bottom' > "$T"
want_render() {  # want_render <set|unset> <notes file>: the render that template should give
  if [[ "$1" == set ]]; then printf '%s\n' top 'kept-if NOTES_IN_AGENTS' "facts go in $2" bottom
  else printf '%s\n' top 'kept-unless NOTES_IN_AGENTS' "facts go in $2" bottom; fi
}
check_render() {  # check_render <label> <adapter> <set|unset> <notes file>
  local label=$1 a=$2
  run env KIT_ADAPTER="$a" "$KI" render "$T"; code "$label: kit-info render exits 0" 0
  eq "$label: $DERIVED is $3, and {{PROJECT_NOTES_FILE}} is $4" "$out" "$(want_render "$3" "$4")"
}
check_render "no adapter (the default)" "$NONE" set AGENTS.md
for a in "$WEB_A" "$WS_A"; do
  m=$(mock_name "$a")
  check_render "$m mock as committed" "$a" set AGENTS.md
  check_render "$m mock copy, PROJECT_NOTES_FILE=AGENTS.md" "$(scratch_adapter "$a" "PROJECT_NOTES_FILE=AGENTS.md")" set AGENTS.md
  check_render "$m mock copy, PROJECT_NOTES_FILE=CLAUDE.local.md" \
    "$(scratch_adapter "$a" "PROJECT_NOTES_FILE=CLAUDE.local.md")" unset CLAUDE.local.md
  check_render "$m mock copy, PROJECT_NOTES_FILE=docs/NOTES.md" \
    "$(scratch_adapter "$a" "PROJECT_NOTES_FILE=docs/NOTES.md")" unset docs/NOTES.md
  check_render "$m mock copy, PROJECT_NOTES_FILE=CLAUDE.local.md and $DERIVED=yes written (not a key)" \
    "$(scratch_adapter "$a" "PROJECT_NOTES_FILE=CLAUDE.local.md" "$DERIVED=yes")" unset CLAUDE.local.md
  run env KIT_ADAPTER="$(scratch_adapter "$a" "$DERIVED=yes")" "$KI" health --no-verify
  has "$m mock copy, $DERIVED=yes: health WARNs it's an unknown key" "^WARN adapter unknown key $DERIVED( |\$)"
done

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
one_line() { tr '\n' ' ' <<<"$1" | tr -s ' '; }  # wrapped prose as one line, so a phrase can't break across lines

# ---- MIGRATION.md (R10) ----------------------------------------------------------------------------------------------
keys_tbl=$(md_section "$CORE/MIGRATION.md" "## New adapter keys")
for k in "${KEYS[@]}"; do
  rows=$(key_rows "$keys_tbl" "$k")
  out=$rows
  eq "MIGRATION.md's New adapter keys has one row for $k" "$(grep -c . <<<"$rows")" 1
  r=$(head -n1 <<<"$rows")
  mapfile -t c < <(cells "$r")
  out="row: $r"
  if [[ "${c[0]:-}" =~ ^\`?$k\`?[[:space:]]+\(0\.6\.0\)$ ]]; then ok; else bad "$k's row is marked (0.6.0)"; fi
  eq "$k's MIGRATION.md default is ${DEF[$k]}" "$(unquote "${c[1]:-}")" "${DEF[$k]}"
  if [[ -n "${c[2]:-}" && -n "${c[3]:-}" ]]; then ok; else bad "$k's row names its layer and what a kit does"; fi
done

# ---- ADAPTER.md's "Install, tools and enable" (R10, R6's line, R8's FAIL) ---------------------------------------------
sec=$(md_section "$CORE/ADAPTER.md" "### Install, tools and enable")
out=$sec
if [[ -n "$sec" ]]; then ok; else bad "ADAPTER.md has a \"### Install, tools and enable\" section"; fi
for k in "${KEYS[@]}"; do
  rows=$(key_rows "$sec" "$k")
  out=$rows
  eq "the section's table has one row for $k" "$(grep -c . <<<"$rows")" 1
  mapfile -t c < <(cells "$(head -n1 <<<"$rows")")
  eq "$k's ADAPTER.md default is ${DEF[$k]}" "$(unquote "${c[1]:-}")" "${DEF[$k]}"
done
out=$(key_rows "$sec" ENABLE_CORE_FILES)
has "ENABLE_CORE_FILES's row names off" "$(word off)"
out=$(key_rows "$sec" ENABLE_PRECOMMIT)
has "ENABLE_PRECOMMIT's row names gitdir" "$(word gitdir)"
prose=$(one_line "$sec")
out=$prose
for k in "${KEYS[@]}"; do has "the section names $k" "$(word "$k")"; done
has "the section names the hookspath mode" "$(word hookspath)"
has "the section names the gitdir mode" "$(word gitdir)"
# R6's line, exactly as plan.md's Settled gives it, on a line of its own (a kit name or a placeholder for it).
R6_RE='^[[:space:]]*"\$\(git rev-parse --path-format=absolute --git-common-dir\)/hooks/[^"/ ]+-pre-commit" \|\| exit 1[[:space:]]*$'
out=$(grep -E -- "$R6_RE" <<<"$sec")
if [[ -n "$out" ]]; then ok; else out=$sec; bad "the section gives R6's line on a line of its own (wanted /$R6_RE/)"; fi
lc=${prose,,}
doc_has() {  # doc_has <what> <ERE, lower case>
  if grep -qE -- "$2" <<<"$lc"; then ok; else out=$prose; bad "ADAPTER.md's enable section: $1 (wanted /$2/)"; fi
}
doc_has "the gitdir hook isn't versioned" "(not|isn't|never|un)[ -]?versioned"
doc_has "nor shared (in the same sentence)" 'versioned[^.]*shared|shared[^.]*versioned'
doc_has "health FAILs, as pre-commit, until the hook runs the core's check" \
  'fail[^.]*pre-commit[^.]*until|until[^.]*fail[^.]*pre-commit'
doc_has "a move from hookspath to gitdir" 'hookspath[^.]*gitdir'
doc_has "the move is by hand" 'by hand'
doc_has "the move unsets the hooks path config" 'unset|(remove|delete|drop)[^.]*core\.hookspath'
doc_has "the move deals with .githooks" '\.githooks'
# The derived-names paragraph names NOTES_IN_AGENTS, and the key it follows.
out=$(awk 'BEGIN { RS = "" } /derived/' "$CORE/ADAPTER.md" | awk -v d="$DERIVED" 'BEGIN { RS = "" } index($0, d)' | tr '\n' ' ')
has "an ADAPTER.md paragraph on derived names names $DERIVED" "$(word "$DERIVED")"
has "that paragraph says what sets it (PROJECT_NOTES_FILE)" "$(word PROJECT_NOTES_FILE)"

# ---- Release notes (R12) ---------------------------------------------------------------------------------------------
RN="$CORE/docs/specs/core-enable-personal/release-notes.md"
if [[ -d "$CORE/docs/specs" ]]; then  # docs/specs/ isn't shipped (export-ignore): a vendored copy skips this
  out=$(ls -l "$RN" 2>&1)
  if [[ -f "$RN" && -s "$RN" ]]; then ok; else bad "docs/specs/core-enable-personal/release-notes.md exists and isn't empty"; fi
  notes=$(cat "$RN" 2>/dev/null)
  out=$notes
  for k in "${KEYS[@]}"; do has "the release notes name $k" "$(word "$k")"; done
  has "the release notes name the derived $DERIVED" "$(word "$DERIVED")"
  has "the release notes name the health check" 'health'
else
  echo "# SKIP the release notes: docs/specs/ isn't shipped, so a vendored copy has none"
fi

finish

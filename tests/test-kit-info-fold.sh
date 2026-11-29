#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and literal backticks
# core-hawthorne-fold T2 (R1, R15's derived name, R16-R20): the interface for the fold.
# - KA_KEYS has RUN_FOLD_FIXUPS once, kind s, default off. With no adapter, kit-info get and --json give off. Both mocks
#   as committed read back off from the adapter (plan.md, Settled: on would change the locked render sums); a scratch
#   copy of either with RUN_FOLD_FIXUPS=on appended reads back on.
# - kit-info health FAILs, naming the key, for yes, On, ON, true, 1 and the empty string written out, and has no FAIL
#   for off or on. Both mocks as committed are health-clean.
# - kit-info render: a {{?FOLD_FIXUPS}} line is kept only with on, a {{!FOLD_FIXUPS}} line with off, On and the default.
#   An adapter line FOLD_FIXUPS=yes sets nothing: the derived name isn't a key.
# - hawthorne --help lists `hawthorne fold <slug> [--repo <r>]` under "/hawthorne run", and still ends on HAWTHORNE_NOW.
# - MIGRATION.md has a (0.6.0) row with the default off; ADAPTER.md's "A run's overlay" documents the key, the verb,
#   "rewriting history" in the forbidden list, the refusals and the undo (branch -f); the spec's release-notes.md has
#   the CHANGELOG lines (skipped where docs/specs/ isn't shipped).
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key or the derived name.
unset RUN_FOLD_FIXUPS FOLD_FIXUPS

KI="$CORE/bin/kit-info"
HW="$CORE/bin/hawthorne"
KEY=RUN_FOLD_FIXUPS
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
mock_name() { local m=${1#"$CORE/tests/mocks/"}; printf '%s' "${m%%/*}"; }

# ---- KA_KEYS (R1, R16) -----------------------------------------------------------------------------------------------
run adapter_bash "$NONE" 'printf "%s\n" "${KA_ORDER[@]}"'
order=$out
out=$(grep -cx -- "$KEY" <<<"$order")
eq "$KEY is in KA_KEYS once" "$out" 1
run adapter_bash "$NONE" '[[ -n "${KA_KIND[$1]:-}" ]] || { echo "no such key $1"; exit 1; }
  printf "kind=%s\ndefault=[%s]\n" "${KA_KIND[$1]}" "${KA_DEFAULT[$1]}"; [[ -n "${KA_DOC[$1]//[[:space:]]/}" ]] && echo doc=yes' "$KEY"
code "$KEY is a key" 0
has "$KEY is kind s (one value; the last line wins)" '^kind=s$'
has "$KEY's default in KA_KEYS is off (0.5.0's behaviour)" '^default=\[off\]$'
has "$KEY has a description" '^doc=yes$'
out=$(grep -cx FOLD_FIXUPS <<<"$order")
eq "KA_KEYS has no FOLD_FIXUPS (it's a derived name, R15)" "$out" 0

# ---- No adapter: the default through kit-info ------------------------------------------------------------------------
export KIT_ADAPTER="$NONE"
json=$("$KI" --json 2>&1); jrc=$?
out=$json; rc=$jrc; code "kit-info --json works with no adapter" 0
out=$(jq -r --arg k "$KEY" '.keys[$k] | if type == "string" then "string:" + . else "not a string: " + tojson end' <<<"$json" 2>&1)
eq "kit-info --json's $KEY with no adapter" "$out" "string:off"
run "$KI" get "$KEY"; code "kit-info get $KEY with no adapter exits 0" 0
eq "kit-info get $KEY with no adapter" "$out" off
run "$KI"
has "kit-info's table shows $KEY as default" "^$KEY +default( +off)? *\$"
unset KIT_ADAPTER

# ---- The mocks' values (R16) -----------------------------------------------------------------------------------------
check_value() {  # check_value <label> <adapter> <wanted value>: get, --json and the table's source (adapter)
  local label=$1 a=$2 want=$3 table j
  run env KIT_ADAPTER="$a" "$KI"; table=$out
  run env KIT_ADAPTER="$a" "$KI" get "$KEY"; code "$label: kit-info get $KEY exits 0" 0
  eq "$label: kit-info get $KEY" "$out" "$want"
  j=$(env KIT_ADAPTER="$a" "$KI" --json 2>&1)
  out=$(jq -r --arg k "$KEY" '.keys[$k] // "missing"' <<<"$j" 2>&1)
  eq "$label: kit-info --json's $KEY" "$out" "$want"
  out=$table; has "$label: the table shows $KEY from the adapter" "^$KEY +adapter( |\$)"
}
for a in "$WEB_A" "$WS_A"; do
  m=$(mock_name "$a")
  check_value "$m mock as committed" "$a" off
  check_value "$m mock copy with $KEY=on appended" "$(scratch_adapter "$a" "$KEY=on")" on
done

# ---- Health (R1) -----------------------------------------------------------------------------------------------------
want_fail() {  # want_fail <base adapter> <line as written> <value as read>
  local base=$1 line=$2 val=$3 a
  a=$(scratch_adapter "$base" "$line")
  line="$(mock_name "$base") mock, $line"
  run env KIT_ADAPTER="$a" "$KI" get "$KEY"
  eq "$line: kit-info get $KEY reads back [$val] (the value health is judging)" "$out" "$val"
  run env KIT_ADAPTER="$a" "$KI" health --no-verify
  has "$line: kit-info health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
  has "$line: kit-info health FAILs, naming $KEY" "^FAIL adapter .*$KEY"
  hasnt "$line: it isn't only an unknown key" "^WARN adapter unknown key $KEY( |\$)"
}
want_clean() {  # want_clean <base adapter> <line as written>
  local base=$1 line=$2
  run env KIT_ADAPTER="$(scratch_adapter "$base" "$line")" "$KI" health --no-verify
  line="$(mock_name "$base") mock, $line"
  has "$line: kit-info health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
  hasnt "$line: kit-info health has no FAIL line" '^FAIL'
  hasnt "$line: and no WARN naming $KEY" "^WARN .*$KEY"
}
for a in "$WEB_A" "$WS_A"; do
  for v in yes On ON true 1; do want_fail "$a" "$KEY=$v" "$v"; done
  want_fail "$a" "$KEY=\"\"" ""
  for v in off on; do want_clean "$a" "$KEY=$v"; done
done

# Both mocks as committed are health-clean.
for a in "$WEB_A" "$WS_A"; do
  m=$(mock_name "$a")
  run env KIT_ADAPTER="$a" "$KI" health --no-verify
  has "$m mock: kit-info health ran" '^PASS adapter '
  hasnt "$m mock: kit-info health --no-verify has no FAIL line" '^FAIL'
  hasnt "$m mock: no unknown key" '^WARN adapter unknown key'
  hasnt "$m mock: no WARN or FAIL naming $KEY" "^(WARN|FAIL) .*$KEY"
done

# ---- kit-info render and the derived name (R15) ----------------------------------------------------------------------
T="$WORK/tpl/fold.md"; mkdir -p "${T%/*}"
printf '%s\n' 'top' '{{?FOLD_FIXUPS}}kept-if FOLD_FIXUPS' '{{!FOLD_FIXUPS}}kept-unless FOLD_FIXUPS' 'bottom' > "$T"
SET=$(printf '%s\n' top 'kept-if FOLD_FIXUPS' bottom)
UNSET=$(printf '%s\n' top 'kept-unless FOLD_FIXUPS' bottom)
check_render() {  # check_render <label> <adapter> <set|unset>
  local label=$1 a=$2 want
  if [[ "$3" == set ]]; then want=$SET; else want=$UNSET; fi
  run env KIT_ADAPTER="$a" "$KI" render "$T"; code "$label: kit-info render exits 0" 0
  eq "$label: FOLD_FIXUPS is $3" "$out" "$want"
}
for a in "$WEB_A" "$WS_A"; do
  m=$(mock_name "$a")
  check_render "$m mock copy, $KEY=on" "$(scratch_adapter "$a" "$KEY=on")" set
  check_render "$m mock copy, $KEY=off" "$(scratch_adapter "$a" "$KEY=off")" unset
  check_render "$m mock copy, $KEY=On (not a value)" "$(scratch_adapter "$a" "$KEY=On")" unset
  check_render "$m mock as committed" "$a" unset
  check_render "$m mock copy, $KEY=off and FOLD_FIXUPS=yes written (not a key)" \
    "$(scratch_adapter "$a" "$KEY=off" FOLD_FIXUPS=yes)" unset
done
check_render "no adapter (the default)" "$NONE" unset

# ---- hawthorne --help (R17, design §7) -------------------------------------------------------------------------------
run "$HW" --help
code "hawthorne --help exits 0" 0
help=$out
out=$(grep -nF -- 'hawthorne fold <slug> [--repo <r>]' <<<"$help")
if [[ -n "$out" ]]; then ok; else out=$help; bad "hawthorne --help prints a line holding: hawthorne fold <slug> [--repo <r>]"; fi
fold_at=${out%%:*}
lead_at=$(grep -nF -- '/hawthorne run' <<<"$help" | head -n1)
lead_at=${lead_at%%:*}
out=$help
if [[ "$fold_at" =~ ^[0-9]+$ && "$lead_at" =~ ^[0-9]+$ ]] && (( fold_at > lead_at )); then ok
else bad "the fold line is under \"/hawthorne run\" (the lead's verbs)"; fi
out=$(tail -n1 <<<"$help")
has "hawthorne --help's last line is still the HAWTHORNE_NOW line" 'HAWTHORNE_NOW'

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

# ---- MIGRATION.md (R16) ----------------------------------------------------------------------------------------------
keys_tbl=$(md_section "$CORE/MIGRATION.md" "## New adapter keys")
rows=$(key_rows "$keys_tbl" "$KEY")
out=$rows
eq "MIGRATION.md's New adapter keys has one row for $KEY" "$(grep -c . <<<"$rows")" 1
r=$(head -n1 <<<"$rows")
mapfile -t c < <(cells "$r")
out="row: $r"
if [[ "${c[0]:-}" =~ ^\`?$KEY\`?[[:space:]]+\(0\.6\.0\)$ ]]; then ok; else bad "$KEY's row is marked (0.6.0)"; fi
eq "$KEY's MIGRATION.md default is off" "$(unquote "${c[1]:-}")" off
if [[ -n "${c[2]:-}" && -n "${c[3]:-}" ]]; then ok; else bad "$KEY's row names its layer and what a kit does"; fi

# ---- ADAPTER.md's "A run's overlay" (R16) ----------------------------------------------------------------------------
sec=$(md_section "$CORE/ADAPTER.md" "### A run's overlay")
out=$sec
if [[ -n "$sec" ]]; then ok; else bad "ADAPTER.md has a \"### A run's overlay\" section"; fi
rows=$(key_rows "$sec" "$KEY")
out=$rows
eq "the section's table has one row for $KEY" "$(grep -c . <<<"$rows")" 1
mapfile -t c < <(cells "$(head -n1 <<<"$rows")")
eq "$KEY's ADAPTER.md default is off" "$(unquote "${c[1]:-}")" off
# The paragraph that lists what the core forbids names rewriting history.
out=$(awk 'BEGIN { RS = "" } /[Tt]he core forbids/' <<<"$sec" | tr '\n' ' ')
has "the core's forbidden-list prose names rewriting history" 'rewriting history'
prose=$(one_line "$sec")
out=$prose
has "the section names $KEY" "$(word "$KEY")"
has "the section names hawthorne fold" 'hawthorne fold'
has "the section gives the undo as branch -f" 'branch -f'
# Settled's checks 1-9, each by a word or phrase (case-insensitive), plus what the plan added (Needs attention 3).
lc=${prose,,}
doc_has() {  # doc_has <what> <ERE, lower case>
  if grep -qE -- "$2" <<<"$lc"; then ok; else out=$prose; bad "ADAPTER.md's fold refusals: $1 (wanted /$2/)"; fi
}
doc_has "1, the ship branch must exist in the repo" 'ship branch[^.]*(exist|missing)|(no|missing) ship branch'
doc_has "2, a recorded start" '(recorded|no) start|start record'
doc_has "3, the start is an ancestor of the ship branch" 'ancestor'
doc_has "4, nothing to fold" 'nothing to fold'
doc_has "5, the ship branch checked out in the main checkout" 'checked out'
doc_has "5, a detached HEAD" 'detached'
doc_has "6, a clean tree" 'clean|dirty'
doc_has "6, no operation in progress" 'in progress'
doc_has "6, a revert" 'revert'
doc_has "6, the sequencer" 'sequencer'
doc_has "6, a bisect" 'bisect'
doc_has "7, a merge in the range" 'merge commit|merges'
doc_has "8, any other ref holding a commit of the range" '(every|any|any other|another) ref'
doc_has "8, any worktree's HEAD" 'worktree'
doc_has "9, squash! commits" 'squash!'
doc_has "9, amend! commits" 'amend!'
doc_has "9, a fixup! whose target isn't exactly one commit" 'exactly one'
doc_has "9, a target newer than its fixup" '(newer|older) than'
doc_has "the rebase keeps other branches where they are" '--no-update-refs'

# ---- Release notes (R18) ---------------------------------------------------------------------------------------------
RN="$CORE/docs/specs/core-hawthorne-fold/release-notes.md"
if [[ -d "$CORE/docs/specs" ]]; then  # docs/specs/ isn't shipped (export-ignore): a vendored copy skips this
  out=$(ls -l "$RN" 2>&1)
  if [[ -f "$RN" && -s "$RN" ]]; then ok; else bad "docs/specs/core-hawthorne-fold/release-notes.md exists and isn't empty"; fi
  notes=$(cat "$RN" 2>/dev/null)
  out=$notes
  has "the release notes name $KEY" "$(word "$KEY")"
  has "the release notes name hawthorne fold" 'hawthorne fold'
  has "the release notes are marked 0.6.0" '0\.6\.0'
  # Each list item (or paragraph) as one line, its wrapped lines joined.
  items=$(awk '
    function flush() { if (item != "") print item; item = "" }
    /^[ \t]*([-*]|[0-9]+\.)[ \t]/ || /^#/ || /^[ \t]*$/ { flush() }
    { item = item " " $0 }
    END { flush() }' <<<"$notes")
  out=$(grep -iE 'rebase' <<<"$items" | grep -iE 'refus')
  has "the release notes have a line on refusing raw git rebase" 'rebase'
  has "that line calls the refusal a tightening" '[Tt]ighten'
  has "that line says it's for every kit" '[Ee]very kit'
  out=$(grep -E 'hawthorne fold|RUN_FOLD_FIXUPS' <<<"$items")
  has "a line on the fold calls it opt-in" '[Oo]pt[- ]in'
else
  echo "# SKIP the release notes: docs/specs/ isn't shipped, so a vendored copy has none"
fi

finish

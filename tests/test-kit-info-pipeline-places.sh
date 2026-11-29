#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, literal {{KEY}}s and backticks
# core-pipeline-places T2 (R1, R9, R15, R20-R22, R24, R25): the interface for in-place agents, personal specs and
# hand-off steps from a template.
# - KA_KEYS has AGENT_ISOLATION (default worktree), SPECS_TRACKED (default yes) and HANDOFF_TEMPLATE (default empty),
#   once each, kind s, each with a description. AGENT_ISOLATION and SPECS_TRACKED follow the pipeline-template keys
#   (right after TOOLS_CHECK_CMD), and HANDOFF_TEMPLATE follows MORNING_ACTIONS_TEMPLATE. KA_FUNCTIONS has
#   kit_isolation once. kit-info get, --json and the table show the defaults with no adapter.
# - The workspace mock sets AGENT_ISOLATION=worktree and defines kit_isolation; the web mock sets SPECS_TRACKED=yes and
#   leaves HANDOFF_TEMPLATE empty. tests/mocks/web/kit/handoff.txt is a two-step template with a note: line, and a
#   scratch copy of the web mock with HANDOFF_TEMPLATE=@KIT@/kit/handoff.txt reads back its absolute path.
# - The workspace mock's kit_isolation <root>, through ka_call: none when <root>/.demo/in-place exists, worktree when
#   it doesn't, exit 0 either way, and one line per call in $MOCK_CALL_LOG when that is set.
# - kit-info render: AGENT_IN_WORKTREE, AGENT_IN_PLACE and AGENT_BY_PLACE are set for worktree, none and caller (and
#   none of them for any other value), SPECS_UNTRACKED only for SPECS_TRACKED=no; {{?…}} keeps a line when set and
#   {{!…}} when not. An unknown {{KEY}} still exits 2. The derived names aren't keys: an adapter line setting one is a
#   health WARN "unknown key", and kit-info lists none of them.
# - MIGRATION.md and ADAPTER.md document the keys, the function, the three verbs and the derived names, and the spec's
#   release-notes.md has the CHANGELOG lines (skipped where docs/specs/ isn't shipped, R24).
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG

KI="$CORE/bin/kit-info"
NEW=(AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE)
declare -A DEF=([AGENT_ISOLATION]=worktree [SPECS_TRACKED]=yes [HANDOFF_TEMPLATE]="")
DERIVED=(AGENT_IN_WORKTREE AGENT_IN_PLACE AGENT_BY_PLACE SPECS_UNTRACKED)
NONE="$WORK/none/adapter.conf"
mkdir -p "$WORK/scratch"
cd "$WORK/scratch" || exit 2

# Scratch copies of both mocks: every adapter line this file adds goes in one of these, never in tests/mocks.
for m in web workspace; do
  mkdir -p "$WORK/copy-$m"
  cp -R "$CORE/tests/mocks/$m/kit" "$WORK/copy-$m/kit" || { echo "Bail out! can't copy the $m mock"; exit 2; }
done
WS="$WORK/copy-workspace/kit/adapter.conf"

# A child bash with lib/adapter.sh sourced against <adapter>; it runs <body> with the remaining arguments.
adapter_bash() {  # adapter_bash <adapter> <body> [args...]
  local a=$1 body=$2; shift 2
  env -u CORE_HOME KIT_ADAPTER="$a" CORE_LIB="$CORE/lib/adapter.sh" bash -c 'set -uo pipefail; . "$CORE_LIB" || exit 9; '"$body" _ "$@"
}
# A scratch adapter: a copy of <base> (or nothing) with the given lines appended (the last line of a key wins).
scratch_adapter() {  # scratch_adapter <name> <base adapter.conf or -> [lines...]
  local d="$WORK/$1" base=$2; shift 2
  mkdir -p "$d/kit"
  if [[ "$base" != - ]]; then cp -R "${base%/*}/." "$d/kit/" || exit 2; else : > "$d/kit/adapter.conf"; fi
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}

# ---- KA_KEYS and KA_FUNCTIONS ----------------------------------------------------------------------------------------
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
run adapter_bash "$NONE" 'printf "%s\n" "${KA_DOC[AGENT_ISOLATION]-}"'
has "AGENT_ISOLATION's description names none" '(^|[^a-z])none([^a-z]|$)'
has "AGENT_ISOLATION's description names caller" 'caller'
out=$(awk 'f && n < 2 { print; n++ } /^TOOLS_CHECK_CMD$/ { f = 1 }' <<<"$order")
eq "AGENT_ISOLATION and SPECS_TRACKED follow the pipeline-template keys (right after TOOLS_CHECK_CMD)" "$out" \
  $'AGENT_ISOLATION\nSPECS_TRACKED'
out=$(awk 'f && n < 1 { print; n++ } /^MORNING_ACTIONS_TEMPLATE$/ { f = 1 }' <<<"$order")
eq "HANDOFF_TEMPLATE follows MORNING_ACTIONS_TEMPLATE" "$out" HANDOFF_TEMPLATE
run adapter_bash "$NONE" 'printf "%s\n" "${KA_FUNCTIONS[@]}"'
fns=$out
out=$(grep -cx kit_isolation <<<"$fns")
eq "KA_FUNCTIONS has kit_isolation once" "$out" 1
for k in "${DERIVED[@]}"; do
  out=$(grep -cx -- "$k" <<<"$order")
  eq "the derived name $k isn't in KA_KEYS" "$out" 0
done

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
out=$table
has "kit-info lists kit_isolation() as not defined with no adapter" '^kit_isolation\(\) +- +not defined *$'

# ---- The committed mocks' values -------------------------------------------------------------------------------------
check_mock() {  # check_mock <label> <KEY> <wanted value> <source in the table>
  run "$KI" get "$2"; code "$1: kit-info get $2 exits 0" 0
  eq "$1: kit-info get $2" "$out" "$3"
  out=$table; has "$1: the table shows $2 from the $4" "^$2 +$4( |\$)"
}
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf"
run "$KI"; table=$out
check_mock "workspace mock" AGENT_ISOLATION worktree adapter
out=$table
has "the workspace mock lists kit_isolation() as defined" '^kit_isolation\(\) +adapter +defined *$'
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
run "$KI"; table=$out
check_mock "web mock" SPECS_TRACKED yes adapter
check_mock "web mock" HANDOFF_TEMPLATE "" default

# ---- The web mock's hand-off template --------------------------------------------------------------------------------
HT="$CORE/tests/mocks/web/kit/handoff.txt"
out=$(ls -l "$HT" 2>&1)
if [[ -f "$HT" && -s "$HT" ]]; then ok; else bad "tests/mocks/web/kit/handoff.txt exists and isn't empty"; fi
tpl=$(cat "$HT" 2>/dev/null)
out=$(grep -c '^step:' <<<"$tpl")
eq "handoff.txt has two step: lines" "$out" 2
out=$(grep -c '^note:' <<<"$tpl")
if (( out >= 1 )); then ok; else out=$tpl; bad "handoff.txt has a note: line"; fi
out=$tpl
for v in SHIP BASE TITLE REVIEW_UNIT; do has "handoff.txt uses {{$v}}" "\\{\\{$v\\}\\}"; done
has "handoff.txt has a {{?EVIDENCE}} line" '^\{\{\?EVIDENCE\}\}'
out=$(grep -vE '^(step|note):' <<<"$tpl")  # command lines only: a title or a note may say there is no push
hasnt "handoff.txt's command lines hold no push (it stands for a review system without one)" '(^|[^[:alnum:]_-])push([^[:alnum:]_-]|$)'

HCOPY=$(scratch_adapter copy-web-handoff "$CORE/tests/mocks/web/kit/adapter.conf" 'HANDOFF_TEMPLATE=@KIT@/kit/handoff.txt')
HKIT=$(readlink -f "$WORK/copy-web-handoff") || exit 2
export KIT_ADAPTER="$HCOPY"
run "$KI"; table=$out
check_mock "web mock copy with HANDOFF_TEMPLATE=@KIT@/kit/handoff.txt" HANDOFF_TEMPLATE "$HKIT/kit/handoff.txt" adapter
if [[ -f "$HKIT/kit/handoff.txt" ]]; then ok; else out=""; bad "the path HANDOFF_TEMPLATE reads back names the copy's handoff.txt"; fi

# ---- The workspace mock's kit_isolation, through ka_call -------------------------------------------------------------
R1="$WORK/roots/in-place"; R2="$WORK/roots/worktree"
mkdir -p "$R1/.demo" "$R2"; : > "$R1/.demo/in-place"
LOG="$WORK/calls.log"; : > "$LOG"
iso() {  # iso <root>: ka_call kit_isolation <root> on the workspace mock copy, run from <root>
  (cd "$1" && MOCK_CALL_LOG="$LOG" adapter_bash "$WS" 'ka_call kit_isolation "$1"' "$1")
}
run iso "$R1"; code "kit_isolation on a root with .demo/in-place exits 0" 0
eq "kit_isolation on a root with .demo/in-place prints none" "$out" none
run iso "$R2"; code "kit_isolation on a root without .demo/in-place exits 0" 0
eq "kit_isolation on a root without .demo/in-place prints worktree" "$out" worktree
log=$(cat "$LOG")
out=$log
eq "kit_isolation logs one line per call to \$MOCK_CALL_LOG" "$(grep -c '^kit_isolation ' <<<"$log")" 2
out=$(grep -F -- "$R1" <<<"$log" | grep -c '^kit_isolation ')
eq "the log line names the root it was asked about ($R1)" "$out" 1
run adapter_bash "$WS" 'cd "$1" && ka_call kit_isolation "$1"' "$R2"
code "kit_isolation with MOCK_CALL_LOG unset exits 0" 0
eq "and still prints worktree" "$out" worktree

# ---- kit-info render and the derived names ---------------------------------------------------------------------------
T="$WORK/tpl/derived.md"; mkdir -p "${T%/*}"
printf '%s\n' 'top' \
  '{{?AGENT_IN_WORKTREE}}kept-if AGENT_IN_WORKTREE' '{{!AGENT_IN_WORKTREE}}kept-unless AGENT_IN_WORKTREE' \
  '{{?AGENT_IN_PLACE}}kept-if AGENT_IN_PLACE' '{{!AGENT_IN_PLACE}}kept-unless AGENT_IN_PLACE' \
  '{{?AGENT_BY_PLACE}}kept-if AGENT_BY_PLACE' '{{!AGENT_BY_PLACE}}kept-unless AGENT_BY_PLACE' \
  '{{?SPECS_UNTRACKED}}kept-if SPECS_UNTRACKED' '{{!SPECS_UNTRACKED}}kept-unless SPECS_UNTRACKED' \
  'bottom' > "$T"
want_render() {  # want_render <the derived names that are set...>: what $T renders to
  local n
  echo top
  for n in "${DERIVED[@]}"; do
    if [[ " $* " == *" $n "* ]]; then echo "kept-if $n"; else echo "kept-unless $n"; fi
  done
  echo bottom
}
check_render() {  # check_render <label> <adapter> <the derived names that should be set...>
  local label=$1 a=$2; shift 2
  run env KIT_ADAPTER="$a" "$KI" render "$T"; code "$label: kit-info render exits 0" 0
  eq "$label: exactly the right derived names are set" "$out" "$(want_render "$@")"
}
for m in web workspace; do
  base="$WORK/copy-$m/kit/adapter.conf"
  check_render "$m mock, AGENT_ISOLATION=worktree" "$(scratch_adapter "r-$m-worktree" "$base" AGENT_ISOLATION=worktree)" AGENT_IN_WORKTREE
  check_render "$m mock, AGENT_ISOLATION=none" "$(scratch_adapter "r-$m-none" "$base" AGENT_ISOLATION=none)" AGENT_IN_PLACE
  check_render "$m mock, AGENT_ISOLATION=caller" "$(scratch_adapter "r-$m-caller" "$base" AGENT_ISOLATION=caller)" AGENT_BY_PLACE
  check_render "$m mock, AGENT_ISOLATION=elsewhere (not a value)" "$(scratch_adapter "r-$m-bogus" "$base" AGENT_ISOLATION=elsewhere)"
  check_render "$m mock, SPECS_TRACKED=no" "$(scratch_adapter "r-$m-untracked" "$base" SPECS_TRACKED=no)" AGENT_IN_WORKTREE SPECS_UNTRACKED
  check_render "$m mock, SPECS_TRACKED=yes" "$(scratch_adapter "r-$m-tracked" "$base" SPECS_TRACKED=yes)" AGENT_IN_WORKTREE
  check_render "$m mock, SPECS_TRACKED=maybe (not a value)" "$(scratch_adapter "r-$m-maybe" "$base" SPECS_TRACKED=maybe)" AGENT_IN_WORKTREE
  check_render "$m mock, AGENT_ISOLATION=none and SPECS_TRACKED=no" \
    "$(scratch_adapter "r-$m-both" "$base" AGENT_ISOLATION=none SPECS_TRACKED=no)" AGENT_IN_PLACE SPECS_UNTRACKED
done
check_render "no adapter (the defaults)" "$NONE" AGENT_IN_WORKTREE

# An unknown {{KEY}} is still an error, inline and as a line prefix.
U="$WORK/tpl/unknown.md"
printf 'a {{AGENT_IN_PLAC}} b\n' > "$U"
run env KIT_ADAPTER="$NONE" "$KI" render "$U"; code "render of {{AGENT_IN_PLAC}} exits 2" 2
has "and names an unknown key" 'unknown key'
printf '{{?AGENT_IN_PLAC}}a line\n' > "$U"
run env KIT_ADAPTER="$NONE" "$KI" render "$U"; code "render of a {{?AGENT_IN_PLAC}} line exits 2" 2
has "and names an unknown key" 'unknown key'

# ---- The derived names aren't adapter keys ---------------------------------------------------------------------------
for m in web workspace; do
  a=$(scratch_adapter "d-$m" "$WORK/copy-$m/kit/adapter.conf" AGENT_IN_WORKTREE=yes AGENT_IN_PLACE=yes AGENT_BY_PLACE=yes SPECS_UNTRACKED=yes)
  export KIT_ADAPTER="$a"
  run "$KI" health --no-verify
  has "kit-info health ran its adapter checks on the $m mock copy" '^(PASS|WARN|FAIL) adapter '
  for k in "${DERIVED[@]}"; do
    has "an adapter line $k=yes is a health WARN unknown key ($m mock copy)" "^WARN adapter unknown key $k( |\$)"
  done
  run "$KI"; table=$out
  json=$("$KI" --json 2>&1)
  for k in "${DERIVED[@]}"; do
    out=$table; hasnt "kit-info doesn't list $k ($m mock copy)" "^$k( |\$)"
    out=$(jq -r --arg k "$k" '.keys | has($k)' <<<"$json" 2>&1)
    eq "kit-info --json has no $k ($m mock copy)" "$out" false
    run "$KI" get "$k"; code "kit-info get $k is refused: not a key ($m mock copy)" 2
  done
done
unset KIT_ADAPTER

# ---- Reading the docs ----------------------------------------------------------------------------------------------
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

# ---- MIGRATION.md (R21) ----------------------------------------------------------------------------------------------
MD="$CORE/MIGRATION.md"
keys_tbl=$(md_section "$MD" "## New adapter keys")
declare -A MDEF=([AGENT_ISOLATION]=worktree [SPECS_TRACKED]=yes)
for k in "${NEW[@]}"; do
  rows=$(key_rows "$keys_tbl" "$k")
  out=$rows
  eq "MIGRATION.md's New adapter keys has one row for $k" "$(grep -c . <<<"$rows")" 1
  r=$(head -n1 <<<"$rows")
  mapfile -t c < <(cells "$r")
  out="row: $r"
  if [[ "${c[0]:-}" =~ ^\`?$k\`?[[:space:]]+\(0\.5\.0\)$ ]]; then ok; else bad "$k's row is marked (0.5.0)"; fi
  if [[ -n "${MDEF[$k]:-}" ]]; then
    eq "$k's MIGRATION.md default is ${MDEF[$k]}" "$(unquote "${c[1]:-}")" "${MDEF[$k]}"
  else
    if [[ "${c[1]:-}" =~ ^\(none(\)|[\;:][[:space:]].*\))$ ]]; then ok; else bad "$k's MIGRATION.md default is (none)"; fi
  fi
  if [[ -n "${c[2]:-}" && -n "${c[3]:-}" ]]; then ok; else bad "$k's row names its layer and what a kit does"; fi
done
fn_sec=$(md_section "$MD" "## New adapter.sh functions")
out=$(grep -E '(^|[^[:alnum:]_])kit_isolation([^[:alnum:]_]|$)' <<<"$fn_sec")
if [[ -n "$out" ]]; then ok; else out=$fn_sec; bad "MIGRATION.md's New adapter.sh functions names kit_isolation"; fi
has "and marks it (0.5.0)" '\(0\.5\.0\)'

# ---- ADAPTER.md (R20, R22) -------------------------------------------------------------------------------------------
AD="$CORE/ADAPTER.md"
pipe_sec=$(md_section "$AD" "### Pipeline templates")
rev_sec=$(md_section "$AD" "### Reviews")
for k in AGENT_ISOLATION SPECS_TRACKED; do
  rows=$(key_rows "$pipe_sec" "$k")
  out=$pipe_sec
  eq "ADAPTER.md's Pipeline templates has a row for $k" "$(grep -c . <<<"$rows")" 1
  r=$(head -n1 <<<"$rows"); mapfile -t c < <(cells "$r")
  out="row: $r"
  eq "ADAPTER.md gives $k's default as ${MDEF[$k]}" "$(unquote "${c[1]:-}")" "${MDEF[$k]}"
done
rows=$(key_rows "$rev_sec" HANDOFF_TEMPLATE)
out=$rev_sec
eq "ADAPTER.md's Reviews has a row for HANDOFF_TEMPLATE" "$(grep -c . <<<"$rows")" 1
r=$(head -n1 <<<"$rows"); mapfile -t c < <(cells "$r")
out="row: $r"
if [[ "${c[1]:-}" =~ ^(none|empty) ]]; then ok; else bad "ADAPTER.md gives HANDOFF_TEMPLATE an empty default (none or empty)"; fi
sh_sec=$(md_section "$AD" "## adapter.sh")
fn=$(grep -E '(^|[^[:alnum:]_])kit_isolation([^[:alnum:]_]|$)' <<<"$sh_sec")
out=$sh_sec
if [[ -n "$fn" ]]; then ok; else bad "ADAPTER.md's adapter.sh section names kit_isolation"; fi
out=$fn
has "ADAPTER.md's kit_isolation entry names exit 0" '(^|[^0-9.])0([^0-9.]|$)'
has "ADAPTER.md's kit_isolation entry names exit 3" '(^|[^0-9.])3([^0-9.]|$)'
has "ADAPTER.md's kit_isolation entry says what any other exit means" '[Aa]nything else|[Aa]ny other|[Oo]therwise'
has "ADAPTER.md's kit_isolation entry names its answers, worktree and none" 'worktree.*none|none.*worktree'
adoc=$(cat "$AD")
out=$adoc
for v in 'kit-info isolation' 'kit-info specs-ignored' 'kit-status handoff'; do
  if grep -qF -- "$v" <<<"$adoc"; then ok; else out=""; bad "ADAPTER.md names $v"; fi
done
for k in "${DERIVED[@]}"; do
  if grep -qE -- "(^|[^A-Z_])$k([^A-Z_]|\$)" <<<"$adoc"; then ok; else out=""; bad "ADAPTER.md names the derived template name $k"; fi
done

# ---- Release notes (R24) ---------------------------------------------------------------------------------------------
RN="$CORE/docs/specs/core-pipeline-places/release-notes.md"
if [[ -d "$CORE/docs/specs" ]]; then  # docs/specs/ isn't shipped (export-ignore): a vendored copy skips this
  out=$(ls -l "$RN" 2>&1)
  if [[ -f "$RN" && -s "$RN" ]]; then ok; else bad "docs/specs/core-pipeline-places/release-notes.md exists and isn't empty"; fi
  notes=$(cat "$RN" 2>/dev/null)
  out=$notes
  for v in AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE kit_isolation; do
    has "the release notes name $v" "(^|[^A-Za-z0-9_])$v([^A-Za-z0-9_]|\$)"
  done
  for v in 'kit-info isolation' 'kit-info specs-ignored' 'kit-status handoff'; do
    if grep -qF -- "$v" <<<"$notes"; then ok; else bad "the release notes name $v"; fi
  done
  has "the release notes are marked 0.5.0" '0\.5\.0'
else
  echo "# SKIP the release notes: docs/specs/ isn't shipped, so a vendored copy has none"
fi

finish

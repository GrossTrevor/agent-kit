#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-hooks T1 (R2, R43): the five guard adapter keys GUARD_PROD_RULES, GUARD_DESTRUCTIVE_DB, GUARD_LOCAL_DB_HOSTS,
# GUARD_SNAPSHOT_RULES and PROTECTED_TEST_GLOBS. Each is kind a (the kit adds to the default) with an empty default;
# both mock kits' values read back exactly, with no unknown-key WARN; a key set twice keeps both lines; a kit's lines
# come after the built-in default and never replace it (ka_get and ka_val; kit-info guards is T7's); ADAPTER.md has
# the "Kit hooks" table; no key switches a hook off. Synthetic data only. Needs no git history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

KEYS=(GUARD_PROD_RULES GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS)
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
NONE="$WORK/none/adapter.conf"
cd "$WORK" || exit 2

# A child bash with lib/adapter.sh sourced against <adapter>; it runs <body> with the remaining arguments.
adapter_bash() {  # adapter_bash <adapter> <body> [args...]
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail; . "$CORE_LIB" || exit 9; '"$body" _ "$@"
}
export CORE_LIB="$CORE/lib/adapter.sh"

# ---- Each key: kind a, empty default, documented (lib/adapter.sh's KA_KEYS) ---------------------------------------
for k in "${KEYS[@]}"; do
  run adapter_bash "$NONE" '[[ -n "${KA_KIND[$1]:-}" ]] || { echo "no such key $1"; exit 1; }
    printf "kind=%s\ndefault=[%s]\n" "${KA_KIND[$1]}" "${KA_DEFAULT[$1]}"; [[ -n "${KA_DOC[$1]}" ]] && echo doc=yes' "$k"
  code "$k is a key in KA_KEYS" 0
  has "$k is kind a: a list the kit adds to, after the default" '^kind=a$'
  has "$k has an empty default (the built-in list is code, not the default)" '^default=\[\]$'
  has "$k has a description" '^doc=yes$'
done

# ---- No adapter: every key is its empty default, through kit-info ------------------------------------------------
export KIT_ADAPTER="$NONE"
json=$(kit-info --json 2>&1); jrc=$?
out=$json; rc=$jrc; code "kit-info --json works with no adapter" 0
run kit-info
table=$out
for k in "${KEYS[@]}"; do
  run kit-info get "$k"; code "kit-info get $k with no adapter" 0; eq "kit-info get $k with no adapter prints nothing" "$out" ""
  out=$(jq -c --arg k "$k" '.keys[$k]' <<<"$json" 2>&1)
  eq "kit-info --json shows $k as an empty list" "$out" "[]"
  out=$table; has "kit-info's table marks $k as default and empty" "^$k +default *$"
done

# ---- The web mock: its five lines read back exactly (design.md, "Mock kit additions") ---------------------------------
declare -A WEB_WANT=(
  [GUARD_PROD_RULES]='mock hosting deploy|re:@START@mockhost[[:space:]]+deploy[^|;&]*--prod'
  [GUARD_DESTRUCTIVE_DB]='mock schema reset|cmd:mockorm reset'
  [GUARD_LOCAL_DB_HOSTS]='devdb.mock'
  [GUARD_SNAPSHOT_RULES]='mock snapshot rewrite|cmd:mocktest --rebaseline'
  [PROTECTED_TEST_GLOBS]='*.mockspec'
)
declare -A WS_WANT=(
  [GUARD_PROD_RULES]='publishing a workspace release|cmd:wsctl (release|publish)'
  [GUARD_DESTRUCTIVE_DB]=''
  [GUARD_LOCAL_DB_HOSTS]=''
  [GUARD_SNAPSHOT_RULES]=''
  [PROTECTED_TEST_GLOBS]='*/checks/*.t'
)
for m in web workspace; do
  if [[ $m == web ]]; then a=$WEB; else a=$WS; fi
  export KIT_ADAPTER="$a"
  json=$(kit-info --json 2>&1); jrc=$?
  out=$json; rc=$jrc; code "kit-info --json works on the $m mock" 0
  run kit-info; table=$out
  for k in "${KEYS[@]}"; do
    if [[ $m == web ]]; then want=${WEB_WANT[$k]}; else want=${WS_WANT[$k]}; fi
    run kit-info get "$k"; code "kit-info get $k on the $m mock" 0
    eq "$k on the $m mock reads back exactly" "$out" "$want"
    out=$(jq -r --arg k "$k" '.keys[$k] | if type == "array" then (length | tostring) + ":" + join("\n") else "not a list: " + tostring end' <<<"$json" 2>&1)
    if [[ -n "$want" ]]; then eq "kit-info --json shows $k on the $m mock as a one-item list" "$out" "1:$want"
    else eq "kit-info --json shows $k on the $m mock as an empty list" "$out" "0:"; fi
    out=$table
    if [[ -n "$want" ]]; then has "kit-info's table marks $k as set by the $m mock" "^$k +adapter +"
    else has "kit-info's table marks $k as default on the $m mock" "^$k +default *$"; fi
  done
  # No line of the mock is an unknown key or a bad line once the keys exist.
  run adapter_bash "$a" 'printf "unknown=[%s]\n" "${KA_UNKNOWN[*]}"; printf "bad=[%s]\n" "${KA_BAD[*]}"'
  has "the $m mock has no unknown key" '^unknown=\[\]$'
  has "the $m mock has no bad line" '^bad=\[\]$'
  run kit-info health
  hasnt "kit-info health on the $m mock gives no unknown-key WARN" '^WARN adapter unknown key'
done

# ---- A key set twice keeps both lines, in order (a list, not last-wins) -------------------------------------------------
mkdir -p "$WORK/twice/kit"
cat > "$WORK/twice/kit/adapter.conf" <<'EOF'
VERIFY_CMD=twice-verify
GUARD_PROD_RULES=first rule|cmd:alpha ship
GUARD_PROD_RULES=second rule|re:@START@beta[[:space:]]+ship@END@
GUARD_DESTRUCTIVE_DB=first tool|cmd:gammaorm wipe
GUARD_DESTRUCTIVE_DB=second tool|cmd:deltaorm drop
GUARD_LOCAL_DB_HOSTS=db1.example.invalid db2.example.invalid
GUARD_LOCAL_DB_HOSTS=db3.example.invalid
GUARD_SNAPSHOT_RULES=first snap|cmd:snapper -u
GUARD_SNAPSHOT_RULES=second snap|cmd:snapper --update
PROTECTED_TEST_GLOBS=*.check
PROTECTED_TEST_GLOBS=spec/**/*.t
EOF
export KIT_ADAPTER="$WORK/twice/kit/adapter.conf"
run kit-info get GUARD_PROD_RULES; eq "GUARD_PROD_RULES set twice keeps both, in order" "$out" $'first rule|cmd:alpha ship\nsecond rule|re:@START@beta[[:space:]]+ship@END@'
run kit-info get GUARD_DESTRUCTIVE_DB; eq "GUARD_DESTRUCTIVE_DB set twice keeps both, in order" "$out" $'first tool|cmd:gammaorm wipe\nsecond tool|cmd:deltaorm drop'
run kit-info get GUARD_LOCAL_DB_HOSTS; eq "GUARD_LOCAL_DB_HOSTS keeps each line as written, in order" "$out" $'db1.example.invalid db2.example.invalid\ndb3.example.invalid'
run kit-info get GUARD_SNAPSHOT_RULES; eq "GUARD_SNAPSHOT_RULES set twice keeps both, in order" "$out" $'first snap|cmd:snapper -u\nsecond snap|cmd:snapper --update'
run kit-info get PROTECTED_TEST_GLOBS; eq "PROTECTED_TEST_GLOBS set twice keeps both, in order" "$out" $'*.check\nspec/**/*.t'

# ---- Adds, never replaces: with a default in place, the kit's lines come after it (ka_get and ka_val) ------------------
# The built-in lists are code (lib/kit-rules.sh, T3), so here a stand-in default plays the built-in part: whatever the
# default holds stays first, and the kit's lines follow. A kind l or s key would drop it.
for k in "${KEYS[@]}"; do
  run adapter_bash "$WEB" 'printf -v "KA_DEFAULT[$1]" "built-in one\nbuilt-in two"; KA_CACHE=()
    ka_get "$1" || exit 3; echo "--"; ka_val v "$1" || exit 4; printf "%s\n" "$v"' "$k"
  code "$k: ka_get and ka_val work with a default in place" 0
  want="built-in one"$'\n'"built-in two"$'\n'"${WEB_WANT[$k]}"
  eq "$k on the web mock: the default first, then the kit's line (ka_get, then ka_val)" "$out" "$want"$'\n--\n'"$want"
  run adapter_bash "$NONE" 'KA_DEFAULT[$1]="built-in one"; KA_CACHE=(); ka_get "$1"' "$k"
  eq "$k with no adapter: just the default" "$out" "built-in one"
done

# ---- R43: no key switches a hook off or removes a built-in rule --------------------------------------------------------
run adapter_bash "$NONE" 'for k in "${KA_ORDER[@]}"; do printf "%s %s\n" "$k" "${KA_KIND[$k]}"; done'
all=$out
out=$(grep -E '^(GUARD_|PROTECTED_TEST|KIT_HOOK|STOP_GATE|TEST_GUARD|SHELL_GUARD)' <<<"$all" | sort)
eq "the guard keys are GUARD_HOOK (the kit's own guard) and the five, all five kind a" "$out" \
  "$(printf '%s\n' "GUARD_DESTRUCTIVE_DB a" "GUARD_HOOK s" "GUARD_LOCAL_DB_HOSTS a" "GUARD_PROD_RULES a" "GUARD_SNAPSHOT_RULES a" "PROTECTED_TEST_GLOBS a")"
out=$all; hasnt "no key name switches anything off" '(DISABLE|SKIP|NO_GUARD|NO_HOOK|_OFF |UNGUARD|REPLACE)'

# ---- ADAPTER.md: the "Kit hooks" table, one row per key, empty defaults, and the built-in note ---------------------------
section=$(awk '/^#+ /{ insec = ($0 ~ /^#+ Kit hooks[[:space:]]*$/) } insec' "$CORE/ADAPTER.md")
out=$section
if [[ -n "$section" ]]; then ok; else bad "ADAPTER.md has a 'Kit hooks' heading"; fi
for k in "${KEYS[@]}"; do
  out=$section; has "ADAPTER.md's Kit hooks table has a row for $k" "^\| \`$k\` \|"
  row=$(grep -E "^\| \`$k\` \|" <<<"$section" | head -n1)
  def=${row#*| \`"$k"\` |}; def=${def%%|*}; def=${def#"${def%%[![:space:]]*}"}
  out=$def; has "ADAPTER.md gives $k an empty default (none or empty)" '^(none|empty)'
done
out=$section; has "ADAPTER.md says the built-in lists always apply" '[Bb]uilt-in[^|]*always appl'

# ---- The D-5 fixtures list the five keys, each with an empty value -------------------------------------------------
for f in kit-info-defaults.tsv kit-info-full.tsv; do
  fx=$(cat "$CORE/tests/fixtures/$f")
  for k in "${KEYS[@]}"; do
    out=$fx; has "$f lists $k with an empty value" "^${k}[[:space:]]*\$"
  done
done

finish

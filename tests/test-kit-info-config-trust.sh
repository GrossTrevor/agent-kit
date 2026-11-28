#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-config-trust T2 (R21-R28): the interface later tasks build on. The adapter key BASE_BRANCH_FALLBACKS, the two
# adapter.sh functions kit_config_file and kit_test_globs, their docs (ADAPTER.md, MIGRATION.md), the spec's release
# notes, and the workspace mock's inert versions of both functions. Synthetic data only. Needs no git history.
#
# The interface, as later code and tests call it (plan.md, "Settled"):
# - KA_KEYS row, right after WORKSPACE_REPOS: BASE_BRANCH_FALLBACKS, kind s, default `main master`. The web mock sets
#   BASE_BRANCH_FALLBACKS=main mainline master; the workspace mock leaves the default.
# - KA_FUNCTIONS has kit_config_file and kit_test_globs. tests/mocks/workspace/kit/adapter.sh defines both; the web
#   mock defines neither (web-mock cases append them to a scratch copy of its kit/, with declare -f from a child bash
#   that sources the workspace mock's adapter.sh, so both must be self-contained).
# - kit_config_file <path> <role>: when MOCK_CALL_LOG is set, appends "kit_config_file <path> <role>" to it, on every
#   call. MOCK_CONFIG_TRUST unset: exit 3, printing nothing. Else it names a file of tab-separated
#   "<role> <path> <exit> <print>" lines; the first whose role and path match (a field of * matches anything)
#   answers: it prints <print> unless that is -, then exits <exit>. An <exit> of kill kills its own bash with
#   SIGKILL (the crash case: 137 to the caller). No matching line: exit 3.
# - kit_test_globs <root>: the same with MOCK_TEST_GLOBS, logging "kit_test_globs <root>". Its lines are
#   "<root> <exit> <glob>". It prints the glob of every matching line (none for -), and exits with the first
#   matching line's code (kill as above), or 3 with no match.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
NONE="$WORK/none/adapter.conf"
KEY=BASE_BRANCH_FALLBACKS
FNS=(kit_config_file kit_test_globs)
export CORE_LIB="$CORE/lib/adapter.sh"
cd "$WORK" || exit 2

adapter_bash() {  # adapter_bash <adapter> <body> [args...]: <body> in a child bash with lib/adapter.sh sourced
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail; . "$CORE_LIB" || exit 9; '"$body" _ "$@"
}
call() {  # call <adapter> <function> [args...]: ka_call, as the core runs it; sets out and rc as run does
  local a=$1; shift
  run env KIT_ADAPTER="$a" bash -c 'set -uo pipefail; . "$1" || exit 9; shift; ka_call "$@"' _ "$CORE_LIB" "$@"
}

# ---- R21: the key, in KA_KEYS, right after WORKSPACE_REPOS --------------------------------------------------------
run adapter_bash "$NONE" '[[ -n "${KA_KIND[$1]:-}" ]] || { echo "no such key $1"; exit 1; }
  prev=""; for k in "${KA_ORDER[@]}"; do [[ "$k" == "$1" ]] && break; prev=$k; done
  printf "kind=%s\ndefault=[%s]\nafter=%s\n" "${KA_KIND[$1]}" "${KA_DEFAULT[$1]}" "$prev"
  [[ -n "${KA_DOC[$1]}" ]] && echo doc=yes' "$KEY"
code "$KEY is a key in KA_KEYS" 0
has "$KEY is kind s: one value, so a kit can put its own name first" '^kind=s$'
has "$KEY's default is main master" '^default=\[main master\]$'
has "$KEY's row comes right after WORKSPACE_REPOS" '^after=WORKSPACE_REPOS$'
has "$KEY has a description" '^doc=yes$'

# ---- R12, R24: kit-info get, --json and the table, with no adapter and on both mocks ------------------------------
for m in none web workspace; do
  case $m in
    none) a=$NONE want='main master' src=default ;;
    web) a=$WEB want='main mainline master' src=adapter ;;
    *) a=$WS want='main master' src=default ;;
  esac
  export KIT_ADAPTER="$a"
  run kit-info get "$KEY"; code "kit-info get $KEY works ($m)" 0; eq "kit-info get $KEY is '$want' ($m)" "$out" "$want"
  json=$(kit-info --json 2>&1); jrc=$?
  out=$json; rc=$jrc; code "kit-info --json works ($m)" 0
  got=$(jq -c --arg k "$KEY" '.keys[$k]' <<<"$json" 2>&1)
  eq "kit-info --json shows $KEY as the string '$want' ($m)" "$got" "\"$want\""
  run kit-info; has "kit-info's table shows $KEY as $src, '$want' ($m)" "^$KEY +$src +$want\$"
  run adapter_bash "$a" '(( ${#KA_UNKNOWN[@]} )) && printf "unknown %s\n" "${KA_UNKNOWN[@]}"; (( ${#KA_BAD[@]} )) && printf "bad %s\n" "${KA_BAD[@]}"; exit 0'
  hasnt "the adapter parses with $KEY known and no bad line ($m)" "^(unknown $KEY\$|bad )"
done
unset KIT_ADAPTER

# ---- R21, R24: both functions in KA_FUNCTIONS; defined on the workspace mock only ---------------------------------
run adapter_bash "$NONE" 'printf "fn %s\n" "${KA_FUNCTIONS[@]}"'
for f in "${FNS[@]}"; do has "KA_FUNCTIONS lists $f" "^fn $f\$"; done
for m in none web workspace; do
  case $m in none) a=$NONE ;; web) a=$WEB ;; *) a=$WS ;; esac
  export KIT_ADAPTER="$a"
  run kit-info
  for f in "${FNS[@]}"; do
    if [[ $m == workspace ]]; then has "kit-info lists $f() as defined ($m)" "^$f\\(\\) +adapter +defined\$"
    else has "kit-info lists $f() as not defined ($m)" "^$f\\(\\) +- +not defined\$"; fi
  done
done
unset KIT_ADAPTER
# The web mock as it is: nothing to call, so nothing runs and nothing is logged, whatever a test sets.
printf '*\t*\t0\t/never\n' > "$WORK/answer-all"; printf '*\t0\tnever/*\n' > "$WORK/globs-all"
export MOCK_CALL_LOG="$WORK/web.log" MOCK_CONFIG_TRUST="$WORK/answer-all" MOCK_TEST_GLOBS="$WORK/globs-all"
call "$WEB" kit_config_file "$WORK/r/.kit/mock.conf" config; code "ka_call kit_config_file on the web mock: not defined" 127
call "$WEB" kit_test_globs "$WORK/r"; code "ka_call kit_test_globs on the web mock: not defined" 127
if [[ ! -e "$WORK/web.log" ]]; then ok; else out=$(cat "$WORK/web.log"); bad "the web mock logs no call"; fi
unset MOCK_CALL_LOG MOCK_CONFIG_TRUST MOCK_TEST_GLOBS

# ---- R28: a scratch copy of the web mock's kit/ with the workspace mock's two functions appended ------------------
WK="$WORK/webkit"; mkdir -p "$WK" || exit 2
cp -R "$CORE/tests/mocks/web/kit" "$WK/" || exit 2
fns=$(bash -c 'source "$1" >/dev/null 2>&1; declare -f "${@:2}"' _ "$CORE/tests/mocks/workspace/kit/adapter.sh" "${FNS[@]}" 2>&1); frc=$?
out=$fns; rc=$frc; code "declare -f takes both functions from the workspace mock" 0
printf '\n%s\n' "$fns" >> "$WK/kit/adapter.sh"
WEBX="$WK/kit/adapter.conf"
export KIT_ADAPTER="$WEBX"; run kit-info; unset KIT_ADAPTER
for f in "${FNS[@]}"; do has "the scratch web kit lists $f() as defined" "^$f\\(\\) +adapter +defined\$"; done

# ---- R25: inert unless a test asks, then the protocol above --------------------------------------------------------
protocol() {  # protocol <adapter> <label>: every case of the mock protocol, through ka_call
  local a=$1 m=$2 e="$WORK/empty-$2" d="$WORK/proto-$2" log want
  mkdir -p "$e" "$d" || exit 2
  # No MOCK_* variable: exit 3, nothing printed, nothing written (the call runs in an empty directory).
  cd "$e" || exit 2
  call "$a" kit_config_file "$WORK/ws/src/a/.wskit/kit.conf" config
  code "kit_config_file with no MOCK_* set exits 3 ($m)" 3; eq "and prints nothing ($m)" "$out" ""
  call "$a" kit_config_file "$WORK/ws/src/a/.agent/deny-commands" deny
  code "kit_config_file deny with no MOCK_* set exits 3 ($m)" 3; eq "and prints nothing ($m)" "$out" ""
  call "$a" kit_test_globs "$WORK/ws/src/a"
  code "kit_test_globs with no MOCK_* set exits 3 ($m)" 3; eq "and prints nothing ($m)" "$out" ""
  out=$(ls -A "$e"); eq "and neither writes a file ($m)" "$out" ""
  cd "$WORK" || exit 2

  # MOCK_CALL_LOG alone: each call is logged, and the answer is still 3.
  log="$d/only-log"; export MOCK_CALL_LOG="$log"
  call "$a" kit_config_file /ws/src/a/.wskit/kit.conf config; code "MOCK_CALL_LOG alone: kit_config_file still exits 3 ($m)" 3
  eq "and prints nothing ($m)" "$out" ""
  call "$a" kit_test_globs /ws/src/a; code "MOCK_CALL_LOG alone: kit_test_globs still exits 3 ($m)" 3
  eq "and prints nothing ($m)" "$out" ""
  want=$'kit_config_file /ws/src/a/.wskit/kit.conf config\nkit_test_globs /ws/src/a'
  out=$(cat "$log" 2>&1); eq "MOCK_CALL_LOG gets one line a call, in order ($m)" "$out" "$want"

  # MOCK_CONFIG_TRUST: the first line whose role and path match answers; * matches anything.
  log="$d/trust-log"; export MOCK_CALL_LOG="$log" MOCK_CONFIG_TRUST="$d/trust"
  printf '%s\t%s\t%s\t%s\n' \
    config /ws/src/a/.wskit/kit.conf 0 /approved/a/kit.conf \
    config /ws/src/a/.wskit/kit.conf 5 - \
    deny /ws/src/a/.agent/deny-commands 1 - \
    allow '*' 2 'allow-commands not approved: run wsctl approve' \
    '*' /ws/src/b/.wskit/kit.conf kill - \
    config /ws/src/c/.wskit/kit.conf 2 'kit.conf not approved: run wsctl approve' > "$d/trust"
  call "$a" kit_config_file /ws/src/a/.wskit/kit.conf config
  code "a matching line's exit, 0 ($m)" 0; eq "and its print, the copy's path ($m)" "$out" /approved/a/kit.conf
  call "$a" kit_config_file /ws/src/a/.agent/deny-commands deny
  code "print - prints nothing, and exits the line's 1 ($m)" 1; eq "nothing printed for - ($m)" "$out" ""
  call "$a" kit_config_file /ws/src/a/.agent/deny-commands config
  code "a line for another role doesn't answer: no match, exit 3 ($m)" 3; eq "and nothing printed ($m)" "$out" ""
  call "$a" kit_config_file /elsewhere/.agent/allow-commands allow
  code "a path of * matches any path: exit 2 ($m)" 2; eq "printing the whole line, spaces and all ($m)" "$out" 'allow-commands not approved: run wsctl approve'
  call "$a" kit_config_file /ws/src/b/.wskit/kit.conf deny
  code "a role of * matches any role, and kill is SIGKILL ($m)" 137
  call "$a" kit_config_file /ws/src/c/.wskit/kit.conf config
  code "exit 2 for an unapproved config ($m)" 2; eq "with the kit's line ($m)" "$out" 'kit.conf not approved: run wsctl approve'
  call "$a" kit_config_file /ws/src/d/.wskit/kit.conf config
  code "no matching line: exit 3 ($m)" 3; eq "and nothing printed ($m)" "$out" ""
  want=$'kit_config_file /ws/src/a/.wskit/kit.conf config\nkit_config_file /ws/src/a/.agent/deny-commands deny'
  want+=$'\nkit_config_file /ws/src/a/.agent/deny-commands config\nkit_config_file /elsewhere/.agent/allow-commands allow'
  want+=$'\nkit_config_file /ws/src/b/.wskit/kit.conf deny\nkit_config_file /ws/src/c/.wskit/kit.conf config'
  want+=$'\nkit_config_file /ws/src/d/.wskit/kit.conf config'
  out=$(cat "$log" 2>&1); eq "every kit_config_file call is logged as <path> <role>, the crash too ($m)" "$out" "$want"
  call "$a" kit_test_globs /ws/src/a; code "MOCK_CONFIG_TRUST doesn't answer kit_test_globs: exit 3 ($m)" 3

  # MOCK_TEST_GLOBS: every matching line's glob is printed; the first matching line's exit is the answer.
  log="$d/globs-log"; export MOCK_CALL_LOG="$log" MOCK_TEST_GLOBS="$d/globs"; unset MOCK_CONFIG_TRUST
  printf '%s\t%s\t%s\n' \
    /ws/src/a 0 'unit/*.t' \
    /ws/src/a 5 - \
    /ws/src/a 0 'more/*.t' \
    /ws/src/b 3 - \
    /ws/src/c kill - \
    /ws/src/d 4 'partial/*.t' > "$d/globs"
  call "$a" kit_test_globs /ws/src/a
  code "the first matching line's exit, 0, not a later line's 5 ($m)" 0
  eq "every matching line's glob, in order, none for - ($m)" "$out" $'unit/*.t\nmore/*.t'
  call "$a" kit_test_globs /ws/src/b; code "a line's exit 3 ($m)" 3; eq "and nothing for - ($m)" "$out" ""
  call "$a" kit_test_globs /ws/src/c; code "kill is SIGKILL ($m)" 137
  call "$a" kit_test_globs /ws/src/d; code "a line's exit 4 ($m)" 4; eq "with its glob ($m)" "$out" 'partial/*.t'
  call "$a" kit_test_globs /ws/src/e; code "no matching line: exit 3 ($m)" 3; eq "and nothing printed ($m)" "$out" ""
  call "$a" kit_config_file /ws/src/a/.wskit/kit.conf config; code "MOCK_TEST_GLOBS doesn't answer kit_config_file: exit 3 ($m)" 3
  want=$'kit_test_globs /ws/src/a\nkit_test_globs /ws/src/b\nkit_test_globs /ws/src/c\nkit_test_globs /ws/src/d'
  want+=$'\nkit_test_globs /ws/src/e\nkit_config_file /ws/src/a/.wskit/kit.conf config'
  out=$(cat "$log" 2>&1); eq "every call is logged, both functions in one log ($m)" "$out" "$want"
  printf '%s\t%s\t%s\n' '*' 0 'any/*.t' /ws/src/a 0 'own/*.t' > "$d/globs"
  call "$a" kit_test_globs /ws/src/a; code "a root of * matches ($m)" 0; eq "with the root's own line after it ($m)" "$out" $'any/*.t\nown/*.t'
  call "$a" kit_test_globs /ws/src/z; code "a root of * matches any root ($m)" 0; eq "alone ($m)" "$out" 'any/*.t'
  unset MOCK_CALL_LOG MOCK_CONFIG_TRUST MOCK_TEST_GLOBS
}
protocol "$WS" workspace
protocol "$WEBX" web

# ---- R23: MIGRATION.md ------------------------------------------------------------------------------------------
md_section() {  # md_section <file> <heading line>: the lines after it, up to the next heading of the same level or higher
  awk -v h="$2" 'BEGIN { lvl = h; sub(/ .*/, "", lvl); n = length(lvl) }
    f && /^#+ / { l = $0; sub(/ .*/, "", l); if (length(l) <= n) exit }
    $0 == h { f = 1; next }
    f { print }' "$1"
}
bullets() {  # bullets: the "- " bullets on stdin, each joined onto one line with its indented continuation lines
  awk '/^- / { if (b != "") print b; b = $0; next }
    /^[ \t]+[^ \t]/ && b != "" { l = $0; sub(/^[ \t]+/, " ", l); b = b l; next }
    { if (b != "") print b; b = "" }
    END { if (b != "") print b }'
}
mig=$(md_section "$CORE/MIGRATION.md" "## New adapter keys")
out=$mig; has "MIGRATION.md's New adapter keys has $KEY's row, marked (0.4.0), with default main master" \
  "^\\| *\`?$KEY\`? \\(0\\.4\\.0\\) *\\| *\`?main master\`? *\\|"
migfn=$(md_section "$CORE/MIGRATION.md" "## New adapter.sh functions" | bullets)
out=$migfn
for f in "${FNS[@]}"; do has "MIGRATION.md has a bullet for $f, marked (0.4.0)" "^- \`${f}[\` ].*\\(0\\.4\\.0\\)"; done

# ---- R22: ADAPTER.md --------------------------------------------------------------------------------------------
A="$CORE/ADAPTER.md"
out=$(md_section "$A" "### Repo shape"); has "ADAPTER.md's Repo shape table has $KEY, default main master" "^\\| *\`$KEY\` *\\| *\`main master\` *\\|"
out=$(md_section "$A" "## adapter.sh")
for f in "${FNS[@]}"; do has "ADAPTER.md's adapter.sh table has $f" "^\\| *\`${f}[\` ]"; done
# The exit table (design §1): a header "exit | config | allow | deny", then a row for 0, 1, 2, 3 and other.
tab=$(awk '/^\|/ { if (t) { print; next }
    l = $0; gsub(/`/, "", l); gsub(/[ \t]+/, "", l)
    if (l ~ /^\|exit\|/ && l ~ /\|config\|/ && l ~ /\|allow\|/ && l ~ /\|deny\|/) { t = 1; print }
    next }
  t { exit }' "$A")
out=$tab
if [[ -n "$tab" ]]; then ok; else bad "ADAPTER.md has kit_config_file's exit table: exit, config, allow, deny"; fi
declare -A COL=() ROW=()
n=0
while IFS= read -r line; do
  n=$((n + 1)); line=${line//\\|/$'\x01'}; line=${line#|}; line=${line%|}
  IFS='|' read -r -a cells <<<"$line"
  for i in "${!cells[@]}"; do c=${cells[$i]//$'\x01'/|}; c=${c//\`/}; c=${c#"${c%%[![:space:]]*}"}; cells[i]=${c%"${c##*[![:space:]]}"}; done
  if (( n == 1 )); then for i in "${!cells[@]}"; do COL[${cells[$i]}]=$i; done; continue; fi
  (( n == 2 )) && continue
  case ${cells[0]} in 0*) r=0 ;; 1*) r=1 ;; 2*) r=2 ;; 3*) r=3 ;; *other*) r=other ;; *) continue ;; esac
  for role in config allow deny; do [[ -n "${COL[$role]:-}" ]] && ROW[$r.$role]=${cells[${COL[$role]}]:-}; done
  ROW[$r]=1
done <<<"$tab"
cell() { printf '%s' "${ROW[$1]:-}"; }
for r in 0 1 2 3 other; do if [[ -n "${ROW[$r]:-}" ]]; then ok; else bad "the exit table has a row for $r"; fi; done
out=$(cell 0.config); has "exit 0, config: the printed copy" 'print|copy|approved'
out=$(cell 0.allow); has "exit 0, allow: the printed copy" 'print|copy|approved'
out=$(cell 0.deny); has "exit 0, deny: the live file (R8's union)" 'live'; has "and the printed copy (R8's union)" 'print|copy|approved'
for r in 1 2; do
  out=$(cell $r.config); has "exit $r, config: nothing" 'nothing'
  out=$(cell $r.allow); has "exit $r, allow: nothing" 'nothing'
  out=$(cell $r.deny); has "exit $r, deny: the live file alone" 'live'; hasnt "and not a copy" 'print|copy|approved'
done
for role in config allow deny; do out=$(cell 3.$role); has "exit 3, $role: the live file" 'live'; done
for role in config allow deny; do out=$(cell other.$role); has "any other exit, $role: refuse" '[Rr]efuse'; done
paras=$(awk 'BEGIN { RS = "" } { gsub(/\n/, " "); print }' "$A")
out=$(grep -iE 'unapproved' <<<"$paras" | grep -E 'agent-verify' | grep -iE 'refuse')
if [[ -n "$out" ]]; then ok; else bad "ADAPTER.md says an unapproved config file makes agent-verify refuse (R22)"; fi

# ---- R26: the release notes, and no Unreleased heading ------------------------------------------------------------
RN="$CORE/docs/specs/core-config-trust/release-notes.md"
if [[ -d "$CORE/docs/specs" ]]; then  # docs/specs/ isn't shipped (export-ignore): a vendored copy skips this
  if [[ -s "$RN" ]]; then ok; else out="no file at $RN"; bad "docs/specs/core-config-trust/release-notes.md exists"; fi
  out=$(cat "$RN" 2>&1)
  for w in "$KEY" "${FNS[@]}"; do has "the release notes name $w" "$w"; done
else
  echo "# SKIP the release notes: docs/specs/ isn't shipped, so a vendored copy has none"
fi
out=$(grep -n '^## Unreleased' "$CORE/CHANGELOG.md")
if [[ -z "$out" ]]; then ok; else bad "CHANGELOG.md has no ## Unreleased heading"; fi

finish

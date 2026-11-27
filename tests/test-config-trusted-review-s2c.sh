#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-config-trust, the S2b fix-round guard review's findings 1-3 (tasks.md T14, plan.md T14; D-9 A, D-7 A kept).
# Each case states what the spec requires; the controls pin what already holds, so no case can pass because nothing
# ran. The reference answers are main's before S2b, and 0.3.2's where the kit defines neither 0.4.0 function.
#   L (finding 1; R6, R7, R19): whatever a kit does to builtin, unset or enable (a builtin() function, an alias,
#     disabling builtin with enable, readonly -f builtin, a kit unset(), disabling unset), with the guard callback in
#     a helper adapter.sh sources, and whether adapter.sh then loads cleanly, exits 1 or trips set -u: ka_has is true
#     and ka_call returns the function's own 5 or 99 (refuse), never 127; the bash guard and the test guard refuse
#     (exit 2, naming kit-info health), and a src/*.sh glob still blocks an edit of src/app.sh, as on main.
#   K (finding 2; R19, "Must not change"): the kit's own functions see their own shell state. kit_test_globs that
#     prints its glob through the kit's own builtin() answers it, and the test guard blocks src/app.sh as an existing
#     test (README.md passes); kit_health that reports through its own builtin() keeps its FAIL line; a kit that
#     disables echo so its own echo on PATH runs answers with that echo's glob.
#   W (finding 3; R6, workspace mock): kit-info health run below a nested ENABLE_MARKER in a workspace repo's linked
#     worktree (inside the workspace, or outside it) FAILs naming that nested kit.conf when only it is refused.
# The s2b-r1 cases for a kit that disables trap stay in that file (locked); its verify line runs it too.
# Both mocks unless a case says otherwise. Synthetic data only, everything under tests/lib.sh's throwaway WORK and HOME.
# Needs no git history of this repo, and builds every fixture in WORK (the mocks are only read).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE CORE_LIB="$CORE/lib"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG KIT_ROOT MAIN EXTRA_FAST_CMD MOCK_NOW UNSET_S2C_VAR \
  E2E_FRAMEWORK E2E_CMD E2E_NONE_REASON VERIFY_STAMP AGENT_SKIP_VERIFY_GATE CI REQUIRE_TESTS TEST_EVIDENCE_REGEX
cd "$WORK" || exit 2
KI="$CORE/bin/kit-info"
GT="$CORE/hooks/kit-guard-tests.sh" GB="$CORE/hooks/kit-guard-bash.sh"
WEBM="$CORE/tests/mocks/web/kit" WSM="$CORE/tests/mocks/workspace/kit"
TRUST="$WORK/trust"
NOLOAD="adapter\.sh doesn't load"

answer() { : > "$TRUST"; while (( $# >= 4 )); do printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$TRUST"; shift 4; done; }
bashp() { jq -n --arg c "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Bash", cwd: $cwd, tool_input: {command: $c}}'; }
edit() { jq -n --arg f "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $cwd, tool_input: {file_path: $f, old_string: "x", new_string: "y"}}'; }
hook() {  # hook <script> <dir> <payload> <adapter.conf>: out and rc of the hook run from <dir> with that adapter
  out=$(cd "$2" && printf '%s' "$3" | KIT_ADAPTER="$4" "$1" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s (%s, %s)\nexit %s\n%s\n' "${1##*/}" "$2" "$4" "$rc" "$out"; fi
  return 0
}
health() {  # health <dir> <adapter.conf>: kit-info health --no-verify run from <dir>
  run env KIT_ADAPTER="$2" bash -c 'cd "$1" && "$2" health --no-verify </dev/null' _ "$1" "$KI"
}
fns() {  # fns <adapter.sh> <name>...: those functions as declare -f prints them
  bash -c 'source "$1" >/dev/null 2>&1; shift; declare -f "$@"' _ "$@"
}
mk() {  # mk <name> <mock kit dir> <text>...: a copy of that mock's kit, verify lists dropped, whose adapter.sh is the
  # texts, one after another; prints its adapter.conf
  local d="$WORK/kits/$1/kit"; shift
  mkdir -p "$d"; cp -R "$1/." "$d/"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|E2E_FRAMEWORK_DIRS)=' "$1/adapter.conf" > "$d/adapter.conf"
  shift
  printf '# shellcheck shell=bash\n' > "$d/adapter.sh"
  printf '%s\n' "$@" >> "$d/adapter.sh"
  printf '%s\n' "$d/adapter.conf"
}
pr() {  # pr <adapter.conf> <function>: has=<ka_has>, call=<ka_call's exit>, one a line
  run env KIT_ADAPTER="$1" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    ka_has "$1"; echo "has=$?"; ka_call "$1" /x/y config >/dev/null 2>&1; echo "call=$?"' _ "$2"
}
cout() {  # cout <adapter.conf> <function> [args]: ka_call's stdout, then rc=<its exit>
  run env KIT_ADAPTER="$1" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    o=$(ka_call "$@" 2>/dev/null); r=$?; printf "%s\n" "$o"; echo "rc=$r"' _ "${@:2}"
}
HOUT=""
hkeep() { health "$@"; HOUT=$out; }  # hkeep <dir> <adapter.conf>: health, its output kept in HOUT
failn() {  # failn <path>: how many FAIL config lines (HOUT) name that path and kit_config_file
  local p=$1 l n=0
  while IFS= read -r l; do
    case "$l" in "FAIL config $p: kit_config_file"*) n=$((n + 1)) ;; esac
  done <<<"$HOUT"
  echo "$n"
}
anyfail() {  # anyfail: how many FAIL config lines HOUT has at all
  local l n=0
  while IFS= read -r l; do case "$l" in "FAIL config "*) n=$((n + 1)) ;; esac; done <<<"$HOUT"
  echo "$n"
}

# What each mock's adapter.sh has besides the two 0.4.0 functions, and those two (inert until a test sets MOCK_*).
WEB_BASE=$(cat "$WEBM/adapter.sh")
WS_BASE=$(fns "$WSM/adapter.sh" kit_credentials_ok_for kit_health)
TWO=$(fns "$WSM/adapter.sh" kit_config_file kit_test_globs)
[[ -n "$WEB_BASE" && -n "$WS_BASE" && "$TWO" == *kit_config_file*kit_test_globs* ]] \
  || { echo "can't read the mocks' adapter.sh functions"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *kit_config_file* && "$WEB_BASE$WS_BASE" != *kit_test_globs* ]] \
  || { echo "the mocks' other functions name kit_config_file or kit_test_globs: the cases below can't tell them apart"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *builtin* && "$WEB_BASE$WS_BASE" != *unset* && "$WEB_BASE$WS_BASE" != *kitcheck* ]] \
  || { echo "the mocks name builtin, unset or kitcheck: the cases below can't tell them apart"; exit 2; }

# The web repo: a main checkout on trunk.
H="$WORK/web"; new_git "$H" trunk; mkdir -p "$H/.kit" "$H/src"
printf '%s\n' 'BASE_BRANCH=trunk' > "$H/.kit/mock.conf"; printf 'x\n' > "$H/src/app.sh"
git -C "$H" add .kit/mock.conf src/app.sh; git -C "$H" commit -qm cfg
# The workspace: its config at the root, repo src/a on trunk, and two linked worktrees of it, one inside the
# workspace and one outside it, each holding a nested ENABLE_MARKER below its top.
W="$WORK/ws"; mkdir -p "$W/.wskit" "$W/src"
printf '%s\n' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace' > "$W/.wskit/kit.conf"
new_git "$W/src/a" trunk; mkdir -p "$W/src/a/src"; printf 'x\n' > "$W/src/a/src/app.sh"
git -C "$W/src/a" add src/app.sh; git -C "$W/src/a" commit -qm app
git -C "$W/src/a" branch inws
git -C "$W/src/a" worktree add -q "$W/wt/a-in" inws
git -C "$W/src/a" branch outws
git -C "$W/src/a" worktree add -q "$WORK/outside-wt" outws
IWT="$W/wt/a-in" OWT="$WORK/outside-wt"
for t in "$IWT" "$OWT"; do mkdir -p "$t/sub/.wskit" "$t/sub/deep"; printf 'X=1\n' > "$t/sub/.wskit/kit.conf"; done
[[ -f "$H/src/app.sh" && -f "$IWT/src/app.sh" && -f "$OWT/src/app.sh" && -f "$IWT/sub/.wskit/kit.conf" \
  && -f "$OWT/sub/.wskit/kit.conf" ]] || { echo "fixture repos weren't built"; exit 2; }

# Per mock: the kit dir, the other functions, and the checkout the guards run in.
mock() {
  if [[ "$m" == web ]]; then MD=$WEBM BASE=$WEB_BASE C=$H
  else MD=$WSM BASE=$WS_BASE C="$W/src/a"; fi
}
INC='. "${BASH_SOURCE[0]%/*}/helper.sh"'
NF='builtin() { :; }'

echo "# L (finding 1): a kit that shadows or disables builtin, unset or enable can't make the probe answer 127"
TRICKS=(
  'none (control)|'
  "builtin()|$NF"
  "alias builtin|shopt -s expand_aliases"$'\n''alias builtin=:'
  'builtin disabled|enable -n builtin'
  "readonly builtin()|$NF"$'\n''readonly -f builtin'
  "kit unset() and builtin()|$NF"$'\n''unset() { :; }'
  "unset disabled and builtin()|$NF"$'\n''enable -n unset'
)
ENDS=(
  'clean load|'
  'exit 1|exit 1'
  'set -u trip|x=$UNSET_S2C_VAR'
)
n=0
for m in web ws; do
  mock
  for tv in "${TRICKS[@]}"; do
    tl=${tv%%|*} tt=${tv#*|}
    for ev in "${ENDS[@]}"; do
      el=${ev%%|*} et=${ev#*|} n=$((n + 1))
      lab="L $m, $tl, $el"
      # kit_config_file in the helper answers 5: main refuses (5 after a clean load, 99 after a failed one).
      A=$(mk "l$n-cfg5" "$MD" "$BASE" "$tt" "$INC" "$et")
      printf '%s\n' 'kit_config_file() { return 5; }' > "${A%/*}/helper.sh"
      pr "$A" kit_config_file
      has "$lab, helper's kit_config_file answers 5: ka_has is true" '^has=0$'
      has "$lab, helper's kit_config_file answers 5: ka_call returns its 5 or 99, never 127" '^call=(5|99)$'
      hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
      code "$lab, helper's kit_config_file answers 5: the bash guard refuses, as on main (R6)" 2
      has "$lab, helper's kit_config_file answers 5: naming kit-info health" 'kit-info health'
      # kit_test_globs in the helper answers 5.
      A=$(mk "l$n-tg5" "$MD" "$BASE" "$tt" "$INC" "$et")
      printf '%s\n' 'kit_test_globs() { return 5; }' > "${A%/*}/helper.sh"
      pr "$A" kit_test_globs
      has "$lab, helper's kit_test_globs answers 5: ka_has is true" '^has=0$'
      has "$lab, helper's kit_test_globs answers 5: ka_call returns its 5 or 99, never 127" '^call=(5|99)$'
      hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
      code "$lab, helper's kit_test_globs answers 5: the test guard refuses an edit of source, as on main (R19)" 2
      has "$lab, helper's kit_test_globs answers 5: naming kit-info health" 'kit-info health'
      # kit_test_globs in the helper protects src/*.sh.
      A=$(mk "l$n-tgsrc" "$MD" "$BASE" "$tt" "$INC" "$et")
      printf '%s\n' 'kit_test_globs() { printf "src/*.sh\n"; }' > "${A%/*}/helper.sh"
      hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
      code "$lab, helper's kit_test_globs protects src/*.sh: the test guard blocks an edit of src/app.sh, as on main (R19)" 2
      if [[ -z "$tt" && -z "$et" ]]; then
        has "$lab, helper's kit_test_globs protects src/*.sh: as an existing test" 'src/app\.sh is an existing test'
        hook "$GT" "$C" "$(edit "$C/README.md" "$C")" "$A"
        code "$lab, helper's kit_test_globs protects src/*.sh: an edit of README.md passes" 0
      fi
    done
  done
done

echo "# K (finding 2): the kit's own functions see their own shell state"
mkdir -p "$WORK/kitbin"; printf '#!/bin/sh\nprintf "src/*.sh\\n"\n' > "$WORK/kitbin/echo"; chmod +x "$WORK/kitbin/echo"
for m in web ws; do
  mock
  # kit_test_globs through the kit's own builtin() (a clean adapter.sh).
  A=$(mk "k-$m-globs" "$MD" "$BASE" 'builtin() { printf "src/*.sh\n"; }' 'kit_test_globs() { builtin; }')
  cout "$A" kit_test_globs "$C"
  has "K $m, kit_test_globs through the kit's builtin(): ka_call prints its glob, as on main" '^src/\*\.sh$'
  has "K $m, kit_test_globs through the kit's builtin(): and returns its 0" '^rc=0$'
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "K $m, kit_test_globs through the kit's builtin(): the test guard blocks an edit of src/app.sh, as on main (R19)" 2
  has "K $m, kit_test_globs through the kit's builtin(): as an existing test, not a refusal" 'src/app\.sh is an existing test'
  hook "$GT" "$C" "$(edit "$C/README.md" "$C")" "$A"
  code "K $m, kit_test_globs through the kit's builtin(): control: an edit of README.md passes" 0
  # kit_health through the kit's own builtin(), neither 0.4.0 function defined ("Must not change": as on 0.3.2).
  A=$(mk "k-$m-health" "$MD" "$BASE" 'builtin() { printf "FAIL kitcheck %s\n" "$*"; return 1; }' \
    'kit_health() { builtin token expired; }')
  cout "$A" kit_health
  has "K $m, kit_health through the kit's builtin(): ka_call prints the kit's FAIL line, as on 0.3.2" '^FAIL kitcheck token expired$'
  has "K $m, kit_health through the kit's builtin(): and returns its 1" '^rc=1$'
  hasnt "K $m, kit_health through the kit's builtin(): never bash's builtin" 'not a shell builtin'
  health "$C" "$A"
  has "K $m, kit_health through the kit's builtin(): health keeps the kit's FAIL line, as on 0.3.2" '^FAIL kitcheck token expired$'
  hasnt "K $m, kit_health through the kit's builtin(): health never shows bash's builtin error" 'not a shell builtin'
  has "K $m, kit_health through the kit's builtin(): health FAILs kit_health's exit 1, as on 0.3.2" 'FAIL kit_health exited 1'
  hasnt "K $m, kit_health through the kit's builtin(): health doesn't FAIL adapter.sh doesn't load" "$NOLOAD"
  # A kit that disables echo so its own echo on PATH answers.
  A=$(mk "k-$m-echo" "$MD" "$BASE" 'enable -n echo' "PATH=$WORK/kitbin:\$PATH" 'kit_test_globs() { echo; }')
  cout "$A" kit_test_globs "$C"
  has "K $m, echo disabled, the kit's echo on PATH: ka_call prints that echo's glob" '^src/\*\.sh$'
  has "K $m, echo disabled, the kit's echo on PATH: and returns its 0" '^rc=0$'
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "K $m, echo disabled, the kit's echo on PATH: the test guard blocks an edit of src/app.sh, as on main (R19)" 2
done

echo "# W (finding 3, workspace mock): health below a nested marker in a workspace repo's linked worktree"
A=$(mk w-ws "$WSM" "$WS_BASE" "$TWO")
export MOCK_CONFIG_TRUST="$TRUST"
for wt in "$IWT|inside the workspace" "$OWT|outside the workspace"; do
  t=${wt%|*} where=${wt#*|}
  NEST="$t/sub/.wskit/kit.conf"
  for d in "$t/sub|below the nested marker" "$t/sub/deep|deeper below it"; do
    dir=${d%|*} at=${d#*|}
    answer '*' '*' 3 -
    hkeep "$dir" "$A"
    eq "W control, worktree $where, $at: every file read as it is: health has no FAIL config line" "$(anyfail)" 0
    answer config "$NEST" 5 - '*' '*' 3 -
    hkeep "$dir" "$A"
    eq "W worktree $where, $at: only the nested kit.conf refused: health FAILs naming it, once, as on main (R6)" \
      "$(failn "$NEST")" 1
    answer config "$W/.wskit/kit.conf" 5 - '*' '*' 3 -
    hkeep "$dir" "$A"
    eq "W control, worktree $where, $at: only the workspace's kit.conf refused: health FAILs naming it, once" \
      "$(failn "$W/.wskit/kit.conf")" 1
    eq "W control, worktree $where, $at: only the workspace's kit.conf refused: never the nested one" \
      "$(failn "$NEST")" 0
  done
done
answer '*' '*' 3 -
unset MOCK_CONFIG_TRUST

finish

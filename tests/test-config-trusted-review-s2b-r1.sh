#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-config-trust, the S2b guard review's findings 1-3, the fix round of T13 (tasks.md T13, plan.md T13; D-8 A,
# D-7 A). Each case states what the spec requires; the controls pin what already holds, so no case can pass because
# nothing ran. The expected answers are main's and 0.3.2's.
#   N (finding 1; R6, R19, "Must not change"): a kit function named `builtin` that doesn't forward (`builtin() { :; }`,
#     or an adapter helper of that name) doesn't hide the kit's functions. Defined in adapter.sh, with kit_config_file
#     or kit_test_globs in a helper adapter.sh sources: ka_has is true and the guards read the helper's answer (5
#     refuses; a glob it prints protects the files it matches). With the functions in adapter.sh itself: adapter.sh
#     loads, and ka_call runs them and returns their own code.
#   P (finding 1; R6, R7, R19, "Must not change"): a pass-through or logging `builtin` wrapper (`command builtin "$@"`)
#     changes no answer, whether adapter.sh is executable or not: ka_call returns the function's own code (3, not 126
#     or 0), kit_test_globs' globs are added, kit_credentials_ok_for answering 1 reads EXPIRED, kit_project_name prints
#     its line, kit_health runs.
#   E (finding 2; "Must not change"): a clean adapter.sh that runs `enable -n echo` (or `enable -n trap`, which main
#     doesn't answer as 0.3.2 did either, or `enable -n exit`, a control) loads as on 0.3.2: ka_call runs its functions
#     and returns their own code, the bash guard reads kit_config_file's answer, and health doesn't FAIL "adapter.sh
#     doesn't load".
#   S (finding 3; R6, workspace mock): kit-info health run below a nested ENABLE_MARKER in a workspace repo's linked
#     worktree that sits outside the workspace FAILs naming the workspace's kit.conf wherever the bash guard refuses
#     there because of it.
# Both mocks unless a case says otherwise. Synthetic data only, everything under tests/lib.sh's throwaway WORK and HOME.
# Needs no git history of this repo, and builds every fixture in WORK (the mocks are only read).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE CORE_LIB="$CORE/lib"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG KIT_ROOT MAIN EXTRA_FAST_CMD MOCK_NOW \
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
pr() {  # pr <adapter.conf> <function>: failed=<ka_load_failed>, has=<ka_has>, call=<ka_call's exit>, one a line
  run env KIT_ADAPTER="$1" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    ka_load_failed; echo "failed=$?"; ka_has "$1"; echo "has=$?"; ka_call "$1" /x/y config >/dev/null 2>&1; echo "call=$?"' _ "$2"
}
cout() {  # cout <adapter.conf> <function> [args]: ka_call's stdout, then rc=<its exit>
  run env KIT_ADAPTER="$1" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    o=$(ka_call "$@" 2>/dev/null); r=$?; printf "%s\n" "$o"; echo "rc=$r"' _ "${@:2}"
}
calls() {  # calls <adapter.conf>: kit_project_name's output and exit, and kit_list_repos' exit (no mock defines it)
  run env KIT_ADAPTER="$1" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    o=$(ka_call kit_project_name 2>&1); r=$?; printf "%s\n" "$o"; echo "name=$r"
    ka_call kit_list_repos >/dev/null 2>&1; echo "repos=$?"'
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

# What each mock's adapter.sh has besides the two 0.4.0 functions, and those two (inert until a test sets MOCK_*).
WEB_BASE=$(cat "$WEBM/adapter.sh")
WS_BASE=$(fns "$WSM/adapter.sh" kit_credentials_ok_for kit_health)
TWO=$(fns "$WSM/adapter.sh" kit_config_file kit_test_globs)
[[ -n "$WEB_BASE" && -n "$WS_BASE" && "$TWO" == *kit_config_file*kit_test_globs* ]] \
  || { echo "can't read the mocks' adapter.sh functions"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *kit_config_file* && "$WEB_BASE$WS_BASE" != *kit_test_globs* ]] \
  || { echo "the mocks' other functions name kit_config_file or kit_test_globs: the cases below can't tell them apart"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *kit_project_name* && "$WEB_BASE$WS_BASE" != *kit_list_repos* && "$WEB_BASE$WS_BASE" != *builtin* ]] \
  || { echo "the mocks define kit_project_name or kit_list_repos, or name builtin: the cases below can't tell them apart"; exit 2; }

# The web repo: a main checkout on trunk.
H="$WORK/web"; new_git "$H" trunk; mkdir -p "$H/.kit" "$H/src"
printf '%s\n' 'BASE_BRANCH=trunk' > "$H/.kit/mock.conf"; printf 'x\n' > "$H/src/app.sh"
git -C "$H" add .kit/mock.conf src/app.sh; git -C "$H" commit -qm cfg
# The workspace: its config at the root, repo src/a on trunk, and a linked worktree of it outside the workspace that
# holds a nested ENABLE_MARKER below its top.
W="$WORK/ws"; mkdir -p "$W/.wskit" "$W/src"
printf '%s\n' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace' > "$W/.wskit/kit.conf"
new_git "$W/src/a" trunk; mkdir -p "$W/src/a/src"; printf 'x\n' > "$W/src/a/src/app.sh"
git -C "$W/src/a" add src/app.sh; git -C "$W/src/a" commit -qm app
git -C "$W/src/a" branch feat
git -C "$W/src/a" worktree add -q "$WORK/outside-wt" feat
OWT="$WORK/outside-wt"
mkdir -p "$OWT/sub/.wskit"; printf 'X=1\n' > "$OWT/sub/.wskit/kit.conf"
[[ -f "$H/src/app.sh" && -f "$OWT/src/app.sh" && -f "$OWT/sub/.wskit/kit.conf" ]] || { echo "fixture repos weren't built"; exit 2; }

# Per mock: the kit dir, the other functions, the checkout the guards run in, and a line kit_health always prints.
mock() {
  if [[ "$m" == web ]]; then MD=$WEBM BASE=$WEB_BASE C=$H HL='^(PASS|WARN) workspaces '
  else MD=$WSM BASE=$WS_BASE C="$W/src/a" HL='^PASS builds '; fi
}
INC='. "${BASH_SOURCE[0]%/*}/helper.sh"'
NAMEFN='kit_project_name() { printf "s2b-r1-name\n"; }'

echo "# N (finding 1): a kit function named builtin that doesn't forward"
NFS=(
  'colon|builtin() { :; }'
  'helper|builtin() { printf "adapter helper\n"; }'
)
for m in web ws; do
  mock
  for v in "${NFS[@]}"; do
    lab=${v%%|*} nf=${v#*|}
    # The guard callback in a helper adapter.sh sources.
    A=$(mk "n-$m-$lab-cfg5" "$MD" "$BASE" "$nf" "$INC")
    printf '%s\n' 'kit_config_file() { return 5; }' > "${A%/*}/helper.sh"
    pr "$A" kit_config_file
    has "N $m $lab, helper's kit_config_file answers 5: adapter.sh loads" '^failed=1$'
    has "N $m $lab, helper's kit_config_file answers 5: ka_has is true" '^has=0$'
    has "N $m $lab, helper's kit_config_file answers 5: ka_call returns its 5, not 127" '^call=5$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "N $m $lab, helper's kit_config_file answers 5: the bash guard refuses, as on main (R6)" 2
    has "N $m $lab, helper's kit_config_file answers 5: naming its exit 5" 'kit_config_file exited 5'
    A=$(mk "n-$m-$lab-tg5" "$MD" "$BASE" "$nf" "$INC")
    printf '%s\n' 'kit_test_globs() { return 5; }' > "${A%/*}/helper.sh"
    pr "$A" kit_test_globs
    has "N $m $lab, helper's kit_test_globs answers 5: ka_call returns its 5, not 127" '^call=5$'
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "N $m $lab, helper's kit_test_globs answers 5: the test guard refuses an edit of source, as on main (R19)" 2
    has "N $m $lab, helper's kit_test_globs answers 5: naming its exit 5" 'kit_test_globs exited 5'
    A=$(mk "n-$m-$lab-tgsrc" "$MD" "$BASE" "$nf" "$INC")
    printf '%s\n' 'kit_test_globs() { printf "src/*.sh\n"; }' > "${A%/*}/helper.sh"
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "N $m $lab, helper's kit_test_globs protects src/*.sh: the test guard blocks an edit of src/app.sh, as on main (R19)" 2
    hook "$GT" "$C" "$(edit "$C/README.md" "$C")" "$A"
    code "N $m $lab, helper's kit_test_globs protects src/*.sh: control: an edit of README.md passes" 0
    # The functions in adapter.sh itself.
    A=$(mk "n-$m-$lab-self" "$MD" "$BASE" "$nf" "$NAMEFN" 'kit_config_file() { return 3; }')
    pr "$A" kit_config_file
    has "N $m $lab, in adapter.sh itself: adapter.sh loads" '^failed=1$'
    has "N $m $lab, in adapter.sh itself: ka_has kit_config_file is true" '^has=0$'
    has "N $m $lab, in adapter.sh itself: ka_call kit_config_file returns its 3, not 99" '^call=3$'
    calls "$A"
    has "N $m $lab, in adapter.sh itself: ka_call kit_project_name runs it and prints its line" '^s2b-r1-name$'
    has "N $m $lab, in adapter.sh itself: and returns its 0" '^name=0$'
    has "N $m $lab, in adapter.sh itself: ka_call of a name it doesn't define returns 127" '^repos=127$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "N $m $lab, in adapter.sh itself: kit_config_file answers 3: the bash guard passes (reads its answer)" 0
    health "$C" "$A"
    hasnt "N $m $lab, in adapter.sh itself: health doesn't FAIL adapter.sh doesn't load" "$NOLOAD"
    has "N $m $lab, in adapter.sh itself: health runs kit_health" "$HL"
  done
  # Control: the same helper without a builtin() refuses, on the branch as on main.
  A=$(mk "n-$m-control" "$MD" "$BASE" "$INC")
  printf '%s\n' 'kit_config_file() { return 5; }' > "${A%/*}/helper.sh"
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "N $m control: no builtin(), helper's kit_config_file answers 5: the bash guard refuses" 2
done

echo "# P (finding 1): a pass-through or logging builtin wrapper changes no answer"
PTS=(
  'pass|builtin() { command builtin "$@"; }'
  'log|builtin() { printf "[log] %s\n" "$*" >&2; command builtin "$@"; }'
  'none (control: no wrapper)|'
)
for m in web ws; do
  mock
  for v in "${PTS[@]}"; do
    lab=${v%%|*} pt=${v#*|}
    for x in 0 1; do
      if (( x )); then xl="$lab, adapter.sh executable"; else xl="$lab, adapter.sh not executable"; fi
      A=$(mk "p-$m-${lab%% *}-$x" "$MD" "$BASE" "$pt" "$NAMEFN" 'kit_config_file() { return 3; }' \
        'kit_test_globs() { printf "src/*.sh\n"; return 0; }' \
        'kit_credentials_ok_for() { printf "creds-missing\n"; return 1; }')
      if (( x )); then chmod +x "${A%/*}/adapter.sh"; fi
      pr "$A" kit_config_file
      has "P $m $xl: adapter.sh loads" '^failed=1$'
      has "P $m $xl: ka_has kit_config_file is true" '^has=0$'
      has "P $m $xl: ka_call kit_config_file returns the function's own 3, not 126 or 0" '^call=3$'
      cout "$A" kit_test_globs "$C"
      has "P $m $xl: ka_call kit_test_globs prints its glob" '^src/\*\.sh$'
      has "P $m $xl: and returns its 0" '^rc=0$'
      calls "$A"
      has "P $m $xl: ka_call kit_project_name prints its line" '^s2b-r1-name$'
      has "P $m $xl: and returns its 0" '^name=0$'
      has "P $m $xl: ka_call of a name it doesn't define returns 127" '^repos=127$'
      run env KIT_ADAPTER="$A" "$KI" credentials 8
      code "P $m $xl: kit_credentials_ok_for answers 1: kit-info credentials exits 1" 1
      has "P $m $xl: and says EXPIRED" '^EXPIRED '
      has "P $m $xl: with the kit's own line" 'creds-missing'
      hasnt "P $m $xl: never OK" '^OK '
      hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
      code "P $m $xl: kit_config_file answers 3: the bash guard passes (reads its answer)" 0
      hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
      code "P $m $xl: kit_test_globs protects src/*.sh: the test guard blocks an edit of src/app.sh (R19)" 2
      hook "$GT" "$C" "$(edit "$C/README.md" "$C")" "$A"
      code "P $m $xl: control: an edit of README.md passes" 0
      health "$C" "$A"
      hasnt "P $m $xl: health doesn't FAIL adapter.sh doesn't load" "$NOLOAD"
      has "P $m $xl: health runs kit_health and shows its line" "$HL"
      hasnt "P $m $xl: health doesn't FAIL kit_health's exit" 'FAIL kit_health exited'
    done
  done
done

echo "# E (finding 2): a clean adapter.sh that disables the echo, trap or exit builtin loads as on 0.3.2"
for m in web ws; do
  mock
  for bf in echo:cfg echo:none trap:cfg trap:none exit:cfg exit:none; do
    b=${bf%:*} fnset=${bf#*:}
    if [[ "$fnset" == cfg ]]; then
      A=$(mk "e-$m-$b-$fnset" "$MD" "enable -n $b" "$BASE" "$NAMEFN" 'kit_config_file() { return 3; }')
      fl="enable -n $b, kit_config_file answers 3"
    else
      A=$(mk "e-$m-$b-$fnset" "$MD" "enable -n $b" "$BASE" "$NAMEFN")
      fl="enable -n $b, neither function (Must not change)"
    fi
    pr "$A" kit_config_file
    has "E $m $fl: adapter.sh loads" '^failed=1$'
    if [[ "$fnset" == cfg ]]; then
      has "E $m $fl: ka_has kit_config_file is true" '^has=0$'
      has "E $m $fl: ka_call kit_config_file returns its 3, not 99" '^call=3$'
    else
      has "E $m $fl: ka_has kit_config_file is false" '^has=1$'
      has "E $m $fl: ka_call kit_config_file returns 127" '^call=127$'
    fi
    calls "$A"
    has "E $m $fl: ka_call kit_project_name prints its line" '^s2b-r1-name$'
    has "E $m $fl: and returns its 0, not 99" '^name=0$'
    has "E $m $fl: ka_call of a name it doesn't define returns 127" '^repos=127$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "E $m $fl: the bash guard passes" 0
    health "$C" "$A"
    hasnt "E $m $fl: health doesn't FAIL adapter.sh doesn't load" "$NOLOAD"
    has "E $m $fl: health runs kit_health" "$HL"
  done
done

echo "# S (finding 3, workspace mock): health below a nested marker in an outside worktree of a workspace repo"
A=$(mk s-ws "$WSM" "$WS_BASE" "$TWO")
export MOCK_CONFIG_TRUST="$TRUST"
answer '*' '*' 3 -
for d in "$OWT/sub|below the nested marker" "$OWT|at the worktree's top"; do
  dir=${d%|*} where=${d#*|}
  hook "$GB" "$dir" "$(bashp 'echo harmless' "$dir")" "$A"
  code "S control, $where: every file read as it is: the bash guard passes" 0
done
answer config "$W/.wskit/kit.conf" 5 - '*' '*' 3 -
for d in "$OWT/sub|below the nested marker" "$OWT|at the worktree's top (control)"; do
  dir=${d%|*} where=${d#*|}
  hook "$GB" "$dir" "$(bashp 'echo harmless' "$dir")" "$A"
  code "S control, $where: only the workspace's kit.conf refused (5): the bash guard refuses" 2
  has "S control, $where: the guard names kit-info health" 'kit-info health'
  hkeep "$dir" "$A"
  eq "S $where: only the workspace's kit.conf refused: health FAILs naming it, once (R6)" "$(failn "$W/.wskit/kit.conf")" 1
done
answer '*' '*' 3 -
unset MOCK_CONFIG_TRUST

finish

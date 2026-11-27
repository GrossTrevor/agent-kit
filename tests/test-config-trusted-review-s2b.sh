#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-config-trust, the S2 guard review's findings 1-3 (tasks.md T13, plan.md T13; D-8 A, D-7 A, campaign D-10 A).
# Each case states what the spec requires; the controls pin what already holds, so no case can pass because nothing ran.
#   W (finding 1; R6, R7, R19, "Must not change"): an adapter.sh that loads cleanly and defines its own `echo` (one that
#     adds a prefix, or writes to stderr), `declare` (to stderr, or one that prints nothing) or `trap` (one that hides
#     -p, or writes to stderr) answers every ka_call as on 0.3.2: the functions it defines run and return their own
#     code, a name it doesn't define is 127, health doesn't FAIL "adapter.sh doesn't load", and the guards read
#     kit_config_file's and kit_test_globs' answers. With neither function defined, nothing changes from 0.3.2. A
#     pass-through wrapper is the control.
#   T (finding 2; R6, R19): an adapter.sh that sets its own EXIT trap and then fails by a top-level `return 1` or a
#     falsy last line, after a helper it sources defined kit_config_file (or kit_test_globs), still counts that function
#     as defined: ka_call returns 99 and the guards refuse, as on main, and health FAILs "adapter.sh doesn't load".
#   O (finding 3; R6, workspace mock): kit-info health run in a workspace repo's linked worktree that sits outside the
#     workspace directory (`git worktree add ../x`) FAILs naming the refused file wherever the bash guard refuses there.
#   D (D-7 A, kept): a clean adapter.sh's own top-level EXIT trap still runs after ka_call's function, and the function's
#     exit code is unchanged, with an echo wrapper too.
# Both mocks unless a case says otherwise. Synthetic data only, everything under tests/lib.sh's throwaway WORK and HOME.
# Needs no git history of this repo, and builds every fixture in WORK (the mocks are only read).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE CORE_LIB="$CORE/lib"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG KIT_ROOT MAIN S2B_NOT_SET EXTRA_FAST_CMD \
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
calls() {  # calls <adapter.conf>: kit_project_name's output and exit, and kit_list_repos' exit (no mock defines it)
  run env KIT_ADAPTER="$1" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    o=$(ka_call kit_project_name 2>&1); r=$?; printf "%s\n" "$o"; echo "name=$r"
    ka_call kit_list_repos >/dev/null 2>&1; echo "repos=$?"'
}
# The line counts read health's output from HOUT, kept apart from $out, which a failing eq replaces.
HOUT=""
hkeep() { health "$@"; HOUT=$out; }  # hkeep <dir> <adapter.conf>: health, its output kept in HOUT
cfgn() {  # cfgn <path>: how many of health's config lines (HOUT) are about exactly that path
  local p=$1 l n=0
  while IFS= read -r l; do
    case "$l" in "PASS config $p "* | "WARN config $p "* | "FAIL config $p "* | "FAIL config $p:"*) n=$((n + 1)) ;; esac
  done <<<"$HOUT"
  echo "$n"
}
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
[[ "$WEB_BASE$WS_BASE" != *kit_project_name* && "$WEB_BASE$WS_BASE" != *kit_list_repos* ]] \
  || { echo "the mocks define kit_project_name or kit_list_repos: the calls cases can't tell them apart"; exit 2; }

# The web repo: a main checkout on trunk, and a linked worktree on develop.
H="$WORK/web"; new_git "$H" trunk; mkdir -p "$H/.kit" "$H/src"
printf '%s\n' 'BASE_BRANCH=develop' > "$H/.kit/mock.conf"; printf 'x\n' > "$H/src/app.sh"
git -C "$H" add .kit/mock.conf src/app.sh; git -C "$H" commit -qm cfg
git -C "$H" branch develop; git -C "$H" worktree add -q "$WORK/web-wt" develop
HWT="$WORK/web-wt"
# The workspace: its config at the root, repo src/a on trunk, and a linked worktree of it outside the workspace.
W="$WORK/ws"; mkdir -p "$W/.wskit" "$W/src"
printf '%s\n' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace' > "$W/.wskit/kit.conf"
new_git "$W/src/a" trunk; mkdir -p "$W/src/a/src"; printf 'x\n' > "$W/src/a/src/app.sh"
git -C "$W/src/a" add src/app.sh; git -C "$W/src/a" commit -qm app
git -C "$W/src/a" branch feat
git -C "$W/src/a" worktree add -q "$WORK/outside-wt" feat
OWT="$WORK/outside-wt"
[[ -f "$HWT/.kit/mock.conf" && -f "$OWT/src/app.sh" ]] || { echo "fixture repos weren't built"; exit 2; }

# Per mock: the kit dir, the other functions, and the checkout the guards run in.
mock() {
  if [[ "$1" == web ]]; then MD=$WEBM BASE=$WEB_BASE C=$H; else MD=$WSM BASE=$WS_BASE C="$W/src/a"; fi
}

echo "# W (finding 1): a clean adapter.sh with its own echo, declare or trap answers every ka_call as on 0.3.2"
NAMEFN='kit_project_name() { builtin printf "s2b-name\n"; }'
WRAP=(
  'echo-pass|echo() { builtin echo "$@"; }'
  'echo-prefix|echo() { builtin echo "[kit] $*"; }'
  'echo-stderr|echo() { builtin echo "$@" >&2; }'
  'declare-stderr|declare() { builtin declare "$@" >&2; }'
  'declare-silent|declare() { :; }'
  'trap-hides-p|trap() { [[ "${1:-}" != -p ]] || return 0; builtin trap "$@"; }'
  'trap-stderr|trap() { builtin trap "$@" >&2; }'
)
for m in web ws; do
  mock "$m"
  for v in "${WRAP[@]}"; do
    lab=${v%%|*} wt=${v#*|}
    [[ "$lab" != *-pass ]] || lab="$lab (control: a pass-through wrapper)"
    # Both 0.4.0 functions answer 3 (read the file as it is; no globs to add).
    A=$(mk "w-$m-${lab%% *}-3" "$MD" "$wt" "$BASE" "$NAMEFN" 'kit_config_file() { return 3; }' 'kit_test_globs() { return 3; }')
    pr "$A" kit_config_file
    has "W $m $lab: adapter.sh loads" '^failed=1$'
    has "W $m $lab: ka_has kit_config_file is true" '^has=0$'
    has "W $m $lab: ka_call kit_config_file returns the function's own 3, not 99 or 127" '^call=3$'
    pr "$A" kit_test_globs
    has "W $m $lab: ka_call kit_test_globs returns the function's own 3, not 99 or 127" '^call=3$'
    calls "$A"
    has "W $m $lab: ka_call kit_project_name runs it and prints its line" '^s2b-name$'
    has "W $m $lab: and returns its 0" '^name=0$'
    has "W $m $lab: ka_call of a name it doesn't define returns 127" '^repos=127$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "W $m $lab: kit_config_file answers 3: the bash guard passes (reads its answer)" 0
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "W $m $lab: kit_test_globs answers 3: the test guard passes an edit of source (reads its answer)" 0
    health "$C" "$A"
    hasnt "W $m $lab: health doesn't FAIL adapter.sh doesn't load" "$NOLOAD"
    hasnt "W $m $lab: health doesn't FAIL kit_health with 99" 'FAIL kit_health .*exited 99'
    # kit_config_file answers 5: the bash guard refuses, naming kit_config_file's own 5.
    A=$(mk "w-$m-${lab%% *}-cfg5" "$MD" "$wt" "$BASE" 'kit_config_file() { return 5; }')
    pr "$A" kit_config_file
    has "W $m $lab, kit_config_file answers 5: ka_call returns 5" '^call=5$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "W $m $lab, kit_config_file answers 5: the bash guard refuses (R6)" 2
    has "W $m $lab, kit_config_file answers 5: naming its exit 5 and kit-info health" 'kit_config_file exited 5.*kit-info health'
    # kit_test_globs answers 5: the test guard refuses, naming kit_test_globs' own 5.
    A=$(mk "w-$m-${lab%% *}-tg5" "$MD" "$wt" "$BASE" 'kit_test_globs() { return 5; }')
    pr "$A" kit_test_globs
    has "W $m $lab, kit_test_globs answers 5: ka_call returns 5" '^call=5$'
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "W $m $lab, kit_test_globs answers 5: the test guard refuses an edit of source (R19)" 2
    has "W $m $lab, kit_test_globs answers 5: naming its exit 5" 'kit_test_globs exited 5'
    # Neither 0.4.0 function ("Must not change"): 0.3.2's answers, guards and health.
    A=$(mk "w-$m-${lab%% *}-none" "$MD" "$wt" "$BASE" "$NAMEFN")
    pr "$A" kit_config_file
    has "W $m $lab, neither function: adapter.sh loads" '^failed=1$'
    has "W $m $lab, neither function: ka_has kit_config_file is false" '^has=1$'
    has "W $m $lab, neither function: ka_call kit_config_file returns 127" '^call=127$'
    calls "$A"
    has "W $m $lab, neither function: ka_call kit_project_name prints its line" '^s2b-name$'
    has "W $m $lab, neither function: and returns its 0" '^name=0$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "W $m $lab, neither function: the bash guard passes" 0
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "W $m $lab, neither function: the test guard passes an edit of source" 0
    health "$C" "$A"
    hasnt "W $m $lab, neither function: health doesn't FAIL adapter.sh doesn't load" "$NOLOAD"
    hasnt "W $m $lab, neither function: health doesn't FAIL kit_health with 99" 'FAIL kit_health .*exited 99'
  done
done

echo "# T (finding 2): the kit's own EXIT trap, then a failed load after a helper defined the function"
for m in web ws; do
  mock "$m"
  for fn in kit_config_file kit_test_globs; do
    for how in return falsy; do
      if [[ "$how" == return ]]; then last='return 1'; else last='[[ -n "${S2B_NOT_SET:-}" ]] && echo never'; fi
      A=$(mk "t-$m-$fn-$how" "$MD" "$BASE" "trap ':' EXIT" '. "${BASH_SOURCE[0]%/*}/helper.sh"' "$last")
      printf '%s() { return 3; }\n' "$fn" > "${A%/*}/helper.sh"
      pr "$A" "$fn"
      has "T $m $fn, kit trap then $how: control: adapter.sh fails to load" '^failed=0$'
      has "T $m $fn, kit trap then $how: ka_has is true (the helper defined it before the load failed)" '^has=0$'
      has "T $m $fn, kit trap then $how: ka_call returns 99, not 127 or the function's 3" '^call=99$'
      if [[ "$fn" == kit_config_file ]]; then
        hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
        code "T $m $fn, kit trap then $how: the bash guard refuses, as on main (R6)" 2
        if [[ "$m" == web ]]; then
          hook "$GB" "$HWT" "$(bashp 'echo harmless' "$HWT")" "$A"
          code "T $m $fn, kit trap then $how: the bash guard refuses from a linked worktree too (R6)" 2
        fi
      else
        hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
        code "T $m $fn, kit trap then $how: the test guard refuses an edit of source, as on main (R19)" 2
      fi
      health "$C" "$A"
      has "T $m $fn, kit trap then $how: control: health FAILs: adapter.sh doesn't load" "FAIL .*$NOLOAD"
    done
    A=$(mk "t-$m-$fn-ok" "$MD" "$BASE" "trap ':' EXIT" '. "${BASH_SOURCE[0]%/*}/helper.sh"' ':')
    printf '%s() { return 3; }\n' "$fn" > "${A%/*}/helper.sh"
    pr "$A" "$fn"
    has "T $m $fn, kit trap, a true last line: control: adapter.sh loads" '^failed=1$'
    has "T $m $fn, kit trap, a true last line: control: ka_call returns the helper function's 3" '^call=3$'
  done
done

echo "# O (finding 3, workspace mock): health in a workspace repo's linked worktree outside the workspace"
A=$(mk o-ws "$WSM" "$WS_BASE" "$TWO")
printf '%s\n' 'REPO_CONFIG=.agent/ws.local.conf' >> "$A"
mkdir -p "$OWT/.agent"; printf 'Y=1\n' > "$OWT/.agent/ws.local.conf"
printf 'mock-never-run-this\n' > "$W/.wskit/deny-commands"
export MOCK_CONFIG_TRUST="$TRUST"
answer '*' '*' 3 -
hook "$GB" "$OWT" "$(bashp 'echo harmless' "$OWT")" "$A"
code "O control: every file read as it is: the bash guard passes in the outside worktree" 0
hkeep "$OWT" "$A"
eq "O: every file read as it is: health lists the outside worktree's own ws.local.conf, once" \
  "$(cfgn "$OWT/.agent/ws.local.conf")" 1
eq "O: every file read as it is: health lists the workspace's .wskit/kit.conf, once" "$(cfgn "$W/.wskit/kit.conf")" 1
for p in "$OWT/.agent/ws.local.conf|config" "$W/.wskit/kit.conf|config" "$W/.wskit/deny-commands|deny"; do
  f=${p%|*} role=${p##*|} lab=${p%|*}; lab=${lab#"$WORK/"}
  answer "$role" "$f" 5 - '*' '*' 3 -
  hook "$GB" "$OWT" "$(bashp 'echo harmless' "$OWT")" "$A"
  code "O control: $lab refused (5): the bash guard refuses in the outside worktree" 2
  has "O control: $lab refused: the guard names kit-info health" 'kit-info health'
  hkeep "$OWT" "$A"
  eq "O: $lab refused: health in the outside worktree FAILs naming it, once" "$(failn "$f")" 1
done
answer config "$OWT/.agent/ws.local.conf" 5 - '*' '*' 3 -
hook "$GB" "$W/src/a" "$(bashp 'echo harmless' "$W/src/a")" "$A"
code "O control: only the outside worktree's file refused: the bash guard passes in the repo's main checkout" 0
health "$W/src/a" "$A"
hasnt "O control: and health in the main checkout has no FAIL for that file" "FAIL config .*outside-wt/\.agent/ws\.local\.conf"
answer '*' '*' 3 -
unset MOCK_CONFIG_TRUST

echo "# D (D-7 A, kept): a clean adapter.sh's own top-level EXIT trap runs after ka_call's function"
for m in web ws; do
  mock "$m"
  A=$(mk "d-$m-plain" "$MD" "$BASE" "trap 'builtin printf \"s2b-kit-cleanup-ran\n\" >&2' EXIT" \
    'kit_health() { builtin printf "s2b-health\n"; return 4; }')
  run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    ka_load_failed; echo "failed=$?"; o=$(ka_call kit_health 2>&1); r=$?; printf "%s\n" "$o"; echo "rc=$r"'
  eq "D $m: loads, kit_health prints, the kit's cleanup runs after it, and the exit stays 4" "$out" \
    $'failed=1\ns2b-health\ns2b-kit-cleanup-ran\nrc=4'
  A=$(mk "d-$m-echo" "$MD" 'echo() { builtin echo "[kit] $*"; }' "$BASE" "trap 'echo s2b-kit-cleanup-ran >&2' EXIT" \
    'kit_health() { echo s2b-health; return 4; }')
  run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    ka_load_failed; echo "failed=$?"; o=$(ka_call kit_health 2>&1); r=$?; printf "%s\n" "$o"; echo "rc=$r"'
  eq "D $m with an echo wrapper (finding 1): loads, the kit's cleanup runs after kit_health, and the exit stays 4" "$out" \
    $'failed=1\n[kit] s2b-health\n[kit] s2b-kit-cleanup-ran\nrc=4'
done

finish

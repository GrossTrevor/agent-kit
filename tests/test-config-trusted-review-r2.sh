#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-config-trust, review round 2 (tasks.md T11, plan.md T12; campaign D-9 A, D-5 B, D-6 A). Each case states what
# the spec requires; the controls pin what already holds, so no case can pass because nothing ran.
#   item 1 (R6): an adapter.sh whose top level runs `exit 1`, `exit 0` or trips `set -u` while ka_call loads it makes
#     ka_call return 99, and the bash guard refuses `git commit` from a linked worktree. A function's own return or
#     exit is unchanged.
#   item 4 (R6, R7, R19, D-6 A): an adapter.sh that stops loading (a syntax error, a top-level `return 1`) above a
#     kit_config_file or kit_test_globs definition makes the guards refuse, and kit-info health FAILs "adapter.sh
#     doesn't load". The same failure in a file that names neither function: both guards as with them undefined (R7).
#   item 2 (R19, workspace mock): health run in a workspace repo's linked worktree FAILs for its kit_test_globs
#     wherever the test guard refuses there.
#   item 3 (R6, D-3 A): health run from a linked worktree FAILs naming the main checkout's config file when the bash
#     guard refuses on it, in a workspace too.
# Both mocks: the web mock's kit (with the workspace mock's two functions where a case needs them) and the workspace
# mock's. Synthetic data only, everything under tests/lib.sh's throwaway WORK and HOME. Needs no git history of this
# repo, and builds every fixture in WORK (the mocks are only read).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE CORE_LIB="$CORE/lib"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG KIT_ROOT MAIN R2_LOAD_EXIT R2_UNSET_VAR EXTRA_FAST_CMD \
  E2E_FRAMEWORK E2E_CMD E2E_NONE_REASON VERIFY_STAMP AGENT_SKIP_VERIFY_GATE CI REQUIRE_TESTS TEST_EVIDENCE_REGEX
cd "$WORK" || exit 2
KI="$CORE/bin/kit-info"
GT="$CORE/hooks/kit-guard-tests.sh" GB="$CORE/hooks/kit-guard-bash.sh" HG="$CORE/hooks/hawthorne-guard.sh"
WEBM="$CORE/tests/mocks/web/kit" WSM="$CORE/tests/mocks/workspace/kit"
TRUST="$WORK/trust" TG="$WORK/tglobs"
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
fns() {  # fns <adapter.sh> <name>...: those functions as declare -f prints them (`name () ` then `{` on its own line)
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

# What each mock's adapter.sh has besides the two 0.4.0 functions, and those two (inert until a test sets MOCK_*).
WEB_BASE=$(cat "$WEBM/adapter.sh")
WS_BASE=$(fns "$WSM/adapter.sh" kit_credentials_ok_for kit_health)
TWO=$(fns "$WSM/adapter.sh" kit_config_file kit_test_globs)
GLOBS=$(fns "$WSM/adapter.sh" kit_test_globs)
[[ -n "$WEB_BASE" && -n "$WS_BASE" && "$TWO" == *kit_config_file*kit_test_globs* && "$GLOBS" == *kit_test_globs* ]] \
  || { echo "can't read the mocks' adapter.sh functions"; exit 2; }
# The same two written the way a kit usually does (`name() {` on one line), so both spellings are covered.
LIT_TWO=$'kit_config_file() { return 3; }\nkit_test_globs() { return 3; }'
LIT_GLOBS='kit_test_globs() { return 3; }'
# Functions whose own answers ka_call must pass through.
OWN=$'r2_ret3() { return 3; }\nr2_exit1() { exit 1; }\nr2_exit0() { exit 0; }\nr2_out4() { echo "r2 said this"; return 4; }'

# The web repo: a main checkout on trunk with BASE_BRANCH=develop, and a linked worktree on develop.
H="$WORK/web"; new_git "$H" trunk; mkdir -p "$H/.kit" "$H/src"
printf '%s\n' 'BASE_BRANCH=develop' > "$H/.kit/mock.conf"; printf 'x\n' > "$H/src/app.sh"
git -C "$H" add .kit/mock.conf src/app.sh; git -C "$H" commit -qm cfg
git -C "$H" branch develop; git -C "$H" worktree add -q "$WORK/web-wt" develop
HWT="$WORK/web-wt"
# The workspace: its config at the root, repo src/a on trunk, and a linked worktree of it inside the repo.
W="$WORK/ws"; mkdir -p "$W/.wskit" "$W/src"
printf '%s\n' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace' > "$W/.wskit/kit.conf"
new_git "$W/src/a" trunk; mkdir -p "$W/src/a/src"; printf 'x\n' > "$W/src/a/src/app.sh"
git -C "$W/src/a" add src/app.sh; git -C "$W/src/a" commit -qm app
git -C "$W/src/a" branch feat; mkdir -p "$W/src/a/.claude/worktrees"
git -C "$W/src/a" worktree add -q "$W/src/a/.claude/worktrees/x" feat
WWT="$W/src/a/.claude/worktrees/x"
[[ -f "$HWT/.kit/mock.conf" && -f "$WWT/src/app.sh" ]] || { echo "fixture repos weren't built"; exit 2; }

export MOCK_CONFIG_TRUST="$TRUST"
answer '*' '*' 3 -

echo "# item 1: an exit while ka_call loads adapter.sh is 99, never the function's answer"
for m in web ws; do
  if [[ "$m" == web ]]; then MD=$WEBM BASE=$WEB_BASE WT=$HWT; else MD=$WSM BASE=$WS_BASE WT=$WWT; fi
  A=$(mk "i1-$m-clean" "$MD" "$BASE" "$TWO" "$OWN" '[[ -z "${R2_LOAD_EXIT:-}" ]] || exit "$R2_LOAD_EXIT"')
  run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    ka_call r2_ret3; echo "ret3=$?"; ka_call r2_exit1; echo "exit1=$?"; ka_call r2_exit0; echo "exit0=$?"
    o=$(ka_call r2_out4); echo "out4=$? [$o]"; ka_call r2_nope; echo "nope=$?"
    ka_call kit_config_file /x/y config >/dev/null; echo "cfg=$?"'
  has "item 1 $m control: a function's own return 3 is unchanged" '^ret3=3$'
  has "item 1 $m control: a function's own exit 1 is unchanged" '^exit1=1$'
  has "item 1 $m control: a function's own exit 0 is unchanged" '^exit0=0$'
  has "item 1 $m control: a function's output and return 4 are unchanged" '^out4=4 \[r2 said this\]$'
  has "item 1 $m control: a function the kit lacks is still 127" '^nope=127$'
  has "item 1 $m control: the kit's kit_config_file answers 3 when adapter.sh loads" '^cfg=3$'
  for x in 1 0; do
    # The same file: ka_has has already found the function; then adapter.sh's top level exits <x> while ka_call loads it.
    run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
      ka_has r2_ret3 || { echo "r2_ret3 not found"; exit 9; }
      export R2_LOAD_EXIT=$1; ka_call r2_ret3; echo "rc=$?"' _ "$x"
    has "item 1 $m: adapter.sh exits $x while ka_call loads it: ka_call returns 99, not $x or the function's 3" '^rc=99$'
  done
  hook "$GB" "$WT" "$(bashp 'git commit -m t' "$WT")" "$A"
  code "item 1 $m control: adapter.sh loads, kit_config_file answers 3: the bash guard passes git commit from the worktree" 0
  for v in 'exit1:[[ -z "${KIT_ROOT:-}" ]] || exit 1' 'exit0:[[ -z "${KIT_ROOT:-}" ]] || exit 0' 'setu:R2_X=$R2_UNSET_VAR/x'; do
    lab=${v%%:*}
    A=$(mk "i1-$m-$lab" "$MD" "$BASE" "$TWO" "${v#*:}")
    run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
      ka_call kit_config_file /x/y config >/dev/null 2>&1; echo "cfg=$?"; ka_call kit_test_globs /x/y >/dev/null 2>&1; echo "globs=$?"'
    has "item 1 $m $lab: ka_call kit_config_file returns 99 (adapter.sh stopped while loading)" '^cfg=99$'
    has "item 1 $m $lab: ka_call kit_test_globs returns 99 too" '^globs=99$'
    hook "$GB" "$WT" "$(bashp 'git commit -m t' "$WT")" "$A"
    code "item 1 $m $lab: the bash guard refuses git commit from the linked worktree (R6)" 2
  done
done
A=$(mk i1-web-hg "$WEBM" "$WEB_BASE" "$TWO")
hook "$HG" "$HWT" "$(bashp 'git commit -m t' "$HWT")" "$A"
code "item 1 control: adapter.sh loads, answers 3: the Hawthorne guard blocks a commit on the base (develop)" 2

echo "# item 4 (D-6 A): adapter.sh stops loading above kit_config_file or kit_test_globs"
for m in web ws; do
  if [[ "$m" == web ]]; then MD=$WEBM BASE=$WEB_BASE BOTH=$LIT_TWO ONLY=$LIT_GLOBS C=$H
  else MD=$WSM BASE=$WS_BASE BOTH=$TWO ONLY=$GLOBS C="$W/src/a"; fi
  A=$(mk "i4-$m-clean" "$MD" "$BASE" "$BOTH")
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "item 4 $m control: the two functions load and answer 3: the bash guard passes" 0
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "item 4 $m control: and the test guard passes an edit of source" 0
  health "$C" "$A"
  hasnt "item 4 $m control: and health doesn't say adapter.sh doesn't load" "$NOLOAD"
  A=$(mk "i4-$m-none" "$MD" "$BASE")
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "item 4 $m control: neither function defined: the bash guard passes (R7)" 0
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "item 4 $m control: neither function defined: the test guard passes an edit of source (R7)" 0
  for v in 'syntax:fi' 'return:return 1'; do
    lab=${v%%:*} L=${v#*:}
    A=$(mk "i4-$m-$lab-both" "$MD" "$BASE" "$L" "$BOTH")
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "item 4 $m $lab: adapter.sh stops above kit_config_file: the bash guard refuses (R6)" 2
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "item 4 $m $lab: and the test guard refuses an edit of source (R19)" 2
    health "$C" "$A"
    has "item 4 $m $lab: and health FAILs: adapter.sh doesn't load" "FAIL .*$NOLOAD"
    A=$(mk "i4-$m-$lab-globs" "$MD" "$BASE" "$L" "$ONLY")
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "item 4 $m $lab: adapter.sh stops above kit_test_globs alone: the test guard refuses (R19)" 2
    health "$C" "$A"
    has "item 4 $m $lab: and health FAILs: adapter.sh doesn't load" "FAIL .*$NOLOAD"
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "item 4 $m $lab: and with no kit_config_file in its text, the bash guard passes (R7, D-6 A)" 0
    A=$(mk "i4-$m-$lab-neither" "$MD" "$BASE" "$L" 'r2_other() { return 0; }')
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "item 4 $m $lab: the same failure in a file naming neither function: the bash guard passes (R7)" 0
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "item 4 $m $lab: and the test guard passes an edit of source (R7)" 0
  done
done

echo "# item 2: health in a workspace repo's linked worktree FAILs for its kit_test_globs where the test guard refuses"
A=$(mk i2-ws "$WSM" "$WS_BASE" "$TWO")
health "$WWT" "$A"
hasnt "item 2 control: with kit_test_globs answering 3, health in the worktree shows no kit_test_globs FAIL" 'FAIL.*kit_test_globs'
printf '%s\t%s\t%s\n' "$WWT" 9 - > "$TG"; export MOCK_TEST_GLOBS="$TG"
hook "$GT" "$WWT" "$(edit "$WWT/src/app.sh" "$WWT")" "$A"
code "item 2 control: kit_test_globs exits 9 for the worktree: the test guard refuses an edit there" 2
has "item 2 control: naming kit-info health" 'kit-info health'
health "$WWT" "$A"
has "item 2: health run in that worktree FAILs for its kit_test_globs, naming it (R19)" "FAIL .*kit_test_globs.*$WWT"
hook "$GT" "$WWT/src" "$(edit "$WWT/src/app.sh" "$WWT/src")" "$A"
code "item 2 control: the test guard refuses from a subdirectory of the worktree too" 2
health "$WWT/src" "$A"
has "item 2: health run in a subdirectory of the worktree FAILs for it too (R19)" "FAIL .*kit_test_globs.*$WWT"
hook "$GT" "$W/src/a" "$(edit "$W/src/a/src/app.sh" "$W/src/a")" "$A"
code "item 2 control: the test guard passes an edit in the repo's main checkout" 0
health "$W/src/a" "$A"
hasnt "item 2 control: and health in the main checkout shows no kit_test_globs FAIL" 'FAIL.*kit_test_globs'
unset MOCK_TEST_GLOBS

echo "# item 3: health from a linked worktree FAILs naming the main checkout's config when the bash guard refuses on it"
A=$(mk i3-web "$WEBM" "$WEB_BASE" "$TWO")
answer config "$H/.kit/mock.conf" 3 - config "$HWT/.kit/mock.conf" 3 -
health "$HWT" "$A"
hasnt "item 3 web control: both read as they are: health in the worktree has no config FAIL" '^FAIL config'
answer config "$H/.kit/mock.conf" 5 - config "$HWT/.kit/mock.conf" 3 -
hook "$GB" "$HWT" "$(bashp 'echo harmless' "$HWT")" "$A"
code "item 3 web control: main's config answers 5: the bash guard refuses from the worktree (D-3 A)" 2
has "item 3 web control: naming main's file and kit-info health" "$H/\.kit/mock\.conf.*kit-info health"
health "$HWT" "$A"
has "item 3 web: health in the worktree FAILs naming main's config file (R6)" "FAIL config $H/\.kit/mock\.conf: kit_config_file"
health "$H" "$A"
has "item 3 web control: health in the main checkout FAILs naming it" "FAIL config $H/\.kit/mock\.conf: kit_config_file"
answer config "$H/.kit/mock.conf" 3 - config "$HWT/.kit/mock.conf" 5 -
health "$HWT" "$A"
has "item 3 web control: the worktree's own file refused: health there FAILs naming it" "FAIL config $HWT/\.kit/mock\.conf: kit_config_file"
A=$(mk i3-ws "$WSM" "$WS_BASE" "$TWO")
answer config "$W/.wskit/kit.conf" 3 -
health "$WWT" "$A"
hasnt "item 3 ws control: read as it is: health in the worktree has no config FAIL" '^FAIL config'
answer config "$W/.wskit/kit.conf" 5 -
hook "$GB" "$WWT" "$(bashp 'echo harmless' "$WWT")" "$A"
code "item 3 ws control: the workspace config answers 5: the bash guard refuses from the repo's worktree" 2
health "$WWT" "$A"
has "item 3 ws: health in the repo's worktree FAILs naming the workspace's config file (R6)" "FAIL config $W/\.wskit/kit\.conf: kit_config_file"
answer '*' '*' 3 -

finish

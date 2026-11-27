#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-config-trust, the S2 review of T12 (plan.md T12; D-6 A, D-7 A). Each case states what the spec requires; the
# controls pin what already holds, so no case can pass because nothing ran.
#   F1 (R6, R7): an adapter.sh that loads cleanly and runs `export -f` or `readonly -f` on kit_config_file or
#     kit_test_globs still defines it: ka_call returns the function's own answer, and the guards act on it.
#   F2 (R6, D-6 A): functions adapter.sh defined before its load failed stay defined (a helper-sourced function and a
#     falsy last line; a definition after a `;` and then `return 1`): ka_call returns 99 and the guards refuse.
#   F3 (D-6 A): when the load fails above them, definitions after `;`, `then`, `{`, `&&` and inside `eval '...'`
#     count as defined (ka_has, ka_call 99, the guards refuse). Other names that merely contain it don't (R7).
#   F4 (R6): an adapter.sh that sets its own `trap ':' EXIT` and then exits while loading counts as failed to load:
#     ka_has finds its kit_config_file, ka_call returns 99, the guards refuse, health FAILs "adapter.sh doesn't load".
#   F5 (D-6 A): once the probe has seen adapter.sh fail to load, ka_call returns 99 without sourcing it again.
#   F6 (D-7 A, R7): a clean adapter.sh's own top-level EXIT trap still runs after ka_call's function, and the
#     function's exit code is unchanged.
#   F7 (R10): health run from a repo's linked worktree prints one line per config or policy file path, FAILs included.
#   F8 (R6, T12): health in a workspace repo's linked worktree FAILs naming that worktree's own config file wherever
#     the bash guard refuses on it there, and lists it (one line) when it's read as it is.
#   F9 (fail-closed): an adapter.sh that exists but can't be read makes kit_config_file and kit_test_globs count as
#     defined, so ka_call returns 99 and both guards refuse. Skipped, with a note, when chmod 000 can't stop the read.
# Both mocks: the web mock's kit and the workspace mock's, each with the adapter.sh text a case needs. Synthetic data
# only, everything under tests/lib.sh's throwaway WORK and HOME. Needs no git history of this repo, and builds every
# fixture in WORK (the mocks are only read).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE CORE_LIB="$CORE/lib"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG KIT_ROOT MAIN S2_NOT_SET S2_SRC_LOG EXTRA_FAST_CMD \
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
cfgdups() {  # cfgdups: the paths health's config lines (HOUT) name more than once, space-separated (empty: none)
  local l p d=""; local -A seen=()
  while IFS= read -r l; do
    [[ "$l" =~ ^(PASS|WARN|FAIL)\ config\ (/[^:[:space:]]+) ]] || continue
    p=${BASH_REMATCH[2]}
    if [[ -n "${seen[$p]:-}" ]]; then [[ " $d " == *" $p "* ]] || d+="${d:+ }$p"; fi
    seen[$p]=1
  done <<<"$HOUT"
  echo "$d"
}

# What each mock's adapter.sh has besides the two 0.4.0 functions, and those two (inert until a test sets MOCK_*).
WEB_BASE=$(cat "$WEBM/adapter.sh")
WS_BASE=$(fns "$WSM/adapter.sh" kit_credentials_ok_for kit_health)
TWO=$(fns "$WSM/adapter.sh" kit_config_file kit_test_globs)
[[ -n "$WEB_BASE" && -n "$WS_BASE" && "$TWO" == *kit_config_file*kit_test_globs* ]] \
  || { echo "can't read the mocks' adapter.sh functions"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *kit_config_file* && "$WEB_BASE$WS_BASE" != *kit_test_globs* ]] \
  || { echo "the mocks' other functions name kit_config_file or kit_test_globs: the cases below can't tell them apart"; exit 2; }

# The web repo: a main checkout on trunk, and a linked worktree on develop.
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

# Per mock: the kit dir, the other functions, and the checkout the guards run in.
mock() {
  if [[ "$1" == web ]]; then MD=$WEBM BASE=$WEB_BASE C=$H; else MD=$WSM BASE=$WS_BASE C="$W/src/a"; fi
}

echo "# F1: an adapter.sh that loads cleanly and exports (or marks readonly) the function still defines it"
for m in web ws; do
  mock "$m"
  for att in export readonly; do
    A=$(mk "f1-$m-$att-cfg5" "$MD" "$BASE" 'kit_config_file() { return 5; }' "$att -f kit_config_file")
    pr "$A" kit_config_file
    has "F1 $m $att -f kit_config_file: adapter.sh loads" '^failed=1$'
    has "F1 $m $att -f kit_config_file: ka_has is true" '^has=0$'
    has "F1 $m $att -f kit_config_file: ka_call returns the function's own 5, not 127" '^call=5$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "F1 $m $att -f kit_config_file (exits 5): the bash guard refuses, as for a plain definition (R6)" 2
    has "F1 $m $att -f kit_config_file: naming kit_config_file and kit-info health" 'kit_config_file exited 5.*kit-info health'
    A=$(mk "f1-$m-$att-cfg3" "$MD" "$BASE" 'kit_config_file() { return 3; }' "$att -f kit_config_file")
    pr "$A" kit_config_file
    has "F1 $m $att -f kit_config_file answering 3: ka_call returns 3, not 127" '^call=3$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "F1 $m $att -f kit_config_file answering 3: control: the bash guard passes" 0
    A=$(mk "f1-$m-$att-tg5" "$MD" "$BASE" 'kit_test_globs() { return 5; }' "$att -f kit_test_globs")
    pr "$A" kit_test_globs
    has "F1 $m $att -f kit_test_globs: ka_has is true" '^has=0$'
    has "F1 $m $att -f kit_test_globs: ka_call returns the function's own 5, not 127" '^call=5$'
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "F1 $m $att -f kit_test_globs (exits 5): the test guard refuses an edit of source, as for a plain definition (R19)" 2
    has "F1 $m $att -f kit_test_globs: naming kit_test_globs" 'kit_test_globs exited 5'
    A=$(mk "f1-$m-$att-tg3" "$MD" "$BASE" 'kit_test_globs() { return 3; }' "$att -f kit_test_globs")
    pr "$A" kit_test_globs
    has "F1 $m $att -f kit_test_globs answering 3: ka_call returns 3, not 127" '^call=3$'
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "F1 $m $att -f kit_test_globs answering 3: control: the test guard passes an edit of source" 0
  done
  A=$(mk "f1-$m-plain" "$MD" "$BASE" 'kit_config_file() { return 5; }' 'kit_test_globs() { return 5; }')
  pr "$A" kit_config_file
  has "F1 $m control: plain kit_config_file: ka_call returns its 5" '^call=5$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "F1 $m control: plain kit_config_file exits 5: the bash guard refuses" 2
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "F1 $m control: plain kit_test_globs exits 5: the test guard refuses" 2
done

echo "# F2: functions defined before adapter.sh's load failed stay defined"
for m in web ws; do
  mock "$m"
  for fn in kit_config_file kit_test_globs; do
    # A helper defines the function; adapter.sh's text never does, and its last top-level line is falsy.
    A=$(mk "f2-$m-helper-$fn" "$MD" "$BASE" '. "${BASH_SOURCE[0]%/*}/helper.sh"' '[[ -n "${S2_NOT_SET:-}" ]] && echo never')
    printf '%s() { return 3; }\n' "$fn" > "${A%/*}/helper.sh"
    pr "$A" "$fn"
    has "F2 $m helper $fn: control: adapter.sh fails to load (its last line is falsy)" '^failed=0$'
    has "F2 $m helper $fn: ka_has is true (the helper defined it before the load failed)" '^has=0$'
    has "F2 $m helper $fn: ka_call returns 99, not the function's 3 or 127" '^call=99$'
    if [[ "$fn" == kit_config_file ]]; then
      hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
      code "F2 $m helper $fn: the bash guard refuses (R6)" 2
    else
      hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
      code "F2 $m helper $fn: the test guard refuses an edit of source (R19)" 2
    fi
    A=$(mk "f2-$m-helper-ok-$fn" "$MD" "$BASE" '. "${BASH_SOURCE[0]%/*}/helper.sh"' ':')
    printf '%s() { return 3; }\n' "$fn" > "${A%/*}/helper.sh"
    pr "$A" "$fn"
    has "F2 $m helper $fn: control: with a true last line it loads" '^failed=1$'
    has "F2 $m helper $fn: control: and ka_call returns the helper function's 3" '^call=3$'
  done
  # A definition after a ; on a line of its own, then a top-level return 1.
  A=$(mk "f2-$m-semi" "$MD" "$BASE" 'kit_health() { :; }; kit_config_file() { return 3; }' 'return 1')
  pr "$A" kit_config_file
  has "F2 $m ; then return 1: control: adapter.sh fails to load" '^failed=0$'
  has "F2 $m ; then return 1: ka_has kit_config_file is true" '^has=0$'
  has "F2 $m ; then return 1: ka_call returns 99" '^call=99$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "F2 $m ; then return 1: the bash guard refuses (R6)" 2
  health "$C" "$A"
  has "F2 $m ; then return 1: control: health FAILs: adapter.sh doesn't load" "FAIL .*$NOLOAD"
done

echo "# F3: a failed load above them: one-line definitions after a command boundary count as defined"
SPELL=(
  'semi|kit_health() { :; }; NAME() { return 3; }'
  'then|if true; then NAME() { return 3; }; fi'
  'group|{ NAME() { return 3; }; }'
  'and|[[ -n x ]] && NAME() { return 3; }'
  "eval|eval 'NAME() { return 3; }'"
)
for m in web ws; do
  mock "$m"
  for fn in kit_config_file kit_test_globs; do
    for v in "${SPELL[@]}"; do
      lab=${v%%|*} t=${v#*|}; t=${t//NAME/$fn}
      A=$(mk "f3-$m-$fn-$lab" "$MD" "$BASE" 'return 1' "$t")
      pr "$A" "$fn"
      has "F3 $m $fn $lab ($t): control: adapter.sh fails to load" '^failed=0$'
      has "F3 $m $fn $lab ($t): ka_has is true (D-6 A)" '^has=0$'
      has "F3 $m $fn $lab ($t): ka_call returns 99" '^call=99$'
      if [[ "$fn" == kit_config_file ]]; then
        hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
        code "F3 $m $fn $lab ($t): the bash guard refuses (R6)" 2
      else
        hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
        code "F3 $m $fn $lab ($t): the test guard refuses an edit of source (R19)" 2
      fi
    done
  done
  A=$(mk "f3-$m-start" "$MD" "$BASE" 'return 1' 'kit_config_file() { return 3; }')
  pr "$A" kit_config_file
  has "F3 $m control: a definition at a line's start: ka_has is true" '^has=0$'
  has "F3 $m control: and ka_call returns 99" '^call=99$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "F3 $m control: and the bash guard refuses" 2
  A=$(mk "f3-$m-others" "$MD" "$BASE" 'return 1' 'my_kit_config_file() { return 3; }; kit_config_file_old() { return 3; }' \
    'x=1; kit_config_file=2')
  pr "$A" kit_config_file
  has "F3 $m control: only other names and a variable: ka_has kit_config_file is false" '^has=1$'
  has "F3 $m control: and ka_call returns 127" '^call=127$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "F3 $m control: and the bash guard passes (R7)" 0
done

echo "# F4: adapter.sh sets its own EXIT trap, then exits while loading"
for m in web ws; do
  mock "$m"
  A=$(mk "f4-$m-exit0" "$MD" "$BASE" 'kit_config_file() { return 3; }' "trap ':' EXIT" 'exit 0')
  pr "$A" kit_config_file
  has "F4 $m trap, exit 0: adapter.sh counts as failed to load" '^failed=0$'
  has "F4 $m trap, exit 0: ka_has kit_config_file is true (its text defines it)" '^has=0$'
  has "F4 $m trap, exit 0: ka_call returns 99" '^call=99$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "F4 $m trap, exit 0: the bash guard refuses (R6)" 2
  health "$C" "$A"
  has "F4 $m trap, exit 0: health FAILs: adapter.sh doesn't load" "FAIL .*$NOLOAD"
  A=$(mk "f4-$m-exit1" "$MD" "$BASE" 'kit_config_file() { return 3; }' "trap ':' EXIT" 'exit 1')
  pr "$A" kit_config_file
  has "F4 $m trap, exit 1: control: adapter.sh fails to load" '^failed=0$'
  has "F4 $m trap, exit 1: ka_call returns 99, not the load's 1 (round 2's C1)" '^call=99$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "F4 $m trap, exit 1: the bash guard refuses (R6)" 2
  A=$(mk "f4-$m-globs" "$MD" "$BASE" 'kit_test_globs() { return 3; }' "trap ':' EXIT" 'exit 0')
  pr "$A" kit_test_globs
  has "F4 $m kit_test_globs, trap, exit 0: ka_has is true" '^has=0$'
  has "F4 $m kit_test_globs, trap, exit 0: ka_call returns 99" '^call=99$'
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "F4 $m kit_test_globs, trap, exit 0: the test guard refuses an edit of source (R19)" 2
  A=$(mk "f4-$m-clean" "$MD" "$BASE" 'kit_config_file() { return 3; }' "trap ':' EXIT")
  pr "$A" kit_config_file
  has "F4 $m control: the same trap, no exit: adapter.sh loads" '^failed=1$'
  has "F4 $m control: and ka_call returns the function's 3" '^call=3$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "F4 $m control: and the bash guard passes" 0
  health "$C" "$A"
  hasnt "F4 $m control: and health doesn't say adapter.sh doesn't load" "$NOLOAD"
done

echo "# F5: the probe saw adapter.sh fail to load: ka_call returns 99 without sourcing it again"
for m in web ws; do
  mock "$m"
  A=$(mk "f5-$m" "$MD" "$BASE" '[[ -z "${S2_SRC_LOG:-}" ]] || echo "sourced ${2:-none}" >> "$S2_SRC_LOG"' \
    '[[ -n "${2:-}" ]] || return 1' 'kit_config_file() { return 1; }')
  log="$WORK/f5-$m.log"; : > "$log"
  run env KIT_ADAPTER="$A" S2_SRC_LOG="$log" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    ka_load_failed; echo "failed=$?"; ka_has kit_config_file; echo "has=$?"
    ka_call kit_config_file /x/y config >/dev/null 2>&1; echo "call=$?"'
  has "F5 $m control: the probe saw adapter.sh fail to load" '^failed=0$'
  has "F5 $m control: ka_has finds kit_config_file in its text" '^has=0$'
  has "F5 $m: ka_call returns 99, not the function's 1 (D-6 A)" '^call=99$'
  run cat "$log"
  has "F5 $m control: the probe sourced adapter.sh (the log works)" '^sourced '
  hasnt "F5 $m: ka_call didn't source adapter.sh again to call kit_config_file" '^sourced kit_config_file$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "F5 $m: the bash guard refuses, as health says it does (R6)" 2
  health "$C" "$A"
  has "F5 $m control: health FAILs: adapter.sh doesn't load" "FAIL .*$NOLOAD"
done

echo "# F6 (D-7 A): a clean adapter.sh's own top-level EXIT trap runs after ka_call's function"
for m in web ws; do
  mock "$m"
  A=$(mk "f6-$m-err" "$MD" "$BASE" "trap 'echo s2-kit-cleanup-ran >&2' EXIT" 'kit_health() { echo s2-health; return 4; }')
  run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    ka_load_failed; echo "failed=$?"; o=$(ka_call kit_health 2>&1); r=$?; printf "%s\n" "$o"; echo "rc=$r"'
  eq "F6 $m trap to stderr: loads, kit_health prints, the kit's cleanup runs, and the exit stays 4" "$out" \
    $'failed=1\ns2-health\ns2-kit-cleanup-ran\nrc=4'
  A=$(mk "f6-$m-out" "$MD" "$BASE" "trap 'echo s2-kit-cleanup-ran' EXIT" 'kit_health() { echo s2-health; return 4; }')
  run env KIT_ADAPTER="$A" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    ka_load_failed; echo "failed=$?"; o=$(ka_call kit_health 2>/dev/null); r=$?; printf "%s\n" "$o"; echo "rc=$r"'
  eq "F6 $m trap to stdout: still loads (R7), the cleanup prints after the function, and the exit stays 4" "$out" \
    $'failed=1\ns2-health\ns2-kit-cleanup-ran\nrc=4'
done

echo "# F7 (R10): health from a repo's linked worktree prints one line per config or policy file"
H7="$WORK/web7"; new_git "$H7" trunk; mkdir -p "$H7/.kit"
printf '%s\n' 'BASE_BRANCH=develop' > "$H7/.kit/mock.conf"
git -C "$H7" add .kit/mock.conf; git -C "$H7" commit -qm cfg
git -C "$H7" branch develop; git -C "$H7" worktree add -q "$WORK/web7-wt" develop
H7WT="$WORK/web7-wt"
# Untracked, main only: the local config and a deny-commands policy file.
mkdir -p "$H7/.agent"; printf 'X=1\n' > "$H7/.agent/mock.local.conf"; printf 'mock-never-run-this\n' > "$H7/.kit/deny-commands"
A=$(mk f7-web "$WEBM" "$WEB_BASE" "$TWO")
export MOCK_CONFIG_TRUST="$TRUST"
answer '*' '*' 3 -
hkeep "$H7WT" "$A"
eq "F7 web control: the worktree's own .kit/mock.conf has one line" "$(cfgn "$H7WT/.kit/mock.conf")" 1
eq "F7 web control: main's .kit/mock.conf has one line" "$(cfgn "$H7/.kit/mock.conf")" 1
eq "F7 web: main's .agent/mock.local.conf has one line" "$(cfgn "$H7/.agent/mock.local.conf")" 1
eq "F7 web: main's .kit/deny-commands has one line" "$(cfgn "$H7/.kit/deny-commands")" 1
eq "F7 web: no path has two config lines" "$(cfgdups)" ""
hkeep "$H7" "$A"
eq "F7 web control: from the main checkout, .agent/mock.local.conf has one line" "$(cfgn "$H7/.agent/mock.local.conf")" 1
eq "F7 web control: from the main checkout, .kit/deny-commands has one line" "$(cfgn "$H7/.kit/deny-commands")" 1
eq "F7 web control: from the main checkout, no path has two config lines" "$(cfgdups)" ""
answer config "$H7/.agent/mock.local.conf" 5 - deny "$H7/.kit/deny-commands" 5 - '*' '*' 3 -
hook "$GB" "$H7WT" "$(bashp 'echo harmless' "$H7WT")" "$A"
code "F7 web control: main's local config refused: the bash guard refuses from the worktree" 2
hkeep "$H7WT" "$A"
eq "F7 web FAIL: main's .agent/mock.local.conf has one FAIL line" \
  "$(failn "$H7/.agent/mock.local.conf")" 1
eq "F7 web FAIL: main's .kit/deny-commands has one FAIL line" \
  "$(failn "$H7/.kit/deny-commands")" 1
eq "F7 web FAIL: no path has two config lines" "$(cfgdups)" ""
answer '*' '*' 3 -

echo "# F7 ws and F8: a workspace repo's linked worktree with its own second REPO_CONFIG file"
W8="$WORK/ws8"; mkdir -p "$W8/.wskit" "$W8/src"
printf '%s\n' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace' > "$W8/.wskit/kit.conf"
printf 'mock-never-run-this\n' > "$W8/.wskit/deny-commands"
new_git "$W8/src/a" trunk; mkdir -p "$W8/src/a/src"; printf 'x\n' > "$W8/src/a/src/app.sh"
git -C "$W8/src/a" add src/app.sh; git -C "$W8/src/a" commit -qm app
git -C "$W8/src/a" branch feat; mkdir -p "$W8/src/a/.claude/worktrees"
git -C "$W8/src/a" worktree add -q "$W8/src/a/.claude/worktrees/x" feat
W8WT="$W8/src/a/.claude/worktrees/x"
mkdir -p "$W8WT/.agent"; printf 'Y=1\n' > "$W8WT/.agent/ws.local.conf"
[[ -f "$W8WT/src/app.sh" ]] || { echo "fixture workspace wasn't built"; exit 2; }
A=$(mk f8-ws "$WSM" "$WS_BASE" "$TWO")
printf '%s\n' 'REPO_CONFIG=.agent/ws.local.conf' >> "$A"
hkeep "$W8WT" "$A"
eq "F7 ws control: the workspace's .wskit/kit.conf has one line" "$(cfgn "$W8/.wskit/kit.conf")" 1
eq "F7 ws control: the workspace's .wskit/deny-commands has one line" "$(cfgn "$W8/.wskit/deny-commands")" 1
eq "F8 ws: the worktree's own .agent/ws.local.conf, read as it is, has one line" "$(cfgn "$W8WT/.agent/ws.local.conf")" 1
eq "F7 ws: no path has two config lines" "$(cfgdups)" ""
answer config "$W8WT/.agent/ws.local.conf" 5 - '*' '*' 3 -
hook "$GB" "$W8WT" "$(bashp 'echo harmless' "$W8WT")" "$A"
code "F8 ws control: the worktree's own ws.local.conf refused: the bash guard refuses from the worktree" 2
has "F8 ws control: naming that file and kit-info health" "x/\.agent/ws\.local\.conf: kit_config_file exited 5.*kit-info health"
hkeep "$W8WT" "$A"
eq "F8 ws: health in the worktree FAILs naming the worktree's refused file, once" \
  "$(failn "$W8WT/.agent/ws.local.conf")" 1
eq "F8 ws: no path has two config lines" "$(cfgdups)" ""
hook "$GB" "$W8/src/a" "$(bashp 'echo harmless' "$W8/src/a")" "$A"
code "F8 ws control: the bash guard passes in the repo's main checkout (it doesn't read the worktree's file)" 0
health "$W8/src/a" "$A"
hasnt "F8 ws control: and health in the main checkout has no FAIL for the worktree's file" "FAIL config .*ws\.local\.conf"
answer '*' '*' 3 -
unset MOCK_CONFIG_TRUST

echo "# F9: an adapter.sh that exists but can't be read"
for m in web ws; do
  mock "$m"
  A=$(mk "f9-$m" "$MD" "$BASE" 'kit_config_file() { return 3; }' 'kit_test_globs() { return 3; }')
  S="${A%/*}/adapter.sh"
  chmod 000 "$S"
  if [[ -r "$S" ]]; then
    echo "# skip F9 $m: adapter.sh is still readable after chmod 000 (running as root?)"
  else
    pr "$A" kit_config_file
    has "F9 $m control: adapter.sh fails to load" '^failed=0$'
    has "F9 $m: ka_has kit_config_file is true (its text can't be read, so it can't say it's undefined)" '^has=0$'
    has "F9 $m: ka_call kit_config_file returns 99" '^call=99$'
    pr "$A" kit_test_globs
    has "F9 $m: ka_has kit_test_globs is true" '^has=0$'
    has "F9 $m: ka_call kit_test_globs returns 99" '^call=99$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "F9 $m: the bash guard refuses (fail-closed)" 2
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "F9 $m: the test guard refuses an edit of source (fail-closed)" 2
    health "$C" "$A"
    has "F9 $m control: health FAILs: adapter.sh doesn't load" "FAIL .*$NOLOAD"
  fi
  chmod 644 "$S"
done

finish

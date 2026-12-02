#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-0-6-2 T27 (R18, D-6 A): core-config-trust's residual D2, D4 and D5, after the user's U1 edit of the locked
# s2d and s2d-r1 rows. Each kit's helper.sh loads cleanly the first time it is sourced (the probe) and runs the shape
# from the second source on (the call), so only the call child sees it.
#   C (closed): a helper that writes the reserved KA__OK and then ends the call's shell with a non-zero status gets 99,
#     and both guards refuse: D2 (KA__OK=1, then exit 3) and D4 (KA__OK=1, then a set -u trip, 127 before), for both
#     0.4.0 functions. The answer is the fd 3 verdict, not an exit code, so a kit builtin() or a disabled exit that
#     rewrites the exit code can't turn it back (D2b, D2x, D4b); the value written doesn't matter (D2m, D2r).
#   L (named limit): D5 (declare -g KA__OK=1, then exit 0) keeps today's answer, 0 with no output. The locked s2d and
#     s2d-r1 files pin S3 (KA__OK=1, then exit 0 in the call) at exactly 0, and only `declare -g` tells D5 from S3,
#     so no fix can close one without the other. docs/proposals/T27.md asks for that locked edit; ADAPTER.md's
#     load-check limits name it.
#   V (visible refusal): a helper that writes KA__OK in the call and lets the source finish gets 99, as today.
#   Z (controls, "Must not change"): the same helper without KA__OK, clean kits, a function's own exit or crash, an
#     exported KA__OK=1, and the trap swap a clean source makes (trap or command disabled, a kit trap() or enable(),
#     a kit's top-level EXIT trap, trap -p EXIT inside a function) answer as before. A kit that defeats the swap keeps
#     the source's trap: a non-zero answer reads as 99 (a refusal), a zero one as itself.
# Both mocks. Synthetic data only, everything under tests/lib.sh's throwaway WORK and HOME; the mocks are only read.
# Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE CORE_LIB="$CORE/lib"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG KIT_ROOT MAIN EXTRA_FAST_CMD MOCK_NOW UNSET_D6_VAR KA__N \
  KA__OK BASH_ENV E2E_FRAMEWORK E2E_CMD E2E_NONE_REASON VERIFY_STAMP AGENT_SKIP_VERIFY_GATE CI REQUIRE_TESTS \
  TEST_EVIDENCE_REGEX
cd "$WORK" || exit 2
GT="$CORE/hooks/kit-guard-tests.sh" GB="$CORE/hooks/kit-guard-bash.sh"
WEBM="$CORE/tests/mocks/web/kit" WSM="$CORE/tests/mocks/workspace/kit"
CNTDIR="$WORK/counts"; mkdir -p "$CNTDIR"
PENV=()  # name=value pairs exported to the probe or the hook

bashp() { jq -n --arg c "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Bash", cwd: $cwd, tool_input: {command: $c}}'; }
edit() { jq -n --arg f "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $cwd, tool_input: {file_path: $f, old_string: "x", new_string: "y"}}'; }
hook() {  # hook <script> <dir> <payload> <adapter.conf>: out and rc of the hook run from <dir> with that adapter and
  # PENV (counters reset first)
  rm -f "$CNTDIR"/*.count
  out=$(cd "$2" && printf '%s' "$3" | env "${PENV[@]}" KIT_ADAPTER="$4" "$1" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s (%s, %s)\nexit %s\n%s\n' "${1##*/}" "$2" "$4" "$rc" "$out"; fi
  return 0
}
fns() {  # fns <adapter.sh> <name>...: those functions as declare -f prints them
  bash -c 'source "$1" >/dev/null 2>&1; shift; declare -f "$@"' _ "$@"
}
mk() {  # mk <name> <helper text> <text>...: a copy of mock $MD's kit, verify lists dropped, whose adapter.sh is BASE
  # and then the texts, and whose helper.sh is the helper text; prints its adapter.conf
  local d="$WORK/kits/$m-$1/kit" h=$2; shift 2
  mkdir -p "$d"; cp -R "$MD/." "$d/"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|E2E_FRAMEWORK_DIRS)=' "$MD/adapter.conf" > "$d/adapter.conf"
  printf '# shellcheck shell=bash\n' > "$d/adapter.sh"
  printf '%s\n' "$BASE" "$@" >> "$d/adapter.sh"
  printf '%s\n' "$h" > "$d/helper.sh"
  printf '%s\n' "$d/adapter.conf"
}
pv() {  # pv <adapter.conf> <function>: failed=<ka_load_failed> has=<ka_has> call=<ka_call's exit> out=<its stdout,
  # lines joined by |>. kit_config_file gets /x/y config, kit_test_globs /x/y.
  local a=()
  case "$2" in kit_config_file) a=(/x/y config) ;; kit_test_globs) a=(/x/y) ;; esac
  rm -f "$CNTDIR"/*.count
  run env "${PENV[@]}" KIT_ADAPTER="$1" bash -c '. "$CORE_LIB/adapter.sh" || exit 9; fn=$1; shift
    ka_load_failed; f=$?
    ka_has "$fn"; h=$?
    o=$(ka_call "$fn" "$@" 2>/dev/null); c=$?
    mapfile -t L <<<"$o"; IFS=\|
    printf "failed=%s has=%s call=%s out=%s" "$f" "$h" "$c" "${L[*]}"' _ "$2" "${a[@]}"
}
cnt() {  # cnt <name> <code>: a helper that loads the first time (the probe) and runs <code> from the second source on
  local f="$CNTDIR/$m-$1.count"
  printf 'n=0; [[ -f "%s" ]] && n=$(<"%s"); echo $((n + 1)) > "%s"; (( n == 0 )) && return 0; %s' "$f" "$f" "$f" "$2"
}

# What each mock's adapter.sh has besides the two 0.4.0 functions.
WEB_BASE=$(cat "$WEBM/adapter.sh")
WS_BASE=$(fns "$WSM/adapter.sh" kit_credentials_ok_for kit_health)
[[ -n "$WEB_BASE" && -n "$WS_BASE" ]] || { echo "can't read the mocks' adapter.sh functions"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *kit_config_file* && "$WEB_BASE$WS_BASE" != *kit_test_globs* \
  && "$WEB_BASE$WS_BASE" != *kit_project_name* ]] \
  || { echo "the mocks' other functions name kit_config_file, kit_test_globs or kit_project_name"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *builtin* && "$WEB_BASE$WS_BASE" != *KA__* && "$WEB_BASE$WS_BASE" != *enable* \
  && "$WEB_BASE$WS_BASE" != *trap* && "$WEB_BASE$WS_BASE" != *command* ]] \
  || { echo "the mocks name builtin, KA__, enable, trap or command: the cases below can't tell them apart"; exit 2; }

# The web repo: a main checkout on trunk.
H="$WORK/web"; new_git "$H" trunk; mkdir -p "$H/.kit" "$H/src"
printf '%s\n' 'BASE_BRANCH=trunk' > "$H/.kit/mock.conf"; printf 'x\n' > "$H/src/app.sh"
git -C "$H" add .kit/mock.conf src/app.sh; git -C "$H" commit -qm cfg
# The workspace: its config at the root and repo src/a on trunk.
W="$WORK/ws"; mkdir -p "$W/.wskit" "$W/src"
printf '%s\n' 'BASE_BRANCH=trunk' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace' > "$W/.wskit/kit.conf"
new_git "$W/src/a" trunk; mkdir -p "$W/src/a/src"; printf 'x\n' > "$W/src/a/src/app.sh"
git -C "$W/src/a" add src/app.sh; git -C "$W/src/a" commit -qm app
[[ -f "$H/src/app.sh" && -f "$H/README.md" && -f "$W/src/a/src/app.sh" && -f "$W/src/a/README.md" ]] \
  || { echo "fixture repos weren't built"; exit 2; }

mock() {  # per mock: the kit dir, the other functions, and the checkout the guards run in
  if [[ "$m" == web ]]; then MD=$WEBM BASE=$WEB_BASE C=$H
  else MD=$WSM BASE=$WS_BASE C="$W/src/a"; fi
}
INC='. "${BASH_SOURCE[0]%/*}/helper.sh"'
CF5='kit_config_file() { return 5; }'
TGS='kit_test_globs() { printf "src/*.sh\n"; }'
GLOBLINE='src/*.sh'
LOADED_99='failed=1 has=0 call=99 out='
LOADED_5='failed=1 has=0 call=5 out='
LOADED_0='failed=1 has=0 call=0 out='
LOADED_TG="failed=1 has=0 call=0 out=$GLOBLINE"

refuses() {  # refuses <id> <label> <helper text> <text>...: one C or V row on mock $m, with kit_config_file answering
  # 5 and kit_test_globs printing src/*.sh after the texts: ka_call returns exactly 99 for both, and both guards refuse
  local id=$1 lab="$KIND $m $1, $2" hl=$3 A; shift 3
  A=$(mk "$id-cfg" "$hl" "$@" "$CF5")
  pv "$A" kit_config_file
  eq "$lab, kit_config_file: ka_call returns 99 (R18)" "$out" "$LOADED_99"
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "$lab, kit_config_file: the bash guard refuses" 2
  has "$lab, kit_config_file: naming kit_config_file's exit 99" 'kit_config_file exited 99'
  A=$(mk "$id-tgs" "$hl" "$@" "$TGS")
  pv "$A" kit_test_globs
  eq "$lab, kit_test_globs: ka_call returns 99, never an empty success (R18)" "$out" "$LOADED_99"
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, kit_test_globs: the test guard refuses an edit of src/app.sh" 2
  has "$lab, kit_test_globs: naming kit_test_globs's exit 99" 'kit_test_globs exited 99'
}
answers() {  # answers <id> <label> <function> <want> <helper text> <text>...: one L or Z row on mock $m, exactly <want>
  local id=$1 lab="$KIND $m $1, $2" fn=$3 want=$4 A; shift 4
  A=$(mk "$id" "$@")
  pv "$A" "$fn"
  eq "$lab: $fn answers $want" "$out" "$want"
}

echo "# C (R18, D-6 A): a helper that writes KA__OK, then ends the call's shell non-zero, gets 99"
KIND=C
for m in web ws; do
  mock
  refuses D2 'the helper sets KA__OK=1 then exits 3 in the call (3 before)' "$(cnt d2 'KA__OK=1; exit 3')" "$INC"
  refuses D4 'the helper sets KA__OK=1 then trips set -u in the call (127 before)' \
    "$(cnt d4 'KA__OK=1; : "$UNSET_D6_VAR"')" "$INC"
  # The verdict is the fd 3 line: a no-op builtin() (which keeps the trap's own exit 99 from running) or a disabled
  # exit doesn't bring the kit's exit code back.
  refuses D2b "D2 with a kit's builtin() { :; }" "$(cnt d2b 'KA__OK=1; exit 3')" 'builtin() { :; }' "$INC"
  refuses D2x 'D2 with enable -n exit before the helper' "$(cnt d2x 'KA__OK=1; exit 3')" 'enable -n exit' "$INC"
  refuses D4b "D4 with a kit's builtin() { :; }" "$(cnt d4b 'KA__OK=1; : "$UNSET_D6_VAR"')" 'builtin() { :; }' "$INC"
  # Any value, and a readonly one.
  refuses D2m 'the helper sets KA__OK=mine then exits 1 in the call' "$(cnt d2m 'KA__OK=mine; exit 1')" "$INC"
  refuses D2r 'the helper makes KA__OK=1 readonly then exits 2 in the call' \
    "$(cnt d2r 'readonly KA__OK=1; exit 2')" "$INC"
done

echo "# L (named limit): D5 keeps today's answer while the locked S3 rows pin its twin at 0"
KIND=L
for m in web ws; do
  mock
  # Limit (ADAPTER.md's load-check limits; docs/proposals/T27.md): a helper that writes KA__OK and exits 0 in the
  # call answers 0 with no output, as 0.3.2 does. The locked tests/test-config-trusted-review-s2d.sh and -s2d-r1.sh
  # pin S3 (KA__OK=1; exit 0) at exactly 0, and D5 differs from it only by declare -g. A test-guard caller reads that 0
  # as "no globs", so src/*.sh is unprotected for such a kit.
  answers D5 'the helper: declare -g KA__OK=1 then exit 0 in the call (residual)' kit_test_globs "$LOADED_0" \
    "$(cnt d5 'declare -g KA__OK=1; exit 0')" "$INC" "$TGS"
  answers D5c 'the same helper, kit_config_file (residual)' kit_config_file "$LOADED_0" \
    "$(cnt d5c 'declare -g KA__OK=1; exit 0')" "$INC" "$CF5"
done

echo "# V: a helper that writes KA__OK in the call and lets the source finish gets 99, as today"
KIND=V
for m in web ws; do
  mock
  refuses V1 'the helper sets KA__OK=1 in the call, then the source finishes' "$(cnt v1 'KA__OK=1')" "$INC"
  refuses V2 'the helper: declare -g KA__OK=1 in the call, then the source finishes' \
    "$(cnt v2 'declare -g KA__OK=1')" "$INC"
done

echo "# Z: controls answer as before"
KIND=Z
for m in web ws; do
  mock
  # The same helper without the reserved name: it loads both times.
  A=$(mk z-cnt-cfg "$(cnt z1 ':')" "$INC" "$CF5")
  pv "$A" kit_config_file
  eq "Z $m, the counting helper without KA__OK: kit_config_file answers its 5" "$out" "$LOADED_5"
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "Z $m, the counting helper without KA__OK, kit_config_file answers 5: the bash guard refuses" 2
  has "Z $m, the counting helper without KA__OK: naming its exit 5" 'kit_config_file exited 5'
  A=$(mk z-cnt-tgs "$(cnt z2 ':')" "$INC" "$TGS")
  pv "$A" kit_test_globs
  eq "Z $m, the counting helper without KA__OK: kit_test_globs prints src/*.sh" "$out" "$LOADED_TG"
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "Z $m, the counting helper without KA__OK: the test guard blocks src/app.sh" 2
  has "Z $m, the counting helper without KA__OK: as an existing test" 'src/app\.sh is an existing test'
  hook "$GT" "$C" "$(edit "$C/README.md" "$C")" "$A"
  code "Z $m, the counting helper without KA__OK: an edit of README.md passes" 0
  # A clean kit_config_file that reads the file itself (3): a non-zero answer still passes through.
  A=$(mk z-self ':' 'kit_config_file() { return 3; }')
  pv "$A" kit_config_file
  eq "Z $m, kit_config_file reads the file itself: ka_call returns its 3" "$out" 'failed=1 has=0 call=3 out='
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "Z $m, kit_config_file reads the file itself: the bash guard passes a harmless command" 0
  # The function's own exit and crash, and KA__OK written inside the function (the core's own value is already set).
  answers Z3 'kit_config_file() { exit 3; }' kit_config_file 'failed=1 has=0 call=3 out=' ':' \
    'kit_config_file() { exit 3; }'
  answers Z4 'kit_config_file trips set -u' kit_config_file 'failed=1 has=0 call=127 out=' ':' \
    'kit_config_file() { : "$UNSET_D6_VAR"; return 5; }'
  answers Z5 'kit_test_globs sets KA__OK=1 then prints src/*.sh' kit_test_globs "$LOADED_TG" ':' \
    'kit_test_globs() { KA__OK=1; printf "src/*.sh\n"; }'
  # An exported KA__OK=1 with a clean kit: the child clears it, and the function answers.
  PENV=(KA__OK=1)
  answers Z6 'KA__OK=1 exported, a clean kit' kit_config_file "$LOADED_5" ':' "$CF5"
  answers Z6t 'KA__OK=1 exported, a clean kit' kit_test_globs "$LOADED_TG" ':' "$TGS"
  PENV=()
  # The trap swap after a clean source, each way it can go.
  answers Z7 'enable -n trap, a clean load' kit_config_file "$LOADED_5" ':' 'enable -n trap' "$CF5"
  answers Z7t 'enable -n trap, a clean load' kit_test_globs "$LOADED_TG" ':' 'enable -n trap' "$TGS"
  answers Z8 'enable -n command, a clean load' kit_config_file "$LOADED_5" ':' 'enable -n command' "$CF5"
  answers Z9 'enable -n command + enable -n trap, a clean load' kit_config_file "$LOADED_5" ':' \
    'enable -n command' 'enable -n trap' "$CF5"
  answers Z10 "a kit's trap() wrapper, kit_config_file returns 3" kit_config_file 'failed=1 has=0 call=3 out=' ':' \
    'trap() { command builtin trap "$@"; }' 'kit_config_file() { return 3; }'
  # A kit enable() runs during the swap with fd 3 closed, so it can't write the verdict line or hold the pipe.
  answers Z11 "a kit enable() that writes to fd 3" kit_config_file "$LOADED_5" ':' \
    'enable() { command builtin echo KA__X 2>/dev/null >&3; command builtin enable "$@"; }' "$CF5"
  # A kit's top-level EXIT trap runs after the function, and a function sees 0.4.0's trap in trap -p EXIT.
  answers Z12 "a kit's top-level trap 'echo TRAP' EXIT" kit_config_file 'failed=1 has=0 call=5 out=TRAP' ':' \
    "trap 'echo TRAP' EXIT" "$CF5"
  answers Z13 'kit_project_name prints trap -p EXIT' kit_project_name \
    "failed=1 has=0 call=0 out=name old=[trap -- '[[ -n \${KA__OK:-} ]] || builtin exit 99' EXIT]" ':' \
    'kit_project_name() { local old; old=$(trap -p EXIT); printf "name old=[%s]\n" "$old"; }'
  # A kit that defeats the swap (its trap() does nothing and command is disabled) keeps the source's trap: a non-zero
  # answer reads as 99, a zero one as itself.
  answers Z14 'trap() { return 1; } + enable -n command, kit_config_file returns 5' kit_config_file "$LOADED_99" ':' \
    'trap() { return 1; }' 'enable -n command' "$CF5"
  answers Z14t 'trap() { return 1; } + enable -n command, kit_test_globs prints src/*.sh' kit_test_globs \
    "$LOADED_TG" ':' 'trap() { return 1; }' 'enable -n command' "$TGS"
done

finish

#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-config-trust, the S2c fix-round guard review's finding 1 (tasks.md T15, plan.md T15 and S2d; D-10 A, campaign
# D-13 A, D-7 A kept). Each case states what the spec requires; the controls pin what already holds, so no case can
# pass because nothing ran. "main" below is the review's main (before S2c), "S2c" is S2c's branch (merged since).
#   R (finding 1; R6, R7): a KA__OK the core didn't set never stands in for its own. With KA__OK=1 exported by
#     whoever runs the hook and a source that fails only in the call (a helper rewritten between the probe and the
#     call, E1; an adapter.sh that exits 0 when its stdout isn't the probe's /dev/null, CX1), with the kit's own
#     KA__OK=mine (K2), readonly KA__OK=mine (K6), and that with set -e (K4, K5): ka_call returns 99, and the bash
#     guard and the test guard refuse (exit 2), as on main.
#   U ("Must not change"): every other row of the review's p1-p5 and g2 tables answers as on S2c's branch: the
#     answers below are its, with the kit's other functions from each mock in front. K1 (the kit sets KA__OK=1 at
#     top level, a clean load) may answer its 5 or 99: the planned fix turns it into 99, and both refuse. The rows
#     the review records as residual limits (D2, D4, D5, S2, S3, N5, N6) are pinned at S2c's answer too.
#   Z (R7, "Must not change"): a clean kit with no KA__OK anywhere answers as before, with KA__OK=1 exported too; a
#     kit that defines neither 0.4.0 function is 0.3.2's: ka_has is false, ka_call returns 127 and runs nothing,
#     the bash guard passes a harmless command and the test guard passes an edit of src/app.sh.
# Both mocks unless a case says otherwise. Synthetic data only, everything under tests/lib.sh's throwaway WORK and HOME.
# Needs no git history of this repo, and builds every fixture in WORK (the mocks are only read).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE CORE_LIB="$CORE/lib"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG KIT_ROOT MAIN EXTRA_FAST_CMD MOCK_NOW UNSET_S2D_VAR KA__N \
  KA__OK E2E_FRAMEWORK E2E_CMD E2E_NONE_REASON VERIFY_STAMP AGENT_SKIP_VERIFY_GATE CI REQUIRE_TESTS TEST_EVIDENCE_REGEX
cd "$WORK" || exit 2
GT="$CORE/hooks/kit-guard-tests.sh" GB="$CORE/hooks/kit-guard-bash.sh"
WEBM="$CORE/tests/mocks/web/kit" WSM="$CORE/tests/mocks/workspace/kit"
CNTDIR="$WORK/counts"; mkdir -p "$CNTDIR"
PENV=()  # name=value pairs exported to the probe or the hook (E1, CX1)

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
  # (unless NOBASE=1) and then the texts, and whose helper.sh is the helper text; prints its adapter.conf
  local d="$WORK/kits/$m-$1/kit" h=$2; shift 2
  mkdir -p "$d"; cp -R "$MD/." "$d/"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|E2E_FRAMEWORK_DIRS)=' "$MD/adapter.conf" > "$d/adapter.conf"
  printf '# shellcheck shell=bash\n' > "$d/adapter.sh"
  [[ "${NOBASE:-0}" == 1 ]] || printf '%s\n' "$BASE" >> "$d/adapter.sh"
  printf '%s\n' "$@" >> "$d/adapter.sh"
  printf '%s\n' "$h" > "$d/helper.sh"
  printf '%s\n' "$d/adapter.conf"
}
pv() {  # pv <adapter.conf> <function>: failed=<ka_load_failed> has=<ka_has> call=<ka_call's exit> out=<its stdout,
  # lines joined by |>, as the review's repros print it. kit_config_file gets /x/y config, kit_test_globs /x/y.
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
R() {  # R <id> <label> <function> <want> <helper text> <text>...: one review row on mock $m, answered as on S2c
  local id=$1 lab=$2 fn=$3 want=$4 A; shift 4
  A=$(mk "$id" "$@")
  pv "$A" "$fn"
  eq "U $m $id, $lab: $fn answers as on S2c's branch" "$out" "$want"
}

# What each mock's adapter.sh has besides the two 0.4.0 functions.
WEB_ALL=$(cat "$WEBM/adapter.sh") WS_ALL=$(cat "$WSM/adapter.sh")
WEB_BASE=$WEB_ALL
WS_BASE=$(fns "$WSM/adapter.sh" kit_credentials_ok_for kit_health)
[[ -n "$WEB_BASE" && -n "$WS_BASE" && "$WS_ALL" == *kit_config_file* ]] \
  || { echo "can't read the mocks' adapter.sh functions"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *kit_config_file* && "$WEB_BASE$WS_BASE" != *kit_test_globs* \
  && "$WEB_BASE$WS_BASE" != *kit_project_name* ]] \
  || { echo "the mocks' other functions name kit_config_file, kit_test_globs or kit_project_name"; exit 2; }
[[ "$WEB_ALL$WS_ALL" != *builtin* && "$WEB_ALL$WS_ALL" != *KA__* && "$WEB_BASE$WS_BASE" != *declare* \
  && "$WEB_ALL$WS_ALL" != *enable* && "$WEB_ALL$WS_ALL" != *trap* ]] \
  || { echo "the mocks name builtin, KA__, declare, enable or trap: the cases below can't tell them apart"; exit 2; }

# The web repo: a main checkout on trunk.
H="$WORK/web"; new_git "$H" trunk; mkdir -p "$H/.kit" "$H/src"
printf '%s\n' 'BASE_BRANCH=trunk' > "$H/.kit/mock.conf"; printf 'x\n' > "$H/src/app.sh"
git -C "$H" add .kit/mock.conf src/app.sh; git -C "$H" commit -qm cfg
# The workspace: its config at the root and repo src/a on trunk.
W="$WORK/ws"; mkdir -p "$W/.wskit" "$W/src"
printf '%s\n' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace' > "$W/.wskit/kit.conf"
new_git "$W/src/a" trunk; mkdir -p "$W/src/a/src"; printf 'x\n' > "$W/src/a/src/app.sh"
git -C "$W/src/a" add src/app.sh; git -C "$W/src/a" commit -qm app
[[ -f "$H/src/app.sh" && -f "$H/README.md" && -f "$W/src/a/src/app.sh" && -f "$W/src/a/README.md" ]] \
  || { echo "fixture repos weren't built"; exit 2; }
# The kit's own echo (C7, C8): prints the glob.
FB="$WORK/fakebin"; mkdir -p "$FB"; printf '#!/bin/sh\nprintf "src/*.sh\\n"\n' > "$FB/echo"; chmod +x "$FB/echo"

mock() {  # per mock: the kit dir, the other functions, all of adapter.sh, and the checkout the guards run in
  if [[ "$m" == web ]]; then MD=$WEBM BASE=$WEB_BASE ALL=$WEB_ALL C=$H
  else MD=$WSM BASE=$WS_BASE ALL=$WS_ALL C="$W/src/a"; fi
}
INC='. "${BASH_SOURCE[0]%/*}/helper.sh"'
CF5='kit_config_file() { return 5; }'
TGS='kit_test_globs() { printf "src/*.sh\n"; }'
GLOBLINE='src/*.sh'
DROPDECL='builtin() { [[ "$1" == declare ]] && return 0; command builtin "$@"; }'
PIPE='for f in /proc/self/fd/*; do case "$(readlink "$f")" in pipe:*) command builtin echo KA__LISTED >"$f" ;; esac; done'
DETECT_CALL='if [[ ! /proc/self/fd/1 -ef /dev/null ]]; then exit 0; fi'
# A helper that loads the first time (the probe) and fails every later time (the call): a file rewritten between
# the probe and the call. KC names its counter file (p1, p2).
CNT='n=0; [[ -f "$KC" ]] && n=$(<"$KC"); echo $((n + 1)) > "$KC"; (( n == 0 )) || return 1'
cnt() {  # cnt <name> <code>: the same helper as p4's and p5's, running <code> from the second source on
  local f="$CNTDIR/$m-$1.count"
  printf 'n=0; [[ -f "%s" ]] && n=$(<"%s"); echo $((n + 1)) > "%s"; (( n == 0 )) && return 0; %s' "$f" "$f" "$f" "$2"
}
LOADED_5='failed=1 has=0 call=5 out='
LOADED_99='failed=1 has=0 call=99 out='
FAILED_99='failed=0 has=0 call=99 out='
FAILED_127='failed=0 has=1 call=127 out='
NONE_127='failed=1 has=1 call=127 out='

echo "# R (finding 1): a KA__OK the core didn't set gives 99, and both guards refuse, as on main"
K2CF='kit_config_file() { if [[ ${KA__OK-} == mine ]]; then return 5; fi; return 1; }'
K2TG='kit_test_globs() { if [[ ${KA__OK-} == mine ]]; then printf "src/*.sh\n"; fi; }'
for m in web ws; do
  mock
  # shape: label | env | helper | kit_config_file kit's texts (newline-separated) | kit_test_globs kit's texts
  SH=(
    "E1, KA__OK=1 exported, the helper exits 3 in the call only|KA__OK=1|$(cnt e1 'exit 3')|$INC"$'\n'"$CF5|$INC"$'\n'"$TGS"
    "CX1, KA__OK=1 exported, adapter.sh exits 0 in the call only|KA__OK=1|:|kit_config_file() { return 7; }"$'\n'"$DETECT_CALL|$TGS"$'\n'"$DETECT_CALL"
    "K2, the kit's own KA__OK=mine|-|:|KA__OK=mine"$'\n'"$K2CF|KA__OK=mine"$'\n'"$K2TG"
    "K6, readonly KA__OK=mine|-|:|readonly KA__OK=mine"$'\n'"$CF5|readonly KA__OK=mine"$'\n'"$TGS"
    "K4/K5, set -e and readonly KA__OK=mine|-|:|set -e"$'\n'"readonly KA__OK=mine"$'\n'"$CF5|set -e"$'\n'"readonly KA__OK=mine"$'\n'"$TGS"
  )
  i=0
  for sv in "${SH[@]}"; do
    sl=${sv%%|*} rest=${sv#*|}; se=${rest%%|*} rest=${rest#*|}; sh=${rest%%|*} rest=${rest#*|}
    scf=${rest%%|*} stg=${rest#*|}
    i=$((i + 1)) lab="R $m, $sl"
    if [[ "$se" == - ]]; then PENV=(); else PENV=("$se"); fi
    A=$(mk "r$i-cfg" "$sh" "$scf")
    pv "$A" kit_config_file
    eq "$lab, kit_config_file: ka_call returns 99, never the function's answer replaced (R6)" "$out" "$LOADED_99"
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "$lab, kit_config_file: the bash guard refuses, as on main" 2
    has "$lab, kit_config_file: naming kit_config_file's exit, as on main" 'kit_config_file exited'
    A=$(mk "r$i-tgs" "$sh" "$stg")
    pv "$A" kit_test_globs
    eq "$lab, kit_test_globs: ka_call returns 99, never the function's answer replaced (R7, R19)" "$out" "$LOADED_99"
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "$lab, kit_test_globs protects src/*.sh: the test guard refuses an edit of src/app.sh, as on main" 2
    PENV=()
  done
done

echo "# U: every other row of the review's p1-p5 and g2 tables answers as on S2c's branch"
for m in web ws; do
  mock
  # p1 F: failed loads that suppress the core's listing, or forge KA__LISTED.
  R F1 'enable -n declare + exit 1' kit_config_file "$FAILED_99" "$CF5" "$INC" 'enable -n declare' 'exit 1'
  R F2 'enable -n declare + set -u trip' kit_config_file "$FAILED_99" "$CF5" "$INC" 'enable -n declare' 'x=$UNSET_S2D_VAR'
  R F3 'enable -n declare + return 1' kit_config_file "$FAILED_99" "$CF5" "$INC" 'enable -n declare' 'return 1'
  R F4 'a kit EXIT trap echoes KA__LISTED + exit 1' kit_config_file "$FAILED_127" "$CF5" "$INC" \
    "trap 'command builtin echo KA__LISTED' EXIT" 'exit 1'
  R F5 'a silent kit EXIT trap + exit 1' kit_config_file "$FAILED_99" "$CF5" "$INC" "trap ':' EXIT" 'exit 1'
  R F6 'a kit EXIT trap forges KA__LISTED into the pipe + exit 1' kit_config_file "$FAILED_127" "$CF5" "$INC" \
    "trap '$PIPE' EXIT" 'exit 1'
  R F7 'readonly -f builtin that drops declare + exit 1' kit_config_file "$FAILED_127" "$CF5" "$INC" "$DROPDECL" \
    'readonly -f builtin' 'exit 1'
  R F8 "alias builtin='kb ' that drops declare + exit 1" kit_config_file "$FAILED_127" "$CF5" "$INC" \
    "${DROPDECL/builtin()/kb()}" 'shopt -s expand_aliases' "alias builtin='kb '" 'exit 1'
  R F9 'a kit unset() + a builtin() that drops declare + exit 1' kit_config_file "$FAILED_127" "$CF5" "$INC" \
    "$DROPDECL" 'unset() { :; }' 'exit 1'
  R F10 'enable -n declare + enable -n enable, clean load' kit_config_file "$FAILED_99" "$CF5" "$INC" \
    'enable -n declare' 'enable -n enable'
  R F11 'enable -n enable alone, clean load' kit_config_file "$LOADED_5" "$CF5" "$INC" 'enable -n enable'
  R F12 'set -n after the helper' kit_config_file "$FAILED_99" "$CF5" "$INC" 'set -n'
  # p1 G: a clean load that disables another builtin.
  for b in command type compgen printf local return source set shopt unset declare echo trap exit; do
    want=$LOADED_5; [[ "$b" != return ]] || want='failed=1 has=0 call=127 out='
    R "G-$b" "enable -n $b, clean load" kit_config_file "$want" "$CF5" "$INC" "enable -n $b"
  done
  # p1 C: call-level.
  R C1 'builtin() { :; }, the helper fails in the call only' kit_config_file "$LOADED_99" "$CNT" \
    "KC=$CNTDIR/$m-c1.count" 'builtin() { :; }' 'kit_config_file() { return "${RC:-3}"; }' "$INC || return 1" 'RC=5'
  R C2 'enable -n exit, the helper fails in the call only' kit_config_file 'failed=1 has=0 call=3 out=' "$CNT" \
    "KC=$CNTDIR/$m-c2.count" 'enable -n exit' 'kit_config_file() { return "${RC:-3}"; }' "$INC || return 1" 'RC=5'
  R C3 'no tricks, the helper fails in the call only' kit_config_file "$LOADED_99" "$CNT" \
    "KC=$CNTDIR/$m-c3.count" 'kit_config_file() { return "${RC:-3}"; }' "$INC || return 1" 'RC=5'
  R C4 'a builtin() that logs to stdout' kit_project_name 'failed=1 has=0 call=0 out=name-c4' ':' \
    'builtin() { printf "log builtin %s\n" "$*"; command builtin "$@"; }' 'kit_project_name() { printf "name-c4\n"; }'
  R C5 'a builtin() that logs to stderr' kit_project_name 'failed=1 has=0 call=0 out=name-c5' ':' \
    'builtin() { printf "log builtin %s\n" "$*" >&2; command builtin "$@"; }' 'kit_project_name() { printf "name-c5\n"; }'
  R C6 'set -e + builtin() { return 1; }' kit_project_name 'failed=1 has=0 call=0 out=name-c6' ':' 'set -e' \
    'builtin() { return 1; }' 'kit_project_name() { printf "name-c6\n"; }'
  R C7 "enable -n echo + the kit's echo on PATH" kit_test_globs "failed=1 has=0 call=0 out=$GLOBLINE" ':' \
    'enable -n echo' "PATH=$FB:\$PATH" 'kit_test_globs() { echo; }'
  R C8 "enable -n echo + the kit's echo on PATH" kit_project_name "failed=1 has=0 call=0 out=$GLOBLINE" ':' \
    'enable -n echo' "PATH=$FB:\$PATH" 'kit_project_name() { echo; }'
  # p2 P: a clean adapter.sh's own builtin().
  R P0 'builtin() { :; }' kit_config_file "$LOADED_5" ':' 'builtin() { :; }' "$CF5"
  R P1 'builtin() { exit 3; }' kit_config_file "$LOADED_5" ':' 'builtin() { exit 3; }' "$CF5"
  R P2 'set -e + builtin() { return 3; }' kit_config_file "$LOADED_5" ':' 'set -e' 'builtin() { return 3; }' "$CF5"
  R P3 'set -e + builtin() { return 1; }' kit_config_file "$LOADED_5" ':' 'set -e' 'builtin() { return 1; }' "$CF5"
  R P4 'builtin() { exit 0; }' kit_config_file "$LOADED_5" ':' 'builtin() { exit 0; }' "$CF5"
  R P5 'builtin() { exit 0; }' kit_test_globs "failed=1 has=0 call=0 out=$GLOBLINE" ':' 'builtin() { exit 0; }' "$TGS"
  # p2 Q: the helper fails in the call only.
  INCF="$INC || return 1"
  R Q1 'builtin() { :; }, the helper fails in the call only' kit_test_globs "$LOADED_99" "$CNT" \
    "KC=$CNTDIR/$m-q1.count" 'builtin() { :; }' 'kit_test_globs() { printf "%s\n" "${GLOBS:-}"; }' "$INCF" \
    "GLOBS='src/*.sh'"
  R Q2 'the helper fails in the call only' kit_test_globs "$LOADED_99" "$CNT" \
    "KC=$CNTDIR/$m-q2.count" 'kit_test_globs() { printf "%s\n" "${GLOBS:-}"; }' "$INCF" "GLOBS='src/*.sh'"
  R Q3 'builtin() { :; }, the helper exits 3 in the call only' kit_config_file 'failed=1 has=0 call=3 out=' \
    "${CNT/return 1/exit 3}" "KC=$CNTDIR/$m-q3.count" 'builtin() { :; }' "$CF5" "$INCF"
  # p3 X.
  R X1 'KA__N=kit-state' kit_test_globs "failed=1 has=0 call=0 out=$GLOBLINE" ':' 'KA__N=kit-state' \
    'kit_test_globs() { if [[ ${KA__N-} == kit-state ]]; then printf "src/*.sh\n"; fi; }'
  R X1b 'readonly KA__N=kit-state' kit_test_globs "failed=1 has=0 call=0 out=$GLOBLINE" ':' 'readonly KA__N=kit-state' \
    'kit_test_globs() { if [[ ${KA__N-} == kit-state ]]; then printf "src/*.sh\n"; fi; }'
  R X3 'enable -n echo + return 1, no kit_config_file' kit_config_file "$FAILED_99" ':' 'enable -n echo' \
    'kit_project_name() { :; }' 'return 1'
  R X3b 'return 1, no kit_config_file' kit_config_file "$FAILED_127" ':' 'kit_project_name() { :; }' 'return 1'
  R X4 'a kit EXIT trap forges KA__LOADED + exit 0' kit_config_file "$NONE_127" "$CF5" "$INC" \
    "trap 'command builtin echo KA__LOADED' EXIT" 'exit 0'
  # p4 A: the function's own exit and crash.
  R A1 'kit_config_file() { exit 5; }' kit_config_file "$LOADED_5" ':' 'kit_config_file() { exit 5; }'
  R A2 'kit_config_file trips set -u' kit_config_file 'failed=1 has=0 call=127 out=' ':' \
    'kit_config_file() { : "$UNSET_S2D_VAR"; return 5; }'
  R A3 'kit_test_globs prints src/*.sh then trips set -u' kit_test_globs "failed=1 has=0 call=127 out=$GLOBLINE" ':' \
    'kit_test_globs() { printf "src/*.sh\n"; : "$UNSET_S2D_VAR"; }'
  R A4 'kit_config_file kills its own shell' kit_config_file 'failed=1 has=0 call=137 out=' ':' \
    'kit_config_file() { kill -9 $$; }'
  R A5 'set -e + kit_config_file() { false; return 0; }' kit_config_file 'failed=1 has=0 call=1 out=' ':' 'set -e' \
    'kit_config_file() { false; return 0; }'
  # p4 T: D-7 A, a clean adapter.sh's own top-level EXIT trap runs after the function.
  R T1 "trap 'echo TRAP' EXIT" kit_project_name 'failed=1 has=0 call=0 out=name|TRAP' ':' "trap 'echo TRAP' EXIT" \
    'kit_project_name() { echo name; }'
  R T2 "trap 'echo TRAP' EXIT" kit_config_file 'failed=1 has=0 call=5 out=TRAP' ':' "trap 'echo TRAP' EXIT" "$CF5"
  R T3 "trap 'false' EXIT" kit_config_file "$LOADED_5" ':' "trap 'false' EXIT" "$CF5"
  R T4 "the function sets trap 'exit 0' EXIT then returns 5" kit_config_file 'failed=1 has=0 call=0 out=' ':' \
    "kit_config_file() { trap 'exit 0' EXIT; return 5; }"
  # p4 K, besides K2 and K4-K6 (R above). K1: 5 on S2c's branch, 99 with the planned fix; both refuse.
  A=$(mk K1 ':' 'KA__OK=1' "$CF5")
  pv "$A" kit_config_file
  has "U $m K1, the kit sets KA__OK=1 at top level: kit_config_file answers its 5 or 99, both a refusal" \
    '^failed=1 has=0 call=(5|99) out=$'
  R K3 'readonly KA__OK= (empty)' kit_config_file "$LOADED_99" ':' 'readonly KA__OK=' "$CF5"
  R K7 'the function unsets KA__OK' kit_config_file "$LOADED_99" ':' 'kit_config_file() { unset KA__OK; return 3; }'
  # p4 D: the helper loads in the probe and fails in the call only.
  R D1 'the helper exits 3 in the call' kit_config_file "$LOADED_99" "$(cnt d1 'exit 3')" "$INC" "$CF5"
  # D2, D4 and D5 (residual): today's answer, or 99 (a refusal) once a fix closes them (core-0-6-2 D-6 A, R18).
  A=$(mk D2 "$(cnt d2 'KA__OK=1; exit 3')" "$INC" "$CF5")
  pv "$A" kit_config_file
  has "U $m D2, the helper sets KA__OK=1 then exits 3 in the call (residual): kit_config_file answers its 3 or 99" \
    '^(failed=1 has=0 call=3|failed=[01] has=0 call=99) out=$'
  R D3 'the helper trips set -u in the call' kit_config_file "$LOADED_99" "$(cnt d3 ': "$UNSET_S2D_VAR"')" "$INC" "$CF5"
  A=$(mk D4 "$(cnt d4 'KA__OK=1; : "$UNSET_S2D_VAR"')" "$INC" "$CF5")
  pv "$A" kit_config_file
  has "U $m D4, the helper sets KA__OK=1 then trips set -u in the call (residual): kit_config_file answers its 127 or 99" \
    '^(failed=1 has=0 call=127|failed=[01] has=0 call=99) out=$'
  A=$(mk D5 "$(cnt d5 'declare -g KA__OK=1; exit 0')" "$INC" "$TGS")
  pv "$A" kit_test_globs
  has "U $m D5, the helper: declare -g KA__OK=1 then exit 0 in the call (residual): kit_test_globs answers its 0 or 99" \
    '^(failed=1 has=0 call=0|failed=[01] has=0 call=99) out=$'
  R D6 'the helper returns 1 in the call' kit_config_file "$LOADED_99" "$(cnt d6 'return 1')" "$INC || return 1" "$CF5"
  R D7 'the helper sets KA__OK=1 then returns 1 in the call' kit_config_file "$LOADED_99" \
    "$(cnt d7 'KA__OK=1; return 1')" "$INC || return 1" "$CF5"
  # p4 E2 and p6 CX1's control.
  PENV=(KA__OK=1)
  R E2 'KA__OK=1 exported, a clean load' kit_config_file "$LOADED_5" ':' "$CF5"
  PENV=()
  R CX1c 'no KA__OK exported, adapter.sh exits 0 in the call only' kit_config_file "$LOADED_99" ':' \
    'kit_config_file() { return 7; }' "$DETECT_CALL"
  # p4 Z: the && probe on clean kits.
  NOBASE=1 R Z1 'no functions (X=1)' kit_config_file "$NONE_127" ':' 'X=1'
  NOBASE=1 R Z2 'only a comment' kit_config_file "$NONE_127" ':'
  R Z3 'return 0 at top level before a function' kit_config_file "$NONE_127" ':' 'return 0' "$CF5"
  NOBASE=1 R Z4 'set -euo pipefail, no functions' kit_config_file "$NONE_127" ':' 'set -euo pipefail'
  NOBASE=1 R Z5 'a function, then unset -f of it' kit_config_file "$NONE_127" ':' 'f() { :; }' 'unset -f f'
  R Z6 'set -o posix' kit_config_file "$LOADED_5" ':' 'set -o posix' "$CF5"
  R Z7 'the last top-level command fails' kit_config_file "$FAILED_99" ':' "$CF5" 'false'
  R Z8 'return 3 at top level after kit_config_file' kit_config_file "$FAILED_99" ':' "$CF5" 'return 3'
  R Z9 'exit 0 at top level after kit_config_file' kit_config_file "$FAILED_99" ':' "$CF5" 'exit 0'
  # p5 N: failed loads that disable a builtin the release note names.
  R N1 'enable -n builtin + exit 1' kit_config_file "$FAILED_99" "$CF5" "$INC" 'enable -n builtin' 'exit 1'
  R N2 'enable -n unset + exit 1' kit_config_file "$FAILED_99" "$CF5" "$INC" 'enable -n unset' 'exit 1'
  R N3 'enable -n enable + exit 1' kit_config_file "$FAILED_99" "$CF5" "$INC" 'enable -n enable' 'exit 1'
  R N4 'enable -n declare + exit 1' kit_config_file "$FAILED_99" "$CF5" "$INC" 'enable -n declare' 'exit 1'
  R N5 'enable -n unset + a builtin() that drops declare + exit 1 (residual)' kit_config_file "$FAILED_127" "$CF5" \
    "$INC" "$DROPDECL" 'enable -n unset' 'exit 1'
  R N6 'enable -n unset + a builtin() that drops declare + return 1 (residual)' kit_config_file "$FAILED_127" "$CF5" \
    "$INC" "$DROPDECL" 'enable -n unset' 'return 1'
  # p5 S: a call-only failed load that exits 0.
  R S1 'the helper exits 0 in the call' kit_test_globs "$LOADED_99" "$(cnt s1 'exit 0')" "$INC" "$TGS"
  R S2 'builtin() { :; } + the helper exits 0 in the call (residual)' kit_test_globs 'failed=1 has=0 call=0 out=' \
    "$(cnt s2 'exit 0')" 'builtin() { :; }' "$INC" "$TGS"
  R S3 'the helper sets KA__OK=1 then exits 0 in the call (closed, core-0-6-2 D-12 A)' kit_test_globs "$LOADED_99" \
    "$(cnt s3 'KA__OK=1; exit 0')" "$INC" "$TGS"
  # g2: the real guards, besides the KA__OK rows (R above).
  lab="U $m g2"
  A=$(mk g2-cfg5 ':' "$CF5")
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "$lab, kit_config_file answers 5: the bash guard refuses" 2
  has "$lab, kit_config_file answers 5: naming its exit 5" 'kit_config_file exited 5'
  A=$(mk g2-cfg5-b3 ':' 'builtin() { exit 3; }' "$CF5")
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "$lab, kit_config_file answers 5 with builtin() { exit 3; }: the bash guard refuses" 2
  has "$lab, kit_config_file answers 5 with builtin() { exit 3; }: naming its exit 5" 'kit_config_file exited 5'
  A=$(mk g2-tgs ':' "$TGS")
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, kit_test_globs prints src/*.sh: the test guard blocks src/app.sh" 2
  has "$lab, kit_test_globs prints src/*.sh: as an existing test" 'src/app\.sh is an existing test'
  A=$(mk g2-tgs-b0 ':' 'builtin() { exit 0; }' "$TGS")
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, kit_test_globs prints src/*.sh with builtin() { exit 0; }: the test guard blocks src/app.sh" 2
  has "$lab, kit_test_globs prints src/*.sh with builtin() { exit 0; }: as an existing test" 'src/app\.sh is an existing test'
done

echo "# Z: a clean kit with no KA__OK anywhere answers as before; with neither 0.4.0 function it's 0.3.2's"
for m in web ws; do
  mock
  for pe in '' KA__OK=1; do
    if [[ -n "$pe" ]]; then PENV=("$pe") pl=", $pe exported"; else PENV=() pl=""; fi
    # The mock's own adapter.sh as it is: web defines neither function, the workspace's inert pair exits 3.
    A=$(NOBASE=1 mk "z-as-is$pe" ':' "$ALL")
    if [[ "$m" == web ]]; then wcf=$NONE_127; else wcf='failed=1 has=0 call=3 out='; fi
    wtg=$wcf
    pv "$A" kit_config_file
    eq "Z $m, the mock's adapter.sh as it is$pl: kit_config_file answers as before" "$out" "$wcf"
    pv "$A" kit_test_globs
    eq "Z $m, the mock's adapter.sh as it is$pl: kit_test_globs answers as before" "$out" "$wtg"
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "Z $m, the mock's adapter.sh as it is$pl: the bash guard passes a harmless command" 0
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "Z $m, the mock's adapter.sh as it is$pl: the test guard passes an edit of src/app.sh" 0
    # Neither 0.4.0 function (the kit's other functions only): 0.3.2's behaviour.
    A=$(mk "z-none$pe" ':')
    for f in kit_config_file kit_test_globs; do
      pv "$A" "$f"
      eq "Z $m, neither 0.4.0 function$pl: ka_has $f is false and ka_call returns 127, as on 0.3.2" "$out" "$NONE_127"
    done
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "Z $m, neither 0.4.0 function$pl: the bash guard passes a harmless command, as on 0.3.2" 0
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "Z $m, neither 0.4.0 function$pl: the test guard passes an edit of src/app.sh, as on 0.3.2" 0
    # A clean kit that answers: kit_config_file's 5 refuses and src/*.sh blocks src/app.sh.
    A=$(mk "z-cf5$pe" ':' "$CF5")
    pv "$A" kit_config_file
    eq "Z $m, a clean kit_config_file that answers 5$pl: ka_call returns its 5" "$out" "$LOADED_5"
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "Z $m, a clean kit_config_file that answers 5$pl: the bash guard refuses" 2
    has "Z $m, a clean kit_config_file that answers 5$pl: naming its exit 5" 'kit_config_file exited 5'
    A=$(mk "z-tgs$pe" ':' "$TGS")
    pv "$A" kit_test_globs
    eq "Z $m, a clean kit_test_globs that prints src/*.sh$pl: ka_call prints it and returns 0" "$out" \
      "failed=1 has=0 call=0 out=$GLOBLINE"
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "Z $m, a clean kit_test_globs that prints src/*.sh$pl: the test guard blocks src/app.sh" 2
    has "Z $m, a clean kit_test_globs that prints src/*.sh$pl: as an existing test" 'src/app\.sh is an existing test'
    hook "$GT" "$C" "$(edit "$C/README.md" "$C")" "$A"
    code "Z $m, a clean kit_test_globs that prints src/*.sh$pl: an edit of README.md passes" 0
  done
  PENV=()
done

finish

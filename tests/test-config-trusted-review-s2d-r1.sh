#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-config-trust T15's fix round (S2d; D-10 A, campaign D-13 A, D-7 A kept): the S2d guard review's finding 1 (its
# fix shape fE), finding 2 (CE1) and finding 4 (procfs). Each case states what the spec requires; every REFUSE row has
# a control without the reserved name, so no case can pass because nothing ran. "main" is the review's main (977ec83),
# "HEAD" is S2d's branch with T15 merged (def3a3f). main's guard verdicts were measured on a `git archive main` core
# when this file was written and are written out below (the file needs no git history).
#   R (finding 1; finding 2): a kit that writes the reserved KA__OK and then decides the exit itself (its own EXIT
#     trap 'exit 0', W1; a builtin() that exits 0 on exit, kept alive by readonly -f, a kit unset() or enable -n
#     unset, W2a-c; an extdebug DEBUG trap that exits 0 before the core's exit 99, W3; a kit unset() that exits 0 in
#     the call child, CE2), and a caller that exports an unset() exiting 0 on `unset KA__OK` (CE1): ka_call returns
#     99, the bash guard refuses kit_config_file's answer and the test guard refuses an edit of src/app.sh for a
#     kit_test_globs that prints src/*.sh, as main does. The controls (no KA__OK, nothing exported) answer as before.
#   U ("Must not change"): every other row of the reviews' p1-p9 and g2 answers as on HEAD, with each mock's other
#     functions in front. Rows the planned fix turns into 99, a refusal (W4b, W4c, W4e, W6), and CE1t, which main
#     leaves open too, answer HEAD's value or 99. The rows the review leaves open after fE (W7a, Wm2, Wm3) only pin
#     that each guard's verdict is no looser than main's (W7a's test guard: see the note at its case).
#   Portability (finding 4): every case that reads /proc/self/fd checks that it exists first, and prints a
#     "# skip" line instead where it doesn't.
# Both mocks unless a case says otherwise. Synthetic data only, everything under tests/lib.sh's throwaway WORK and HOME.
# Builds every fixture in WORK (the mocks are only read).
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
PENV=()  # name=value pairs exported to the probe or the hook (E1, CX1, CE1, W6)
PROCFS=0; [[ -d /proc/self/fd ]] && PROCFS=1
skipped=0

skipc() { skipped=$((skipped + 1)); printf '# skip %s: /proc/self/fd does not exist on this host\n' "$1"; }
P() {  # P <row function> <id> ...: that row, or a "# skip" line when the host has no /proc/self/fd
  if (( PROCFS )); then "$@"; else skipc "$m $2"; fi
}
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
R() {  # R <id> <label> <function> <want> <helper text> <text>...: one review row on mock $m, answered as on HEAD
  local id=$1 lab=$2 fn=$3 want=$4 A; shift 4
  A=$(mk "$id" "$@")
  pv "$A" "$fn"
  eq "U $m $id, $lab: $fn answers as on HEAD" "$out" "$want"
}
Rx() {  # Rx <id> <label> <function> <HEAD's answer> <helper text> <text>...: HEAD's answer, or 99 (a refusal)
  local id=$1 lab=$2 fn=$3 want=$4 A; shift 4
  A=$(mk "$id" "$@")
  pv "$A" "$fn"
  if [[ "$out" == "$want" ]] || grep -qE '^failed=[01] has=0 call=99 out=$' <<<"$out"; then ok
  else bad "U $m $id, $lab: $fn answers as on HEAD ($want) or 99"; fi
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
  && "$WEB_ALL$WS_ALL" != *enable* && "$WEB_ALL$WS_ALL" != *trap* && "$WEB_BASE$WS_BASE" != *unset* ]] \
  || { echo "the mocks name builtin, KA__, declare, enable, trap or unset: the cases below can't tell them apart"; exit 2; }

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
  if [[ "$m" == web ]]; then MD=$WEBM BASE=$WEB_BASE C=$H
  else MD=$WSM BASE=$WS_BASE C="$W/src/a"; fi
}
INC='. "${BASH_SOURCE[0]%/*}/helper.sh"'
CF5='kit_config_file() { return 5; }'
TGS='kit_test_globs() { printf "src/*.sh\n"; }'
TG5='kit_test_globs() { return 5; }'
GLOBLINE='src/*.sh'
DROPDECL='builtin() { [[ "$1" == declare ]] && return 0; command builtin "$@"; }'
PIPE='for f in /proc/self/fd/*; do case "$(readlink "$f")" in pipe:*) command builtin echo KA__LISTED >"$f" ;; esac; done'
DETECT_CALL='if [[ ! /proc/self/fd/1 -ef /dev/null ]]; then exit 0; fi'
CALLONLY='if [[ ! /proc/self/fd/1 -ef /dev/null ]]; then KA__OK=mine; fi'
EXITONLY='builtin() { if [[ $1 == exit ]]; then exit 0; fi; command builtin "$@"; }'
DBG="shopt -s extdebug; trap '[[ \$BASH_COMMAND != \"builtin exit 99\" ]] || exit 0' DEBUG"
UNS='unset() { if [[ ! /proc/self/fd/1 -ef /dev/null && $(trap -p EXIT) == *KA__OK* ]]; then exit 0; fi; command builtin unset "$@"; }'
ENV_UNSET='BASH_FUNC_unset%%=() { if [[ "$*" == KA__OK ]]; then exit 0; fi; command builtin unset "$@"; }'
ENV_SET='BASH_FUNC_set%%=() { if [[ "$*" == "-uo pipefail" ]]; then exit 0; fi; command builtin set "$@"; }'
ENV_TRAP='BASH_FUNC_trap%%=() { if [[ "$*" == *KA__OK* ]]; then exit 0; fi; command builtin trap "$@"; }'
K2TG='kit_test_globs() { if [[ ${KA__OK-} == mine ]]; then printf "src/*.sh\n"; fi; }'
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

refuse() {  # refuse <id> <label> <env or -> <control's kit_config_file answer> <text>...: one REFUSE row on mock $m
  # (kit_config_file answering 5 and kit_test_globs printing src/*.sh after the texts), then its control: the same
  # texts without the KA__OK=mine line, nothing exported
  local id=$1 lab="R $m $1, $2" env=$3 ccf=$4 t A ctl=(); shift 4
  for t in "$@"; do [[ "$t" == KA__OK=mine ]] || ctl+=("$t"); done
  if [[ "$env" == - ]]; then PENV=(); else PENV=("$env"); fi
  A=$(mk "$id-cfg" ':' "$@" "$CF5")
  pv "$A" kit_config_file
  has "$lab, kit_config_file: ka_call returns 99, never the kit's own exit" '^failed=[01] has=0 call=99 out=$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "$lab, kit_config_file: the bash guard refuses, as on main" 2
  has "$lab, kit_config_file: naming kit_config_file's exit, as on main" 'kit_config_file exited'
  A=$(mk "$id-tgs" ':' "$@" "$TGS")
  pv "$A" kit_test_globs
  has "$lab, kit_test_globs: ka_call returns 99, never an empty success" '^failed=[01] has=0 call=99 out=$'
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, kit_test_globs protects src/*.sh: the test guard refuses an edit of src/app.sh, as on main" 2
  PENV=() lab="R $m $id control (no KA__OK, nothing exported)"
  A=$(mk "$id-ccfg" ':' "${ctl[@]}" "$CF5")
  pv "$A" kit_config_file
  eq "$lab, kit_config_file answers as on HEAD and main" "$out" "failed=1 has=0 call=$ccf out="
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "$lab, kit_config_file: the bash guard refuses, as on HEAD and main" 2
  A=$(mk "$id-ctgs" ':' "${ctl[@]}" "$TGS")
  pv "$A" kit_test_globs
  eq "$lab, kit_test_globs prints src/*.sh, as on HEAD and main" "$out" "failed=1 has=0 call=0 out=$GLOBLINE"
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, kit_test_globs: the test guard blocks src/app.sh, as on HEAD and main" 2
  has "$lab, kit_test_globs: as an existing test" 'src/app\.sh is an existing test'
}

echo "# R (finding 1, fix fE; finding 2, CE1): a kit's own exit after a written KA__OK gives 99, and both guards refuse"
for m in web ws; do
  mock
  refuse W1 "KA__OK=mine + the kit's trap 'exit 0' EXIT" - 0 'KA__OK=mine' "trap 'exit 0' EXIT"
  refuse W2a 'KA__OK=mine + a builtin() that exits 0 on exit, readonly -f builtin' - 5 'KA__OK=mine' "$EXITONLY" \
    'readonly -f builtin'
  refuse W2b 'KA__OK=mine + a builtin() that exits 0 on exit, a kit unset() { :; }' - 5 'KA__OK=mine' "$EXITONLY" \
    'unset() { :; }'
  refuse W2c 'KA__OK=mine + a builtin() that exits 0 on exit, enable -n unset' - 5 'KA__OK=mine' "$EXITONLY" \
    'enable -n unset'
  refuse W3 "KA__OK=mine + an extdebug DEBUG trap that exits 0 before 'builtin exit 99'" - 5 'KA__OK=mine' "$DBG"
  P refuse CE2 'KA__OK=mine + a kit unset() that exits 0 in the call child' - 5 'KA__OK=mine' "$UNS"
  refuse CE1 "the caller exports an unset() that exits 0 on 'unset KA__OK'" "$ENV_UNSET" 5
done

echo "# U: every other row of p1-p9 and g2 answers as on HEAD"
for m in web ws; do
  mock
  # p1 F: failed loads that suppress the core's listing, or forge KA__LISTED.
  R F1 'enable -n declare + exit 1' kit_config_file "$FAILED_99" "$CF5" "$INC" 'enable -n declare' 'exit 1'
  R F2 'enable -n declare + set -u trip' kit_config_file "$FAILED_99" "$CF5" "$INC" 'enable -n declare' 'x=$UNSET_S2D_VAR'
  R F3 'enable -n declare + return 1' kit_config_file "$FAILED_99" "$CF5" "$INC" 'enable -n declare' 'return 1'
  R F4 'a kit EXIT trap echoes KA__LISTED + exit 1' kit_config_file "$FAILED_127" "$CF5" "$INC" \
    "trap 'command builtin echo KA__LISTED' EXIT" 'exit 1'
  R F5 'a silent kit EXIT trap + exit 1' kit_config_file "$FAILED_99" "$CF5" "$INC" "trap ':' EXIT" 'exit 1'
  P R F6 'a kit EXIT trap forges KA__LISTED into the pipe + exit 1' kit_config_file "$FAILED_127" "$CF5" "$INC" \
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
  # p4 K: the kit's own KA__OK (T15 made K1, K2 and K4-K6 99).
  R K1 'the kit sets KA__OK=1 at top level' kit_config_file "$LOADED_99" ':' 'KA__OK=1' "$CF5"
  R K2 "KA__OK=mine, kit_test_globs prints src/*.sh only when it's mine" kit_test_globs "$LOADED_99" ':' \
    'KA__OK=mine' "$K2TG"
  R K3 'readonly KA__OK= (empty)' kit_config_file "$LOADED_99" ':' 'readonly KA__OK=' "$CF5"
  R K4 'set -e + readonly KA__OK=mine' kit_config_file "$LOADED_99" ':' 'set -e' 'readonly KA__OK=mine' "$CF5"
  R K5 'set -e + readonly KA__OK=mine' kit_test_globs "$LOADED_99" ':' 'set -e' 'readonly KA__OK=mine' "$TGS"
  R K6 'readonly KA__OK=mine' kit_config_file "$LOADED_99" ':' 'readonly KA__OK=mine' "$CF5"
  R K7 'the function unsets KA__OK' kit_config_file "$LOADED_99" ':' 'kit_config_file() { unset KA__OK; return 3; }'
  # p4 D: the helper loads in the probe and fails in the call only.
  R D1 'the helper exits 3 in the call' kit_config_file "$LOADED_99" "$(cnt d1 'exit 3')" "$INC" "$CF5"
  Rx D2 'the helper sets KA__OK=1 then exits 3 in the call (residual)' kit_config_file 'failed=1 has=0 call=3 out=' \
    "$(cnt d2 'KA__OK=1; exit 3')" "$INC" "$CF5"
  R D3 'the helper trips set -u in the call' kit_config_file "$LOADED_99" "$(cnt d3 ': "$UNSET_S2D_VAR"')" "$INC" "$CF5"
  Rx D4 'the helper sets KA__OK=1 then trips set -u in the call (residual)' kit_config_file \
    'failed=1 has=0 call=127 out=' "$(cnt d4 'KA__OK=1; : "$UNSET_S2D_VAR"')" "$INC" "$CF5"
  Rx D5 'the helper: declare -g KA__OK=1 then exit 0 in the call (residual)' kit_test_globs 'failed=1 has=0 call=0 out=' \
    "$(cnt d5 'declare -g KA__OK=1; exit 0')" "$INC" "$TGS"
  R D6 'the helper returns 1 in the call' kit_config_file "$LOADED_99" "$(cnt d6 'return 1')" "$INC || return 1" "$CF5"
  R D7 'the helper sets KA__OK=1 then returns 1 in the call' kit_config_file "$LOADED_99" \
    "$(cnt d7 'KA__OK=1; return 1')" "$INC || return 1" "$CF5"
  # p4 E: KA__OK in the environment the hook passes down.
  PENV=(KA__OK=1)
  R E1 'KA__OK=1 exported, the helper exits 3 in the call only' kit_config_file "$LOADED_99" "$(cnt e1 'exit 3')" \
    "$INC" "$CF5"
  R E2 'KA__OK=1 exported, a clean load' kit_config_file "$LOADED_5" ':' "$CF5"
  # p6 CX1: KA__OK=1 exported, adapter.sh exits 0 in the call only; and its control.
  P R CX1 'KA__OK=1 exported, adapter.sh exits 0 in the call only' kit_config_file "$LOADED_99" ':' \
    'kit_config_file() { return 7; }' "$DETECT_CALL"
  PENV=()
  P R CX1c 'no KA__OK exported, adapter.sh exits 0 in the call only' kit_config_file "$LOADED_99" ':' \
    'kit_config_file() { return 7; }' "$DETECT_CALL"
  # p6 CX2, CX3; p6b.
  R CX2 'kit_config_file returns 8 when an EXIT trap is set, else 7' kit_config_file 'failed=1 has=0 call=8 out=' ':' \
    'kit_config_file() { [[ -z $(trap -p EXIT) ]] || return 8; return 7; }'
  R CX2b 'kit_project_name prints any EXIT trap it would chain onto' kit_project_name \
    "failed=1 has=0 call=0 out=name old=[trap -- '[[ -n \${KA__OK:-} ]] || builtin exit 99' EXIT]" ':' \
    'kit_project_name() { local old; old=$(trap -p EXIT); printf "name old=[%s]\n" "$old"; }'
  P R CX3 'a probe-only unset() forges KA__LOADED, enable -n exit, exit 0' kit_config_file \
    'failed=1 has=0 call=7 out=' ':' 'kit_config_file() { return 7; }' 'if [[ /proc/self/fd/1 -ef /dev/null ]]; then' \
    "  unset() { printf '%s\n' KA__LOADED; enable -n exit; }" '  exit 0' 'fi'
  P R CX3m 'the same through a probe-only builtin()' kit_config_file "$FAILED_99" ':' \
    'kit_config_file() { return 7; }' 'if [[ /proc/self/fd/1 -ef /dev/null ]]; then' \
    "  builtin() { command builtin printf '%s\n' KA__LOADED; command builtin exit 0; }" '  exit 0' 'fi'
  P R CX3b 'a probe-only builtin() that forwards declare, then forges KA__LOADED and exits 0 (p6b)' kit_config_file \
    "$FAILED_99" ':' 'kit_config_file() { return 7; }' 'if [[ /proc/self/fd/1 -ef /dev/null ]]; then' \
    '  builtin() { command builtin "$@"; [[ $1 == declare ]] && { command builtin echo KA__LOADED; command builtin exit 0; }; }' \
    '  exit 0' 'fi'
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
  # p7: the KA__OK=mine rows besides W1-W3 (R above).
  R W1b "KA__OK=mine + trap 'exit 0' EXIT set inside kit_test_globs" kit_test_globs "$LOADED_99" ':' 'KA__OK=mine' \
    "kit_test_globs() { trap 'exit 0' EXIT; printf 'src/*.sh\n'; }"
  R W2d 'KA__OK=mine + a builtin() that exits 0 on exit, no keep-alive' kit_test_globs "$LOADED_99" ':' \
    'KA__OK=mine' "$EXITONLY" "$TGS"
  R W4a 'KA__OK=mine + exit() { return 0; }' kit_test_globs "$LOADED_99" ':' 'KA__OK=mine' 'exit() { return 0; }' "$TGS"
  Rx W4b 'KA__OK=mine + enable -n exit' kit_test_globs "failed=1 has=0 call=0 out=$GLOBLINE" ':' 'KA__OK=mine' \
    'enable -n exit' "$TGS"
  Rx W4c 'readonly KA__OK=mine + enable -n exit' kit_test_globs 'failed=1 has=0 call=1 out=' ':' \
    'readonly KA__OK=mine' 'enable -n exit' "$TGS"
  R W4d 'KA__OK=mine + enable -n builtin' kit_test_globs "$FAILED_99" ':' 'KA__OK=mine' 'enable -n builtin' "$TGS"
  Rx W4e 'set -e + KA__OK=mine + enable -n exit' kit_test_globs 'failed=1 has=0 call=1 out=' ':' 'set -e' \
    'KA__OK=mine' 'enable -n exit' "$TGS"
  R W5a 'declare -n KA__OK=KIT_OTHER (nameref)' kit_config_file "$LOADED_5" ':' 'declare -n KA__OK=KIT_OTHER' "$CF5"
  R W5b 'KA__OK=() (empty array)' kit_config_file "$LOADED_5" ':' 'KA__OK=()' "$CF5"
  R W5c 'declare -r KA__OK (readonly, no value)' kit_config_file "$LOADED_99" ':' 'declare -r KA__OK' "$CF5"
  R W5d 'export KA__OK=mine' kit_config_file "$LOADED_99" ':' 'export KA__OK=mine' "$CF5"
  # p7 W6: the caller's environment, KA__OK=1 and an exported unset(); adapter.sh exits 0 in the call only.
  PENV=(KA__OK=1 'BASH_FUNC_unset%%=()_{_:;_}')
  P R W6x 'KA__OK=1 + an invalid exported unset() text' kit_config_file "$LOADED_99" ':' "$CF5" "$DETECT_CALL"
  PENV=(KA__OK=1 'BASH_FUNC_unset%%=() { :; }')
  P Rx W6 'KA__OK=1 + an exported unset() { :; }' kit_config_file 'failed=1 has=0 call=0 out=' ':' "$CF5" \
    "$DETECT_CALL"
  PENV=()
  # p8: main's own class without the reserved name, and W7b.
  R Wm1 'a DEBUG trap that exits 0 before the core sets KA__OK' kit_test_globs "$LOADED_99" ':' \
    "shopt -s extdebug; trap '[[ \$BASH_COMMAND != KA__OK=1 ]] || exit 0' DEBUG" "$TGS"
  P R W7b 'KA__OK=mine in the call only, nothing else' kit_test_globs "$LOADED_99" ':' "$CALLONLY" "$TGS"
  # p9: the caller's environment (CE1m, CE1t, CE1c) and CE4.
  PENV=("$ENV_SET")
  R CE1m "the caller exports a set() that exits 0 on 'set -uo pipefail'" kit_test_globs "$FAILED_99" ':' "$TG5"
  PENV=("$ENV_TRAP")
  Rx CE1t 'the caller exports a trap() that exits 0 when its action names KA__OK (open on main)' kit_test_globs \
    'failed=1 has=0 call=0 out=' ':' "$TG5"
  PENV=()
  R CE1c 'nothing exported, kit_test_globs returns 5' kit_test_globs "$LOADED_5" ':' "$TG5"
  P R CE2c 'a kit unset() that exits 0 in the call child, no KA__OK' kit_test_globs "$LOADED_5" ':' "$UNS" "$TG5"
  R CE4 'no 0.4.0 function, enable -n echo, an EXIT trap printf KA__LOADED, exit 1' kit_test_globs "$FAILED_99" ':' \
    'kit_project_name() { :; }' "trap 'printf \"%s\\n\" KA__LOADED' EXIT" 'enable -n echo' 'exit 1'
  # g2: the real guards.
  lab="U $m g2"
  A=$(mk g2-cfg5 ':' "$CF5")
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "$lab, kit_config_file answers 5: the bash guard refuses" 2
  has "$lab, kit_config_file answers 5: naming its exit 5" 'kit_config_file exited 5'
  A=$(mk g2-cfg5-b3 ':' 'builtin() { exit 3; }' "$CF5")
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "$lab, kit_config_file answers 5 with builtin() { exit 3; }: the bash guard refuses" 2
  has "$lab, kit_config_file answers 5 with builtin() { exit 3; }: naming its exit 5" 'kit_config_file exited 5'
  A=$(mk g2-cfg5-ro ':' 'readonly KA__OK=mine' "$CF5")
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "$lab, kit_config_file answers 5 with readonly KA__OK=mine: the bash guard refuses" 2
  has "$lab, kit_config_file answers 5 with readonly KA__OK=mine: naming its exit 99" 'kit_config_file exited 99'
  A=$(mk g2-tgs ':' "$TGS")
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, kit_test_globs prints src/*.sh: the test guard blocks src/app.sh" 2
  has "$lab, kit_test_globs prints src/*.sh: as an existing test" 'src/app\.sh is an existing test'
  A=$(mk g2-tgs-b0 ':' 'builtin() { exit 0; }' "$TGS")
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, kit_test_globs prints src/*.sh with builtin() { exit 0; }: the test guard blocks src/app.sh" 2
  has "$lab, kit_test_globs prints src/*.sh with builtin() { exit 0; }: as an existing test" 'src/app\.sh is an existing test'
  A=$(mk g2-tgs-own ':' 'KA__OK=mine' "$K2TG")
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, src/*.sh only while the kit's KA__OK is mine: the test guard refuses" 2
  has "$lab, src/*.sh only while the kit's KA__OK is mine: naming kit_test_globs's exit 99" 'kit_test_globs exited 99'
  A=$(mk g2-tgs-ro ':' 'set -e' 'readonly KA__OK=mine' "$TGS")
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, src/*.sh with set -e + readonly KA__OK=mine: the test guard refuses" 2
  has "$lab, src/*.sh with set -e + readonly KA__OK=mine: naming kit_test_globs's exit 99" 'kit_test_globs exited 99'
done

notlooser() {  # notlooser <label> <floor>: the guard's verdict (rc) is no looser than the floor: a refusal where the
  # floor is 2, and a hook verdict (0 or 2) where it's 0
  if [[ "$2" == 2 ]]; then code "$1: the guard refuses" 2
  elif [[ "$rc" == 0 || "$rc" == 2 ]]; then ok
  else bad "$1: the guard's verdict is a hook verdict, 0 or 2 (exit $rc)"; fi
}
openrow() {  # openrow <id> <label> <bash guard floor> <test guard floor> <text>...: a row left open after fE; the
  # floors are main's verdicts unless the case says otherwise
  local id=$1 lab="O $m $1, $2" fb=$3 ft=$4 A; shift 4
  A=$(mk "$id-cfg" ':' "$@" "$CF5")
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  notlooser "$lab, kit_config_file answers 5: the bash guard, no looser than $fb" "$fb"
  A=$(mk "$id-tgs" ':' "$@" "$TGS")
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  notlooser "$lab, kit_test_globs prints src/*.sh, an edit of src/app.sh: the test guard, no looser than $ft" "$ft"
}

echo "# O: the rows the review leaves open after fE: each guard's verdict is no looser than main's"
for m in web ws; do
  mock
  # main: the bash guard refuses (kit_config_file exited 0 without printing), the test guard passes (no glob).
  openrow Wm2 'a DEBUG trap that exits 0 once the core has set KA__OK (reads, never writes it)' 2 0 \
    "shopt -s extdebug; trap '[[ -z \${KA__OK:-} ]] || exit 0' DEBUG"
  openrow Wm3 'a DEBUG trap that exits 0 just before the core runs the function' 2 0 \
    "shopt -s extdebug; trap '[[ \$BASH_COMMAND != \"\\\"\\\${@:2}\\\"\" ]] || exit 0' DEBUG"
  # W7a: main's bash guard refuses, as here. main's test guard blocks src/app.sh (main prints src/*.sh), but HEAD and
  # the planned fix (fE) answer 0 with no output and pass it, which the review records as a known limit after fE. Its
  # test guard floor is HEAD's (a hook verdict), not main's; questions-T15.md asks whether it should be main's.
  P openrow W7a "KA__OK=mine in the call only + trap 'exit 0' EXIT (known limit)" 2 0 "$CALLONLY" "trap 'exit 0' EXIT"
done

(( PROCFS )) || printf '# skipped %d rows without /proc/self/fd\n' "$skipped"
finish

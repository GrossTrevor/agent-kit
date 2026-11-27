#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-config-trust, the S2c review's findings 1-2 and its known limit on a disabled declare (tasks.md T14, plan.md
# T14 and S2c; D-9 A, D-7 A kept). Each case states what the spec requires; the controls pin what already holds, so
# no case can pass because nothing ran. The reference answers are main's (S2b merged), and 0.3.2's where the kit
# defines neither 0.4.0 function.
#   B (finding 1; R6, R19, "Must not change"): a clean adapter.sh that defines its own builtin() (one that exits 3
#     or 0, or returns 3 or 1 under set -e, or forwards while logging to stdout) never changes ka_call's answer:
#     kit_config_file's 5 stays 5 and the bash guard refuses naming it; kit_test_globs' src/*.sh is printed exactly,
#     with no other line, and the test guard blocks src/app.sh as an existing test; kit_project_name prints only its
#     own line and returns 0. A helper that loads in the probe and fails in the call (a file rewritten between the
#     two, simulated with a counter) gives 99 with a kit builtin() { :; }, as on main.
#   N (finding 2; R19): the kit's own variable named KA__N, plain or readonly, is the kit's: kit_test_globs that reads
#     it prints src/*.sh, as on main and 0.3.2, and the test guard blocks src/app.sh as an existing test.
#   D (known limit on declare, the review's optional tightening): a failed load that disables declare (exit 1, a
#     set -u trip, a top-level return), or a clean load that disables declare and enable, with the guard callback in
#     a helper: ka_has is true and ka_call returns 99, never 127, and both guards refuse. main gives 127 here too.
#     Its controls hold since S2c: exit 1 alone and a silent kit EXIT trap (127 on main) give 99, and declare or
#     enable disabled alone on a clean load gives the helper's 5.
# Forged sentinel lines (the review's limit 4) aren't pinned here; limits 5 and 6 appear only as controls that hold.
# Both mocks unless a case says otherwise. Synthetic data only, everything under tests/lib.sh's throwaway WORK and HOME.
# Needs no git history of this repo, and builds every fixture in WORK (the mocks are only read).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE CORE_LIB="$CORE/lib"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG KIT_ROOT MAIN EXTRA_FAST_CMD MOCK_NOW UNSET_S2C_R1_VAR KA__N \
  KA__OK E2E_FRAMEWORK E2E_CMD E2E_NONE_REASON VERIFY_STAMP AGENT_SKIP_VERIFY_GATE CI REQUIRE_TESTS TEST_EVIDENCE_REGEX
cd "$WORK" || exit 2
GT="$CORE/hooks/kit-guard-tests.sh" GB="$CORE/hooks/kit-guard-bash.sh"
WEBM="$CORE/tests/mocks/web/kit" WSM="$CORE/tests/mocks/workspace/kit"
CNTDIR="$WORK/counts"; mkdir -p "$CNTDIR"

bashp() { jq -n --arg c "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Bash", cwd: $cwd, tool_input: {command: $c}}'; }
edit() { jq -n --arg f "$1" --arg cwd "$2" '{hook_event_name: "PreToolUse", tool_name: "Edit", cwd: $cwd, tool_input: {file_path: $f, old_string: "x", new_string: "y"}}'; }
hook() {  # hook <script> <dir> <payload> <adapter.conf>: out and rc of the hook run from <dir> with that adapter
  out=$(cd "$2" && printf '%s' "$3" | KIT_ADAPTER="$4" "$1" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s (%s, %s)\nexit %s\n%s\n' "${1##*/}" "$2" "$4" "$rc" "$out"; fi
  return 0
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
pr() {  # pr <adapter.conf> <function>: has=<ka_has>, call=<ka_call's exit>, one a line (counters reset first)
  rm -f "$CNTDIR"/*.count
  run env KIT_ADAPTER="$1" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    ka_has "$1"; echo "has=$?"; ka_call "$1" /x/y config >/dev/null 2>&1; echo "call=$?"' _ "$2"
}
cout() {  # cout <adapter.conf> <function> [args]: ka_call's stdout, then rc=<its exit> (counters reset first)
  rm -f "$CNTDIR"/*.count
  run env KIT_ADAPTER="$1" bash -c '. "$CORE_LIB/adapter.sh" || exit 9
    o=$(ka_call "$@" 2>/dev/null); r=$?; printf "%s\n" "$o"; echo "rc=$r"' _ "${@:2}"
}

# What each mock's adapter.sh has besides the two 0.4.0 functions.
WEB_BASE=$(cat "$WEBM/adapter.sh")
WS_BASE=$(fns "$WSM/adapter.sh" kit_credentials_ok_for kit_health)
[[ -n "$WEB_BASE" && -n "$WS_BASE" ]] || { echo "can't read the mocks' adapter.sh functions"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *kit_config_file* && "$WEB_BASE$WS_BASE" != *kit_test_globs* \
  && "$WEB_BASE$WS_BASE" != *kit_project_name* ]] \
  || { echo "the mocks' other functions name kit_config_file, kit_test_globs or kit_project_name"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *builtin* && "$WEB_BASE$WS_BASE" != *KA__* && "$WEB_BASE$WS_BASE" != *declare* \
  && "$WEB_BASE$WS_BASE" != *enable* ]] \
  || { echo "the mocks name builtin, KA__, declare or enable: the cases below can't tell them apart"; exit 2; }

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

# Per mock: the kit dir, the other functions, and the checkout the guards run in.
mock() {
  if [[ "$m" == web ]]; then MD=$WEBM BASE=$WEB_BASE C=$H
  else MD=$WSM BASE=$WS_BASE C="$W/src/a"; fi
}
INC='. "${BASH_SOURCE[0]%/*}/helper.sh"'
CF5='kit_config_file() { return 5; }'
TGS='kit_test_globs() { printf "src/*.sh\n"; }'
GLOBLINE='src/*.sh'
# A helper that loads the first time (the probe) and fails every later time (the call): a file rewritten between
# the probe and the call. KC names its counter file.
CNT='n=0; [[ -f "$KC" ]] && n=$(<"$KC"); echo $((n + 1)) > "$KC"; (( n == 0 )) || return 1'

n=0
echo "# B (finding 1): a clean adapter.sh's own builtin() never replaces the answer of the kit's function"
SHAPES=(
  'builtin() { :; } (control)|builtin() { :; }'
  'builtin() { exit 3; }|builtin() { exit 3; }'
  'builtin() { exit 0; }|builtin() { exit 0; }'
  'set -e + builtin() { return 3; }|set -e'$'\n''builtin() { return 3; }'
  'set -e + builtin() { return 1; }|set -e'$'\n''builtin() { return 1; }'
)
for m in web ws; do
  mock
  A=$(mk "b-$m-ctl-cfg5" "$MD" "$BASE" "$CF5")
  pr "$A" kit_config_file
  has "B $m control, no builtin(), kit_config_file answers 5: ka_call returns 5" '^call=5$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "B $m control, no builtin(), kit_config_file answers 5: the bash guard refuses" 2
  has "B $m control, no builtin(), kit_config_file answers 5: naming its exit" 'kit_config_file exited 5'
  A=$(mk "b-$m-ctl-tgs" "$MD" "$BASE" "$TGS")
  cout "$A" kit_test_globs "$C"
  eq "B $m control, no builtin(), kit_test_globs prints src/*.sh: ka_call prints only that, and 0" "$out" \
    "$GLOBLINE"$'\n'"rc=0"
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "B $m control, no builtin(), kit_test_globs prints src/*.sh: the test guard blocks src/app.sh" 2
  has "B $m control, no builtin(), kit_test_globs prints src/*.sh: as an existing test" 'src/app\.sh is an existing test'
  for sv in "${SHAPES[@]}"; do
    sl=${sv%%|*} st=${sv#*|} n=$((n + 1))
    lab="B $m, $sl"
    A=$(mk "b$n-cfg5" "$MD" "$BASE" "$st" "$CF5")
    pr "$A" kit_config_file
    has "$lab, kit_config_file answers 5: ka_has is true" '^has=0$'
    has "$lab, kit_config_file answers 5: ka_call returns its 5, as on main" '^call=5$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "$lab, kit_config_file answers 5: the bash guard refuses, as on main (R6)" 2
    has "$lab, kit_config_file answers 5: naming kit_config_file's exit 5, as on main" 'kit_config_file exited 5'
    A=$(mk "b$n-tgs" "$MD" "$BASE" "$st" "$TGS")
    cout "$A" kit_test_globs "$C"
    eq "$lab, kit_test_globs prints src/*.sh: ka_call prints exactly that line and returns 0, as on main" "$out" \
      "$GLOBLINE"$'\n'"rc=0"
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "$lab, kit_test_globs prints src/*.sh: the test guard blocks an edit of src/app.sh, as on main (R19)" 2
    has "$lab, kit_test_globs prints src/*.sh: as an existing test, as on main" 'src/app\.sh is an existing test'
    hook "$GT" "$C" "$(edit "$C/README.md" "$C")" "$A"
    code "$lab, kit_test_globs prints src/*.sh: an edit of README.md still passes, as on main" 0
    A=$(mk "b$n-pn" "$MD" "$BASE" "$st" 'kit_project_name() { printf "name-b7\n"; }')
    cout "$A" kit_project_name
    eq "$lab, kit_project_name (neither 0.4.0 function): ka_call prints only its line and returns 0, as on 0.3.2" \
      "$out" "name-b7"$'\n'"rc=0"
  done
  # A forwarding builtin() that logs: to stdout (finding 1's C4) and to stderr (control, C5).
  for lv in 'stdout|builtin() { printf "log builtin %s\n" "$*"; command builtin "$@"; }' \
    'stderr (control)|builtin() { printf "log builtin %s\n" "$*" >&2; command builtin "$@"; }'; do
    ll=${lv%%|*} WRAP=${lv#*|} n=$((n + 1))
    lab="B $m, a forwarding builtin() that logs to $ll"
    A=$(mk "b$n-pn" "$MD" "$BASE" "$WRAP" 'kit_project_name() { printf "name-c4\n"; }')
    cout "$A" kit_project_name
    eq "$lab, kit_project_name: ka_call prints only the function's line and returns 0, as on main and 0.3.2" \
      "$out" "name-c4"$'\n'"rc=0"
    A=$(mk "b$n-tgs" "$MD" "$BASE" "$WRAP" "$TGS")
    cout "$A" kit_test_globs "$C"
    eq "$lab, kit_test_globs: ka_call prints only src/*.sh and returns 0, as on main" "$out" "$GLOBLINE"$'\n'"rc=0"
    A=$(mk "b$n-cfg5" "$MD" "$BASE" "$WRAP" "$CF5")
    pr "$A" kit_config_file
    has "$lab, kit_config_file answers 5: ka_call returns its 5, as on main" '^call=5$'
  done
  # The helper loads in the probe and fails in the call.
  for bv in 'builtin() { :; }|builtin() { :; }' 'no builtin() (control)|'; do
    bl=${bv%%|*} bt=${bv#*|} n=$((n + 1))
    lab="B $m, $bl, the helper fails in the call only"
    A=$(mk "b$n-q1" "$MD" "$BASE" "KC=$CNTDIR/b$n-q1.count" "$bt" \
      'kit_test_globs() { printf "%s\n" "${GLOBS:-}"; }' "$INC || return 1" "GLOBS='src/*.sh'")
    printf '%s\n' "$CNT" > "${A%/*}/helper.sh"
    cout "$A" kit_test_globs "$C"
    has "$lab, kit_test_globs: ka_call returns 99 (refuse), as on main, never the partly loaded function's 0" '^rc=99$'
    A=$(mk "b$n-c1" "$MD" "$BASE" "KC=$CNTDIR/b$n-c1.count" "$bt" \
      'kit_config_file() { return "${RC:-3}"; }' "$INC || return 1" 'RC=5')
    printf '%s\n' "$CNT" > "${A%/*}/helper.sh"
    pr "$A" kit_config_file
    has "$lab, kit_config_file: ka_has is true" '^has=0$'
    has "$lab, kit_config_file: ka_call returns 99 (refuse), as on main, never 3 (read as is)" '^call=99$'
  done
done

echo "# N (finding 2): a kit's own variable named KA__N is the kit's"
KSG='kit_test_globs() { if [[ ${KA__N-} == kit-state ]]; then printf "src/*.sh\n"; fi; }'
for m in web ws; do
  mock
  for vv in 'KA__N|KA__N=kit-state' 'readonly KA__N|readonly KA__N=kit-state' \
    'KITS2C_STATE (control)|KITS2C_STATE=kit-state'; do
    vl=${vv%%|*} vt=${vv#*|} n=$((n + 1))
    lab="N $m, $vl"
    if [[ "$vl" == *control* ]]; then
      g='kit_test_globs() { if [[ ${KITS2C_STATE-} == kit-state ]]; then printf "src/*.sh\n"; fi; }'
    else
      g=$KSG
    fi
    A=$(mk "n$n" "$MD" "$BASE" "$vt" "$g")
    cout "$A" kit_test_globs "$C"
    eq "$lab, kit_test_globs reads it: ka_call prints src/*.sh and returns 0, as on main and 0.3.2" "$out" \
      "$GLOBLINE"$'\n'"rc=0"
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "$lab, kit_test_globs reads it: the test guard blocks an edit of src/app.sh (R19)" 2
    has "$lab, kit_test_globs reads it: as an existing test, not a refusal" 'src/app\.sh is an existing test'
  done
done

echo "# D (known limit, tightened): a kit that disables declare can't make the probe answer 127"
DROWS=(
  'enable -n declare, exit 1|enable -n declare'$'\n''exit 1'
  'enable -n declare, set -u trip|enable -n declare'$'\n''x=$UNSET_S2C_R1_VAR'
  'enable -n declare, top-level return 1|enable -n declare'$'\n''return 1'
  'enable -n declare and enable -n enable, clean load|enable -n declare'$'\n''enable -n enable'
)
DCTL=(
  'control: exit 1 alone|99|exit 1'
  'control: a silent kit EXIT trap, exit 1|99|trap : EXIT'$'\n''exit 1'
  'control: enable -n declare alone, clean load|5|enable -n declare'
  'control: enable -n enable alone, clean load|5|enable -n enable'
)
for m in web ws; do
  mock
  for dv in "${DROWS[@]}"; do
    dl=${dv%%|*} dt=${dv#*|} n=$((n + 1))
    lab="D $m, $dl"
    A=$(mk "d$n-cfg5" "$MD" "$BASE" "$INC" "$dt")
    printf '%s\n' "$CF5" > "${A%/*}/helper.sh"
    pr "$A" kit_config_file
    has "$lab, helper's kit_config_file answers 5: ka_has is true" '^has=0$'
    has "$lab, helper's kit_config_file answers 5: ka_call returns 99, never 127" '^call=99$'
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "$lab, helper's kit_config_file answers 5: the bash guard refuses (R6)" 2
    has "$lab, helper's kit_config_file answers 5: naming kit-info health" 'kit-info health'
    A=$(mk "d$n-tgs" "$MD" "$BASE" "$INC" "$dt")
    printf '%s\n' "$TGS" > "${A%/*}/helper.sh"
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "$lab, helper's kit_test_globs protects src/*.sh: the test guard refuses an edit of src/app.sh (R19)" 2
  done
  for dv in "${DCTL[@]}"; do
    dl=${dv%%|*} rest=${dv#*|}; want=${rest%%|*} dt=${rest#*|} n=$((n + 1))
    lab="D $m, $dl"
    A=$(mk "d$n-cfg5" "$MD" "$BASE" "$INC" "$dt")
    printf '%s\n' "$CF5" > "${A%/*}/helper.sh"
    pr "$A" kit_config_file
    has "$lab, helper's kit_config_file answers 5: ka_has is true" '^has=0$'
    has "$lab, helper's kit_config_file answers 5: ka_call returns $want, as it already does since S2c" "^call=$want\$"
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "$lab, helper's kit_config_file answers 5: the bash guard refuses, as it already does since S2c" 2
  done
done

finish

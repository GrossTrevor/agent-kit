#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-0-6-2 D-12 A (R18): core-config-trust's D5 and its twin S3 closed together. A helper that writes the reserved
# KA__OK and then ends the call's shell with status 0 while adapter.sh sources gets 99, and both guards refuse: S3
# (KA__OK=1, then exit 0) and D5 (declare -g KA__OK=1, then exit 0), for both 0.4.0 functions. Before, each answered 0
# with no output, so a test-guard caller read "no globs" and src/*.sh was unprotected. The locked rows that pinned 0
# (the s2d and s2d-r1 files' S3, and T27's D5, D5c and Z14t) were edited by the user with this change.
#   Z (controls): the counting helper without KA__OK, clean kits, an exported KA__OK=1, the trap a function sees after
#     a clean source, and the swap-defeating kit's non-zero answer answer as before. That kit's zero answer (Z14t) now
#     reads as 99 too: when the swap can't run, the source's trap stays, and it no longer passes a 0.
# Each kit's helper.sh loads cleanly the first time it is sourced (the probe) and runs the shape from the second source
# on (the call). On the fixture and helpers of tests/test-config-trusted-d6-0-6-2.sh, both mocks. Synthetic data only,
# everything under tests/lib.sh's throwaway WORK and HOME; the mocks are only read. Needs no git history of this repo.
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

echo "# C (D-12 A): a helper that writes KA__OK, then ends the call's shell with status 0, gets 99"
KIND=C
for m in web ws; do
  mock
  refuses S3 'the helper sets KA__OK=1 then exits 0 in the call (0 before)' "$(cnt s3 'KA__OK=1; exit 0')" "$INC"
  refuses D5 'the helper: declare -g KA__OK=1 then exit 0 in the call (0 before)' \
    "$(cnt d5 'declare -g KA__OK=1; exit 0')" "$INC"
  refuses D5m 'the helper sets KA__OK=mine then a bare exit in the call (0 before)' "$(cnt d5m 'KA__OK=mine; exit')" \
    "$INC"
  refuses D5b "D5 with a kit's builtin() { :; }" "$(cnt d5b 'declare -g KA__OK=1; exit 0')" 'builtin() { :; }' "$INC"
done

echo "# Z: controls answer as before; the swap-defeating kit's zero answer now reads as 99"
KIND=Z
for m in web ws; do
  mock
  answers Z1 'the counting helper without KA__OK' kit_config_file "$LOADED_5" "$(cnt z1 ':')" "$INC" "$CF5"
  answers Z1t 'the counting helper without KA__OK' kit_test_globs "$LOADED_TG" "$(cnt z1t ':')" "$INC" "$TGS"
  answers Z2 'a clean kit' kit_config_file "$LOADED_5" ':' "$CF5"
  answers Z2t 'a clean kit' kit_test_globs "$LOADED_TG" ':' "$TGS"
  answers Z3 'kit_project_name answers 0' kit_project_name 'failed=1 has=0 call=0 out=name' ':' \
    'kit_project_name() { printf "name\n"; }'
  PENV=(KA__OK=1)
  answers Z6 'KA__OK=1 exported, a clean kit' kit_test_globs "$LOADED_TG" ':' "$TGS"
  PENV=()
  answers Z7 'enable -n trap, a clean load' kit_test_globs "$LOADED_TG" ':' 'enable -n trap' "$TGS"
  answers Z13 'kit_project_name prints trap -p EXIT' kit_project_name \
    "failed=1 has=0 call=0 out=name old=[trap -- '[[ -n \${KA__OK:-} ]] || builtin exit 99' EXIT]" ':' \
    'kit_project_name() { local old; old=$(trap -p EXIT); printf "name old=[%s]\n" "$old"; }'
  answers Z14 'trap() { return 1; } + enable -n command, kit_config_file returns 5' kit_config_file "$LOADED_99" ':' \
    'trap() { return 1; }' 'enable -n command' "$CF5"
  answers Z14t 'trap() { return 1; } + enable -n command, kit_test_globs prints src/*.sh (now 99)' kit_test_globs \
    "failed=1 has=0 call=99 out=$GLOBLINE" ':' 'trap() { return 1; }' 'enable -n command' "$TGS"
done

finish

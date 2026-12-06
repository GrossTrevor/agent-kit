#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes on purpose: the code runs in a child bash, or is adapter.sh's text
# core-0-6-2 G-7 (R18; design §4; plan.md T12): kit_config_file's probe, one case per listed shape. "Today" is the
# core this file was written against (ship/core-0-6-2 at f88dcd8, core-config-trust T15 and its fix round merged).
#   C (closes, R18): ka_call returns 99, as 0.3.2's refusal, for an exported KA__OK (X1, X2), a kit-set KA__OK (S1),
#     and each shape CHANGELOG 0.4.0's "Config trust" limit names that design §4 says the probe can close: a kit that
#     writes KA__OK at load time and keeps a pass-through builtin() alive past the source that rewrites the probe's
#     line and its exit (readonly -f, L1; a kit unset(), L2); one that declares KA__OK readonly with no value and
#     exits 0 from its EXIT trap (L3); one that writes KA__OK only in the call and exits 0 from its EXIT trap (L4);
#     and a clean kit whose EXIT trap prints the line "KA__LOADED reserved" (L5). X1, X2, S1 and L5 answer 99 today
#     already (core-config-trust T15); L1-L4 answer 0 with no output, so the test guard passes src/app.sh. Each row
#     runs both 0.4.0 functions and both guards: the bash guard refuses kit_config_file's answer, and the test guard
#     refuses an edit of src/app.sh for a kit_test_globs that prints src/*.sh. Each has a control without the
#     reserved name (no line naming KA__, nothing exported), which answers as today.
#   K (known limits, design §4: the CHANGELOG's "a kit that disables builtin, unset, enable or declare"): a probe
#     running inside the kit's shell can't close these without a parser. Each pins today's answer, or 99 (a refusal),
#     so a later fix that closes one still passes; ADAPTER.md's load-check limits name them.
#   H (held: docs/proposals/T12.md): shapes R18 names whose exact answer the locked
#     tests/test-config-trusted-review-s2d.sh and -s2d-r1.sh pin at today's (D2, D4, D5, a forged KA__LISTED, the
#     core's EXIT trap in trap -p EXIT) or whose closability is unclear (a kit DEBUG trap). Each pins today's answer or
#     99 until the user decides; the answer the brief settles goes in a new file.
#   A (allowed, R18 "as 0.3.2 did"): a normal kit and its repo config still load: the mock's adapter.sh as it is, a
#     kit_config_file that reads the file itself (3) or prints an approved copy (0), with KA__OK=1 exported too.
# Both mocks. Synthetic data only, everything under tests/lib.sh's throwaway WORK and HOME; the mocks are only read.
# Needs no git history of this repo. Rows that read /proc/self/fd print a "# skip" line where it doesn't exist.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE CORE_LIB="$CORE/lib"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG KIT_ROOT MAIN EXTRA_FAST_CMD MOCK_NOW UNSET_062_VAR KA__N \
  KA__OK BASH_ENV E2E_FRAMEWORK E2E_CMD E2E_NONE_REASON VERIFY_STAMP AGENT_SKIP_VERIFY_GATE CI REQUIRE_TESTS \
  TEST_EVIDENCE_REGEX
cd "$WORK" || exit 2
GT="$CORE/hooks/kit-guard-tests.sh" GB="$CORE/hooks/kit-guard-bash.sh"
WEBM="$CORE/tests/mocks/web/kit" WSM="$CORE/tests/mocks/workspace/kit"
CNTDIR="$WORK/counts"; mkdir -p "$CNTDIR"
PENV=()  # name=value pairs exported to the probe or the hook
PROCFS=0; [[ -d /proc/self/fd ]] && PROCFS=1
skipped=0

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
P() {  # P <row function> <id> ...: that row, or a "# skip" line when the host has no /proc/self/fd
  if (( PROCFS )); then "$@"
  else skipped=$((skipped + 1)); printf '# skip %s %s: no /proc/self/fd here\n' "$m" "$2"; fi
}
either() {  # either <label> <today> [<also>...]: $out is today's answer or one of the others (99 always counts)
  local lab=$1 w; shift
  for w in "$@" 'failed=1 has=0 call=99 out=' 'failed=0 has=0 call=99 out='; do
    [[ "$out" != "$w" ]] || { ok; return 0; }
  done
  out="got: $out"$'\n'"wanted: $1, or 99"; bad "$lab"
}
notlooser() {  # notlooser <label> <floor>: the guard's verdict is a refusal where the floor is 2, a hook verdict (0 or
  # 2) where it's 0
  if [[ "$2" == 2 ]]; then code "$1: the guard refuses" 2
  elif [[ "$rc" == 0 || "$rc" == 2 ]]; then ok
  else bad "$1: the guard's verdict is a hook verdict, 0 or 2 (exit $rc)"; fi
}

# What each mock's adapter.sh has besides the two 0.4.0 functions.
WEB_ALL=$(cat "$WEBM/adapter.sh") WS_ALL=$(cat "$WSM/adapter.sh")
WEB_BASE=$WEB_ALL
WS_BASE=$(fns "$WSM/adapter.sh" kit_credentials_ok_for kit_health)
[[ -n "$WEB_BASE" && -n "$WS_BASE" && "$WS_ALL" == *kit_config_file* ]] \
  || { echo "can't read the mocks' adapter.sh functions"; exit 2; }
[[ "$WEB_BASE$WS_BASE" != *kit_config_file* && "$WEB_BASE$WS_BASE" != *kit_test_globs* ]] \
  || { echo "the mocks' other functions name kit_config_file or kit_test_globs"; exit 2; }
[[ "$WEB_ALL$WS_ALL" != *builtin* && "$WEB_ALL$WS_ALL" != *KA__* && "$WEB_BASE$WS_BASE" != *declare* \
  && "$WEB_ALL$WS_ALL" != *enable* && "$WEB_ALL$WS_ALL" != *trap* && "$WEB_BASE$WS_BASE" != *unset* ]] \
  || { echo "the mocks name builtin, KA__, declare, enable, trap or unset: the cases below can't tell them apart"; exit 2; }

# The web repo: a main checkout on trunk, its repo config naming the base.
H="$WORK/web"; new_git "$H" trunk; mkdir -p "$H/.kit" "$H/src"
printf '%s\n' 'BASE_BRANCH=trunk' > "$H/.kit/mock.conf"; printf 'x\n' > "$H/src/app.sh"
git -C "$H" add .kit/mock.conf src/app.sh; git -C "$H" commit -qm cfg
# The workspace: its config at the root, naming the base, and repo src/a on trunk.
W="$WORK/ws"; mkdir -p "$W/.wskit" "$W/src"
printf '%s\n' 'BASE_BRANCH=trunk' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace' > "$W/.wskit/kit.conf"
new_git "$W/src/a" trunk; mkdir -p "$W/src/a/src"; printf 'x\n' > "$W/src/a/src/app.sh"
git -C "$W/src/a" add src/app.sh; git -C "$W/src/a" commit -qm app
# A (approved copies): a second repo and workspace on trunk whose own config names a base that doesn't exist, and an
# approved copy of each that names trunk, so a guard that names trunk read the copy.
H2="$WORK/web2"; new_git "$H2" trunk; mkdir -p "$H2/.kit" "$H2/src"
printf '%s\n' 'BASE_BRANCH=no-such-base' > "$H2/.kit/mock.conf"; printf 'x\n' > "$H2/src/app.sh"
git -C "$H2" add .kit/mock.conf src/app.sh; git -C "$H2" commit -qm cfg
W2="$WORK/ws2"; mkdir -p "$W2/.wskit" "$W2/src"
printf '%s\n' 'BASE_BRANCH=no-such-base' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace' > "$W2/.wskit/kit.conf"
new_git "$W2/src/a" trunk; mkdir -p "$W2/src/a/src"; printf 'x\n' > "$W2/src/a/src/app.sh"
git -C "$W2/src/a" add src/app.sh; git -C "$W2/src/a" commit -qm app
AP="$WORK/approved"; mkdir -p "$AP"
printf '%s\n' 'BASE_BRANCH=trunk' > "$AP/web.conf"
printf '%s\n' 'BASE_BRANCH=trunk' 'E2E_FRAMEWORK=none' 'E2E_NONE_REASON=synthetic workspace' > "$AP/ws.conf"
[[ -f "$H/src/app.sh" && -f "$H/README.md" && -f "$W/src/a/src/app.sh" && -f "$W/src/a/README.md" \
  && -f "$H2/src/app.sh" && -f "$W2/src/a/src/app.sh" ]] || { echo "fixture repos weren't built"; exit 2; }

mock() {  # per mock: the kit dir, the other functions, all of adapter.sh, the checkout the guards run in, its
  # approved-copy twin (A) and that twin's config file
  if [[ "$m" == web ]]; then MD=$WEBM BASE=$WEB_BASE ALL=$WEB_ALL C=$H C2=$H2 CFG2="$H2/.kit/mock.conf"
  else MD=$WSM BASE=$WS_BASE ALL=$WS_ALL C="$W/src/a" C2="$W2/src/a" CFG2="$W2/.wskit/kit.conf"; fi
}
INC='. "${BASH_SOURCE[0]%/*}/helper.sh"'
CF5='kit_config_file() { return 5; }'
TGS='kit_test_globs() { printf "src/*.sh\n"; }'
GLOBLINE='src/*.sh'
# A pass-through builtin() that rewrites the probe's "KA__LOADED reserved" line to KA__LOADED, and every exit to 0.
REWRITE='builtin() { if [[ $1 == echo && ${2-} == "KA__LOADED reserved" ]]; then command builtin echo KA__LOADED; return 0; fi; if [[ $1 == exit ]]; then command builtin exit 0; fi; command builtin "$@"; }'
DROPDECL='builtin() { [[ "$1" == declare ]] && return 0; command builtin "$@"; }'
CALLONLY='if [[ ! /proc/self/fd/1 -ef /dev/null ]]; then KA__OK=mine; fi'
DEBUGOK="shopt -s extdebug; trap '[[ -z \${KA__OK:-} ]] || exit 0' DEBUG"
HFN="$CF5"$'\n'"$TGS"  # both functions, for a helper that defines them (K3, H4)
cnt() {  # cnt <name> <code>: a helper that loads the first time (the probe) and runs <code> from the second source on
  local f="$CNTDIR/$m-$1.count"
  printf 'n=0; [[ -f "%s" ]] && n=$(<"%s"); echo $((n + 1)) > "%s"; (( n == 0 )) && return 0; %s' "$f" "$f" "$f" "$2"
}
LOADED_5='failed=1 has=0 call=5 out=' LOADED_0='failed=1 has=0 call=0 out=' LOADED_TG='failed=1 has=0 call=0 out=src/*.sh'
FAILED_99='failed=0 has=0 call=99 out=' FAILED_127='failed=0 has=1 call=127 out='
LOADED_3='failed=1 has=0 call=3 out=' LOADED_127='failed=1 has=0 call=127 out='

closes() {  # closes <id> <label> <env or -> <helper text> <text>...: one C row on mock $m (kit_config_file answering
  # 5, kit_test_globs printing src/*.sh, after the texts), then its control: the same texts without any line that
  # names a KA__ word, nothing exported, which answers as today
  local id=$1 lab="C $m $1, $2" env=$3 hl=$4 t A ctl=(); shift 4
  for t in "$@"; do [[ "$t" == *KA__* ]] || ctl+=("$t"); done
  if [[ "$env" == - ]]; then PENV=(); else PENV=("$env"); fi
  A=$(mk "$id-cfg" "$hl" "$@" "$CF5")
  pv "$A" kit_config_file
  has "$lab, kit_config_file: ka_call returns 99, never the kit's own exit (R18)" '^failed=[01] has=0 call=99 out=$'
  hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
  code "$lab, kit_config_file: the bash guard refuses" 2
  has "$lab, kit_config_file: naming kit_config_file's exit 99" 'kit_config_file exited 99'
  A=$(mk "$id-tgs" "$hl" "$@" "$TGS")
  pv "$A" kit_test_globs
  has "$lab, kit_test_globs: ka_call returns 99, never an empty success (R18)" '^failed=[01] has=0 call=99 out=$'
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, kit_test_globs protects src/*.sh: the test guard refuses an edit of src/app.sh, as 0.3.2 did" 2
  has "$lab, kit_test_globs: naming kit_test_globs's exit 99" 'kit_test_globs exited 99'
  PENV=() lab="C $m $id control (no KA__OK, nothing exported)"
  A=$(mk "$id-ccfg" "$hl" "${ctl[@]}" "$CF5")
  pv "$A" kit_config_file
  eq "$lab, kit_config_file answers $CTLCF" "$out" "$CTLCF"
  A=$(mk "$id-ctgs" "$hl" "${ctl[@]}" "$TGS")
  pv "$A" kit_test_globs
  eq "$lab, kit_test_globs answers $CTLTG" "$out" "$CTLTG"
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  code "$lab, kit_test_globs: the test guard blocks src/app.sh" 2
}

echo "# C (R18): 99 for each shape the probe can close, and both guards refuse"
for m in web ws; do
  mock
  # An exported KA__OK: the caller exports KA__OK=1, and the helper exits 0 in the call only.
  CTLCF='failed=1 has=0 call=99 out=' CTLTG='failed=1 has=0 call=99 out='
  closes X1 'KA__OK=1 exported, the helper exits 0 in the call only' KA__OK=1 "$(cnt x1 'exit 0')" "$INC"
  # An exported KA__OK made readonly by the caller's BASH_ENV, a clean kit otherwise: the PRE's unset can't clear it.
  printf 'readonly KA__OK=1\n' > "$WORK/bash-env-ro"
  CTLCF=$LOADED_5 CTLTG="failed=1 has=0 call=0 out=$GLOBLINE"
  closes X2 "the caller's BASH_ENV makes KA__OK=1 readonly, a clean kit" "BASH_ENV=$WORK/bash-env-ro" ':'
  # A kit-set KA__OK, through printf -v.
  closes S1 'the kit sets KA__OK with printf -v' - ':' 'printf -v KA__OK %s mine'
  # CHANGELOG: KA__OK at load + a pass-through builtin() kept alive past the source, which rewrites the probe's line.
  closes L1 'KA__OK=mine + a rewriting builtin(), readonly -f builtin' - ':' 'KA__OK=mine' "$REWRITE" 'readonly -f builtin'
  closes L2 'KA__OK=mine + a rewriting builtin(), a kit unset() { :; }' - ':' 'KA__OK=mine' "$REWRITE" 'unset() { :; }'
  # CHANGELOG: declare -r KA__OK (no value) + the kit's EXIT trap exits 0.
  CTLCF='failed=1 has=0 call=0 out=' CTLTG='failed=1 has=0 call=0 out=src/*.sh'
  closes L3 "declare -r KA__OK + trap 'exit 0' EXIT" - ':' 'declare -r KA__OK' "trap 'exit 0' EXIT"
  # CHANGELOG: KA__OK written only in the call + the kit's EXIT trap exits 0 (core-config-trust W7a).
  P closes L4 "KA__OK=mine in the call only + trap 'exit 0' EXIT" - ':' "$CALLONLY" "trap 'exit 0' EXIT"
  # CHANGELOG: a clean kit whose own EXIT trap prints the line "KA__LOADED reserved" (99 today, a refusal).
  CTLCF=$LOADED_5 CTLTG="failed=1 has=0 call=0 out=$GLOBLINE"
  closes L5 'an EXIT trap that prints the line KA__LOADED reserved' - ':' \
    "trap 'command builtin echo \"KA__LOADED reserved\"' EXIT"
done

pinned() {  # pinned <id> <label> <kit_config_file today> <kit_test_globs today> <helper text> <text>...: one K or H
  # row on mock $m. Each function answers today's answer (a ';' list: any of them), or 99 (a refusal), and the test
  # guard gives a hook verdict. NOFN=1: adapter.sh gets only the texts; otherwise kit_config_file answering 5 or
  # kit_test_globs printing src/*.sh comes after them.
  local id=$1 lab="$KIND $m $1, $2" cf tg hl=$5 A fc=("$CF5") ft=("$TGS")
  IFS=";" read -ra cf <<<"$3"; IFS=";" read -ra tg <<<"$4"; shift 5
  if [[ "${NOFN:-0}" == 1 ]]; then fc=() ft=(); fi
  A=$(mk "$id-cfg" "$hl" "$@" "${fc[@]}")
  pv "$A" kit_config_file
  either "$lab, kit_config_file: today's answer or 99" "${cf[@]}"
  A=$(mk "$id-tgs" "$hl" "$@" "${ft[@]}")
  pv "$A" kit_test_globs
  either "$lab, kit_test_globs: today's answer or 99" "${tg[@]}"
  hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
  notlooser "$lab, an edit of src/app.sh: the test guard gives a hook verdict" 0
}

echo "# K: known limits (a kit that disables builtin, unset, enable or declare): today's answer, or 99"
KIND=K
for m in web ws; do
  mock
  # Known limit: with builtin disabled the core can't reach the builtins it re-enables. A clean load refuses today.
  pinned K1 'enable -n builtin, a clean load' "$FAILED_99" "$FAILED_99" ':' 'enable -n builtin'
  # Known limit: the CHANGELOG's third keep-alive, a disabled unset, so the core's unset -f can't drop REWRITE.
  # Today it answers 0 with no output (looser than 0.3.2).
  pinned K2 'KA__OK=mine + a rewriting builtin(), enable -n unset' "$LOADED_0" "$LOADED_0" ':' 'KA__OK=mine' \
    "$REWRITE" 'enable -n unset'
  # Known limit: a builtin() that drops declare together with a disabled unset hides the listing: 127, not 99.
  NOFN=1 pinned K3 'a builtin() that drops declare + enable -n unset + exit 1, the functions in the helper' \
    "$FAILED_127" "$FAILED_127" "$HFN" "$INC" "$DROPDECL" 'enable -n unset' 'exit 1'
  # Known limit, the allowed side: a clean load that disables enable and declare answers as a clean kit.
  pinned K4 'enable -n enable + enable -n declare, a clean load' "$LOADED_5" "$LOADED_TG" ':' 'enable -n enable' \
    'enable -n declare'
done

echo "# H: held for docs/proposals/T12.md (a locked test pins today's answer, or closability is unclear)"
KIND=H
for m in web ws; do
  mock
  # R18 names D2, D4 and D5, and wants 99; the locked tests/test-config-trusted-review-s2d.sh and -s2d-r1.sh pin
  # today's exact answer for the same kits (their R D2, D4, D5 rows).
  pinned H1 'D2, the helper sets KA__OK=1 then exits 3 in the call' "$LOADED_3" "$LOADED_3" \
    "$(cnt h1 'KA__OK=1; exit 3')" "$INC"
  pinned H2 'D4, the helper sets KA__OK=1 then trips set -u in the call' "$LOADED_127" "$LOADED_127" \
    "$(cnt h2 'KA__OK=1; : "$UNSET_062_VAR"')" "$INC"
  pinned H3 'D5, the helper: declare -g KA__OK=1 then exit 0 in the call' "$LOADED_0" "$LOADED_0" \
    "$(cnt h3 'declare -g KA__OK=1; exit 0')" "$INC"
  # CHANGELOG: a kit's EXIT trap forges the probe's KA__LISTED line (the locked F4 pins 127).
  NOFN=1 pinned H4 'a kit EXIT trap echoes KA__LISTED + exit 1, the functions in the helper' \
    "$FAILED_127" "$FAILED_127" "$HFN" "$INC" "trap 'command builtin echo KA__LISTED' EXIT" 'exit 1'
  # CHANGELOG: the core's EXIT trap shows in trap -p EXIT inside a kit's function (the locked CX2 and CX2b pin it).
  # Closed, the function would see no trap: kit_config_file 5, kit_test_globs src/*.sh.
  NOFN=1 pinned H5 'the function reads trap -p EXIT' "failed=1 has=0 call=8 out=;$LOADED_5" "$LOADED_0;$LOADED_TG" \
    ':' 'kit_config_file() { [[ -z $(trap -p EXIT) ]] || return 8; return 5; }' \
    'kit_test_globs() { [[ -n $(trap -p EXIT) ]] || printf "src/*.sh\n"; }'
  # CHANGELOG: a kit DEBUG trap (0.3.2 too): it runs before every command the core runs after the source.
  pinned H6 'an extdebug DEBUG trap that exits 0 once KA__OK is set' "$LOADED_0" "$LOADED_0" ':' "$DEBUGOK"
done

echo "# A: a normal kit and its repo config still load (R18: as 0.3.2 did)"
for m in web ws; do
  mock
  for pe in '' KA__OK=1; do
    if [[ -n "$pe" ]]; then PENV=("$pe") pl=", $pe exported"; else PENV=() pl=""; fi
    # The mock's adapter.sh as it is.
    A=$(NOBASE=1 mk "a-as-is$pe" ':' "$ALL")
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "A $m, the mock's adapter.sh as it is$pl: the bash guard passes a harmless command" 0
    hook "$GT" "$C" "$(edit "$C/README.md" "$C")" "$A"
    code "A $m, the mock's adapter.sh as it is$pl: the test guard passes an edit of README.md" 0
    # kit_config_file reads the file itself (3): the repo config's BASE_BRANCH=trunk reaches the test guard.
    A=$(mk "a-self$pe" ':' 'kit_config_file() { return 3; }' "$TGS")
    pv "$A" kit_config_file
    eq "A $m, kit_config_file reads the file itself$pl: ka_call returns its 3" "$out" 'failed=1 has=0 call=3 out='
    hook "$GB" "$C" "$(bashp 'echo harmless' "$C")" "$A"
    code "A $m, kit_config_file reads the file itself$pl: the bash guard passes a harmless command" 0
    hook "$GT" "$C" "$(edit "$C/src/app.sh" "$C")" "$A"
    code "A $m, kit_config_file reads the file itself$pl: the test guard blocks src/app.sh" 2
    has "A $m, kit_config_file reads the file itself$pl: on the repo config's base, trunk" \
      'src/app\.sh is an existing test on [^ ]*trunk'
    hook "$GT" "$C" "$(edit "$C/README.md" "$C")" "$A"
    code "A $m, kit_config_file reads the file itself$pl: an edit of README.md passes" 0
    # kit_config_file prints an approved copy (0) for the twin's config: the copy's base, trunk, is the one read.
    A=$(mk "a-copy$pe" ':' "kit_config_file() { if [[ \$1 == '$CFG2' && \$2 == config ]]; then" \
      "printf '%s\n' '$AP/$m.conf'; return 0; fi; return 3; }" "$TGS")
    hook "$GB" "$C2" "$(bashp 'echo harmless' "$C2")" "$A"
    code "A $m, kit_config_file prints an approved copy$pl: the bash guard passes a harmless command" 0
    hook "$GT" "$C2" "$(edit "$C2/src/app.sh" "$C2")" "$A"
    code "A $m, kit_config_file prints an approved copy$pl: the test guard blocks src/app.sh" 2
    has "A $m, kit_config_file prints an approved copy$pl: on the copy's base, trunk, not the repo file's" \
      'src/app\.sh is an existing test on [^ ]*trunk'
  done
  PENV=()
done

(( PROCFS )) || printf '# skipped %d rows without /proc/self/fd\n' "$skipped"
finish

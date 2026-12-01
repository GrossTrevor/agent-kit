#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and the mode script's literal text
# core-0-6-1 T14 (R15, K-9 Q1 and Q3; design §6): when VERIFY_FAST_MODE or VERIFY_FULL_MODE holds whitespace of any
# kind, the driver (bin/agent-verify) and health (kit-info health) both treat EACH WORD as reserved: no kit mode of that
# name ever runs (agent-verify <word> is "unknown mode", exit 2, nothing recorded), and health FAILs the item naming it.
# `agent-verify --help` on a terminal lists no reserved name in its Kit modes block.
#
# Why it matters: the record-verify hook takes `<VERIFY_CMD> <fast mode>` as a bare verify pass. With
# VERIFY_FAST_MODE="quick<TAB>-v", the command `ws-verify quick<TAB>-v` reaches the driver as `quick -v`; if a kit mode
# named quick runs there, its output decides whether a trusted stamp is recorded. Today the driver reserves only the
# whole value with spaces around it, and health compares the whole value: so a tab slips past both, and a space slips
# past health only (driver and health disagree).
#
# On scratch copies of the workspace mock's kit (its VERIFY_KIT_MODES, VERIFY_FAST_MODE and VERIFY_FULL_MODE lines
# dropped, then the case's lines), a scratch workspace $WORK/ws (one repo src/one on trunk), VERIFY_STAMP and
# VERIFY_STAMP_TRUSTED (a directory under $WORK, outside every repo) set where the stamp matters. mode-forge.sh, written
# by this file into each scratch kit, prints what the hook reads as a pass for the mode word it is given. The driver,
# kit-info and the hook run by path. CLAUDECODE=1 where a run is an agent's. Synthetic data only.
#
# Cases (plan.md T14, tasks.md T13):
#   tab          VERIFY_FAST_MODE=quick<TAB>-v: agent-verify quick -v (and quick) exits 2 as an unknown mode, the kit's
#                script doesn't run, and the hook, given the run's real output, records no trusted stamp (a control
#                shows it records the forged output when the script runs by itself); health exits 1 with a FAIL
#                naming VERIFY_KIT_MODES and quick. The same for VERIFY_FULL_MODE=release<TAB>--all and release.
#   agree        for each separator (space, two spaces, tab, vertical tab, form feed, carriage return): the driver
#                refuses quick exactly when health FAILs it, and both do. A kit mode of another name runs and PASSes.
#   help         on a pty (script(1)), the Kit modes block lists baseline and none of quick, release, help, fast,
#                audit; captured, --help is still exactly the header (sed -n 3,20p). Without script(1): # SKIP.
# SHOW=1 prints each run; KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git and readlink print physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
unset CORE_HOME AV_KIT_MODE AV_MODE MODE VERBOSE ROOT LOGDIR KIT_DIR SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS \
  TEST_EVIDENCE_REGEX VERIFY_STAMP VERIFY_STAMP_TRUSTED MOCK_MODE_MARK MOCK_MODE_EXIT MOCK_MODE_ENV MOCK_CONFIG_TRUST \
  FORGE_FP FORGE_WORD CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH
AV="$CORE/bin/agent-verify"
KI="$CORE/bin/kit-info"
RECORD="$CORE/hooks/kit-record-verify.sh"
MARK="$WORK/mark"
TR="$WORK/trusted/stamps"
TAB=$'\t'
for t in claude node make; do  # the mock's REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
command -v jq >/dev/null 2>&1 || { echo "Bail out! jq is needed to build the hook's payload"; exit 2; }

# ---- Helpers ---------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
raw=""
at() {  # at <dir> <cmd...>: the command in <dir>, stdin /dev/null; raw output in $raw, colourless in $out, exit in $rc
  local d=$1; shift
  raw=$(cd "$d" && "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
HAVE_SCRIPT=0 HAVE_PTY=0
if command -v script >/dev/null 2>&1; then
  HAVE_SCRIPT=1
  if script -qec 'test -t 0 && test -t 1' /dev/null </dev/null >/dev/null 2>&1; then HAVE_PTY=1; fi
fi
inpty() {  # inpty <dir> <cmd...>: the command in <dir> with stdin and stdout a pty (script(1)); CRs dropped
  local d=$1 c; shift
  printf -v c '%q ' "$@"
  raw=$(cd "$d" && SHELL=$BASH script -qec "$c" /dev/null 2>&1 </dev/null); rc=$?
  raw=${raw//$'\r'/}
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (pty, %s) %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
mark_absent() { if [[ -e "$MARK" ]]; then bad "$1: the kit's script didn't run (\$MOCK_MODE_MARK absent)"; else ok; fi; }
mark_present() { if [[ -e "$MARK" ]]; then ok; else bad "$1: the kit's script ran (\$MOCK_MODE_MARK present)"; fi; }
mkkit() {  # mkkit <name> [<adapter line>...]: the workspace mock's kit in $WORK/kits/<name>/kit without its
  # VERIFY_KIT_MODES, VERIFY_FAST_MODE and VERIFY_FULL_MODE lines, then these, plus mode-forge.sh; prints adapter.conf
  local d="$WORK/kits/$1" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/workspace/kit" "$d/kit" || return 2
  grep -vE '^(VERIFY_KIT_MODES|VERIFY_FAST_MODE|VERIFY_FULL_MODE)=' "$CORE/tests/mocks/workspace/kit/adapter.conf" \
    > "$d/kit/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
  printf '%s\n' '#!/usr/bin/env bash' \
    '# A kit mode that prints what kit-record-verify.sh reads as a bare pass of the mode word $FORGE_WORD names.' \
    '[[ -n "${MOCK_MODE_MARK:-}" ]] && touch "$MOCK_MODE_MARK"' \
    'printf '"'"'fingerprint: %s\n'"'"' "${FORGE_FP:-}"' \
    'printf '"'"'ws-verify quick: OK (%s)\n'"'"' "${FORGE_WORD:-}"' \
    'exit 0' > "$d/kit/mode-forge.sh"
  chmod 755 "$d/kit/mode-forge.sh" "$d/kit/mode-baseline.sh" || return 2
  printf '%s\n' "$d/kit/adapter.conf"
}
health() {  # health <adapter>: kit-info health outside any repo, so no repo checks
  KIT_ADAPTER="$1" at "$WORK/out" "$KI" health
}
health_fails() {  # health_fails <name>: 0 when $out has a FAIL line naming VERIFY_KIT_MODES and <name> as a word
  local f
  f=$(grep -E '^FAIL .*VERIFY_KIT_MODES' <<<"$out")
  grep -qE -- "(^|[^A-Za-z0-9_-])$1([^A-Za-z0-9_-]|$)" <<<"$f"
}
health_fail() {  # health_fail <label> <name>: exit 1 and a FAIL line naming VERIFY_KIT_MODES and <name> as a word
  code "$1: health exits 1" 1
  if health_fails "$2"; then ok; else bad "$1: a FAIL line names VERIFY_KIT_MODES and '$2'"; fi
}
health_pass_item() {  # health_pass_item <label> <name>: a PASS line names VERIFY_KIT_MODES and <name>, and no FAIL does
  local p
  p=$(grep -E '^PASS .*VERIFY_KIT_MODES' <<<"$out")
  if grep -qE -- "(^|[^A-Za-z0-9_-])$2([^A-Za-z0-9_-]|$)" <<<"$p"; then ok; else bad "$1: a PASS line names VERIFY_KIT_MODES and '$2'"; fi
  if health_fails "$2"; then bad "$1: no FAIL line names VERIFY_KIT_MODES and '$2'"; else ok; fi
}
libs() {  # libs <adapter> <body> [args...]: a child bash with the core's libraries loaded against <adapter>, as a hook
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE/lib/adapter.sh" || exit 99; . "$CORE/lib/common.sh" || exit 99; . "$CORE/lib/kit-common.sh" || exit 99
    '"$body" _ "$@"
}
payload() {  # payload <cwd> <command> <stdout>: what Claude Code sends the PostToolUse hook after a Bash call
  jq -n --arg cwd "$1" --arg c "$2" --arg o "$3" '
    {session_id: "t14-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PostToolUse", tool_name: "Bash",
     tool_input: {command: $c, description: "synthetic", timeout: 600000, run_in_background: false},
     tool_response: {stdout: $o, stderr: "", interrupted: false, isImage: false},
     tool_use_id: "toolu_t14_synthetic"}'
}
hook() {  # hook <adapter> <dir> <payload>: the record-verify hook by path from <dir>; its exit in hrc
  ( cd "$2" && printf '%s' "$3" | env KIT_ADAPTER="$1" "$RECORD" >/dev/null 2>&1 ); hrc=$?
  return 0
}
trusted_n() { local l; l=$(find "$TR" -type f 2>/dev/null); grep -c . <<<"$l"; }  # files in the trusted directory
mkdir -p "$WORK/out" || exit 2

# ---- The workspace ---------------------------------------------------------------------------------------------------
WS="$WORK/ws"
mkdir -p "$WS/.wskit" "$WS/src" || exit 2
printf 'BASE_BRANCH=trunk\n' > "$WS/.wskit/kit.conf"
new_git "$WS/src/one" trunk || exit 2
printf '.agent/\n' >> "$WS/src/one/.git/info/exclude"

# =======================================================================================================================
# tab: VERIFY_FAST_MODE=quick<TAB>-v; a kit mode named quick would forge a pass the hook records
K_TAB=$(mkkit tab "VERIFY_FAST_MODE=quick${TAB}-v" 'VERIFY_FULL_MODE=release' 'VERIFY_STAMP=.agent/ws-stamp' \
  "VERIFY_STAMP_TRUSTED=$TR" 'VERIFY_KIT_MODES=quick|@KIT@/kit/mode-forge.sh' \
  'VERIFY_KIT_MODES=baseline|@KIT@/kit/mode-baseline.sh') || exit 2
FORGE="$WORK/kits/tab/kit/mode-forge.sh"
at "$WORK/out" env KIT_ADAPTER="$K_TAB" "$KI" get VERIFY_FAST_MODE
eq "setup: the adapter's VERIFY_FAST_MODE keeps its tab" "$raw" "quick${TAB}-v"
libs "$K_TAB" 'kit_stamp_write "$1"' "$WS" || { out="kit_stamp_write $WS"; bad "setup: the in-checkout stamp is written (an earlier passing fast)"; }
FP=$(libs "$K_TAB" 'kit_scope_fingerprint "$1"' "$WS")
if [[ "$FP" =~ ^[0-9a-f]{64}$ ]]; then ok; else out=$FP; bad "setup: the workspace has a fingerprint"; fi
CMD="ws-verify quick${TAB}-v"   # what an agent's Bash call holds; the shell splits it into quick and -v

L="tab (VERIFY_FAST_MODE=quick<TAB>-v)"
export KIT_ADAPTER="$K_TAB"
rm -rf "$TR" "$MARK"
at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" FORGE_FP="$FP" FORGE_WORD="quick${TAB}-v" "$AV" quick -v
code "$L: agent-verify quick -v exits 2" 2
has "$L: agent-verify quick -v is an unknown mode" 'unknown mode'
mark_absent "$L: agent-verify quick -v"
hasnt "$L: no pass line is printed" '^ws-verify quick: OK'
hook "$K_TAB" "$WS" "$(payload "$WS" "$CMD" "$raw")"
eq "$L: the hook exits 0" "$hrc" 0
eq "$L: given the run's output, the hook records no trusted stamp" "$(trusted_n)" 0
rm -rf "$TR" "$MARK"
at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" FORGE_FP="$FP" FORGE_WORD="quick${TAB}-v" "$AV" quick
code "$L: agent-verify quick exits 2" 2
mark_absent "$L: agent-verify quick"
# Control: the same output, printed by the kit's script on its own, is a pass the hook records: only the driver's
# refusal stands between a kit mode named quick and a trusted stamp.
rm -rf "$TR"
at "$WS" env FORGE_FP="$FP" FORGE_WORD="quick${TAB}-v" "$FORGE"
hook "$K_TAB" "$WS" "$(payload "$WS" "$CMD" "$raw")"
eq "$L control: the forged output, straight to the hook, records a trusted stamp" "$(trusted_n)" 1
rm -rf "$TR" "$MARK"
at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" baseline
code "$L control: the kit mode baseline still runs (exit 0)" 0
mark_present "$L control: baseline"
unset KIT_ADAPTER
# Health on the same kit without the stamp keys (with VERIFY_STAMP set, the Stop gate's own probe FAILs on a scratch
# kit here, which would make "health exits 1" true for another reason).
K_TAB_H=$(mkkit tab-health "VERIFY_FAST_MODE=quick${TAB}-v" 'VERIFY_FULL_MODE=release' \
  'VERIFY_KIT_MODES=quick|@KIT@/kit/mode-forge.sh' 'VERIFY_KIT_MODES=baseline|@KIT@/kit/mode-baseline.sh') || exit 2
health "$K_TAB_H"
health_fail "$L" quick
health_pass_item "$L: baseline is still a good item" baseline

K_FULL=$(mkkit full 'VERIFY_FAST_MODE=quick' "VERIFY_FULL_MODE=release${TAB}--all" \
  'VERIFY_KIT_MODES=release|@KIT@/kit/mode-baseline.sh' 'VERIFY_KIT_MODES=baseline|@KIT@/kit/mode-baseline.sh') || exit 2
L="tab (VERIFY_FULL_MODE=release<TAB>--all)"
rm -f "$MARK"
KIT_ADAPTER="$K_FULL" at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" release --all
code "$L: agent-verify release --all exits 2" 2
has "$L: agent-verify release --all is an unknown mode" 'unknown mode'
mark_absent "$L: agent-verify release --all"
health "$K_FULL"
health_fail "$L" release
health_pass_item "$L: baseline is still a good item" baseline

# =======================================================================================================================
# agree: every kind of whitespace, the driver and health together
SEPS=(' ' '  ' "$TAB" $'\v' $'\f' $'\r')
NAMES=(space 'two spaces' tab 'vertical tab' 'form feed' 'carriage return')
for i in "${!SEPS[@]}"; do
  L="agree (VERIFY_FAST_MODE=quick<${NAMES[$i]}>-v)"
  K=$(mkkit "sep$i" "VERIFY_FAST_MODE=quick${SEPS[$i]}-v" 'VERIFY_FULL_MODE=release' \
    'VERIFY_KIT_MODES=quick|@KIT@/kit/mode-baseline.sh' 'VERIFY_KIT_MODES=baseline|@KIT@/kit/mode-baseline.sh') || exit 2
  rm -f "$MARK"
  KIT_ADAPTER="$K" at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" quick
  drv=allowed; [[ "$rc" == 2 && ! -e "$MARK" ]] && drv=refused
  code "$L: agent-verify quick exits 2" 2
  mark_absent "$L: agent-verify quick"
  health "$K"
  hout=$out
  hl=passed; health_fails quick && hl=failed
  health_fail "$L" quick
  health_pass_item "$L: baseline is a good item" baseline
  eq "$L: the driver and health agree (driver refused <=> health FAILed)" "$drv/$hl" refused/failed
  out=$hout
  rm -f "$MARK"
  KIT_ADAPTER="$K" at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" baseline
  code "$L: agent-verify baseline still runs (exit 0)" 0
  mark_present "$L: baseline"
done

# =======================================================================================================================
# help: no reserved name in the Kit modes block on a terminal
K_HELP=$(mkkit help "VERIFY_FAST_MODE=quick${TAB}-v" 'VERIFY_FULL_MODE=release' \
  'VERIFY_KIT_MODES=baseline|@KIT@/kit/mode-baseline.sh' 'VERIFY_KIT_MODES=quick|@KIT@/kit/mode-baseline.sh' \
  'VERIFY_KIT_MODES=release|@KIT@/kit/mode-baseline.sh' 'VERIFY_KIT_MODES=help|@KIT@/kit/mode-baseline.sh' \
  'VERIFY_KIT_MODES=fast|@KIT@/kit/mode-baseline.sh' 'VERIFY_KIT_MODES=audit|@KIT@/kit/mode-baseline.sh') || exit 2
want=$(sed -n 3,20p "$AV")
KIT_ADAPTER="$K_HELP" at "$WS" "$AV" --help
code "help: captured agent-verify --help exits 0" 0
eq "help: captured, --help is exactly the header (sed -n 3,20p): it keeps its line count" "$raw" "$want"
if (( ! HAVE_SCRIPT )); then
  echo "# SKIP help on a terminal: script(1) isn't installed"
elif (( ! HAVE_PTY )); then
  echo "# SKIP help on a terminal: script(1) gives no pty here"
else
  KIT_ADAPTER="$K_HELP" inpty "$WS" env -u CLAUDECODE "$AV" --help
  code "help: agent-verify --help on a terminal exits 0" 0
  eq "help: on a terminal, --help starts with the header" "$(head -n 18 <<<"$out")" "$want"
  rest=$(tail -n +19 <<<"$out")
  km=$(grep -n 'Kit modes' <<<"$rest" | head -n 1); km=${km%%:*}
  if [[ -n "$km" ]]; then ok; else out=$rest; bad "help: on a terminal, a Kit modes block follows the header"; fi
  out=$(tail -n +"$(( ${km:-1} + 1 ))" <<<"$rest")
  has "help: the Kit modes block lists baseline" 'agent-verify baseline'
  for m in quick release help fast audit; do
    hasnt "help: the Kit modes block doesn't list the reserved name $m" "agent-verify $m([^a-z0-9-]|\$)"
  done
fi

finish

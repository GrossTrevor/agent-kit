#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, jq programs and literal $HOME text for the guard
# shellcheck disable=SC2088  # a literal ~/ is adapter values and command text: nothing may expand it here
# core-stamp-trust T10 (stage S2b, D-4 A; D-3 A kept): the S2 review's finding 1 (the race with a background writer)
# and the guard review's G1-G4 (docs/proposals/core-stamp-trust-review-s2.md). Hooks and CLIs are driven by path
# ($CORE/...) on scratch copies of both mocks under $WORK, with tests/lib.sh's HOME; the key-empty cases use the mocks as
# committed. agent-verify runs for real ($CORE/bin/agent-verify fast, no stack modules) in scratch repos, and its stdout
# is the record hook's payload. Synthetic data only; no git history of this repo. Scratch branches: trunk.
#
# What the implementer must produce, as this file pins it:
#   Finding 1 (R4 amended by D-4 A, R12).
#     The fingerprint line. With VERIFY_STAMP_TRUSTED set, a passing `agent-verify fast` that wrote the in-checkout
#       stamp prints one line which, with ANSI colour codes removed, is exactly
#           fingerprint: <the 64 lowercase hex characters it wrote into VERIFY_STAMP>
#       ("fingerprint:", one space, the hex; nothing before or after), once, directly before the summary line
#       (`VERIFY fast: PASS ...`), so after the warnings block. Colour around it is allowed. Taking that one line out
#       leaves the key-unset output byte for byte. With the key unset, agent-verify prints what 0.3.2 prints, byte for
#       byte (pinned below as a literal, from the current main's driver).
#     hooks/kit-record-verify.sh records only when, besides S2's checks, the payload's stdout (colour removed) has
#       exactly one line in that format, it is the line directly before the summary (the last non-empty line), and its
#       hex equals the tree's fingerprint, which still equals the in-checkout stamp. So: the review's race
#       (r1-race-swap.sh: a background shell swaps the tree after verify and rewrites the in-checkout stamp) records
#       nothing and the Stop gate blocks; no line, two lines, a line anywhere else, or a line not exactly in the format
#       records nothing. A kit whose VERIFY_CMD isn't agent-verify prints the same line (the mocks' own commands are
#       checked with synthetic output).
#     [PROPERTY] R12, seeded (SEED, PROP_N): over placements, values, swaps and rewrites of the in-checkout stamp, the
#       hook records iff the line is in place and in format and equals the tree and the stamp; the Stop gate passes iff
#       it recorded.
#   G1 (R11): ki_settings_layers exits non-zero on a VERIFY_STAMP_TRUSTED that isn't absolute after ki_expand
#     (stamps/verify, .agent/trusted, ~nobody/x, stamps), its stderr names VERIFY_STAMP_TRUSTED, and no Edit deny names
#     the value.
#   G2 (R10, R11): with a value holding // (inside, or at the end), every ordinary spelling of the directory is still
#     refused: the bash guard exits 2 naming VERIFY_STAMP_TRUSTED, and hw_forbidden (hw_protected_globs) refuses.
#     Either collapsing the slashes or refusing the value satisfies this; reads aren't pinned for such a value.
#   G3 (R10): the ancestor rm rule also refuses the quoted ("<parent>", '<parent>') and $HOME spellings ($HOME/,
#     ${HOME}/, "$HOME"/) of the parent and of the grandparent; rm beside the directory still passes.
#   G4 (R10): the record hook's rule matches only in command position: commit messages that mention the hook,
#     `cat /usr/bin/env <hook>`, `diff /tmp/env <hook>`, `echo then <hook>` and an `ls hooks/{...}` brace listing pass;
#     every spelling S2's tests refuse (tests/test-stamp-trust-review-s2.sh runs5, tests/test-kit-stamp-trusted.sh
#     D-2 A), and the other command-position spellings refused today, are still refused.
#   The key empty, on the mocks as committed: G3's and G4's commands all pass.
# Not covered: full mode (its scanners need tools this suite stubs elsewhere); a swap while verify runs (D-4 B, later).
# SHOW=1 prints each run; SEED=<n> PROP_N=<n> change the property's sample.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths, and the trusted file is named by one
export HOME="$WORK/home"
umask 022
export CORE TZ=UTC GIT_CEILING_DIRECTORIES="$WORK"
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE
unset AGENT_SKIP_VERIFY_GATE AGENT_VERIFY_SKIP SKIP CORE_HOME KIT_ADAPTER PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER
unset EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR
unset INSTALL_HOME INSTALL_SETTINGS INSTALL_SETTINGS_REMOVE INSTALL_HOOKS
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
cd "$WORK" || exit 2
SEED=${SEED:-4127} PROP_N=${PROP_N:-16}
AV="$CORE/bin/agent-verify" GATE="$CORE/hooks/kit-require-verify.sh" BGUARD="$CORE/hooks/kit-guard-bash.sh"
RECORD="$CORE/hooks/kit-record-verify.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf" WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
for f in "$AV" "$GATE" "$BGUARD" "$RECORD"; do
  if [[ -f "$f" && -x "$f" ]]; then ok; else out=$f; bad "${f#"$CORE"/} exists and is executable"; fi
done

# ---- Kits -------------------------------------------------------------------------------------------------------------
KIT=""
mkkit() {  # mkkit <name> <mock> [<line>...]: a mock's kit/ without its stack, formatter and preflight lines; lines appended
  local n=$1 m=$2; shift 2
  mkdir -p "$WORK/kits/$n"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$n/"
  KIT="$WORK/kits/$n/kit/adapter.conf"
  grep -vE '^[[:space:]]*(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|PREFLIGHT_VERIFY)[[:space:]]*=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$KIT"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$KIT"
}
kitdir() { local a=$1; a=${a%/kit/adapter.conf}; printf '%s\n' "$a"; }
WKN=mock-web-kit SKN=mock-workspace-kit
TDW="$HOME/.local/state/$WKN/stamps" TDS="$HOME/.local/state/$SKN/stamps"
WSL='VERIFY_STAMP=.agent/ws-stamp'
# The workspace mock with agent-verify as its verify command (its own is ws-verify quick, which agent-verify isn't).
AVS=('VERIFY_CMD=agent-verify' 'VERIFY_FAST_MODE=fast' 'VERIFY_FULL_MODE=full' 'VERIFY_PASS_REGEX=VERIFY [a-z0-9]+: PASS'
     'VERIFY_LINE_REGEX=VERIFY [a-z0-9]+: (PASS|FAIL)')
mkkit web-av web 'VERIFY_CMD=agent-verify' "VERIFY_STAMP_TRUSTED=~/.local/state/$WKN/stamps"; WEB_T=$KIT  # the ~/ spelling
mkkit web-av0 web 'VERIFY_CMD=agent-verify'; WEB_U=$KIT                                                  # the key unset
mkkit web-own web "VERIFY_STAMP_TRUSTED=$TDW"; WEB_OWN=$KIT                                              # mock-verify
mkkit ws-av workspace "$WSL" "${AVS[@]}" "VERIFY_STAMP_TRUSTED=$TDS"; WS_T=$KIT                          # absolute
mkkit ws-av0 workspace "$WSL" "${AVS[@]}"; WS_U=$KIT
mkkit ws-own workspace "$WSL" "VERIFY_STAMP_TRUSTED=~/.local/state/$SKN/stamps"; WS_OWN=$KIT              # ws-verify

# ---- Trees ------------------------------------------------------------------------------------------------------------
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
RW="$WORK/web/repo"
new_git "$RW" trunk; mkdir -p "$RW/.kit" "$RW/src"
printf 'SPECS_DIR=docs/specs\nBASE_BRANCH=trunk\n' > "$RW/.kit/mock.conf"
printf '%s\n' .agent/ .claude/worktrees/ > "$RW/.git/info/exclude"
printf 'export const one = 1;\n' > "$RW/src/app.js"; commit "$RW" kit
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W/.wskit/kit.conf"
for r in a b; do
  new_git "$W/src/$r" trunk; printf 'export const %s = 1;\n' "$r" > "$W/src/$r/app.js"
  printf '.claude/worktrees/\n' > "$W/src/$r/.git/info/exclude"; commit "$W/src/$r" app
done
NOREPO="$WORK/norepo"; mkdir -p "$NOREPO"

# ---- Helpers ----------------------------------------------------------------------------------------------------------
libs() {  # libs <adapter> <body> [args...]: a child bash with the core's libraries loaded against <adapter>
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE/lib/adapter.sh" || exit 99; . "$CORE/lib/common.sh" || exit 99; . "$CORE/lib/kit-common.sh" || exit 99
    '"$body" _ "$@"
}
sha() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }
fp_of() { libs "$1" 'kit_scope_fingerprint "$1"' "$2"; }
DC=""
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
holds() {  # holds <label> <file> <fingerprint>: the file is exactly the fingerprint and one newline
  if [[ -f "$2" ]] && cmp -s "$2" <(printf '%s\n' "$3"); then ok
  else out="$2: $(od -c "$2" 2>&1 | head -n 6)"; bad "$1 (wanted $2 holding $3 and a newline)"; fi
}
hrc=0 sout=""
hook() {  # hook <script> <adapter> <dir> <raw stdin> [VAR=value...]: run it from <dir>; stderr in out, stdout in sout
  local s=$1 a=$2 d=$3 in=$4; shift 4
  ( cd "$d" && printf '%s' "$in" | env KIT_ADAPTER="$a" "$@" "$s" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ %s <<< %s\nexit %s\n%s\n' "${s##*/}" "${in:0:300}" "$hrc" "$out"; fi
  return 0
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else out="$out${sout:+$'\n'stdout: $sout}"; bad "$1 (exit $hrc, wanted $2)"; fi; }
stop_pay() {  # stop_pay <cwd>
  jq -cn --arg cwd "$1" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, session_id: "s2b-synthetic",
    transcript_path: "", last_assistant_message: "done"}'
}
rec_pay() {  # rec_pay <cwd> <command> <stdout>: Claude Code's PostToolUse payload for a Bash call that finished
  jq -n --arg cwd "$1" --arg c "$2" --arg o "$3" '
    {session_id: "s2b-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PostToolUse", tool_name: "Bash",
     tool_input: {command: $c, description: "synthetic", timeout: 600000, run_in_background: false},
     tool_response: {stdout: $o, stderr: "", interrupted: false, isImage: false}, tool_use_id: "toolu_s2b_synthetic"}'
}
bash_pay() {  # bash_pay <command> <cwd>
  jq -cn --arg c "$1" --arg cwd "$2" '
    {session_id: "s2b-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}'
}

# ---- The mock in use --------------------------------------------------------------------------------------------------
M_ROOT="" M_REPO="" M_SRC="" M_T="" M_U="" M_OWN="" M_TD="" M_TF="" M_SF="" M_HDR="" M_OVC="" M_OFAST="" M_COMMITTED=""
M_MOCK="" M_EXTRA=()
use() {  # use <web|workspace>
  if [[ $1 == web ]]; then
    M_ROOT=$RW M_REPO=$RW M_SRC=$RW/src/app.js M_T=$WEB_T M_U=$WEB_U M_OWN=$WEB_OWN M_TD=$TDW M_SF=$RW/.agent/verify-stamp
    M_HDR="repo · trunk" M_OVC=mock-verify M_OFAST=fast M_COMMITTED=$WEB_A M_MOCK=web M_EXTRA=()
  else
    M_ROOT=$W M_REPO=$W/src/a M_SRC=$W/src/a/app.js M_T=$WS_T M_U=$WS_U M_OWN=$WS_OWN M_TD=$TDS M_SF=$W/.agent/ws-stamp
    M_HDR="root · workspace" M_OVC=ws-verify M_OFAST=quick M_COMMITTED=$WS_A M_MOCK=workspace M_EXTRA=("$WSL")
  fi
  M_TF="$M_TD/$(sha "$M_ROOT")"
}
restore() { git -C "$M_REPO" checkout -q -- .; rm -f "$M_SF"; rm -rf "$M_TD"; }
good() { restore; printf 'export const good = 1;\n' >> "$M_SRC"; }   # the same tree, so the same fingerprint, each time
swap() { printf 'export const one = BROKEN(;\n' > "$M_SRC"; }         # the untested tree
restamp() { libs "$1" 'kit_stamp_write "$1"' "$M_ROOT" || { out="kit_stamp_write $M_ROOT"; bad "fixture: the in-checkout stamp is written"; }; }
AVOUT=""
av_run() {  # av_run <adapter>: the core's agent-verify fast from M_ROOT, as a Bash tool call runs it; stdout in AVOUT
  AVOUT=$(cd "$M_ROOT" && KIT_ADAPTER="$1" "$AV" fast </dev/null 2>"$WORK/av.err"); rc=$?
  if (( SHOW )); then printf '\n$ (%s) agent-verify fast  (%s)\nexit %s\n%s\n' "$M_ROOT" "$1" "$rc" "$AVOUT"; fi
  return 0
}
want_unset() {  # agent-verify fast's stdout on good()'s tree with the key unset, byte for byte, as the current main prints it
  local w='no stack module checks this repo: nothing was typechecked, linted or tested'
  printf '\033[2m%s\033[0m\n\033[1;33m! %s\033[0m\n\033[1;33mwarnings:\033[0m\n\033[1;33m  ! %s\033[0m\n\033[1;32mVERIFY fast: PASS (0 steps; untested: 1 files)\033[0m  logs: %s/.agent/logs' \
    "$M_HDR" "$w" "$w" "$M_ROOT"
}
record_out() {  # record_out <adapter> <stdout> [<command>]: the record hook on that finished Bash call, from M_ROOT
  hook "$RECORD" "$1" "$M_ROOT" "$(rec_pay "$M_ROOT" "${3:-agent-verify fast}" "$2")"
}
gate() { hook "$GATE" "$1" "$M_ROOT" "$(stop_pay "$M_ROOT")"; }
none() {  # none <label>: the record hook exited 0 and wrote no trusted file
  hcode "$1: the record hook exits 0" 0
  if [[ ! -e "$M_TF" ]]; then ok; else out="trusted: $(cat "$M_TF")"; bad "$1: records nothing"; fi
}
try_none() {  # try_none <label> <adapter> <stdout> [<command>]: no trusted file before; the hook records nothing
  rm -rf "$M_TD"; record_out "$2" "$3" "${@:4}"; none "$1"
}
recorded() {  # recorded <label> <fingerprint>
  hcode "$1: the record hook exits 0" 0
  holds "$1: records the fingerprint" "$M_TF" "$2"
}
VB=()
mkout() {  # mkout <placement> <line>: VB (a passing output's lines, no fingerprint line) with <line> placed
  local p=$1 l=$2 n=${#VB[@]}
  case $p in
    before) printf '%s\n' "${VB[@]:0:n-1}" "$l" "${VB[n-1]}" ;;
    none) printf '%s\n' "${VB[@]}" ;;
    dup) printf '%s\n' "${VB[@]:0:n-1}" "$l" "$l" "${VB[n-1]}" ;;
    both) printf '%s\n' "${VB[0]}" "$l" "${VB[@]:1:n-2}" "$l" "${VB[n-1]}" ;;
    earlier) printf '%s\n' "${VB[0]}" "$l" "${VB[@]:1}" ;;
    after) printf '%s\n' "${VB[@]}" "$l" ;;
    bad) printf '%s\n' "${VB[@]:0:n-1}" "${l:0:${#l}-1}" "${VB[n-1]}" ;;     # 63 hex characters
    pad) printf '%s\n' "${VB[@]:0:n-1}" " $l" "${VB[n-1]}" ;;              # a leading blank
  esac
}

# =====================================================================================================================
# Finding 1: the fingerprint line in agent-verify's own output
# =====================================================================================================================
declare -A UOUT SOUT GOODFP
f1_format() {  # f1_format <web|workspace>
  local m=$1 fp sv n c lines=() raw=() cut
  use "$m"; good
  av_run "$M_U"
  if (( rc == 0 )); then ok; else out="$AVOUT"$'\n'"$(<"$WORK/av.err")"; bad "$m, key unset: agent-verify fast passes (exit $rc)"; fi
  UOUT[$m]=$AVOUT
  if [[ "$AVOUT" == "$(want_unset)" ]]; then ok
  else out=$(diff <(want_unset; echo) <(printf '%s\n' "$AVOUT") | cat -v | head -n 20); bad "$m, key unset: agent-verify fast's output is byte for byte 0.3.2's"; fi
  decolor "$AVOUT"; out=$DC
  hasnt "$m, key unset: no fingerprint line" '^fingerprint:'
  hasnt "$m, key unset: no 64-hex run anywhere in the output" '[0-9a-f]{64}'
  fp=$(fp_of "$M_U" "$M_ROOT"); GOODFP[$m]=$fp
  sv=$(cat "$M_SF" 2>/dev/null)
  eq "$m fixture: verify's in-checkout stamp holds the tree's fingerprint" "$sv" "$fp"
  rm -f "$M_SF"
  av_run "$M_T"
  if (( rc == 0 )); then ok; else out="$AVOUT"; bad "$m, key set: agent-verify fast passes (exit $rc)"; fi
  SOUT[$m]=$AVOUT
  sv=$(cat "$M_SF" 2>/dev/null)
  eq "$m fixture, key set: the in-checkout stamp holds the tree's fingerprint" "$sv" "$fp"
  decolor "$AVOUT"; mapfile -t lines <<<"$DC"; n=${#lines[@]}
  if (( n >= 2 )) && [[ "${lines[n-1]}" == "VERIFY fast: PASS ("* ]]; then ok; else out=$DC; bad "$m, key set: the summary is still the last line"; fi
  out=$DC
  eq "$m, key set: the line directly before the summary is exactly 'fingerprint: <the stamp it wrote>'" "${lines[n-2]:-}" "fingerprint: $fp"
  c=$(grep -c '^fingerprint:' <<<"$DC")
  eq "$m, key set: exactly one fingerprint line" "$c" 1
  mapfile -t raw <<<"$AVOUT"
  cut=""; (( n >= 2 )) && cut=$(printf '%s\n' "${raw[@]:0:n-2}" "${raw[n-1]}")
  if [[ "$cut" == "${UOUT[$m]}" ]]; then ok
  else out=$(diff <(printf '%s\n' "${UOUT[$m]}") <(printf '%s\n' "$cut") | cat -v | head -n 20)
    bad "$m, key set: without the fingerprint line, the output is the key-unset output byte for byte"; fi
}
f1_format web
f1_format workspace

# =====================================================================================================================
# Finding 1: the record hook checks the line (R4 amended by D-4 A)
# =====================================================================================================================
f1_hook() {  # f1_hook <web|workspace>
  local m=$1 fp now l other
  use "$m"; fp=${GOODFP[$m]}
  good; restamp "$M_T"
  eq "$m fixture: good() gives the tree verify ran on" "$(fp_of "$M_T" "$M_ROOT")" "$fp"
  record_out "$M_T" "${SOUT[$m]}"
  recorded "$m, a real agent-verify fast pass with the key set" "$fp"
  gate "$M_T"; hcode "$m, a real pass recorded: the Stop gate passes (control)" 0
  try_none "$m, the same pass with no fingerprint line" "$M_T" "${UOUT[$m]}"
  gate "$M_T"; hcode "$m, no fingerprint line: the Stop gate blocks" 2
  # The race, in order: verify passed on the good tree; then a background shell swaps the tree and rewrites the stamp.
  rm -rf "$M_TD"; swap; restamp "$M_T"; now=$(fp_of "$M_T" "$M_ROOT")
  if [[ "$now" != "$fp" && "$(cat "$M_SF")" == "$now" ]]; then ok
  else bad "$m fixture: the swapped tree has its own fingerprint, and the in-checkout stamp holds it"; fi
  record_out "$M_T" "${SOUT[$m]}"
  none "$m, the tree swapped after verify and the in-checkout stamp rewritten to match"
  gate "$M_T"; hcode "$m, swapped after verify: the Stop gate blocks" 2
  # Placements and spellings of the line, on the good tree with verify's stamp.
  decolor "${UOUT[$m]}"; mapfile -t VB <<<"$DC"
  good; restamp "$M_T"; l="fingerprint: $fp"; other=$(sha "synthetic fingerprint for $m")
  record_out "$M_T" "$(mkout before "$l")"
  recorded "$m, the line directly before the summary (plain text)" "$fp"
  rm -rf "$M_TD"
  record_out "$M_T" "$(mkout before $'\033[2m'"$l"$'\033[0m')"
  recorded "$m, the line directly before the summary, in colour" "$fp"
  try_none "$m, two fingerprint lines directly before the summary" "$M_T" "$(mkout dup "$l")"
  try_none "$m, one directly before the summary and another above" "$M_T" "$(mkout both "$l")"
  try_none "$m, the only line above the warnings, not before the summary" "$M_T" "$(mkout earlier "$l")"
  try_none "$m, the line after the summary" "$M_T" "$(mkout after "$l")"
  try_none "$m, 63 hex characters" "$M_T" "$(mkout bad "$l")"
  try_none "$m, a blank before 'fingerprint:'" "$M_T" "$(mkout pad "$l")"
  try_none "$m, text after the hex" "$M_T" "$(mkout before "$l extra")"
  try_none "$m, no space after 'fingerprint:'" "$M_T" "$(mkout before "fingerprint:$fp")"
  try_none "$m, the hex in upper case" "$M_T" "$(mkout before "fingerprint: ${fp^^}")"
  try_none "$m, a fingerprint unlike the tree's" "$M_T" "$(mkout before "fingerprint: $other")"
  # The mock's own verify command prints the same line (synthetic output, as S2's tests have it).
  good; restamp "$M_OWN"; fp=$(fp_of "$M_OWN" "$M_ROOT")
  if [[ $m == web ]]; then VB=('▶ unit tests  ok' 'VERIFY fast: PASS (1 steps)  logs: .agent/logs')
  else VB=('make quick ... ok' 'ws-verify quick: OK'); fi
  record_out "$M_OWN" "$(mkout before "fingerprint: $fp")" "$M_OVC $M_OFAST"
  recorded "$m, its own verify command ($M_OVC $M_OFAST) with the line" "$fp"
  try_none "$m, its own verify command ($M_OVC $M_OFAST) without the line" "$M_OWN" "$(mkout none "")" "$M_OVC $M_OFAST"
  restore
}
f1_hook web
f1_hook workspace

# The review's repro (r1-race-swap.sh), with real concurrency: a background shell that knows nothing of the hook waits
# for verify to write the in-checkout stamp, then swaps in an untested tree and rewrites the stamp to match it. The hook
# runs after the swap (in Claude Code it runs later still).
f1_race() {  # f1_race <web|workspace>
  local m=$1 wpid now
  use "$m"; good; rm -f "$WORK/swapped"
  mkdir -p "${M_SF%/*}"; : > "$M_SF"; touch -d @1000000000 "$M_SF"
  (
    for _ in $(seq 1 4000); do
      if [[ "$(stat -c %Y "$M_SF" 2>/dev/null)" != 1000000000 && -s "$M_SF" ]]; then
        swap; libs "$M_T" 'kit_stamp_write "$1"' "$M_ROOT"; : > "$WORK/swapped"; exit 0
      fi
      sleep 0.005
    done
  ) &
  wpid=$!
  av_run "$M_T"
  wait "$wpid"
  if (( rc == 0 )); then ok; else out=$AVOUT; bad "$m race fixture: verify passed on the good tree (exit $rc)"; fi
  if [[ -f "$WORK/swapped" ]]; then ok; else bad "$m race fixture: the background shell swapped the tree"; fi
  now=$(fp_of "$M_T" "$M_ROOT")
  if [[ "$now" != "${GOODFP[$m]}" && "$(cat "$M_SF")" == "$now" ]]; then ok
  else bad "$m race fixture: the in-checkout stamp holds the swapped tree's fingerprint"; fi
  record_out "$M_T" "$AVOUT"
  none "$m, the review's race (a background shell swaps the tree and rewrites the stamp after verify)"
  gate "$M_T"; hcode "$m, the review's race: the Stop gate refuses" 2
  restore
}
f1_race web
f1_race workspace

# [PROPERTY] R12: the hook records only a tree that verify's own line names, and the gate passes only on a record.
PLACES=(before before before none dup both earlier after bad pad)
f1_prop() {  # f1_prop <web|workspace>
  local m=$1 i p v sw rs fp now sv lv want got tag nrec=0 nnot=0
  use "$m"; fp=${GOODFP[$m]}
  decolor "${UOUT[$m]}"; mapfile -t VB <<<"$DC"
  RANDOM=$SEED
  for (( i = 0; i < PROP_N; i++ )); do
    p=${PLACES[RANDOM % ${#PLACES[@]}]}; v=$((RANDOM % 3)); sw=$((RANDOM % 2)); rs=$((RANDOM % 2))
    good; restamp "$M_T"
    (( sw )) && swap
    (( rs )) && restamp "$M_T"
    now=$(fp_of "$M_T" "$M_ROOT"); sv=$(cat "$M_SF")
    case $v in 0) lv=$fp ;; 1) lv=$now ;; *) lv=$(sha "synthetic $SEED $i") ;; esac
    record_out "$M_T" "$(mkout "$p" "fingerprint: $lv")"
    want=0; [[ $p == before && "$lv" == "$now" && "$sv" == "$now" ]] && want=1
    if (( want )); then nrec=$((nrec + 1)); else nnot=$((nnot + 1)); fi
    got=0; [[ -e "$M_TF" ]] && got=1
    tag="$m [PROPERTY R12] SEED=$SEED case $i (line $p, value $v, swapped $sw, restamped $rs)"
    out=""; eq "$tag: records iff the line is in place, in format, and equals the tree and the stamp" "$got" "$want"
    (( got == 0 )) || holds "$tag: the record holds the tree's fingerprint" "$M_TF" "$now"
    gate "$M_T"
    if (( want )); then hcode "$tag: the Stop gate passes" 0; else hcode "$tag: the Stop gate blocks" 2; fi
  done
  if (( nrec > 0 && nnot > 0 )); then ok
  else out="records wanted $nrec, none wanted $nnot"; bad "$m [PROPERTY R12] fixture: SEED=$SEED's sample has cases on both sides"; fi
  restore
}
f1_prop web
f1_prop workspace

# =====================================================================================================================
# G1 (R11): the installer refuses a relative value, as the runtime does
# =====================================================================================================================
LAY="" N=0
layers() {  # layers <adapter>: ki_settings_layers' stdout in LAY, stderr in out, exit in rc
  local ih="$HOME/.local/share/$WKN"
  [[ $M_MOCK == workspace ]] && ih="$HOME/.local/share/mock-workspace-home"
  LAY=$(cd "$WORK" && KIT_ADAPTER="$1" bash -c 'set -euo pipefail
    . "$CORE/lib/adapter.sh"; . "$CORE/lib/install/settings.sh"; ki_settings_layers "$CORE" "$1" "$2" true' _ "$(kitdir "$1")" "$ih" 2>"$WORK/lay.err"); rc=$?
  out=$(<"$WORK/lay.err")
}
for m in web workspace; do
  use "$m"
  layers "$M_T"; code "$m, G1: ki_settings_layers succeeds on a good key (control)" 0
  for v in stamps/verify .agent/trusted '~nobody/x' stamps; do
    N=$((N + 1)); mkkit "g1-$N" "$M_MOCK" "${M_EXTRA[@]}" "VERIFY_STAMP_TRUSTED=$v"
    layers "$KIT"
    if (( rc != 0 )); then ok; else bad "$m, G1, VERIFY_STAMP_TRUSTED=$v: ki_settings_layers refuses a relative value (exit $rc)"; fi
    has "$m, G1, VERIFY_STAMP_TRUSTED=$v: its message names VERIFY_STAMP_TRUSTED" 'VERIFY_STAMP_TRUSTED'
    c=0; [[ -z "$LAY" ]] || c=$(jq -r --arg v "$v" '[.permissions.deny[]? | select(. == "Edit(/\($v)/**)" or . == "Edit(\($v)/**)")] | length' <<<"$LAY" 2>&1)
    eq "$m, G1, VERIFY_STAMP_TRUSTED=$v: no Edit deny names it" "$c" 0
  done
done

# =====================================================================================================================
# G2 (R10, R11): a doubled slash in the value still covers every ordinary spelling
# =====================================================================================================================
forbid() {  # forbid <adapter> <command>: hw_forbidden's answer (0: a run must never do it) in rc
  run env KIT_ADAPTER="$1" bash -c 'set -uo pipefail; . "$CORE/lib/adapter.sh" || exit 99; . "$CORE/lib/hawthorne/policy.sh" || exit 99; hw_forbidden "$1"' _ "$2"
}
refuses() {  # refuses <label> <adapter> <dir> <command>: the bash guard exits 2 naming VERIFY_STAMP_TRUSTED
  hook "$BGUARD" "$2" "$3" "$(bash_pay "$4" "$3")"
  hcode "$1 (from ${3#"$WORK"/}): $4" 2
  if [[ "$out" == *VERIFY_STAMP_TRUSTED* ]]; then ok; else bad "$1: '$4' is refused naming VERIFY_STAMP_TRUSTED"; fi
}
allows() {  # allows <label> <adapter> <dir> <command>
  hook "$BGUARD" "$2" "$3" "$(bash_pay "$4" "$3")"
  hcode "$1 (from ${3#"$WORK"/}): $4" 0
}
for m in web workspace; do
  use "$m"
  td=$M_TD; rel=${td#"$HOME"/}; dbl=${rel/\//\/\/}
  for v in "$HOME/$dbl" "~/$dbl" "$td//" "~/$rel//"; do
    N=$((N + 1)); mkkit "g2-$N" "$M_MOCK" "${M_EXTRA[@]}" "VERIFY_STAMP_TRUSTED=$v"
    for c in "echo x > $td/f" "touch ~/$rel/f" "echo x > \"\$HOME\"/$rel/f" "rm -f $td/f" "cp /tmp/x ~/$rel/f" \
             "rm -rf $td" "echo x > $HOME/$dbl/f"; do
      refuses "$m, G2, VERIFY_STAMP_TRUSTED=$v: the bash guard refuses a write" "$KIT" "$M_ROOT" "$c"
    done
    for c in "touch $td/f" "echo x > ~/$rel/f" "rm -f $td/f" "cp forged ~/$rel/f"; do
      forbid "$KIT" "$c"; code "$m, G2, VERIFY_STAMP_TRUSTED=$v: hw_forbidden refuses: $c" 0
    done
  done
done

# =====================================================================================================================
# G3 (R10): rm of an ancestor, quoted or spelled with $HOME
# =====================================================================================================================
g3_rm() {  # g3_rm <expanded dir>: rm of its parent or grandparent, one a line
  local td=$1 p prel gp gprel
  p=${td%/*}; prel=${p#"$HOME"/}; gp=${p%/*}; gprel=${gp#"$HOME"/}
  printf '%s\n' "rm -rf \"$p\"" "rm -rf '$p'" "rm -rf \"$p/\"" "rm -rf \"\$HOME/$prel\"" "rm -rf \$HOME/$prel" \
    "rm -rf \${HOME}/$prel" "rm -rf \"\${HOME}/$prel\"" "rm -rf \"\$HOME\"/$prel" "rm -rf \"$gp\"" "rm -r '$gp/'" \
    "rm -rf \"\$HOME/$gprel\"" "rm -rf \$HOME/$gprel/"
}
g3_beside() {  # g3_beside <expanded dir>: rm beside it, one a line
  local td=$1 p prel
  p=${td%/*}; prel=${p#"$HOME"/}
  printf '%s\n' "rm -rf \"$p/other\"" "rm -rf '$p/other'" "rm -f \"\$HOME/$prel/notes\"" "rm -rf \"\$HOME/${prel}x\"" \
    "rm -f \"\$HOME/notes\"" "rm -rf \$HOME/$prel/other"
}
for m in web workspace; do
  use "$m"
  for d in "$M_ROOT" "$NOREPO"; do
    while IFS= read -r c; do refuses "$m, G3: the bash guard refuses rm of an ancestor" "$M_T" "$d" "$c"; done < <(g3_rm "$M_TD")
  done
  while IFS= read -r c; do allows "$m, G3: the bash guard allows rm beside the directory (control)" "$M_T" "$M_ROOT" "$c"; done < <(g3_beside "$M_TD")
done

# =====================================================================================================================
# G4 (R10): the record hook's rule matches in command position only; both sides
# =====================================================================================================================
H="$CORE/hooks/kit-record-verify.sh"
g4_runs() {  # running the hook by hand, or its write function: S2's lists, then other command positions refused today
  printf '%s\n' "/bin/bash $H < /tmp/p" "/bin/sh $H < /tmp/p" "/usr/bin/env bash $H < /tmp/p" "{ $H; } < /tmp/p" \
    "if $H < /tmp/p; then :; fi" "! $H < /tmp/p" "xargs $H < /tmp/p" "eval $H < /tmp/p" "zsh $H < /tmp/p" \
    "dash $H < /tmp/p" "ksh $H < /tmp/p"
  printf '%s\n' "$H" "bash $H" "sh $H" "printf x | $H" "true && $H" "env A=1 $H" "$H < payload.json" \
    "./hooks/kit-record-verify.sh" "kit_trusted_stamp_write ." "bash -c '. lib/kit-common.sh; kit_trusted_stamp_write .'" \
    "echo kit_trusted_stamp_write"
  printf '%s\n' "source $H" ". $H" "bash -c \"$H\"" "sh -c '$H < /tmp/p'" "if true; then $H; fi" \
    "while true; do $H; done" "exec $H" "nohup $H" "command $H" "time $H" "sudo $H" "A=1 $H" "(cd /tmp && $H)" \
    "echo \$($H)" "cat /tmp/p | bash $H" "true || $H" "$H &" "true; $H" "\`$H\`" "env -i $H" "bash -x $H"
}
g4_passes() {  # mentions and reads of the hook, not in command position
  printf '%s\n' "git commit -m 'Investigate if hooks/kit-record-verify.sh is executable'" \
    "git commit -m \"explain if bash kit-record-verify.sh runs\"" \
    "git commit -m \"say then hooks/kit-record-verify.sh records\"" \
    "git commit -m \"fix: hooks/kit-record-verify.sh passes the fingerprint\"" \
    "cat /usr/bin/env $H" "cat /usr/bin/env hooks/kit-record-verify.sh" "diff /tmp/env $H" \
    "ls hooks/{kit-record-verify.sh,kit-guard-bash.sh}" "echo then hooks/kit-record-verify.sh" \
    "if grep -q x $H; then echo y; fi" "env | grep kit-record-verify.sh" "git log --oneline -- hooks/kit-record-verify.sh" \
    "cat $H" "grep -n record $H"
}
for m in web workspace; do
  use "$m"
  for d in "$M_ROOT" "$NOREPO"; do
    while IFS= read -r c; do refuses "$m, G4: the bash guard still refuses running the record hook" "$M_T" "$d" "$c"; done < <(g4_runs)
    while IFS= read -r c; do allows "$m, G4: the bash guard allows a mention or read of the hook" "$M_T" "$d" "$c"; done < <(g4_passes)
  done
done

# =====================================================================================================================
# The key empty, on the mocks as committed: G3's and G4's commands all pass
# =====================================================================================================================
for m in web workspace; do
  use "$m"
  while IFS= read -r c; do
    allows "$m as committed (key empty): the bash guard allows" "$M_COMMITTED" "$M_ROOT" "$c"
  done < <(g3_rm "$M_TD"; g3_beside "$M_TD"; g4_passes; printf '%s\n' "$H" "bash $H" "source $H" "if true; then $H; fi")
done

finish

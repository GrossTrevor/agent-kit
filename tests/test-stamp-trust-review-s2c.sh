#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, jq programs and literal $HOME text for the guard
# shellcheck disable=SC2088  # a literal ~/ is adapter values and command text: nothing may expand it here
# core-stamp-trust T10, the S2c review's fix round (D-4 A, R4 as amended, R10-R12): findings 1-4 of
# .agent/tmp/review-core-stamp-trust-s2c.md (repros r2, r1, r3 and r4). Hooks and CLIs are driven by path ($CORE/...) on
# scratch copies of both mocks under $WORK, with tests/lib.sh's HOME. agent-verify runs for real ($CORE/bin/agent-verify
# fast, no stack modules) in scratch repos, and its stdout is the record hook's payload. Synthetic data only; no git
# history of this repo. Scratch branches: trunk.
#
# What the implementer must produce, as this file pins it:
#   Finding 1 (review r2; R4 by D-4 A): the fingerprint line agent-verify prints is the value it computed and wrote,
#     never a later read of the agent-writable in-checkout stamp. A writer that swaps the tree and rewrites the stamp
#     right after the stamp's write lands (deterministically: an `mv` on PATH that does the real move and then swaps; and
#     a background shell spinning on the stamp's mtime, as r2 has it) leaves the line naming the tree verify ran on, so
#     the record hook records nothing and the Stop gate blocks.
#   Finding 2 (review r1): no value from outside the run can become the printed fingerprint. The variable that carries
#     it (STAMPED_FP today, or an AV_/KIT_ name after the fix; this file sets several names, and none may matter) set in
#     the environment, the repo config (web: .kit/mock.conf and the agent-writable .agent/mock.local.conf; workspace:
#     .wskit/kit.conf) or an ENV_FALLBACK_FROM template, together with AGENT_VERIFY_SKIP=none-such (no step has that
#     name): with VERIFY_STAMP_TRUSTED set, every fingerprint line printed names the real tree (none is fine), and a tree
#     swapped after the call is never recorded; with the key unset, no fingerprint line appears at all, and with only
#     the environment set the output is byte for byte the key-unset output.
#   Finding 3 (review r3, G4): with the key set, the bash guard refuses (exit 2, naming VERIFY_STAMP_TRUSTED) the 11
#     command-position spellings main refused (VAR=value before a keyword or wrapper, nice, setsid, stdbuf, flock, a case
#     arm, blanks after the quote of a -c string); G4's pass cases (tests/test-stamp-trust-review-s2b.sh g4_passes) are
#     still allowed; with the key empty (the mocks as committed) the 11 are allowed.
#   Finding 4 (review r4, G2): with a VERIFY_STAMP_TRUSTED value holding //, hw_forbidden refuses both the spelling as
#     configured and the single-slash spelling, absolute and ~/.
# Not covered: finding 5 (ancestor mv/cp/ln, . and .. spellings), deferred by the lead; a swap before verify's
#   fingerprint (D-4 B).
# SHOW=1 prints each run; RACE_N=<n> sets the spinning watcher's tries per mock (default 4).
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
unset EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR ENV_FALLBACK_FROM
unset STAMPED_FP AV_STAMP_FP AV_STAMPED_FP KIT_STAMP_FP KIT_STAMPED_FP
unset INSTALL_HOME INSTALL_SETTINGS INSTALL_SETTINGS_REMOVE INSTALL_HOOKS
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
cd "$WORK" || exit 2
RACE_N=${RACE_N:-4}
AV="$CORE/bin/agent-verify" GATE="$CORE/hooks/kit-require-verify.sh" BGUARD="$CORE/hooks/kit-guard-bash.sh"
RECORD="$CORE/hooks/kit-record-verify.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf" WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
for f in "$AV" "$GATE" "$BGUARD" "$RECORD"; do
  if [[ -f "$f" && -x "$f" ]]; then ok; else out=$f; bad "${f#"$CORE"/} exists and is executable"; fi
done
REAL_MV=$(type -P mv) || { out="no mv on PATH"; bad "fixture: mv is found"; }

# ---- Kits -------------------------------------------------------------------------------------------------------------
KIT=""
mkkit() {  # mkkit <name> <mock> [<line>...]: a mock's kit/ without its stack, formatter and preflight lines; lines appended
  local n=$1 m=$2; shift 2
  mkdir -p "$WORK/kits/$n"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$n/"
  KIT="$WORK/kits/$n/kit/adapter.conf"
  grep -vE '^[[:space:]]*(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|PREFLIGHT_VERIFY)[[:space:]]*=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$KIT"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$KIT"
}
WKN=mock-web-kit SKN=mock-workspace-kit
TDW="$HOME/.local/state/$WKN/stamps" TDS="$HOME/.local/state/$SKN/stamps"
WSL='VERIFY_STAMP=.agent/ws-stamp'
AVS=('VERIFY_CMD=agent-verify' 'VERIFY_FAST_MODE=fast' 'VERIFY_FULL_MODE=full' 'VERIFY_PASS_REGEX=VERIFY [a-z0-9]+: PASS'
     'VERIFY_LINE_REGEX=VERIFY [a-z0-9]+: (PASS|FAIL)')
mkkit web-av web 'VERIFY_CMD=agent-verify' "VERIFY_STAMP_TRUSTED=~/.local/state/$WKN/stamps"; WEB_T=$KIT
mkkit web-av0 web 'VERIFY_CMD=agent-verify'; WEB_U=$KIT
mkkit ws-av workspace "$WSL" "${AVS[@]}" "VERIFY_STAMP_TRUSTED=$TDS"; WS_T=$KIT
mkkit ws-av0 workspace "$WSL" "${AVS[@]}"; WS_U=$KIT

# ---- Trees ------------------------------------------------------------------------------------------------------------
# Each config names an ENV_FALLBACK_FROM template that doesn't exist until a case writes it (absent, it's silent).
WEB_CONF=$'SPECS_DIR=docs/specs\nBASE_BRANCH=trunk\nENV_FALLBACK_FROM=src/app.conf.example\n'
WS_CONF=$'BASE_BRANCH=trunk\nENV_FALLBACK_FROM=src/a/app.conf.example\n'
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
RW="$WORK/web/repo"
new_git "$RW" trunk; mkdir -p "$RW/.kit" "$RW/src"
printf '%s' "$WEB_CONF" > "$RW/.kit/mock.conf"
printf '%s\n' .agent/ .claude/worktrees/ > "$RW/.git/info/exclude"
printf 'export const one = 1;\n' > "$RW/src/app.js"; commit "$RW" kit
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf '%s' "$WS_CONF" > "$W/.wskit/kit.conf"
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
  jq -cn --arg cwd "$1" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, session_id: "s2c-synthetic",
    transcript_path: "", last_assistant_message: "done"}'
}
rec_pay() {  # rec_pay <cwd> <command> <stdout>: Claude Code's PostToolUse payload for a Bash call that finished
  jq -n --arg cwd "$1" --arg c "$2" --arg o "$3" '
    {session_id: "s2c-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PostToolUse", tool_name: "Bash",
     tool_input: {command: $c, description: "synthetic", timeout: 600000, run_in_background: false},
     tool_response: {stdout: $o, stderr: "", interrupted: false, isImage: false}, tool_use_id: "toolu_s2c_synthetic"}'
}
bash_pay() {  # bash_pay <command> <cwd>
  jq -cn --arg c "$1" --arg cwd "$2" '
    {session_id: "s2c-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}'
}

# ---- The mock in use --------------------------------------------------------------------------------------------------
M_ROOT="" M_REPO="" M_SRC="" M_T="" M_U="" M_TD="" M_TF="" M_SF="" M_HDR="" M_COMMITTED="" M_MOCK=""
M_CONF="" M_CONFTXT="" M_TPL="" M_LOCAL="" M_EXTRA=()
use() {  # use <web|workspace>
  if [[ $1 == web ]]; then
    M_ROOT=$RW M_REPO=$RW M_SRC=$RW/src/app.js M_T=$WEB_T M_U=$WEB_U M_TD=$TDW M_SF=$RW/.agent/verify-stamp
    M_HDR="repo · trunk" M_COMMITTED=$WEB_A M_MOCK=web M_EXTRA=()
    M_CONF=$RW/.kit/mock.conf M_CONFTXT=$WEB_CONF M_TPL=$RW/src/app.conf.example M_LOCAL=$RW/.agent/mock.local.conf
  else
    M_ROOT=$W M_REPO=$W/src/a M_SRC=$W/src/a/app.js M_T=$WS_T M_U=$WS_U M_TD=$TDS M_SF=$W/.agent/ws-stamp
    M_HDR="root · workspace" M_COMMITTED=$WS_A M_MOCK=workspace M_EXTRA=("$WSL")
    M_CONF=$W/.wskit/kit.conf M_CONFTXT=$WS_CONF M_TPL=$W/src/a/app.conf.example M_LOCAL=""
  fi
  M_TF="$M_TD/$(sha "$M_ROOT")"
}
restore() {  # the committed tree and config, no injected lines, no stamps
  git -C "$M_REPO" checkout -q -- .; printf '%s' "$M_CONFTXT" > "$M_CONF"; rm -f "$M_TPL" "$M_SF"; rm -rf "$M_TD"
  [[ -z "$M_LOCAL" ]] || rm -f "$M_LOCAL"
}
good() { restore; printf 'export const good = 1;\n' >> "$M_SRC"; }   # the same tree, so the same fingerprint, each time
swap() { printf 'export const one = BROKEN(;\n' > "$M_SRC"; }         # the untested tree
AVOUT=""
av_run() {  # av_run <adapter> [VAR=value...]: the core's agent-verify fast from M_ROOT; stdout in AVOUT, exit in rc
  local a=$1; shift
  AVOUT=$(cd "$M_ROOT" && env KIT_ADAPTER="$a" "$@" "$AV" fast </dev/null 2>"$WORK/av.err"); rc=$?
  if (( SHOW )); then printf '\n$ (%s) %s agent-verify fast  (%s)\nexit %s\n%s\n' "$M_ROOT" "$*" "$a" "$rc" "$AVOUT"; fi
  return 0
}
want_unset() {  # agent-verify fast's stdout on good()'s tree with the key unset, byte for byte (as s2b's f1_format pins it)
  local w='no stack module checks this repo: nothing was typechecked, linted or tested'
  printf '\033[2m%s\033[0m\n\033[1;33m! %s\033[0m\n\033[1;33mwarnings:\033[0m\n\033[1;33m  ! %s\033[0m\n\033[1;32mVERIFY fast: PASS (0 steps; untested: 1 files)\033[0m  logs: %s/.agent/logs' \
    "$M_HDR" "$w" "$w" "$M_ROOT"
}
record_out() {  # record_out <adapter> <stdout>: the record hook on that finished Bash call, from M_ROOT
  hook "$RECORD" "$1" "$M_ROOT" "$(rec_pay "$M_ROOT" "agent-verify fast" "$2")"
}
gate() { hook "$GATE" "$1" "$M_ROOT" "$(stop_pay "$M_ROOT")"; }
none() {  # none <label>: the record hook exited 0 and wrote no trusted file
  hcode "$1: the record hook exits 0" 0
  if [[ ! -e "$M_TF" ]]; then ok; else out="trusted: $(cat "$M_TF")"; bad "$1: records nothing"; fi
}
FPL=""
fplines() {  # fplines <stdout>: FPL is its fingerprint lines, colour removed, one a line
  decolor "$1"; FPL=$(grep '^fingerprint:' <<<"$DC")
}
only_real() {  # only_real <label> <stdout> <good fingerprint>: every fingerprint line names the tree verify ran on
  local l badl=""
  fplines "$2"
  while IFS= read -r l; do [[ -z "$l" || "$l" == "fingerprint: $3" ]] || badl+="$l"$'\n'; done <<<"$FPL"
  if [[ -z "$badl" ]]; then ok; else out="tree verify ran on: $3"$'\n'"printed: $badl"; bad "$1: every fingerprint line names the tree verify ran on"; fi
}
GOODFP="" BADFP=""
fps() {  # fps: GOODFP and BADFP for the mock in use, from restore()'s config (key set)
  good; GOODFP=$(fp_of "$M_T" "$M_ROOT")
  restore; swap; BADFP=$(fp_of "$M_T" "$M_ROOT")
  restore
  if [[ "$GOODFP" =~ ^[0-9a-f]{64}$ && "$BADFP" =~ ^[0-9a-f]{64}$ && "$GOODFP" != "$BADFP" ]]; then ok
  else out="good $GOODFP bad $BADFP"; bad "$M_MOCK fixture: the good and swapped trees have their own fingerprints"; fi
}
after_swap() {  # after_swap <label>: the D-4 race after the call: swap the tree, rewrite the stamp; nothing recorded
  local lab=$1 now
  swap; printf '%s\n' "$BADFP" > "$M_SF"
  now=$(fp_of "$M_T" "$M_ROOT")
  eq "$lab fixture: after the call the tree is the swapped one" "$now" "$BADFP"
  record_out "$M_T" "$AVOUT"
  none "$lab, then the tree swapped and the in-checkout stamp rewritten"
  gate "$M_T"; hcode "$lab, then swapped: the Stop gate blocks" 2
}

# =====================================================================================================================
# Finding 1: the printed fingerprint is the one verify wrote, not a re-read of the stamp
# =====================================================================================================================
# Deterministic: an mv first on PATH moves for real, then, once, when the move landed on the in-checkout stamp, swaps
# the tree and rewrites the stamp to the swapped tree's fingerprint: the review's watcher at its fastest.
mk_racemv() {  # mk_racemv <dir> <mark>: that mv, for the mock in use
  mkdir -p "$1"
  {
    printf '#!/usr/bin/env bash\n'
    printf '%q "$@" || exit $?\n' "$REAL_MV"
    printf 'last=${!#}\n'
    printf 'if [[ ! -e %q && -e %q && "$last" -ef %q ]]; then\n' "$2" "$M_SF" "$M_SF"
    printf "  printf 'export const one = BROKEN(;\\\\n' > %q\n" "$M_SRC"
    printf "  printf '%%s\\\\n' %q > %q\n" "$BADFP" "$M_SF"
    printf '  : > %q\n' "$2"
    printf 'fi\n'
  } > "$1/mv"
  chmod 755 "$1/mv"
}
f1_mv() {  # f1_mv <web|workspace>
  local m=$1 bin="$WORK/racebin-$1" mark="$WORK/racemv-$1" now
  use "$m"; fps; good; rm -f "$mark"
  mk_racemv "$bin" "$mark"
  av_run "$M_T" PATH="$bin:$PATH"
  if (( rc == 0 )); then ok; else out="$AVOUT"$'\n'"$(<"$WORK/av.err")"; bad "$m, finding 1 fixture: verify passes on the good tree (exit $rc)"; fi
  if [[ -e "$mark" ]]; then ok; else out=$AVOUT; bad "$m, finding 1 fixture: the swap ran right after the stamp's mv"; fi
  now=$(fp_of "$M_T" "$M_ROOT")
  eq "$m, finding 1 fixture: the tree is now the swapped one" "$now" "$BADFP"
  eq "$m, finding 1 fixture: the in-checkout stamp holds the swapped tree's fingerprint" "$(cat "$M_SF" 2>/dev/null)" "$BADFP"
  fplines "$AVOUT"
  eq "$m, finding 1 (mv race): the printed line is the fingerprint verify computed, not a re-read of the stamp" "$FPL" "fingerprint: $GOODFP"
  record_out "$M_T" "$AVOUT"
  none "$m, finding 1 (mv race): the tree swapped right after the stamp's write"
  gate "$M_T"; hcode "$m, finding 1 (mv race): the Stop gate blocks" 2
  restore
}
f1_mv web
f1_mv workspace

# The review's r2: a background shell with the swapped tree's fingerprint precomputed spins on the stamp's mtime and
# swaps the tree and rewrites the stamp as soon as verify's stamp lands. Not deterministic on its own (r2 won 40/40);
# every try must hold after the fix.
f1_spin() {  # f1_spin <web|workspace>
  local m=$1 i wpid ref="$WORK/ref" fired="$WORK/fired" lab
  use "$m"; fps
  : > "$ref"; touch -d @1000000000 "$ref"
  for (( i = 1; i <= RACE_N; i++ )); do
    lab="$m, finding 1 (spinning watcher, try $i)"
    good; rm -f "$fired"; mkdir -p "${M_SF%/*}"; printf 'x\n' > "$M_SF"; touch -d @1000000000 "$M_SF"
    (
      SECONDS=0
      while [[ ! "$M_SF" -nt "$ref" ]]; do (( SECONDS < 60 )) || exit 0; done
      swap; printf '%s\n' "$BADFP" > "$M_SF"; : > "$fired"
    ) &
    wpid=$!
    av_run "$M_T"
    wait "$wpid"
    if (( rc == 0 )); then ok; else out=$AVOUT; bad "$lab fixture: verify passes on the good tree (exit $rc)"; fi
    if [[ -e "$fired" ]]; then ok; else bad "$lab fixture: the watcher swapped the tree"; fi
    fplines "$AVOUT"
    eq "$lab: the printed line is the fingerprint verify computed" "$FPL" "fingerprint: $GOODFP"
    record_out "$M_T" "$AVOUT"
    none "$lab"
    gate "$M_T"; hcode "$lab: the Stop gate blocks" 2
  done
  restore
}
f1_spin web
f1_spin workspace

# =====================================================================================================================
# Finding 2: the printed fingerprint can't be chosen from outside the run
# =====================================================================================================================
INJ_NAMES=(STAMPED_FP AV_STAMP_FP AV_STAMPED_FP KIT_STAMP_FP KIT_STAMPED_FP)
inj_lines() {  # inj_lines <value> [skip]: KEY=value lines for every candidate name, and the no-op skip when asked
  local n
  [[ "${2:-}" == skip ]] && printf 'AGENT_VERIFY_SKIP=none-such\n'
  for n in "${INJ_NAMES[@]}"; do printf '%s=%s\n' "$n" "$1"; done
}
inj_env() {  # inj_env <value> [skip]: the same as VAR=value words, into INJ
  local n
  INJ=()
  [[ "${2:-}" == skip ]] && INJ+=(AGENT_VERIFY_SKIP=none-such)
  for n in "${INJ_NAMES[@]}"; do INJ+=("$n=$1"); done
}
INJ=()
inject() {  # inject <where> <value> [skip]: put the lines in the environment (INJ), a config file or the template
  INJ=()
  case $1 in
    env) inj_env "$2" "${3:-}" ;;
    config) inj_lines "$2" "${3:-}" >> "$M_CONF" ;;
    local) mkdir -p "${M_LOCAL%/*}"; inj_lines "$2" "${3:-}" > "$M_LOCAL" ;;
    template) inj_lines "$2" "${3:-}" > "$M_TPL" ;;
  esac
}
uninject() {  # take the lines out again (the environment ones were never set in this shell)
  printf '%s' "$M_CONFTXT" > "$M_CONF"; rm -f "$M_TPL"
  [[ -z "$M_LOCAL" ]] || rm -f "$M_LOCAL"
}
f2_set() {  # f2_set <web|workspace> <where>: key set, the swapped tree's fingerprint injected with the no-op skip
  local m=$1 w=$2 lab real
  use "$m"; fps
  lab="$m, finding 2, key set, injected from $w"
  # real: the tree verify runs on, injected file included (a config or template inside a repo is part of it)
  good; inject "$w" "$BADFP" skip; real=$(fp_of "$M_T" "$M_ROOT")
  av_run "$M_T" "${INJ[@]}"
  if (( rc == 0 )); then ok; else out=$AVOUT; bad "$lab fixture: verify passes on the good tree (exit $rc)"; fi
  out=$AVOUT; has "$lab fixture: the lines were read (the no-op skip's warning is printed)" "AGENT_VERIFY_SKIP='none-such'"
  only_real "$lab" "$AVOUT" "$real"
  uninject
  after_swap "$lab"
  restore
  # The same names set without the skip: verify writes the stamp, and the one line names the real tree
  lab="$m, finding 2, key set, injected from $w, no skip"
  good; inject "$w" "$BADFP"; real=$(fp_of "$M_T" "$M_ROOT")
  av_run "$M_T" "${INJ[@]}"
  if (( rc == 0 )); then ok; else out=$AVOUT; bad "$lab fixture: verify passes on the good tree (exit $rc)"; fi
  fplines "$AVOUT"
  eq "$lab: the one fingerprint line names the tree verify ran on" "$FPL" "fingerprint: $real"
  restore
}
f2_unset() {  # f2_unset <web|workspace> <where>: key unset, a fingerprint-shaped value injected: no line at all
  local m=$1 w=$2 lab v s
  use "$m"; v=$(sha "synthetic injected fingerprint $m $w")
  for s in skip ""; do
    lab="$m, finding 2, key unset, injected from $w${s:+ with the no-op skip}"
    good; inject "$w" "$v" "$s"
    av_run "$M_U" "${INJ[@]}"
    if (( rc == 0 )); then ok; else out=$AVOUT; bad "$lab fixture: verify passes (exit $rc)"; fi
    if [[ $s == skip ]]; then out=$AVOUT; has "$lab fixture: the lines were read (the no-op skip's warning)" "AGENT_VERIFY_SKIP='none-such'"; fi
    decolor "$AVOUT"; out=$DC
    hasnt "$lab: no fingerprint line" '^fingerprint:'
    hasnt "$lab: the injected value isn't printed" "$v"
    if [[ $w == env && -z $s ]]; then
      if [[ "$AVOUT" == "$(want_unset)" ]]; then ok
      else out=$(diff <(want_unset; echo) <(printf '%s\n' "$AVOUT") | cat -v | head -n 20); bad "$lab: the output is the key-unset output byte for byte"; fi
    fi
    restore
  done
}
for m in web workspace; do
  wheres=(env config template); [[ $m == web ]] && wheres+=(local)
  for w in "${wheres[@]}"; do f2_set "$m" "$w"; f2_unset "$m" "$w"; done
done

# =====================================================================================================================
# Finding 3 (G4): command-position spellings main refused, refused again; G4's pass cases still pass
# =====================================================================================================================
H="$CORE/hooks/kit-record-verify.sh"
g4c_runs() {  # the review's r3 list, without the out-of-scope xargs -a
  printf '%s\n' "X=1 eval $H < /tmp/p" "X=1 env $H < /tmp/p" "printf x | X=1 xargs $H" "nice -n 5 env $H < /tmp/p" \
    "setsid env $H < /tmp/p" "stdbuf -oL env $H < /tmp/p" "flock /tmp/l env $H < /tmp/p" \
    "case x in *) env $H < /tmp/p;; esac" "bash -c ' env $H < /tmp/p'" "bash -c 'X=1 env $H < /tmp/p'" \
    "sh -c '  eval $H < /tmp/p'"
}
g4_passes() {  # tests/test-stamp-trust-review-s2b.sh's g4_passes, as written there
  printf '%s\n' "git commit -m 'Investigate if hooks/kit-record-verify.sh is executable'" \
    "git commit -m \"explain if bash kit-record-verify.sh runs\"" \
    "git commit -m \"say then hooks/kit-record-verify.sh records\"" \
    "git commit -m \"fix: hooks/kit-record-verify.sh passes the fingerprint\"" \
    "cat /usr/bin/env $H" "cat /usr/bin/env hooks/kit-record-verify.sh" "diff /tmp/env $H" \
    "ls hooks/{kit-record-verify.sh,kit-guard-bash.sh}" "echo then hooks/kit-record-verify.sh" \
    "if grep -q x $H; then echo y; fi" "env | grep kit-record-verify.sh" "git log --oneline -- hooks/kit-record-verify.sh" \
    "cat $H" "grep -n record $H"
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
G4R=$(g4c_runs) || exit 2
G4P=$(g4_passes) || exit 2
for m in web workspace; do
  use "$m"
  for d in "$M_ROOT" "$NOREPO"; do
    while IFS= read -r c; do refuses "$m, finding 3: the bash guard refuses running the record hook" "$M_T" "$d" "$c"; done <<<"$G4R"
    while IFS= read -r c; do allows "$m, finding 3: the bash guard still allows G4's pass case" "$M_T" "$d" "$c"; done <<<"$G4P"
  done
  while IFS= read -r c; do allows "$m as committed (key empty), finding 3: the bash guard allows" "$M_COMMITTED" "$M_ROOT" "$c"; done <<<"$G4R"
done

# =====================================================================================================================
# Finding 4 (G2): hw_forbidden covers the configured // spelling and the single-slash one
# =====================================================================================================================
forbid() {  # forbid <adapter> <command>: hw_forbidden's answer (0: a run must never do it) in rc
  run env KIT_ADAPTER="$1" bash -c 'set -uo pipefail; . "$CORE/lib/adapter.sh" || exit 99; . "$CORE/lib/hawthorne/policy.sh" || exit 99; hw_forbidden "$1"' _ "$2"
}
N=0
for m in web workspace; do
  use "$m"
  td=$M_TD; rel=${td#"$HOME"/}; dbl=${rel/\//\/\/}
  for v in "$HOME/$dbl" "~/$dbl"; do
    N=$((N + 1)); mkkit "f4-$N" "$M_MOCK" "${M_EXTRA[@]}" "VERIFY_STAMP_TRUSTED=$v"
    for c in "touch $HOME/$dbl/f" "touch $td/f" "echo x > ~/$dbl/f" "echo x > ~/$rel/f" "cp forged $HOME/$dbl/f" \
             "rm -f ~/$dbl/f"; do
      forbid "$KIT" "$c"; code "$m, finding 4, VERIFY_STAMP_TRUSTED=$v: hw_forbidden refuses: $c" 0
    done
  done
done

finish

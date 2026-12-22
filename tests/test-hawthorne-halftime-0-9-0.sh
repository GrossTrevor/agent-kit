#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, what a stub session runs, and jq
# core-0-9-0-notify T4 (R19, R20; design.md IA-14 Halftime; plan.md "Defaults taken", T4): Hawthorne's halftime push.
# The contract under test:
# - Only while NOTIFY_ACTIONS is non-empty and .halftime_sent is absent or null. The supervisor's tick, after the
#   heartbeat check, tests used_seconds + (now - segment_started) >= budget_seconds / 2 on the run's own clock (hw_now,
#   the clock segment_started was written with); hw_classify_end, after .spent_usd is written, tests
#   spent_usd >= max_usd / 2 when max_usd is a number. The first that holds calls kn_action halftime <done> <total>
#   <parked> (hw_counts' numbers), then writes .halftime_sent (the ISO time, as $at) whether the push was sent, dropped
#   or failed, so it is tried once a run, and leaves one run note: "halftime sent" or "halftime not sent: <why>" (no
#   notifier, dropped, timed out, exited N). A halftime note never starts "heartbeat" (the report counts those).
# - The push: {"message":"Hawthorne halftime [<tag>]: <d>/<t> done, <p> parked","cwd":"/<tag>","kind":"halftime",
#   "priority":"min"}. The heartbeat lines and the stop push keep kn_send's {message, cwd: "/hawthorne"}.
# - hw_sane_numbers: halftime_sent absent stays absent, a string stays, anything else becomes null; nothing in it runs.
# Real runs on the nohup backend with a stub lead and a fake clock (a stub `date` first on PATH prints $CLOCK for
# `date +%s`; the stub lead advances it), as tests/test-hawthorne-session-time-0-9-0.sh drives them. Epoch-sized times.
# Never a real notification (R20): HAWTHORNE_NOTIFY is a stub that appends stdin to a file in $WORK, and a stub
# mock-notify (the web mock's NOTIFY_CMD) sits first on PATH; the one case that needs no notifier unsets
# HAWTHORNE_NOTIFY and drops that directory from PATH. Both mock kits, side by side: the web mock as it is
# (NOTIFY_ACTIONS=on) and a copy without the key; a copy of the workspace mock with the key, and the mock as it is.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW NOTIFY_ACTIONS
unset MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW HW_NOTIFY_SECS
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
# Repos made under $WORK are found; nothing above $WORK is ever taken for a repo (the workspace root isn't one).
export GIT_CEILING_DIRECTORIES="$WORK"
_th_cleanup() {
  local f
  for f in $(jobs -p); do kill "$f" 2>/dev/null; done
  for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}
trap _th_cleanup EXIT
NOPATH=$PATH   # lib.sh's PATH: the stubs in $WORK/bin, the core, the system; no mock-notify
mkdir -p "$WORK/nbin" "$HOME/.claude" "$WORK/kits"
export PATH="$WORK/nbin:$PATH"
export CORE HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify"
umask 022
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
NOW=$(date +%s)
export REAL_DATE; REAL_DATE=$(command -v date)
# The fake clock starts 9000 s before the real time: the stop file's real mtime is compared with the fake clock for the
# grace period (1200 s), so the clock must not run ahead of the real one by more than that. No run here advances it
# by more than 8000 s.
START=$((NOW - 9000))
ISO_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'

# ---- The fake clock, the stub lead and the stub notifiers ------------------------------------------------------------
printf '%s\n' '#!/usr/bin/env bash' 'if [[ "${1:-}" == +%s && $# -eq 1 && -n "${CLOCK:-}" ]]; then cat "$CLOCK"; else exec "$REAL_DATE" "$@"; fi' > "$WORK/bin/date"
# Session n runs $STUB_DIR/plan-<n>, or works as a lead does: asks `next`, finishes the task or the spec, and ends its
# turn on anything else. adv <s> moves the clock; waitht waits (at most 6 s) for the supervisor to write
# .halftime_sent; stopnow writes the stop file. Each session has its own id and costs $STUB_DIR/cost (else 0.01), so
# the run's spend adds up. Past 6 sessions it stops the run, so a wrong loop ends.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l) + 1 )); me="$STUB_DIR/call-$n"
cat "$RJ" > "$me.run"
printf '%s\n' "$@" > "$me.argv"
change() { jq "$@" "$RJ" > "$me.tmp" && cp "$me.tmp" "$RJ.stub" && mv "$RJ.stub" "$RJ"; }
adv() { echo $(( $(cat "$CLOCK") + $1 )) > "$CLOCK"; }
finish() { local t; for t in "$@"; do change --arg t "$t" '.tasks |= map(if .id == $t then .status = "done" else . end)'; done; }
park() { local t; for t in "$@"; do change --arg t "$t" '.tasks |= map(if .id == $t then .status = "parked" else . end)'; done; }
waitht() { local i; for (( i = 0; i < 30; i++ )); do jq -e '.halftime_sent != null' "$RJ" >/dev/null 2>&1 && return 0; sleep 0.2; done; }
stopnow() { printf 'stopped\n' > .agent/hawthorne/stop; }
ask() { ans=$("$CORE/bin/hawthorne" next 2>>"$me.err"); act=$(jq -r .action <<<"$ans"); }
lead() {
  local i
  for (( i = 0; i < 20; i++ )); do
    ask
    case "$act" in
      task) finish "$(jq -r .task <<<"$ans")" ;;
      spec) change '.specs |= map(.finished = true)' ;;
      *) return 0 ;;
    esac
  done
}
if (( n > 6 )); then stopnow
elif [[ -f "$STUB_DIR/plan-$n" ]]; then . "$STUB_DIR/plan-$n"
else lead; fi
cost=0.01; [[ -f "$STUB_DIR/cost" ]] && cost=$(cat "$STUB_DIR/cost")
jq -cn --arg s "stub-$n" --argjson c "$cost" '{type: "result", subtype: "success", session_id: $s, total_cost_usd: $c, is_error: false, permission_denials: []}'
EOF
# The notifiers: one line of stdin a call, appended to $HT_SENT (each suite has its own). notify3 then exits 3;
# notify-slow outlives any timeout here.
printf '%s\n' '#!/usr/bin/env bash' 'l=$(cat); printf "%s\n" "$l" >> "$HT_SENT"' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'l=$(cat); printf "%s\n" "$l" >> "$HT_SENT"; exit 3' > "$WORK/bin/notify3"
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null; sleep 10' > "$WORK/bin/notify-slow"
printf '%s\n' '#!/usr/bin/env bash' 'l=$(cat); printf "%s\n" "$l" >> "$HT_SENT"' > "$WORK/nbin/mock-notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"* "$WORK/nbin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# hw_sane_numbers called the way bin/hawthorne's libs define it (a driver sources them).
cat > "$WORK/sane.sh" <<'EOF'
#!/usr/bin/env bash
# sane.sh <core> <run id>: hw_sane_numbers on that run, in the kit root here
set -uo pipefail
CORE_HOME=$1
# shellcheck disable=SC1091
. "$CORE_HOME/lib/adapter.sh" && . "$CORE_HOME/lib/common.sh" && . "$CORE_HOME/lib/hawthorne/policy.sh" \
  && . "$CORE_HOME/lib/hawthorne/run.sh" && . "$CORE_HOME/lib/hawthorne/session.sh" || { echo "sane: can't source the core's libs" >&2; exit 9; }
kc_trust_prime_here "$PWD" || { echo "sane: $KC_TRUST_WHY" >&2; exit 9; }
hw_env
hw_run "$2"
hw_sane_numbers
EOF
chmod +x "$WORK/sane.sh"

# ---- Scratch kits: each mock copied whole, NOTIFY_ACTIONS removed, then set to on where asked ------------------------
_th_mkkit() {  # _th_mkkit <name> <mock dir> <on|off>
  local d="$WORK/kits/$1"
  cp -Rp "$2" "$d" || return 1
  grep -v '^[[:space:]]*NOTIFY_ACTIONS=' "$2/kit/adapter.conf" > "$d/kit/adapter.conf"
  if [[ $3 == on ]]; then printf '\nNOTIFY_ACTIONS=on\n' >> "$d/kit/adapter.conf"; fi
  return 0
}
_th_mkkit web-off "$CORE/tests/mocks/web" off || exit 2
_th_mkkit ws-on "$CORE/tests/mocks/workspace" on || exit 2
WEB_ON="$CORE/tests/mocks/web/kit/adapter.conf" WEB_OFF="$WORK/kits/web-off/kit/adapter.conf"
WS_ON="$WORK/kits/ws-on/kit/adapter.conf" WS_OFF="$CORE/tests/mocks/workspace/kit/adapter.conf"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
_th_kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture ($M): kit-status $1"; }; }
_th_rjq() { jq "$@" "$RJ"; }
_th_rj() { if ! { jq "$1" "$RJ" > "$RJ.edit" && mv "$RJ.edit" "$RJ"; }; then out=$1; bad "fixture ($M): editing the run file"; fi; }
_th_calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l | tr -d ' '; }
_th_plan() { printf '%s\n' "$2" > "$STUB_DIR/plan-$1"; }  # _th_plan <session> <code>: instead of working as a lead does
_th_at_launch() { jq -c "$2" "$STUB_DIR/call-$1.run" 2>/dev/null || echo "(no session $1)"; }
_th_lines() { if [[ -z "$1" ]]; then echo 0; else grep -c '' <<<"$1"; fi; }
_th_kind() { jq -c 'select(type == "object" and has("kind"))' "$HT_SENT" 2>/dev/null; }          # the action pushes
_th_plain() { jq -c 'select(type == "object" and (has("kind") | not))' "$HT_SENT" 2>/dev/null; } # kn_send's lines
_th_sentall() { cat "$HT_SENT" 2>/dev/null; }
_th_notes() { jq -r '.log[].text' "$RJ" 2>/dev/null; }
_th_htnotes() { local n; n=$(_th_notes); grep -E '^halftime' <<<"$n"; }
_th_state() {  # _th_state <run file>: .halftime_sent as text, or (absent), or (<type>)
  jq -r 'if has("halftime_sent") then (.halftime_sent | if type == "string" then . else "(\(type))" end) else "(absent)" end' "$1" 2>/dev/null
}
_th_want() {  # _th_want <done> <total> <parked>: the halftime line, keys sorted
  jq -cnS --arg m "Hawthorne halftime [$TAG]: $1/$2 done, $3 parked" --arg c "/$TAG" '{message: $m, cwd: $c, kind: "halftime", priority: "min"}'
}
_th_wait_finished() {
  local i
  for (( i = 0; i < 600; i++ )); do
    [[ ! -f "$HWD/pid" && "$(_th_rjq -r '.finished_at // ""' 2>/dev/null)" != "" ]] && return 0; sleep 0.1
  done
  out=$(tail -n 20 "$HWD"/supervise-*.log 2>/dev/null); bad "the run never finished ($M)"; kill "$(cat "$HWD/pid")" 2>/dev/null; sleep 2; return 1
}
declare -A _th_root=() _th_kit=()  # by root name (on, spend, off): its directory and its kit's adapter.conf
_th_use() {  # _th_use <on|spend|off>: this suite's root of that name; sets ROOT HWD ID RJ KIT_ADAPTER TAG
  ROOT=${_th_root[$1]}; KIT_ADAPTER=${_th_kit[$1]}
  HWD="$ROOT/.agent/hawthorne"; ID=$(cat "$WORK/$M-$1.id" 2>/dev/null); RJ="$HWD/run-$ID.json"; SNAP="$SCR/approved-$1"
  TAG=$(cat "$ROOT/.agent/notify-tag" 2>/dev/null)
  export RJ KIT_ADAPTER
  cd "$ROOT" || exit 2
}
_th_fresh() {  # _th_fresh <root>: the approved run as prep left it, the clock at START, nothing sent or logged
  _th_use "$1"
  rm -rf "$HWD"; cp -a "$SNAP" "$HWD"; rm -rf "$APPROVED" "$ROOT/.agent/notify"; rm -f "$STUB_DIR"/*
  echo "$START" > "$CLOCK"; : > "$HT_SENT"
}
_th_started() {  # _th_started <label> [env args...]: start the run, and wait for it to finish
  local lab=$1; shift
  run env "$@" timeout 60 "$HW" start "$ID"; code "$lab: start" 0
  if (( rc == 0 )); then _th_wait_finished; fi
}

# ---- What a case checks ----------------------------------------------------------------------------------------------
_th_iso() {  # _th_iso <label>: .halftime_sent is an ISO time
  local s; s=$(_th_state "$RJ")
  if [[ "$s" =~ $ISO_RE ]]; then ok; else out="halftime_sent: $s"; bad "$1: .halftime_sent holds the ISO time it was written"; fi
}
_th_one_sent() {  # _th_one_sent <label> <done> <total> <parked>: one halftime push, exactly, recorded and noted as sent
  local k raw n
  k=$(_th_kind); out=$(_th_sentall)
  eq "$1: one halftime push" "$(_th_lines "$k")" 1
  out=$(_th_sentall); eq "$1: the halftime push, exactly" "$(jq -cS . <<<"$k" 2>/dev/null)" "$(_th_want "$2" "$3" "$4")"
  raw=$(grep -F '"kind"' "$HT_SENT" 2>/dev/null)
  out=$raw; eq "$1: the push is one compact JSON line" "$raw" "$(jq -c . <<<"$raw" 2>/dev/null)"
  _th_iso "$1"
  n=$(_th_htnotes); out=$(_th_notes)
  eq "$1: one halftime note, and it says sent" "$n" "halftime sent"
}
_th_not_sent() {  # _th_not_sent <label> <ERE>: tried once and noted as not sent, with why; .halftime_sent still written
  local n; n=$(_th_htnotes); out=$(_th_notes)
  eq "$1: one halftime note" "$(_th_lines "$n")" 1
  out=$n; has "$1: the note says not sent, and why" "^halftime not sent: .*$2"
  _th_iso "$1"
}
_th_none() {  # _th_none <label>: no halftime push, no halftime note
  local k n
  k=$(_th_kind); out=$(_th_sentall); eq "$1: no halftime push" "$k" ""
  n=$(_th_htnotes); out=$(_th_notes); eq "$1: no halftime note" "$n" ""
}
_th_stop_push() {  # _th_stop_push <label> <want>: the last kn_send line is the stop push, exactly (the notifier works)
  local p; p=$(_th_plain); out=$(_th_sentall)
  eq "$1: the stop push went out, as before" "$(tail -n 1 <<<"$p")" "$2"
}
_th_no_hb_halftime() {  # _th_no_hb_halftime <label>: no heartbeat note is about halftime, and no halftime note is a heartbeat
  local n; n=$(_th_notes); out=$n
  eq "$1: no note starting heartbeat mentions halftime" "$(grep -E '^heartbeat' <<<"$n" | grep -ci 'halftime')" 0
}

# ---- Fixtures --------------------------------------------------------------------------------------------------------
_th_spec() {  # _th_spec <specs dir> <slug> <goal suffix>: three tasks with no dependencies, approved
  local i names=(- one two three)
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  {
    printf '# Plan\n\n## Tasks\n'
    for i in 1 2 3; do printf '### T%s\n- `goal`: step %s%s\n- `verify`: `%s`\n\n' "$i" "${names[i]}" "$3" "$VCMD"; done
    printf '## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for i in 1 2 3; do printf '| T%s | S | - | - | step %s%s |\n' "$i" "${names[i]}" "$3"; done
  } > "$1/$2/plan.md"
  _th_kst init "$2"; _th_kst sync "$2"; _th_kst set "$2" phase approved
}
_th_make_web() {  # _th_make_web <dir> <tag>
  ROOT=$1; new_git "$ROOT"; cd "$ROOT" || exit 2
  mkdir -p .kit .agent; printf 'BASE_BRANCH=main\n' > .kit/mock.conf; printf '.agent/\n.claude/\n' > .git/info/exclude
  printf '%s\n' "$2" > .agent/notify-tag
  _th_spec docs/specs htspec ""
  git add .kit docs; git commit -qm "spec htspec"
}
_th_make_workspace() {  # _th_make_workspace <dir> <tag>
  local p; ROOT=$1; mkdir -p "$ROOT/.wskit" "$ROOT/src" "$ROOT/.agent"; cd "$ROOT" || exit 2
  printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
  printf '%s\n' "$2" > .agent/notify-tag
  for p in pkga pkgb; do new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  _th_spec specs htspec " in pkga"
}
_th_prep() {  # _th_prep <root name> <make function> <dir> [init flags...]: an approved run with a 2 hour budget, snapshotted
  local name=$1 make=$2 dir=$3 id; shift 3
  KIT_ADAPTER=${_th_kit[$name]}; export KIT_ADAPTER
  "$make" "$dir" "ht-$M"
  _th_root[$name]=$ROOT
  HWD="$ROOT/.agent/hawthorne"
  hw preflight htspec; code "fixture ($M, $name): preflight" 0
  run "$HW" init htspec --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md" "$@"; code "fixture ($M, $name): init" 0
  id=$(cat "$HWD/current" 2>/dev/null); printf '%s\n' "$id" > "$WORK/$M-$name.id"
  hw dry-run; code "fixture ($M, $name): dry run" 0
  hw overlay "$id"; code "fixture ($M, $name): the overlay is written" 0
  hw approve "$id"; code "fixture ($M, $name): approve" 0
  cp -a "$HWD" "$SCR/approved-$name"
}

# ---- The cases -------------------------------------------------------------------------------------------------------
_th_cases() {
  local l h1 p seeded rep k

  # ==== the kits: the key as each root reads it =======================================================================
  _th_use on; run "$CORE/bin/kit-info" get NOTIFY_ACTIONS
  eq "fixture ($M): the on root's kit sets NOTIFY_ACTIONS" "$out" on
  _th_use off; run "$CORE/bin/kit-info" get NOTIFY_ACTIONS
  eq "fixture ($M): the off root's kit leaves NOTIFY_ACTIONS empty" "$out" ""
  eq "fixture ($M): without \$WORK/nbin on PATH, no mock-notify resolves" "$(PATH=$NOPATH command -v mock-notify || echo none)" none

  # ==== time first: a 2 h budget, sessions of 3000 s and 1000 s, a heartbeat every second ==============================
  l="time first ($M)"
  _th_fresh on; _th_rj '.heartbeat_seconds = 1'
  _th_plan 1 'finish T1; adv 3000'; _th_plan 2 'adv 1000; waitht; finish T2; lead'
  _th_started "$l"
  eq "$l: two sessions ran, and the run finished" "$(_th_calls) $(_th_rjq -r .stop_reason)" "2 all-done"
  eq "$l: under half after the first session (3000 of 7200 s): nothing sent yet" "$(_th_at_launch 2 .halftime_sent)" null
  _th_one_sent "$l" 1 3 0
  p=$(_th_plain); out=$(_th_sentall)
  eq "$l: the heartbeats and the stop push keep kn_send's keys" "$(jq -c keys <<<"$p" 2>/dev/null | sort -u)" '["cwd","message"]'
  eq "$l: every one of them is a heartbeat's text, to /hawthorne" \
    "$(grep -cvE '^\{"message":"hawthorne: [0-9]+/3 tasks done, [0-9]+ parked, (running|stopped: all-done)","cwd":"/hawthorne"\}$' <<<"$p")" 0
  if grep -qE ', running","cwd":"/hawthorne"\}$' <<<"$p"; then ok; else bad "$l: a running heartbeat went out in the same run"; fi
  _th_stop_push "$l" '{"message":"hawthorne: 3/3 tasks done, 0 parked, stopped: all-done","cwd":"/hawthorne"}'
  out=$(_th_notes)
  eq "$l: one heartbeat note per heartbeat line, as before" "$(grep -cE '^heartbeat (sent|not sent)' <<<"$out")" "$(_th_lines "$p")"
  _th_no_hb_halftime "$l"

  # ==== spend first: --max-usd 1, sessions costing 0.6: halftime after the first session, not the time one later =======
  l="spend first ($M)"
  _th_fresh spend; echo 0.6 > "$STUB_DIR/cost"
  _th_plan 1 'finish T1; park T2; adv 1000'; _th_plan 2 'adv 3000; sleep 1.5'
  _th_started "$l"
  eq "$l: two sessions ran, then the spend cap" "$(_th_calls) $(_th_rjq -r .stop_reason)" "2 spend-cap"
  eq "$l: the first session launched with nothing sent" "$(_th_at_launch 1 .halftime_sent)" null
  if [[ "$(_th_at_launch 2 '.halftime_sent | type')" == '"string"' ]]; then ok; else out=$(_th_at_launch 2 .halftime_sent); bad "$l: sent when the first session's spend (0.6 of 1) was added, before the second launched"; fi
  _th_one_sent "$l" 1 3 1
  _th_no_hb_halftime "$l"

  # ==== a run that stops before half: stopped at 1000 s of 2 h =========================================================
  l="stopped before half ($M)"
  _th_fresh on; _th_plan 1 'adv 1000; sleep 1.5; stopnow'
  _th_started "$l"
  eq "$l: the run stopped" "$(_th_calls) $(_th_rjq -r .stop_reason)" "1 stopped"
  _th_none "$l"
  eq "$l: .halftime_sent is never written" "$(_th_state "$RJ")" "(absent)"
  _th_stop_push "$l" '{"message":"hawthorne: 0/3 tasks done, 0 parked, stopped: stopped","cwd":"/hawthorne"}'

  # ==== the edge: 3599 s isn't half of 7200, 3600 s is =================================================================
  l="3599 s of 7200 ($M)"
  _th_fresh on; _th_plan 1 'adv 3599; sleep 1.5; stopnow'
  _th_started "$l"
  _th_none "$l"
  eq "$l: .halftime_sent is never written" "$(_th_state "$RJ")" "(absent)"
  l="3600 s of 7200 ($M)"
  _th_fresh on; _th_plan 1 'adv 3600; waitht; stopnow'
  _th_started "$l"
  _th_one_sent "$l" 0 3 0

  # ==== a resumed run with halftime_sent set sends none again, even with more budget ===================================
  l="resumed ($M)"
  _th_fresh on; _th_plan 1 'adv 4000; waitht; stopnow'; _th_plan 2 'adv 4000; sleep 1.5; lead'
  _th_started "$l, first segment"
  _th_one_sent "$l, first segment" 0 3 0
  h1=$(_th_state "$RJ")
  hw resume "$ID" --budget 2h; code "$l: resume --budget 2h" 0
  if (( rc == 0 )); then _th_wait_finished; fi
  eq "$l: the second segment ran past half of the new budget (8000 of 14400 s)" "$(_th_calls) $(_th_rjq -c '[.budget_seconds, .used_seconds]')" "2 [14400,8000]"
  k=$(_th_kind); out=$(_th_sentall); eq "$l: still one halftime push" "$(_th_lines "$k")" 1
  out=$(_th_notes); eq "$l: still one halftime note" "$(_th_htnotes)" "halftime sent"
  eq "$l: .halftime_sent is the first segment's" "$(_th_state "$RJ")" "$h1"

  # ==== no notifier resolves: tried once, noted with why, and recorded ================================================
  l="no notifier ($M)"
  _th_fresh on; _th_plan 1 'adv 4000; waitht; lead'
  _th_started "$l" -u HAWTHORNE_NOTIFY PATH="$NOPATH"
  eq "$l: the run went on to its end" "$(_th_rjq -r .stop_reason)" all-done
  out=$(_th_sentall); eq "$l: nothing reached any notifier" "$out" ""
  _th_not_sent "$l" '.'
  rep=$(cat "$HWD/report-$ID.md" 2>/dev/null); out=$rep
  has "$l: the report counts the stop push alone as a heartbeat" '^Heartbeats: 1 of 1 not sent'
  _th_no_hb_halftime "$l"

  # ==== the notifier exits 3; the notifier times out; a halftime sent minutes ago (dropped) ============================
  l="notifier exits 3 ($M)"
  _th_fresh on; _th_plan 1 'adv 4000; waitht; lead'
  _th_started "$l" HAWTHORNE_NOTIFY="$WORK/bin/notify3"
  eq "$l: the run went on to its end" "$(_th_rjq -r .stop_reason)" all-done
  k=$(_th_kind); out=$(_th_sentall); eq "$l: tried once" "$(_th_lines "$k")" 1
  _th_not_sent "$l" 'exited 3'
  l="notifier times out ($M)"
  _th_fresh on; _th_plan 1 'adv 4000; waitht; lead'
  _th_started "$l" HAWTHORNE_NOTIFY="$WORK/bin/notify-slow" HW_NOTIFY_SECS=1
  eq "$l: the run went on to its end" "$(_th_rjq -r .stop_reason)" all-done
  _th_not_sent "$l" 'timed out'
  l="dropped ($M)"
  _th_fresh on; mkdir -p "$ROOT/.agent/notify"
  printf '%s\thalftime\tsent\n' "$(date -u -d '2 minutes ago' +%Y-%m-%dT%H:%M:%SZ)" > "$ROOT/.agent/notify/log"
  _th_plan 1 'adv 4000; waitht; lead'
  _th_started "$l"
  k=$(_th_kind); out=$(_th_sentall); eq "$l: nothing sent" "$k" ""
  _th_not_sent "$l" 'dropped'

  # ==== a run file that already holds a string halftime_sent: never re-sent, never run ================================
  l="halftime_sent already a string ($M)"
  _th_fresh on; seeded='$(touch '"$WORK/ran-run-$M"')'
  _th_rj '.halftime_sent = "$(touch '"$WORK"'/ran-run-'"$M"')"'
  _th_plan 1 'adv 4000; sleep 1.5; lead'
  _th_started "$l"
  _th_none "$l"
  eq "$l: .halftime_sent is kept as it was" "$(_th_state "$RJ")" "$seeded"
  eq "$l: and nothing in it ran" "$([[ -e "$WORK/ran-run-$M" ]] && echo ran || echo no)" no

  # ==== the key unset: nothing new at all ==============================================================================
  l="NOTIFY_ACTIONS unset ($M)"
  _th_fresh off; _th_plan 1 'adv 4000; sleep 1.5; lead'
  _th_started "$l"
  _th_none "$l"
  eq "$l: no .halftime_sent" "$(_th_state "$RJ")" "(absent)"
  _th_stop_push "$l" '{"message":"hawthorne: 3/3 tasks done, 0 parked, stopped: all-done","cwd":"/hawthorne"}'

  # ==== hw_sane_numbers ================================================================================================
  _th_fresh on
  _th_numbers() {  # _th_numbers <filter>: the approved run with this change, cleaned; the result in $SCR/after.json
    jq "$1" "$SNAP/run-$ID.json" > "$RJ" || { out=$1; bad "fixture ($M): numbers"; }
    jq -cS . "$RJ" > "$SCR/before.json"
    run bash -c 'cd "$1" && "$2" "$3" "$4"' _ "$ROOT" "$WORK/sane.sh" "$CORE" "$ID"; code "sane ($M): hw_sane_numbers runs" 0
    jq -cS . "$RJ" > "$SCR/after.json"
  }
  _th_numbers 'del(.halftime_sent)'
  eq "sane ($M): halftime_sent absent stays absent" "$(_th_state "$SCR/after.json")" "(absent)"
  if cmp -s "$SCR/before.json" "$SCR/after.json"; then ok; else out=$(diff "$SCR/before.json" "$SCR/after.json"); bad "sane ($M): a run file without halftime_sent is unchanged"; fi
  _th_numbers '.halftime_sent = "2026-12-22T03:04:05Z"'
  if cmp -s "$SCR/before.json" "$SCR/after.json"; then ok; else out=$(diff "$SCR/before.json" "$SCR/after.json"); bad "sane ($M): a string halftime_sent stays, and the file is unchanged"; fi
  _th_numbers '.halftime_sent = null'
  eq "sane ($M): a null halftime_sent stays null" "$(_th_state "$SCR/after.json")" "(null)"
  _th_numbers '.halftime_sent = "$(touch '"$WORK"'/ran-str-'"$M"')"'
  eq "sane ($M): a string holding \$(touch …) stays as text" "$(_th_state "$SCR/after.json")" '$(touch '"$WORK/ran-str-$M"')'
  _th_numbers '.halftime_sent = 1893456000'
  eq "sane ($M): a number becomes null" "$(_th_state "$SCR/after.json")" "(null)"
  _th_numbers '.halftime_sent = {at: "$(touch '"$WORK"'/ran-obj-'"$M"')"}'
  eq "sane ($M): an object holding \$(touch …) becomes null" "$(_th_state "$SCR/after.json")" "(null)"
  _th_numbers '.halftime_sent = ["$(touch '"$WORK"'/ran-arr-'"$M"')"]'
  eq "sane ($M): an array becomes null" "$(_th_state "$SCR/after.json")" "(null)"
  _th_numbers '.halftime_sent = true'
  eq "sane ($M): true becomes null" "$(_th_state "$SCR/after.json")" "(null)"
  _th_numbers '.halftime_sent = {at: 5} | .used_seconds = 1234 | .budget_seconds = 7200'
  eq "sane ($M): cleaning halftime_sent leaves the other numbers as they were" "$(jq -c '[.halftime_sent, .used_seconds, .budget_seconds]' "$SCR/after.json")" "[null,1234,7200]"
  eq "sane ($M): no canary ever appears" "$(find "$WORK" -maxdepth 1 -name "ran-*-$M" | wc -l | tr -d ' ')" 0
}

_th_suite() {  # _th_suite <mock> <make function> <on kit> <off kit>: in a background shell of its own; totals go through a file
  local kit
  M=$1 pass=0 fail=0 SCR="$WORK/$1-tmp"; export STUB_DIR="$WORK/$1-stub" CLOCK="$WORK/$1-clock" HT_SENT="$WORK/$1-sent"
  mkdir -p "$SCR" "$STUB_DIR"; echo "$START" > "$CLOCK"; : > "$HT_SENT"
  _th_kit=([on]=$3 [spend]=$3 [off]=$4)
  kit=$(sed -n 's/^KIT_NAME=//p' "$3"); APPROVED="$HOME/.local/state/$kit/hawthorne/approved"
  _th_prep on "$2" "$WORK/$1-on"
  _th_prep spend "$2" "$WORK/$1-spend" --max-usd 1
  _th_prep off "$2" "$WORK/$1-off"
  _th_cases
  echo "$pass $fail" > "$SCR/totals"
}

# ==== The runs, on both mock kits =====================================================================================
export VCMD="mock-verify fast"
_th_suite web _th_make_web "$WEB_ON" "$WEB_OFF" > "$WORK/web.out" 2>&1 &
export VCMD="ws-verify quick" MOCK_NOW=$NOW
_th_suite workspace _th_make_workspace "$WS_ON" "$WS_OFF" > "$WORK/workspace.out" 2>&1 &
wait
for m in web workspace; do
  cat "$WORK/$m.out"
  if read -r p f 2>/dev/null < "$WORK/$m-tmp/totals"; then pass=$((pass + p)) fail=$((fail + f))
  else out="no totals"; bad "the $m suite ran to its end"; fi
done

cd "$CORE" || exit 2
finish

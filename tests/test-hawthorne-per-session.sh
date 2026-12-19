#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, what a stub session runs, and jq
# core-0-9-0-approve T3 (C-39; R17 to R23): per-session checkpoints.
# - R17: start and resume take --per-session N (digits, read base 10), stored in .per_session. start refuses 0 and anything
#   that isn't a whole number, changing nothing; resume's 0 turns it off. Without the flag, start leaves it off, after an
#   earlier start that was refused too, and resume keeps what's stored.
# - R18: .finished_at_launch is the count of done and parked tasks as each session launches, with .per_session null too.
# - R19, R20, R23: `hawthorne next` answers a checkpoint in place of a task or a spec once N tasks finished since the
#   launch; never in place of a stop, and never with no session going.
# - R21 (D-4 A): the supervisor starts a fresh session after a session that met the condition, notes it, and doesn't count
#   it as a stall. Its neighbours: sessions that finish fewer than N, sessions that finish nothing (still lead-stalled),
#   a stop, and an overlay changed at the checkpoint.
# Green before the change, pinned: R22, with .per_session null or absent, `next`'s output byte for byte and the notes of a
# run of several sessions, against literals captured from the code before T3; R23.
# Both mock kits, side by side to halve the wait. A stub lead first on PATH (tests/stub-claude.sh doesn't know `checkpoint`). Synthetic data only; no git
# history needed; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
cleanup() {
  local f
  for f in $(jobs -p); do kill "$f" 2>/dev/null; done
  for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}
trap cleanup EXIT
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME
export CORE HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify"
umask 022
mkdir -p "$HOME/.claude"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
NOW=$(date +%s)

# ---- The stub lead ---------------------------------------------------------------------------------------------------
# Session n keeps the run file as it was at its launch, then runs $STUB_DIR/plan-<n>, or with none works as a lead does:
# it asks `next`, finishes the task (parks it when $STUB_DIR/park names it) or the spec, and ends its turn on anything
# else. Every answer it got is in call-<n>.next. Past 12 sessions it stops the run, so a wrong loop ends.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l) + 1 )); me="$STUB_DIR/call-$n"
cat "$RJ" > "$me.run"; : > "$me.next"
printf '%s\n' "$@" > "$me.argv"
change() { jq "$@" "$RJ" > "$me.tmp" && cp "$me.tmp" "$RJ.stub" && mv "$RJ.stub" "$RJ"; }
finish() {  # finish <task>...
  local t s
  for t in "$@"; do
    s=done; if grep -qxF -- "$t" "$STUB_DIR/park" 2>/dev/null; then s=parked; fi
    change --arg t "$t" --arg s "$s" '.tasks |= map(if .id == $t then .status = $s else . end)'
  done
}
ask() { ans=$("$CORE/bin/hawthorne" next 2>>"$me.err"); printf '%s\n' "$ans" >> "$me.next"; act=$(jq -r .action <<<"$ans"); }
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
if (( n > 12 )); then printf 'stopped\n' > .agent/hawthorne/stop
elif [[ -f "$STUB_DIR/plan-$n" ]]; then . "$STUB_DIR/plan-$n"
else lead; fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- What 0.8.3 answers (R22) ----------------------------------------------------------------------------------------
# Captured from `hawthorne next` before T3, with .base_sha set to the value `state` writes.
WEB_T3='{"action":"task","spec":"psspec","ship":"ship/psspec","from":null,"start":"base0","task":"T3","goal":"step three","verify":"mock-verify fast","attempt":1,"of":3,"resuming":false}'
WEB_T3_AGAIN='{"action":"task","spec":"psspec","ship":"ship/psspec","from":null,"start":"base0","task":"T3","goal":"step three","verify":"mock-verify fast","attempt":2,"of":3,"resuming":true}'
WEB_SPEC='{"action":"spec","spec":"psspec","ship":"ship/psspec","complete":true}'
WEB_SPEC_PART='{"action":"spec","spec":"psspec","ship":"ship/psspec","complete":false}'
WS_T3='{"action":"task","spec":"psspec","ship":"feature/psspec","from":null,"start":{"pkga":"base1","pkgb":"base2"},"task":"T3","goal":"step three in pkga","verify":"ws-verify quick","attempt":1,"of":3,"resuming":false}'
WS_T3_AGAIN='{"action":"task","spec":"psspec","ship":"feature/psspec","from":null,"start":{"pkga":"base1","pkgb":"base2"},"task":"T3","goal":"step three in pkga","verify":"ws-verify quick","attempt":2,"of":3,"resuming":true}'
WS_SPEC='{"action":"spec","spec":"psspec","ship":"feature/psspec","complete":true}'
WS_SPEC_PART='{"action":"spec","spec":"psspec","ship":"feature/psspec","complete":false}'
STOP_THEN='"then":"Finish the step you are on, commit what passed, then end your turn. The supervisor writes the report."}'
STOP_STOPPED='{"action":"stop","reason":"stopped",'"$STOP_THEN"
STOP_BUDGET='{"action":"stop","reason":"budget",'"$STOP_THEN"
STOP_DONE='{"action":"stop","reason":"all-done",'"$STOP_THEN"
STOP_PARKED='{"action":"stop","reason":"all-parked",'"$STOP_THEN"
STOP_HALT='{"action":"stop","reason":"context",'"$STOP_THEN"
# The notes of two runs under 0.8.3, from "started" on: sessions that end early or do nothing, and a stall.
NOTES_MANY='started
lead session ended, exit 0
lead ended with work left; starting a fresh one
lead session ended, exit 0
lead ended with work left; starting a fresh one
lead session ended, exit 0
lead ended with work left; starting a fresh one
stopping: all-parked
lead session ended, exit 0
finished, stopped: all-parked
heartbeat sent (stopped: all-parked)'
NOTES_STALL='started
lead session ended, exit 0
lead ended with work left; starting a fresh one
lead session ended, exit 0
lead ended with work left; starting a fresh one
lead session ended, exit 0
three lead sessions in a row made no progress
finished, stopped: lead-stalled
heartbeat sent (stopped: lead-stalled)'

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
rjq() { jq "$@" "$RJ"; }
per() { rjq -c '.per_session'; }
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l | tr -d ' '; }
plan() { printf '%s\n' "$2" > "$STUB_DIR/plan-$1"; }  # plan <session> <code>: instead of working as a lead does
at_launch() { jq -c "$2" "$STUB_DIR/call-$1.run" 2>/dev/null || echo "(no session $1)"; }  # at_launch <session> <filter>
prompt() { tail -n 1 "$STUB_DIR/call-$1.argv" 2>/dev/null || echo "(no session $1)"; }
answers() { jq -r 'if .action == "task" then .task elif .action == "checkpoint" then "checkpoint \(.finished)" else .action end' "$STUB_DIR/call-$1.next" 2>/dev/null | paste -sd' '; }
launches() {  # launches: .finished_at_launch as each session saw it, in order
  local i n; n=$(calls)
  for (( i = 1; i <= n; i++ )); do at_launch "$i" .finished_at_launch; done | paste -sd' '
}
notes() { rjq -r '.log | (map(.text) | index("started")) as $s | .[$s:][].text'; }
noted() { local t; t=$(notes); grep -cE -- "$1" <<<"$t"; }  # noted <ERE>: how many notes match
LEFT='^lead ended with work left'
wait_finished() {
  local i
  for (( i = 0; i < 600; i++ )); do
    [[ ! -f "$HWD/pid" && "$(rjq -r '.finished_at // ""' 2>/dev/null)" != "" ]] && return 0; sleep 0.1
  done
  out=$(tail -n 20 "$HWD"/supervise-*.log 2>/dev/null); bad "the run never finished"; kill "$(cat "$HWD/pid")" 2>/dev/null; sleep 2; return 1
}
fresh() { rm -rf "$HWD"; cp -a "$SCR/approved-run" "$HWD"; rm -rf "$APPROVED"; rm -f "$STUB_DIR"/*; }
started() {  # started <label> [<flags>...]: start, and the run to its end
  local L=$1; shift
  run timeout 60 "$HW" start "$ID" "$@"; code "$L: start" 0
  if (( rc == 0 )); then wait_finished; fi
}
resumed() {  # resumed <label> [<flags>...]
  local L=$1; shift
  run timeout 60 "$HW" resume "$ID" "$@"; code "$L: resume" 0
  if (( rc == 0 )); then wait_finished; fi
}
refused() {  # refused <label> start|resume <arguments>...: exit 2, naming the flag, with no session and the run file as it was
  local L=$1 before; shift; before=$(calls); cp "$RJ" "$SCR/rj.before"
  run timeout 60 "$HW" "$@"; code "$L: refused" 2
  has "$L: the refusal names the flag" '--per-session'; hasnt "$L: as a flag it knows" 'unknown flag|no such run'
  if (( rc == 0 )); then wait_finished; fi
  eq "$L: no session starts" "$(calls)" "$before"
  if cmp -s "$RJ" "$SCR/rj.before"; then ok; else out=$(diff "$SCR/rj.before" "$RJ" | head -n 10); bad "$L: the run file is as it was"; fi
  [[ ! -e "$HWD/pid" ]] || { out=""; bad "$L: no supervisor either"; }
}

# `state` writes a run file for `next`, from the approved run. The filter sees $now, and done, parked, running (ids),
# wrapped (the spec is finished) and going(N; L): a session under --per-session N that launched with L finished.
STATE='def to($ids; $s): .tasks |= map(if .id as $i | $ids | index($i) then .status = $s else . end);
def done($ids): to($ids; "done"); def parked($ids): to($ids; "parked"); def running($ids): to($ids; "running");
def wrapped: .specs |= map(.finished = true);
def going($n; $l): .per_session = $n | .segment_started = $now | .finished_at_launch = $l;
.base_sha = $base | '
state() {  # state <filter>
  rm -f "$HWD/stop"
  jq --argjson now "$NOW" --arg base "$BASE_SHA" "$STATE$1" "$SCR/approved-run/run-$ID.json" > "$RJ" || { out=$1; bad "fixture: state"; }
}
ask() {  # ask [<VAR=value>...]: `next`'s stdout, byte for byte, in $SCR/answer, and in $out
  env HAWTHORNE_NOW="$NOW" "$@" "$HW" next "$ID" > "$SCR/answer" 2>"$SCR/answer.err"; rc=$?
  out=$(cat "$SCR/answer" "$SCR/answer.err"); if (( SHOW )); then printf '\n$ hawthorne next\n%s\n' "$out"; fi
  (( rc == 0 )) || bad "next failed (exit $rc)"
}
says() {  # says <label> <literal>: the last answer is exactly that line
  printf '%s\n' "$2" > "$SCR/wanted"
  if cmp -s "$SCR/wanted" "$SCR/answer"; then ok; else out+=$'\n'"wanted: $2"; bad "$1"; fi
}
checkpoint() {  # checkpoint <label> <finished>: R19's object, nothing else
  if jq -es --argjson n "$2" 'length == 1 and (.[0] | type == "object" and keys == ["action", "finished", "then"]
      and .action == "checkpoint" and .finished == $n
      and (.then | type == "string" and test("commit what passed"; "i") and test("end your turn"; "i")))' "$SCR/answer" >/dev/null 2>&1; then ok
  else bad "$1 (wanted a checkpoint after $2)"; fi
}

# ---- Fixtures --------------------------------------------------------------------------------------------------------
spec() {  # spec <specs dir> <slug> <goal suffix>: five tasks with no dependencies, approved
  local i names=(- one two three four five)
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  {
    printf '# Plan\n\n## Tasks\n'
    for i in 1 2 3 4 5; do printf '### T%s\n- `goal`: step %s%s\n- `verify`: `%s`\n\n' "$i" "${names[i]}" "$3" "$VCMD"; done
    printf '## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for i in 1 2 3 4 5; do printf '| T%s | S | - | - | step %s%s |\n' "$i" "${names[i]}" "$3"; done
  } > "$1/$2/plan.md"
  kst init "$2"; kst sync "$2"; kst set "$2" phase approved
}
make_web() {  # one repo with an approved spec
  ROOT="$WORK/web-repo"; new_git "$ROOT"; cd "$ROOT" || exit 2
  mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf; printf '.agent/\n.claude/\n' > .git/info/exclude
  spec docs/specs psspec ""
  git add .kit docs; git commit -qm "spec psspec"
  DIRTY="$ROOT/README.md"
  BASE_SHA=base0 T3=$WEB_T3 T3_AGAIN=$WEB_T3_AGAIN SPEC=$WEB_SPEC SPEC_PART=$WEB_SPEC_PART
}
make_workspace() {  # two repos under src/, the run's state at the workspace root
  local p; ROOT="$WORK/ws-root"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
  printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
  for p in pkga pkgb; do new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  spec specs psspec " in pkga"
  DIRTY="$ROOT/src/pkga/README.md"
  BASE_SHA=$'pkga base1\npkgb base2' T3=$WS_T3 T3_AGAIN=$WS_T3_AGAIN SPEC=$WS_SPEC SPEC_PART=$WS_SPEC_PART
}
prep() {  # an approved run in $ROOT; sets HWD, OV, ID and RJ
  HWD="$ROOT/.agent/hawthorne" OV="$ROOT/.agent/hawthorne/settings.json"
  hw preflight psspec; code "fixture ($M): preflight" 0
  run env HAWTHORNE_NOW="$NOW" "$HW" init psspec --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"; code "fixture ($M): init" 0
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  hw dry-run; code "fixture ($M): dry run" 0
  hw overlay "$ID"; code "fixture ($M): the overlay is written" 0
  hw approve "$ID"; code "fixture ($M): approve" 0
  eq "fixture ($M): five tasks wait" "$(rjq -c '[.tasks[] | [.id, .status]]')" '[["T1","pending"],["T2","pending"],["T3","pending"],["T4","pending"],["T5","pending"]]'
  export OV RJ
  cp -a "$HWD" "$SCR/approved-run"
}

# ---- `hawthorne next` on its own -------------------------------------------------------------------------------------
next_off() {  # next_off <label> <filter>: the filter's state with checkpoints off, as null and with no such field
  local f
  for f in "going(null; 0)" "going(null; 0) | del(.per_session)" "going(null; 0) | del(.per_session, .finished_at_launch)"; do
    state "$2 | $f"; ask; says "R22 ($M), pinned: $1 ($f)" "$3"
  done
}
next_suite() {
  # ==== R22: off, nothing changes, however much has finished =========================================================
  next_off "a task" 'done(["T1"]) | parked(["T2"])' "$T3"
  next_off "a task in progress" 'done(["T1"]) | parked(["T2"]) | running(["T3"]) | .tasks[2].attempts = 1' "$T3_AGAIN"
  next_off "a spec to wrap up" 'done(["T1", "T2", "T3", "T4", "T5"])' "$SPEC"
  next_off "a spec with a parked task" 'done(["T1", "T3", "T4", "T5"]) | parked(["T2"])' "$SPEC_PART"
  next_off "every task done" 'done(["T1", "T2", "T3", "T4", "T5"]) | wrapped' "$STOP_DONE"
  next_off "every task parked" 'parked(["T1", "T2", "T3", "T4", "T5"])' "$STOP_PARKED"

  # ==== R19: N or more finished since the launch ======================================================================
  state 'going(2; 0) | done(["T1"]) | parked(["T2"])'; ask; checkpoint "R19 ($M): one done and one parked" 2
  cp "$SCR/answer" "$SCR/first"; ask; eq "R19 ($M): asked again, the same answer" "$(cat "$SCR/answer")" "$(cat "$SCR/first")"
  eq "R19 ($M): a checkpoint doesn't stop the run" "$(rjq -c '[.stop_reason, .finished_at]')" '[null,null]'
  state 'going(2; 0) | done(["T1", "T2"])'; ask; checkpoint "R19 ($M): two done" 2
  state 'going(2; 0) | parked(["T1", "T2"])'; ask; checkpoint "R19 ($M): two parked" 2
  state 'going(2; 0) | done(["T1", "T2"]) | parked(["T4"])'; ask; checkpoint "R19 ($M): more than N" 3
  state 'going(1; 0) | done(["T1"])'; ask; checkpoint "R19 ($M): N is 1" 1
  state 'going(2; 2) | done(["T1", "T2", "T3"]) | parked(["T4"])'; ask; checkpoint "R19 ($M): only those since the launch are counted" 2
  state 'going(2; 0) | done(["T1"]) | parked(["T2"]) | running(["T3"])'; ask; checkpoint "R19 ($M): in place of a task in progress" 2
  state 'going(2; 3) | done(["T1", "T2", "T3", "T4", "T5"])'; ask; checkpoint "R19 ($M): in place of a spec" 2
  state 'going(2; 3) | done(["T1", "T3", "T4", "T5"]) | parked(["T2"])'; ask; checkpoint "R19 ($M): in place of a spec with a parked task" 2
  # The neighbours: one short of N.
  state 'going(3; 0) | done(["T1"]) | parked(["T2"])'; ask; says "R19 ($M): one below N gives the task" "$T3"
  state 'going(2; 1) | done(["T1"]) | parked(["T2"])'; ask; says "R19 ($M): one below N since the launch gives the task" "$T3"
  state 'going(3; 0) | done(["T1"]) | parked(["T2"]) | running(["T3"]) | .tasks[2].attempts = 1'; ask; says "R19 ($M): a running task isn't finished" "$T3_AGAIN"
  state 'going(2; 2) | done(["T1"]) | parked(["T2"])'; ask; says "R19 ($M): nothing since the launch gives the task" "$T3"
  state 'going(2; 4) | done(["T1", "T2", "T3", "T4", "T5"])'; ask; says "R19 ($M): one below N gives the spec" "$SPEC"

  # ==== R20: a stop wins ==============================================================================================
  state 'going(2; 0) | done(["T1"]) | parked(["T2"])'; printf 'stopped\n' > "$HWD/stop"; ask; says "R20 ($M): a stop file" "$STOP_STOPPED"
  state 'going(2; 0) | done(["T1"]) | parked(["T2"])'; : > "$HWD/stop"; ask; says "R20 ($M): an empty stop file" "$STOP_STOPPED"
  state 'going(2; 0) | done(["T1"]) | parked(["T2"])'; ask HAWTHORNE_NOW="$((NOW + 7200))"; says "R20 ($M): the time budget is used up" "$STOP_BUDGET"
  state 'going(2; 0) | done(["T1"]) | parked(["T2"])'; ask HAWTHORNE_NOW="$((NOW + 7199))"; checkpoint "R20 ($M): a second of the budget left" 2
  state 'going(2; 0) | done(["T1"]) | parked(["T2"]) | .stop_reason = "context"'; ask; says "R20 ($M): the run has a stop reason" "$STOP_HALT"
  state 'going(2; 0) | done(["T1", "T2", "T3", "T4", "T5"]) | wrapped'; ask; says "R20 ($M): every task done" "$STOP_DONE"
  eq "R20 ($M): and that stop is recorded" "$(rjq -r .stop_reason)" all-done
  state 'going(2; 0) | parked(["T1", "T2", "T3", "T4", "T5"])'; ask; says "R20 ($M): every task parked" "$STOP_PARKED"
  state 'going(2; 0) | done(["T1"]) | parked(["T2", "T3", "T4", "T5"]) | wrapped'; ask; says "R20 ($M): every task done or parked" "$STOP_PARKED"

  # ==== R23: no session going =========================================================================================
  state 'going(2; 0) | done(["T1"]) | parked(["T2"]) | .segment_started = null'; ask; says "R23 ($M), pinned: between sessions, the task" "$T3"
  state 'going(2; 3) | done(["T1", "T2", "T3", "T4", "T5"]) | .segment_started = null'; ask; says "R23 ($M), pinned: between sessions, the spec" "$SPEC"
  state '.per_session = 2 | done(["T1"]) | parked(["T2"])'; ask; says "R23 ($M), pinned: before the first session" "$T3"
}

# ---- Whole runs ------------------------------------------------------------------------------------------------------
flag_suite() {  # R17
  local c v want
  fresh
  for v in 0 00 -1 +2 x 1.5 2h "2 " ""; do refused "R17 ($M), start --per-session '$v'" start "$ID" --per-session "$v"; [[ "$rc" == 2 ]] || fresh; done
  refused "R17 ($M), start --per-session with no value" start "$ID" --per-session; [[ "$rc" == 2 ]] || fresh
  refused "R17 ($M), start --per-session 0, before the run id" start --per-session 0 "$ID"; [[ "$rc" == 2 ]] || fresh
  refused "R17 ($M), start --per-session with only a run id after it" start --per-session "$ID"; [[ "$rc" == 2 ]] || fresh

  # A start refused for something else leaves nothing behind that a plain start would pick up.
  fresh; plan 1 'printf "stopped\n" > .agent/hawthorne/stop'
  cp "$DIRTY" "$SCR/kept"; echo more >> "$DIRTY"
  run timeout 60 "$HW" start "$ID" --per-session 2; code "R17 ($M): start, with a dirty tree" 2
  has "R17 ($M): start, refused for the tree" "working tree isn't clean"
  if (( rc == 0 )); then wait_finished; fi
  cat "$SCR/kept" > "$DIRTY"
  started "R17 ($M), no flag"; eq "R17 ($M): start without the flag leaves it off" "$(at_launch 1 .per_session)" null

  # Both places for the run id, and none; digits are read base 10.
  for c in "8|start $ID --per-session 08" "10|start --per-session 010 $ID" "3|start --per-session 3"; do
    want=${c%%|*}; c=${c#*|}; fresh; plan 1 'finish T1; printf "stopped\n" > .agent/hawthorne/stop'
    # shellcheck disable=SC2086  # $c is a list of plain words
    run timeout 60 "$HW" $c; code "R17 ($M): ${c/"$ID"/<run>}" 0
    if (( rc == 0 )); then wait_finished; fi
    eq "R17 ($M): ${c/"$ID"/<run>}: the first session has it" "$(at_launch 1 .per_session)" "$want"
  done

  # resume, from the run just left: stopped after T1, with 3 stored.
  for v in -1 x 1.5 ""; do refused "R17 ($M), resume --per-session '$v'" resume "$ID" --per-session "$v"; done
  refused "R17 ($M), resume --per-session with no value" resume "$ID" --per-session
  cp -a "$HWD" "$SCR/stopped"; cp -a "$APPROVED" "$SCR/stopped-copy"
  for c in "3|" "0 null|--per-session 0" "00 null|--per-session 00" "09|--per-session 09" "4 and a budget|--per-session 4 --budget 1h" "5 after a budget|--budget 1h --per-session 5"; do
    want=${c%%|*}; c=${c#*|}; [[ "$want" == *null ]] && want=null; want=${want%% *}; want=${want#0}
    rm -rf "$HWD" "$APPROVED"; cp -a "$SCR/stopped" "$HWD"; cp -a "$SCR/stopped-copy" "$APPROVED"; rm -f "$STUB_DIR"/*; plan 1 'printf "stopped\n" > .agent/hawthorne/stop'
    # shellcheck disable=SC2086  # $c is a list of plain words
    resumed "R17 ($M), resume ${c:-without the flag}" $c
    eq "R17 ($M): resume ${c:-without the flag}: the session has it" "$(at_launch 1 .per_session)" "$want"
    eq "R18 ($M): resume ${c:-without the flag}: counts what was finished" "$(at_launch 1 .finished_at_launch)" 1
  done
}

run_suite() {
  local detail
  # ==== R18, R19, R21: one done and one parked a session, then the spec ===============================================
  fresh; echo T2 > "$STUB_DIR/park"; started "R21 ($M), N is 2" --per-session 2
  eq "R21 ($M): N is 2: .per_session" "$(per)" 2
  eq "R21 ($M): N is 2: three sessions" "$(calls)" 3
  eq "R19 ($M): N is 2: what session 1 was told" "$(answers 1)" "T1 T2 checkpoint 2"
  eq "R19 ($M): N is 2: what session 2 was told" "$(answers 2)" "T3 T4 checkpoint 2"
  eq "R19 ($M): N is 2: what session 3 was told" "$(answers 3)" "T5 spec stop"
  eq "R18 ($M): N is 2: finished at each launch" "$(launches)" "0 2 4"
  eq "R21 ($M): N is 2: a note for each checkpoint" "$(noted '^checkpoint after 2 tasks; starting a fresh session$')" 2
  eq "R21 ($M): N is 2: and no other checkpoint note" "$(noted 'checkpoint')" 2
  eq "R21 ($M): N is 2: none that the lead ended with work left" "$(noted "$LEFT")" 0
  eq "R21 ($M): N is 2: .restarts" "$(rjq .restarts)" 2
  eq "R21 ($M): N is 2: .restarts as each session saw it" "$(at_launch 2 .restarts) $(at_launch 3 .restarts)" "1 2"
  eq "R21 ($M): N is 2: the fresh session resumes the run" "$(prompt 2)" "/hawthorne resume $ID"
  eq "R20 ($M): N is 2: the run ends on its own stop" "$(rjq -r .stop_reason)" all-parked

  # ==== R21: five checkpoints in a row, the last in place of the spec =================================================
  fresh; started "R21 ($M), N is 1" --per-session 1
  eq "R21 ($M): N is 1: never stalled" "$(rjq -r .stop_reason)" all-done
  eq "R21 ($M): N is 1: six sessions" "$(calls)" 6
  eq "R21 ($M): N is 1: the notes" "$(noted '^checkpoint after 1 tasks?; starting a fresh session$') $(noted "$LEFT")" "5 0"
  eq "R18 ($M): N is 1: finished at each launch" "$(launches)" "0 1 2 3 4 5"
  eq "R19 ($M): N is 1: the spec waits for the next session" "$(answers 5) / $(answers 6)" "T5 checkpoint 1 / spec stop"

  # ==== R21: what is a checkpoint is the condition, not what the lead asked (D-4 A) ===================================
  # Session 1 finishes three of N=2 and never asks. Sessions 2 and 3 finish one each: below N, however many in all.
  fresh; plan 1 'finish T1 T2 T3'; plan 2 'finish T4'; plan 3 'finish T5'; started "R21 ($M), no asking" --per-session 2
  eq "R21 ($M): a session that met N without asking is a checkpoint, with its count" "$(noted '^checkpoint after 3 tasks; starting a fresh session$') $(noted checkpoint)" "1 1"
  eq "R21 ($M): sessions below N ended with work left" "$(noted "$LEFT")" 2
  eq "R21 ($M): no asking: .restarts and the end" "$(rjq -r '"\(.restarts) \(.stop_reason)"')" "3 all-done"

  # ==== R21: sessions that achieve nothing still stall the run ========================================================
  fresh; plan 1 :; plan 2 :; plan 3 :; started "R21 ($M), a stall" --per-session 1
  eq "R21 ($M): three sessions with no progress: lead-stalled" "$(rjq -r .stop_reason) $(calls)" "lead-stalled 3"
  eq "R21 ($M): three sessions with no progress: no checkpoint" "$(noted checkpoint)" 0
  # A checkpoint made progress, so the stalls on either side of it aren't three in a row.
  fresh; plan 1 :; plan 2 :; plan 4 :; plan 5 :; started "R21 ($M), stalls around a checkpoint" --per-session 4
  eq "R21 ($M): two stalls, a checkpoint, two stalls: not three in a row" "$(rjq -r .stop_reason) $(calls)" "all-done 6"
  eq "R21 ($M): two stalls, a checkpoint, two stalls: the notes" "$(noted '^checkpoint after 4 tasks; starting a fresh session$') $(noted "$LEFT")" "1 4"
  fresh; plan 2 :; plan 3 :; plan 4 :; started "R21 ($M), a checkpoint, then a stall" --per-session 1
  eq "R21 ($M): a checkpoint, then three sessions with no progress: lead-stalled" "$(rjq -r .stop_reason) $(calls)" "lead-stalled 4"

  # ==== R20, R21: a run that stops isn't a checkpoint =================================================================
  fresh; plan 1 'finish T1 T2; printf "stopped\n" > .agent/hawthorne/stop'; started "R20 ($M), stopped at N" --per-session 2
  eq "R20 ($M): stopped with N finished: it stops" "$(rjq -r .stop_reason) $(calls) $(noted checkpoint)" "stopped 1 0"
  # Resumed, the count starts again from what was finished.
  resumed "R17, R18 ($M), resumed"
  eq "R17 ($M): resume without the flag keeps the value" "$(per)" 2
  eq "R18 ($M): resumed: finished at each launch" "$(launches)" "0 2 4"
  eq "R19 ($M): resumed: the first session gets its own two tasks" "$(answers 2)" "T3 T4 checkpoint 2"
  eq "R21 ($M): resumed: the end" "$(rjq -r .stop_reason) $(calls) $(noted checkpoint)" "all-done 3 1"
  fresh; printf 'T%s\n' 1 2 3 4 5 > "$STUB_DIR/park"; plan 1 'finish T1 T2 T3 T4 T5'; started "R20 ($M), all parked at N" --per-session 2
  eq "R20 ($M): every task parked, and N met: it stops" "$(rjq -r .stop_reason) $(calls) $(noted checkpoint)" "all-parked 1 0"

  # ==== R21: the fresh session's overlay is checked first (R11) =======================================================
  fresh; plan 1 'lead; echo >> "$OV"'; started "R21 ($M), the overlay changed at a checkpoint" --per-session 2
  eq "R21 ($M): the overlay changed at a checkpoint: no fresh session" "$(rjq -r .stop_reason) $(calls)" "other 1"
  eq "R19 ($M): the overlay changed at a checkpoint: there was one" "$(answers 1)" "T1 T2 checkpoint 2"
  detail=$(rjq -r '.stop_detail // ""'); out=$detail
  if grep -qF -- "$OV" <<<"$detail"; then ok; else bad "R21 ($M): the overlay changed at a checkpoint: stop_detail names it"; fi

  # ==== R22: off, a run goes as it did ================================================================================
  fresh; echo T2 > "$STUB_DIR/park"; plan 1 'finish T1 T2'; plan 2 :; plan 3 'finish T3'; started "R22 ($M), off"
  eq "R22 ($M), pinned: off, the notes of four sessions" "$(notes)" "$NOTES_MANY"
  eq "R22 ($M), pinned: off, .restarts, sessions and the last one's answers" "$(rjq .restarts) $(calls) $(answers 4)" "3 4 T4 T5 spec stop"
  eq "R18 ($M): off, finished at each launch all the same" "$(launches)" "0 2 2 3"
  eq "R22 ($M), pinned: off, it stays off" "$(per)" null
  fresh; plan 1 :; plan 2 :; plan 3 :; started "R22 ($M), off, a stall"
  eq "R22 ($M), pinned: off, the notes of a stall" "$(notes)" "$NOTES_STALL"
  # Turned off at resume: the rest of the tasks in one session.
  fresh; plan 1 'finish T1; printf "stopped\n" > .agent/hawthorne/stop'; started "R17 ($M), then off" --per-session 1
  resumed "R17 ($M), turned off" --per-session 0
  eq "R17 ($M): resume --per-session 0 turns checkpoints off" "$(per) $(calls) $(answers 2)" "null 2 T2 T3 T4 T5 spec stop"
}

suite() {  # suite <mock> <make function>: in a background shell of its own, so its totals go through a file
  local kit
  M=$1 pass=0 fail=0 SCR="$WORK/$1-tmp"; export STUB_DIR="$WORK/$1-stub"; mkdir -p "$SCR" "$STUB_DIR"
  kit=$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER"); APPROVED="$HOME/.local/state/$kit/hawthorne/approved"
  "$2"; prep
  next_suite; flag_suite; run_suite
  echo "$pass $fail" > "$SCR/totals"
}

# ==== The runs, on both mock kits =====================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
suite web make_web > "$WORK/web.out" 2>&1 &
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick" MOCK_NOW=$NOW
suite workspace make_workspace > "$WORK/workspace.out" 2>&1 &
wait
for m in web workspace; do
  cat "$WORK/$m.out"
  if read -r p f 2>/dev/null < "$WORK/$m-tmp/totals"; then pass=$((pass + p)) fail=$((fail + f))
  else out="no totals"; bad "the $m suite ran to its end"; fi
done

cd "$CORE" || exit 2
finish

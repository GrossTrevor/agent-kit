#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, what a stub session runs, and jq
# core-0-9-0-approve, review r1 follow-up: hw_sane_numbers (lib/hawthorne/session.sh) capped every number at 1e9, and
# .segment_started is an epoch timestamp (about 1.8e9), so the clean-up after each session nulled it and
# `.used_seconds += now - (.segment_started // now)` added 0: the night's time budget was never used up.
# Real epoch-sized times, and a fake clock: a stub `date` first on PATH prints $CLOCK for `date +%s`, which hw_now (and so
# the supervisor, the stub lead and `hawthorne next`) reads, and the stub lead advances the file. No real time is measured.
# - (a) a session in which the clock moves 1000 s leaves .used_seconds at 1000, a second one of 500 s at 1500.
# - (b) sessions that use the budget up: the run stops with stop_reason budget and starts no further session, and a plain
#   resume refuses because the time is used up.
# - (c) hw_sane_numbers called the way bin/hawthorne's libs define it (a driver sources them): a normal run file's numbers
#   come out unchanged, small fractions and the largest --per-session included; a text value in .segment_started is still
#   neutralised, without running anything.
# Both mock kits, side by side. Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1
# keeps $WORK.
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
export REAL_DATE; REAL_DATE=$(command -v date)
# The fake clock starts 9000 s before the real time: the stop file's real mtime is compared with the fake clock for the
# grace period (1200 s), so the clock must not run ahead of the real one by more than that.
START=$((NOW - 9000))

# ---- The fake clock and the stub lead --------------------------------------------------------------------------------
printf '%s\n' '#!/usr/bin/env bash' 'if [[ "${1:-}" == +%s && $# -eq 1 && -n "${CLOCK:-}" ]]; then cat "$CLOCK"; else exec "$REAL_DATE" "$@"; fi' > "$WORK/bin/date"
# Session n runs $STUB_DIR/plan-<n>, or works as a lead does: asks `next`, finishes the task or the spec, and ends its
# turn on anything else. adv <s> moves the clock; waitstop waits (at most 10 s) for the supervisor's stop file, then asks.
# Past 6 sessions it stops the run, so a wrong loop ends.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
n=$(( $(find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l) + 1 )); me="$STUB_DIR/call-$n"
cat "$RJ" > "$me.run"
printf '%s\n' "$@" > "$me.argv"
change() { jq "$@" "$RJ" > "$me.tmp" && cp "$me.tmp" "$RJ.stub" && mv "$RJ.stub" "$RJ"; }
adv() { echo $(( $(cat "$CLOCK") + $1 )) > "$CLOCK"; }
finish() {
  local t
  for t in "$@"; do change --arg t "$t" '.tasks |= map(if .id == $t then .status = "done" else . end)'; done
}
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
waitstop() {
  local i
  for (( i = 0; i < 50; i++ )); do [[ -f .agent/hawthorne/stop ]] && break; sleep 0.2; done
  ask
}
if (( n > 6 )); then printf 'stopped\n' > .agent/hawthorne/stop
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

# The driver for (c): the core's libs as bin/hawthorne sources them, then one run's hw_sane_numbers.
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

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
rjq() { jq "$@" "$RJ"; }
calls() { find "$STUB_DIR" -maxdepth 1 -name 'call-*.argv' | wc -l | tr -d ' '; }
plan() { printf '%s\n' "$2" > "$STUB_DIR/plan-$1"; }  # plan <session> <code>: instead of working as a lead does
at_launch() { jq -c "$2" "$STUB_DIR/call-$1.run" 2>/dev/null || echo "(no session $1)"; }  # at_launch <session> <filter>
wait_finished() {
  local i
  for (( i = 0; i < 600; i++ )); do
    [[ ! -f "$HWD/pid" && "$(rjq -r '.finished_at // ""' 2>/dev/null)" != "" ]] && return 0; sleep 0.1
  done
  out=$(tail -n 20 "$HWD"/supervise-*.log 2>/dev/null); bad "the run never finished"; kill "$(cat "$HWD/pid")" 2>/dev/null; sleep 2; return 1
}
fresh() { rm -rf "$HWD"; cp -a "$SCR/approved-run" "$HWD"; rm -rf "$APPROVED"; rm -f "$STUB_DIR"/*; echo "$START" > "$CLOCK"; }
started() {  # started <label>
  run timeout 60 "$HW" start "$ID"; code "$1: start" 0
  if (( rc == 0 )); then wait_finished; fi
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
make_web() {
  ROOT="$WORK/web-repo"; new_git "$ROOT"; cd "$ROOT" || exit 2
  mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf; printf '.agent/\n.claude/\n' > .git/info/exclude
  spec docs/specs psspec ""
  git add .kit docs; git commit -qm "spec psspec"
}
make_workspace() {
  local p; ROOT="$WORK/ws-root"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
  printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
  for p in pkga pkgb; do new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  spec specs psspec " in pkga"
}
prep() {  # an approved run in $ROOT with a 2 hour budget; sets HWD, OV, ID and RJ
  HWD="$ROOT/.agent/hawthorne" OV="$ROOT/.agent/hawthorne/settings.json"
  hw preflight psspec; code "fixture ($M): preflight" 0
  run "$HW" init psspec --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"; code "fixture ($M): init" 0
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  hw dry-run; code "fixture ($M): dry run" 0
  hw overlay "$ID"; code "fixture ($M): the overlay is written" 0
  hw approve "$ID"; code "fixture ($M): approve" 0
  export OV RJ
  cp -a "$HWD" "$SCR/approved-run"
}

time_suite() {
  # ==== (a) two sessions, 1000 s and 500 s ============================================================================
  fresh; plan 1 'adv 1000; finish T1'; plan 2 'adv 500; lead'
  started "(a) ($M)"
  eq "(a) ($M): two sessions ran, and the run finished" "$(calls) $(rjq -r .stop_reason)" "2 all-done"
  eq "(a) ($M): the first session launched with no time used" "$(at_launch 1 .used_seconds)" 0
  eq "(a) ($M): after a session of 1000 s, .used_seconds is 1000" "$(at_launch 2 .used_seconds)" 1000
  eq "(a) ($M): after a second session of 500 s, it is 1500" "$(rjq .used_seconds)" 1500
  eq "(a) ($M): no segment is left open" "$(rjq -c .segment_started)" null

  # ==== (b) the budget (2 h) is used up: 3000 + 3000 s, then a session that runs past it ==============================
  fresh
  plan 1 'adv 3000; finish T1'; plan 2 'adv 3000; finish T2'; plan 3 'adv 2000; waitstop'
  started "(b) ($M)"
  eq "(b) ($M): the run stops for the budget" "$(rjq -r .stop_reason)" budget
  eq "(b) ($M): no session starts after that" "$(calls)" 3
  eq "(b) ($M): the time used is the clock's" "$(rjq .used_seconds)" 8000
  eq "(b) ($M): the sessions launched with 0, 3000 and 6000 used" "$(for i in 1 2 3; do at_launch "$i" .used_seconds; done | paste -sd' ')" "0 3000 6000"
  hw resume "$ID"; code "(b) ($M): a plain resume refuses" 2
  has "(b) ($M): because the time is used up" 'time budget is used up'
  eq "(b) ($M): and starts no session" "$(calls)" 3
  if (( rc == 0 )); then wait_finished; fi

  # ==== (c) the clean-up leaves a normal run file's numbers as they are ===============================================
  fresh
  numbers() {  # numbers <filter>: the approved run with these fields changed; the clean-up's output in $SCR/after.json
    jq "$1" "$SCR/approved-run/run-$ID.json" > "$RJ" || { out=$1; bad "fixture: numbers"; }
    jq -cS . "$RJ" > "$SCR/before.json"
    run bash -c 'cd "$1" && "$2" "$3" "$4"' _ "$ROOT" "$WORK/sane.sh" "$CORE" "$ID"; code "(c) ($M): hw_sane_numbers runs" 0
    jq -cS . "$RJ" > "$SCR/after.json"
  }
  unchanged() {  # unchanged <label> <filter>: every field of the run file comes out the same
    numbers "$2"
    if cmp -s "$SCR/before.json" "$SCR/after.json"; then ok; else out=$(diff <(jq . "$SCR/before.json") <(jq . "$SCR/after.json") | head -n 12); bad "(c) ($M): $1: the run file is unchanged"; fi
  }
  unchanged "a run's usual values" '.heartbeat_seconds = 7200 | .restarts = 3 | .gate_lines_at_start = 12 | .budget_seconds = 28800 | .used_seconds = 1234 | .spent_usd = 12.3456 | .max_usd = 25 | .segment_started = 1893456000 | .per_session = 4 | .finished_at_launch = 2'
  unchanged "small fractions" '.used_seconds = 0.5 | .spent_usd = 0.001 | .max_usd = 0.25 | .budget_seconds = 0.5 | .segment_started = 1893456000'
  unchanged "zeros" '.used_seconds = 0 | .spent_usd = 0 | .max_usd = 0 | .heartbeat_seconds = 0 | .restarts = 0 | .segment_started = 0 | .per_session = null | .finished_at_launch = 0'
  unchanged "nulls where null is allowed" '.max_usd = null | .segment_started = null | .per_session = null | .finished_at_launch = null'
  unchanged "the largest --per-session and an epoch-sized segment_started" '.per_session = 999999999 | .finished_at_launch = 999999999 | .segment_started = 99999999999 | .budget_seconds = 1000000000 | .used_seconds = 1000000000'
  unchanged "the optional fields absent" 'del(.per_session, .finished_at_launch, .max_usd, .segment_started)'
  numbers '.segment_started = "$(touch '"$WORK"'/ran-'"$M"')" | .used_seconds = 5'
  eq "(c) ($M): a text .segment_started is neutralised to null" "$(jq -c '[.segment_started, .used_seconds]' "$SCR/after.json")" "[null,5]"
  eq "(c) ($M): and nothing ran" "$([[ -e "$WORK/ran-$M" ]] && echo ran || echo no)" no
  numbers '.segment_started = 1e12 | .used_seconds = 1e12'
  eq "(c) ($M): past the epoch range, .segment_started is null and .used_seconds is 0" "$(jq -c '[.segment_started, .used_seconds]' "$SCR/after.json")" "[null,0]"
  numbers '.segment_started = -1'
  eq "(c) ($M): a negative .segment_started is null" "$(jq -c .segment_started "$SCR/after.json")" null
}

suite() {  # suite <mock> <make function>: in a background shell of its own, so its totals go through a file
  local kit
  M=$1 pass=0 fail=0 SCR="$WORK/$1-tmp"; export STUB_DIR="$WORK/$1-stub" CLOCK="$WORK/$1-clock"
  mkdir -p "$SCR" "$STUB_DIR"; echo "$START" > "$CLOCK"
  kit=$(sed -n 's/^KIT_NAME=//p' "$KIT_ADAPTER"); APPROVED="$HOME/.local/state/$kit/hawthorne/approved"
  "$2"; prep
  time_suite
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

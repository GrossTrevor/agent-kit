# shellcheck shell=bash
# shellcheck disable=SC2016  # single quotes hold jq
# The launcher and the supervisor. The run is headless on purpose: `claude -p --permission-prompts none` has no
# prompt to get stuck on. A denied call just fails, and the lead parks the task. The supervisor holds what must
# not depend on the model: the time budget, the stop file, restarts, heartbeats and the end-of-run checks.
# The pane is a one-line-per-event log to watch; there's nothing to type into.

# shellcheck source-path=SCRIPTDIR
# shellcheck source=../notify.sh
. "$CORE_HOME/lib/notify.sh"

hw_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }
hw_alive() {  # the pid may be in another namespace (a sandboxed `hawthorne status`), so a fresh tick counts too
  local p now; now=$(date +%s)
  [[ -f "$HW_DIR/pid" ]] || return 1
  p=$(cat "$HW_DIR/pid" 2>/dev/null)
  [[ -n "$p" ]] && kill -0 "$p" 2>/dev/null && return 0
  [[ -f "$HW_DIR/alive" ]] && (( now - $(hw_mtime "$HW_DIR/alive") < 90 ))
}
hw_counts() {  # "<done>/<total> tasks done, <n> parked"
  jq -r '"\([.tasks[] | select(.status == "done")] | length)/\(.tasks | length) tasks done, \([.tasks[] | select(.status == "parked")] | length) parked"' "$RUN_JSON"
}
hw_halftime() {  # one push and one run note, on every outcome, so a run tries once. Counts go to kn_action, which checks them
  local _hh_c _hh_d _hh_t _hh_p _hh_note _hh_secs _hh_why
  _hh_c=$(jq -r '[([.tasks[] | select(.status == "done")] | length), (.tasks | length), ([.tasks[] | select(.status == "parked")] | length)] | map(tostring) | join(" ")' "$RUN_JSON" 2>/dev/null) || _hh_c=""
  read -r _hh_d _hh_t _hh_p <<<"$_hh_c"
  kn_action halftime "$_hh_d" "$_hh_t" "$_hh_p" || KN_OUT=none KN_WHY="the push was refused"
  case $KN_OUT in
    sent) _hh_note="halftime sent" ;;
    dropped) _hh_note="halftime not sent: dropped" ;;
    failed)
      if [[ $KN_RC == 124 || $KN_RC == 137 ]]; then _hh_secs=$(kn_secs); _hh_note="halftime not sent: timed out after $_hh_secs s"
      else _hh_note="halftime not sent: exited $KN_RC"; fi ;;
    *) _hh_why=$(printf '%s' "${KN_WHY:-no notifier}" | tr -d '\000-\037\177'); _hh_note="halftime not sent: $_hh_why" ;;
  esac
  st_update '.halftime_sent = $at | note($n)' --arg n "$_hh_note"
  return 0
}
hw_halftime_check() {  # hw_halftime_check time <now> | spend: the push, once, when half the time or half the spend is used
  local _hh_key="" _hh_r
  ka_val _hh_key NOTIFY_ACTIONS || return 0
  [[ -n $_hh_key ]] || return 0
  case ${1:-} in
    time)
      [[ ${2:-} =~ ^[0-9]{1,11}$ ]] || return 0
      _hh_r=$(st -r --arg n "$2" '.halftime_sent == null and (.used_seconds | type) == "number" and (.segment_started | type) == "number" and (.budget_seconds | type) == "number"
        and (.used_seconds + (($n | tonumber) - .segment_started) >= .budget_seconds / 2)' 2>/dev/null) || return 0 ;;
    spend)
      _hh_r=$(st -r '.halftime_sent == null and (.max_usd | type) == "number" and .max_usd > 0 and (.spent_usd | type) == "number" and .spent_usd >= .max_usd / 2' 2>/dev/null) || return 0 ;;
    *) return 0 ;;
  esac
  [[ $_hh_r == true ]] || return 0
  hw_halftime
}
hw_notifier() {  # sets HW_NOTIFY_PATH, or HW_NOTIFY_WHY (and returns 1): $HAWTHORNE_NOTIFY, else NOTIFY_CMD on PATH
  local rc=0
  kn_resolve || rc=1
  HW_NOTIFY_PATH=$KN_PATH; HW_NOTIFY_WHY=$KN_WHY; HW_NOTIFY_KEY=$KN_KEY
  return "$rc"
}
hw_warn_notifier() {  # R30: heartbeats are on and nothing resolves: say so on stderr, and go on
  (( $(hw_int .heartbeat_seconds) > 0 )) || return 0
  hw_notifier && return 0
  printf 'hawthorne: warning: heartbeats are on, but no notifier resolves (%s). Set HAWTHORNE_NOTIFY to an executable%s, or init with --heartbeat 0.\n' \
    "$(printf '%s' "$HW_NOTIFY_WHY" | tr -d '\000-\037\177')" "${HW_NOTIFY_KEY:+, or put $HW_NOTIFY_KEY on PATH}" >&2
  return 0
}
hw_heartbeat() {  # only counts, and no repo name: the push goes through a third party. One run note says what happened
  local state=$1 rc=0 why secs
  secs=$(kn_secs)
  if ! hw_notifier; then
    why=$(printf '%s' "$HW_NOTIFY_WHY" | tr -d '\000-\037\177')
    st_update 'note("heartbeat not sent: \($w)")' --arg w "$why"; return 0
  fi
  KN_PATH=$HW_NOTIFY_PATH
  kn_send "hawthorne: $(hw_counts), $state" "$secs" || rc=$?
  case $rc in
    0) st_update 'note("heartbeat sent (\($s))")' --arg s "$state" ;;
    124|137) st_update 'note("heartbeat not sent: timed out after \($n) s")' --arg n "$secs" ;;
    *) st_update 'note("heartbeat not sent: exited \($c)")' --arg c "$rc" ;;
  esac
  return 0
}
hw_fmt() {  # the stream, as one short line per event, for whoever is watching the pane
  jq -R --unbuffered -r '
    def clean: tostring | gsub("[\u0000-\u001f\u007f]"; " ") | .[0:140];
    fromjson? |
    if .type == "assistant" then
      (.message.content[]? | select(.type == "tool_use")
       | "\(now | strftime("%H:%M")) \(.name): \((.input.command // .input.description // .input.file_path // .input.skill // "") | clean)")
    elif .type == "result" then "\(now | strftime("%H:%M")) lead finished a turn (\(.subtype // "?"))"
    else empty end' 2>/dev/null
}

# ---- the user's commands -----------------------------------------------------------------------------------
hw_refuse_if_agent() {
  [[ -z "${CLAUDECODE:-}" ]] || die "The user starts runs from their own shell. Give the user the exact command: hawthorne $1"
}
hw_refuse_campaign_direct() {  # hw_refuse_campaign_direct start|resume: a campaign's stage goes through moab, whose preflight comes first
  local c; c=$(st -r '.campaign.name // ""')
  [[ -z "$c" || "${MOAB_STAGE_RUN:-}" == "$RUN" ]] \
    || die "run $RUN is stage $(st -r '.campaign.stage') of the Moab campaign $c, so it starts after the stage's preflight. From your own shell: moab $1 $c"
}
hw_refuse_weakened() {  # a run never starts with a guard already switched off (the kit's WEAKENED_ENV and WEAKENED_FILES)
  local e v f
  while IFS= read -r e; do
    v=${e%%|*}; [[ -n "$v" && "$v" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    [[ -z "${!v:-}" ]] || die "refused: $v is set, which ${e#*|}. Unset it."
  done < <(ka_get WEAKENED_ENV)
  while IFS= read -r e; do
    f=${e%%|*}; [[ -n "$f" ]] || continue
    [[ ! -e "$MAIN/$f" ]] || die "refused: $f exists, which ${e#*|}. Delete it."
  done < <(ka_get WEAKENED_FILES)
  hw_refuse_override  # last, so a kit that lists the override keeps its own words (R16)
  return 0
}
hw_check_pins() {  # R6: plan.md's table, read where init read it, is still the one that was approved
  local slugs s ship got want
  slugs=$(st -r '.specs[].slug') || die "can't read the run's specs from $RUN_JSON"
  while IFS= read -r s; do
    [[ -n "$s" ]] || continue
    ship=$(st -r --arg s "$s" '.specs[] | select(.slug == $s) | .ship // ""') || die "can't read $s from $RUN_JSON"
    want=$(st -c --arg s "$s" '[(.pinned // [])[] | select(.slug == $s)]') || die "can't read the pinned locked edits from $RUN_JSON"
    got=$(hw_plan_pins "$s" "$ship" 2>/dev/null) \
      && got=$(jq -Rnc --arg s "$s" '[inputs | select(. != "") | split("\t") | {slug: $s, file: .[0], task: .[1], change: .[2]}]' <<<"$got") || got=unreadable
    [[ "$got" == "$want" ]] \
      || die "refused: plan.md's pinned locked edits for $s changed after the run was prepared. Prepare it again: /hawthorne prep $(st -r '[.specs[].slug] | join(" ")')"
  done <<<"$slugs"
}
hw_weakened_vars() { ka_get WEAKENED_ENV | cut -d'|' -f1 | grep -E '^[A-Za-z_][A-Za-z0-9_]*$'; }
hw_backend() {
  local b=${HAWTHORNE_BACKEND:-}
  if [[ -n "$b" ]]; then echo "$b"; return; fi
  # Herdr's CLI talks to the session it's inside, so outside a pane it isn't an option.
  if [[ "${HERDR_ENV:-}" == 1 ]] && command -v herdr >/dev/null; then echo herdr
  elif command -v tmux >/dev/null; then echo tmux
  else echo none; fi
}
hw_launch() {  # starts the supervisor detached; prints how to watch it
  local backend cmd out pane; backend=$(hw_backend)
  printf -v cmd 'cd %q && PATH=%q %q _supervise %q' "$MAIN" "$PATH" "$CORE_HOME/bin/hawthorne" "$RUN"
  # tmux and Herdr start the command from their own environment, so a chosen adapter is passed along by hand.
  [[ -z "${KIT_ADAPTER:-}" ]] || printf -v cmd 'cd %q && KIT_ADAPTER=%q PATH=%q %q _supervise %q' "$MAIN" "$KIT_ADAPTER" "$PATH" "$CORE_HOME/bin/hawthorne" "$RUN"
  rm -f "$HW_DIR/pid" "$HW_DIR/alive"
  case "$backend" in
    herdr)
      out=$(herdr tab create --workspace "${HERDR_WORKSPACE_ID:-}" --cwd "$MAIN" --label "hawthorne" --no-focus 2>&1) || die "herdr couldn't create a tab: $out"
      pane=$(jq -r '.result.root_pane.pane_id // empty' <<<"$out")
      [[ -n "$pane" ]] || die "herdr gave no pane id: $out"
      herdr pane run "$pane" "$cmd" >/dev/null || die "herdr couldn't start the run in pane $pane"
      st_update '.session = {backend: "herdr", pane: $p}' --arg p "$pane"
      say "watch it: the 'hawthorne' tab in this Herdr workspace (pane $pane)" ;;
    tmux)
      tmux new-session -d -s "hawthorne-$RUN" "$cmd; echo; echo 'Run ended. See its report. Press enter to close.'; read -r _" || die "tmux couldn't start the session"
      st_update '.session = {backend: "tmux", name: $n}' --arg n "hawthorne-$RUN"
      say "watch it: tmux attach -t hawthorne-$RUN" ;;
    nohup)
      setsid nohup bash -c "$cmd" >"$HW_DIR/supervise-$RUN.log" 2>&1 </dev/null &
      st_update '.session = {backend: "nohup"}'
      say "watch it: tail -f ${HW_DIR#"$MAIN"/}/supervise-$RUN.log" ;;
    *) die "neither Herdr nor tmux is available, so a run can't outlive this shell. Install tmux, or start from a Herdr pane." ;;
  esac
  local i
  for (( i = 0; i < 40; i++ )); do [[ -f "$HW_DIR/alive" ]] && break; sleep 0.25; done
  [[ -f "$HW_DIR/alive" ]] || die "the run didn't start. Try its command by hand to see why: $cmd"
  if [[ "$backend" != herdr ]] && command -v loginctl >/dev/null \
     && [[ "$(loginctl show-user "$(id -un)" -p Linger --value 2>/dev/null)" == no ]] \
     && [[ "$(loginctl show-session "${XDG_SESSION_ID:-}" -p Type --value 2>/dev/null)" != "" ]]; then
    say "note: lingering is off for your user. If this box kills user processes at logout, stay logged in, or: loginctl enable-linger $(id -un)"
  fi
}
hw_sane_numbers() {  # the lead can write the run file, and the supervisor's arithmetic evaluates a variable's text as code
  # A number in range keeps its value, so a normal run's file is unchanged. Otherwise: a safe default, 0 for the budget
  # (which stops the run). Failure ends the run: never go on with a file that wasn't cleaned.
  # .segment_started is an epoch time (about 1.8e9), so it gets 1e11: under 1e9 it was nulled and used time never added up.
  st_update '
    def n($d; $hi): if type == "number" and . >= 0 and . <= $hi then (if . > 0 and . < 0.001 then 0 else . end) else $d end;
    def n($d): n($d; 1e9);
    def whole($d): n($d) | if type == "number" then floor else . end;
    def fix(k; f; $nullok): if has(k) and (.[k] != null or ($nullok | not)) then .[k] |= f else . end;
    (.heartbeat_seconds //= null) | (.restarts //= null) | (.budget_seconds //= null) | (.used_seconds //= null) | (.spent_usd //= null)
    | fix("heartbeat_seconds"; whole(0); false) | fix("restarts"; whole(0); false) | fix("gate_lines_at_start"; whole(0); false)
    | fix("budget_seconds"; n(0); false) | fix("used_seconds"; n(0); false) | fix("spent_usd"; n(0); false)
    | fix("max_usd"; n(0); true) | fix("segment_started"; n(null; 1e11); true) | fix("per_session"; whole(null); true)
    | fix("finished_at_launch"; whole(0); true)
    | fix("halftime_sent"; if type == "string" then . else null end; true)'
}
hw_per_session() {  # prints the number, base 10; 9 digits at most so bash arithmetic can't overflow
  [[ "${1:-}" =~ ^[0-9]{1,9}$ ]] || die "--per-session: use a whole number of tasks, such as 3"
  printf '%d\n' "$((10#$1))"
}
cmd_start() {
  local a run="" ps=""
  while (( $# )); do
    a=$1
    case "$a" in
      --per-session) ps=$(hw_per_session "${2:-}") || exit 2; (( ps > 0 )) || die "--per-session: use 1 or more tasks"; shift 2 ;;
      -*) die "unknown flag: $a" ;;
      *) run=$a; shift ;;
    esac
  done
  hw_run "$run"
  hw_refuse_if_agent "start $RUN"
  hw_refuse_campaign_direct start
  hw_alive && die "a run is already going here. See hawthorne status."
  [[ "$(st -r '.finished_at // ""')" == "" && "$(st -r '.segment_started // ""')" == "" && "$(st '.used_seconds')" == 0 ]] \
    || die "run $RUN has already been started. To continue it: hawthorne resume $RUN"
  hw_check_approved
  hw_check_pins
  hw_write_approved start || exit 2
  hw_refuse_weakened
  local dirty; dirty=$(hw_tree_dirty)
  [[ -z "$dirty" ]] || die "refused: the working tree isn't clean, and agent worktrees only see commits. Commit or stash these first: $(head -n 5 <<<"$dirty" | tr '\n' ' ')"
  hw_check_probe
  local base_sha; base_sha=$(hw_base_shas) || die "base branch $BASE doesn't exist$(kc_multi && printf ' in every repo: %s' "$(grep ' missing$' <<<"$base_sha" | cut -d' ' -f1 | paste -sd' ')")"
  rm -f "$HW_DIR/stop" "$HW_DIR/stop.grace"
  # R21: the backlog's highest id now, so the report can tell what the night filed. Left out when it can't be read.
  local bl hi
  if bl=$(hw_kit backlog list --status all --json 2>/dev/null) && hi=$(jq -e '[.[].num] | (max // 0) | select(type == "number" and . == floor)' <<<"$bl" 2>/dev/null); then
    st_update '.backlog_at_start = $n' --argjson n "$hi"
  fi
  st_update '.base_sha = $b | .refs_sha = $r | .gate_lines_at_start = $g | .per_session = $p | note("started")' --argjson p "${ps:-null}" --arg b "$base_sha" --arg r "$(hw_refs_hash)" --argjson g "$( { wc -l < "$HW_DIR/gate.log"; } 2>/dev/null || echo 0)"
  printf '%s\n' "$RUN" > "$HW_DIR/current"
  hw_sane_numbers
  hw_warn_notifier
  hw_approval_line
  hw_launch
  say "hawthorne: run $RUN started. $(hw_counts). Morning report: ${HW_DIR#"$MAIN"/}/report-$RUN.md"
}
cmd_status() {
  hw_run "${1:-}"
  local state="not running" cur
  hw_alive && state=running
  [[ "$state" == running ]] && [[ -f "$HW_DIR/stop" ]] && state="running, stopping at the next safe point"
  [[ "$(st -r '.finished_at // ""')" != "" ]] && state="finished, stopped: $(st -r '.stop_reason // "unknown"')"
  cur=$(st -r '[.tasks[] | select(.status == "running") | "\(.slug)/\(.id) \(.goal)"] | first // "none"')
  say "run $RUN: $state"
  say "$(hw_counts)"
  say "current task: $cur"
  local left; left=$(hw_deadline); if [[ -n "$left" ]]; then say "budget left: $(hw_duration "$(( ${left%.*} > 0 ? ${left%.*} : 0 ))")"; fi
  say "--- run file: ${RUN_MD#"$MAIN"/}"
  tail -n 6 "$RUN_MD"
}
cmd_stop() {
  local grace=1200 wait=0 a run=""
  while (( $# )); do
    a=$1
    case "$a" in
      --grace) grace=$(hw_seconds "${2:-}") || die "--grace: use 20m or 300"; shift 2 ;;
      --wait) wait=1; shift ;;
      -*) die "unknown flag: $a" ;;
      *) run=$a; shift ;;
    esac
  done
  hw_run "$run"
  hw_alive || die "no run is going here. To read the last one: hawthorne report"
  printf '%s\n' "$grace" > "$HW_DIR/stop.grace"
  printf 'stopped\n' > "$HW_DIR/stop"
  say "asked run $RUN to stop: it finishes its current step and checkpoints. If it hasn't within $(hw_duration "$grace"), it's killed. The task in hand restarts on resume."
  if (( wait )); then
    local i
    for (( i = 0; i < grace + 120; i++ )); do hw_alive || break; sleep 1; done
    hw_alive && die "still running: check the pane"
    say "stopped. Report: ${HW_DIR#"$MAIN"/}/report-$RUN.md"
  fi
}
hw_resume_cmd() {  # the command that accepts --new-overlay: a campaign stage only resumes through Moab, which refuses the hawthorne one
  local c; c=$(st -r '.campaign.name // ""' | hw_clean) || return 1
  if [[ -n "$c" ]]; then printf 'moab resume %s' "$c"; else printf 'hawthorne resume %s' "$(printf '%s' "$RUN" | hw_clean)"; fi
}
hw_refuse_other_runs() {  # hw_refuse_other_runs <this run's dir> <resume command>: D-6 A, a run forged overnight has no copy of its own
  local kdir=${1%/*} n
  if [[ -e "$1" || -L "$1" || ! -e "$kdir" ]]; then return 0; fi
  n=$(find "$kdir" -mindepth 1 -maxdepth 1 -print) || die "couldn't list $kdir, so there's no telling whether another run of this repo was approved there"
  [[ -z "$n" ]] || die "$(hw_clean <<<"run $RUN has no approved copy, but another run of this repo does ($kdir). If this run is meant to go on with the live overlay: $2 --new-overlay")"
}
cmd_resume() {
  local add="" a run="" new_overlay=0 dir copy_msg ps="" rcmd ap
  while (( $# )); do
    a=$1
    case "$a" in
      --budget) add=$(hw_seconds "${2:-}") || die "--budget: use 2h or 90m"; shift 2 ;;
      --per-session) ps=$(hw_per_session "${2:-}") || exit 2; shift 2 ;;
      --new-overlay) new_overlay=1; shift ;;
      -*) die "unknown flag: $a" ;;
      *) run=$a; shift ;;
    esac
  done
  hw_run "$run"
  hw_refuse_if_agent "resume $RUN"
  hw_refuse_campaign_direct resume
  hw_alive && die "this run is still going. See hawthorne status."
  hw_sane_numbers
  hw_check_approved
  hw_check_pins
  # Before the budget changes anything: a resume that's refused for the overlay adds no time.
  dir=$(hw_approved_dir) || exit 2
  rcmd=$(hw_resume_cmd) || exit 2
  if [[ ! -e "$dir/settings.json" ]]; then
    if (( new_overlay )); then
      hw_rule_diff /dev/null "$OVERLAY" || exit 2  # no old copy: every rule is new to the user
      hw_write_approved "resume --new-overlay" || exit 2
    else
      hw_refuse_other_runs "$dir" "$rcmd"
      hw_write_approved resume || exit 2
    fi
  elif (( new_overlay )); then
    hw_rule_diff "$dir/settings.json" "$OVERLAY" || exit 2
    hw_write_approved "resume --new-overlay" || exit 2
  elif ! cmp -s "$OVERLAY" "$dir/settings.json"; then
    die "$(hw_clean <<<"the overlay was approved again at $(st -r '.approved.at'), but it isn't the copy this run was approved with ($dir/settings.json). If the change is meant: $rcmd --new-overlay")"
  fi
  hw_check_probe
  hw_refuse_weakened
  [[ "$(st '[.tasks[] | select(.status == "pending" or .status == "running")] | length')" -gt 0 || "$(st '[.specs[] | select(.finished | not)] | length')" -gt 0 ]] \
    || die "nothing left to resume: every task is done or parked. Read the report, answer what's parked with /decide, then /hawthorne prep."
  if [[ -n "$add" ]]; then
    # Before the rewrite below, which would otherwise record a forged run file's scope as approved (D-2 A).
    copy_msg=$(hw_check_copy) || die "$(hw_clean <<<"$copy_msg. To accept the live overlay as it is: hawthorne approve, then $rcmd --new-overlay")"
    # The user just typed this: the new budget is what they approved. One read of the run file serves both hashes, so the
    # scope that is checked is the scope that is recorded. The hash is over the copy, never the live overlay, which could
    # have been swapped since; the record goes first, so a record that can't be written adds no time.
    local snap cur rec_ap
    snap=$(cat "$RUN_JSON") || die "can't read $RUN_JSON"
    cur=$(hw_approval_hash_of "$dir/settings.json" <(printf '%s' "$snap")) || cur=
    rec_ap=$(jq -r '.approval | select(type == "string")' "$dir/record.json" 2>/dev/null) || rec_ap=
    [[ "$cur" =~ ^[0-9a-f]{64}$ && "$cur" == "$rec_ap" ]] \
      || die "$(hw_clean <<<"the scope changed after it was approved. Check it, then: hawthorne approve, then $rcmd --new-overlay")"
    snap=$(jq '.budget_seconds += ($a | tonumber)' --arg a "$add" <<<"$snap") || die "couldn't work out the new approval hash"
    ap=$(hw_approval_hash_of "$dir/settings.json" <(printf '%s' "$snap")) || die "couldn't work out the new approval hash"
    [[ "$ap" =~ ^[0-9a-f]{64}$ ]] || die "couldn't work out the new approval hash"
    hw_write_record "$dir" "resume --budget" "$ap" || exit 2
    st_update '.budget_seconds += ($a | tonumber) | .approved.sha = $h | note("budget extended by \($a) seconds")' --arg a "$add" --arg h "$ap"
    # The update works on the live file: a scope that changed since the read shows here, and nothing launches on it.
    cur=$(hw_approval_hash_of "$dir/settings.json") || cur=
    [[ "$cur" == "$ap" ]] || die "$(hw_clean <<<"the scope changed while the budget was extended. Check it, then: hawthorne approve, then $rcmd --new-overlay")"
  fi
  copy_msg=$(hw_check_copy) || die "$(hw_clean <<<"$copy_msg. To accept the live overlay as it is: hawthorne approve, then $rcmd --new-overlay")"
  [[ "$(st -r '(.budget_seconds - .used_seconds) | floor')" =~ ^[1-9][0-9]{0,9}$ ]] || die "the time budget is used up. Give it more: hawthorne resume $RUN --budget 2h"
  local dirty; dirty=$(hw_tree_dirty)
  [[ -z "$dirty" ]] || say "note: the tree isn't clean (the run may have stopped mid-step); the lead sees these: $(head -n 5 <<<"$dirty" | tr '\n' ' ')"
  rm -f "$HW_DIR/stop" "$HW_DIR/stop.grace"
  [[ -z "$ps" ]] || st_update '.per_session = (if $p > 0 then $p else null end)' --argjson p "$ps"
  st_update '.stop_reason = null | .stop_detail = null | .finished_at = null | .segment_started = null | .safety = null | .restarts += 1 | note("resumed")'
  printf '%s\n' "$RUN" > "$HW_DIR/current"
  hw_approval_line
  if (( new_overlay )) && [[ -f "$dir/pinned.json" ]]; then hw_print_pins "$dir/pinned.json"; fi  # what the guard will read
  hw_launch
  say "hawthorne: run $RUN resumed. $(hw_counts)."
}

# ---- The supervisor --------------------------------------------------------------------------------------
hw_progress() { st -c '[(.tasks[] | [.status, .attempts]), (.specs[] | .finished), (.decisions | length)]' | sha256sum | cut -d' ' -f1; }
hw_touch_alive() { date +%s > "$HW_DIR/alive"; }
hw_classify_end() {  # hw_classify_end <lines to skip> <exit code>: sets .stop_reason for limits; adds up the spend
  local off=$1 rc=$2 res err spent
  res=$(tail -n +"$((off + 1))" "$HW_DIR/stream-$RUN.jsonl" 2>/dev/null | jq -R -c 'fromjson? | select(.type == "result")' 2>/dev/null | tail -n 1)
  spent=$(jq -R -s 'split("\n") | map(fromjson? | select(.type == "result" and .total_cost_usd)) | group_by(.session_id) | map(last.total_cost_usd) | add // 0' "$HW_DIR/stream-$RUN.jsonl" 2>/dev/null || echo 0)
  st_update '.spent_usd = $s' --argjson s "${spent:-0}"
  hw_halftime_check spend
  err=$(tail -n 20 "$HW_DIR/stream-$RUN.err" 2>/dev/null)
  if [[ -n "$res" ]] && jq -e '.subtype == "error_max_budget_usd"' <<<"$res" >/dev/null; then
    st_update '.stop_reason = (.stop_reason // "spend-cap") | note("the spend cap was reached")'
  elif { [[ -n "$res" ]] && jq -e '.api_error_status == 429 or (.is_error == true and ((.result // "") | tostring | test("(session|weekly|usage|spend) limit|hit your"; "i")))' <<<"$res" >/dev/null; } \
    || { [[ -z "$res" ]] && (( rc != 0 )) && grep -Eiq "(session|weekly|usage|spend) limit|hit your" <<<"$err"; }; then
    st_update '.stop_reason = (.stop_reason // "usage-limit") | note("a usage limit was reached; stopping cleanly")'
  fi
}
hw_segment() {  # one lead session; returns when it ends. A fresh session each time: the state is in files.
  local prompt=$1 now off cpid rc killed=0 term_at=0 grace left max_left dir copy msg
  # Before anything is recorded or launched: every session runs on the approved copy, so it must be intact (C-32).
  if dir=$(hw_approved_dir 2>&1); then copy=$dir/settings.json; msg=$(hw_check_copy) || dir=; else msg=$dir; dir=; fi
  if [[ -z "$dir" ]]; then
    st_update '.stop_reason = "other" | .stop_detail = $m | note("no session started: \($m)")' --arg m "$msg"
    return 0
  fi
  local -a args=(-p --permission-mode auto --permission-prompts none --settings "$copy" --output-format stream-json --verbose)
  args+=(--disallowedTools=AskUserQuestion)  # one word: the flag is variadic and would swallow the prompt
  max_left=$(st -r 'if .max_usd then (.max_usd - .spent_usd) else "" end')
  if [[ -n "$max_left" ]]; then
    (( $(jq -n --argjson m "$max_left" 'if $m > 0 then 1 else 0 end') )) || { st_update '.stop_reason = (.stop_reason // "spend-cap") | note("the spend cap was reached")'; return 0; }
    args+=(--max-budget-usd "$max_left")
  fi
  if [[ -z "${HW_JSON_SCHEMA:-}" ]]; then
    local help; help=$(claude --help 2>/dev/null </dev/null) || help=""
    HW_JSON_SCHEMA=off HW_SCHEMA_ARG=""
    if grep -q -- '--json-schema' <<<"$help" && HW_SCHEMA_ARG=$(jq -c . "$CORE_HOME/lib/hawthorne/lead-result.schema.json" 2>/dev/null) && [[ -n "$HW_SCHEMA_ARG" ]]; then
      HW_JSON_SCHEMA=on
    fi
    st_update '.json_schema = $j' --arg j "$HW_JSON_SCHEMA"
  fi
  [[ "$HW_JSON_SCHEMA" != on ]] || args+=(--json-schema "$HW_SCHEMA_ARG")
  local sn; sn=$(( $(hw_int .restarts) + 1 ))
  now=$(hw_now)
  st_update "$HW_CHECKPOINT_JQ"'.segment_started = ($n | tonumber) | .finished_at_launch = hw_finished' --arg n "$now"
  off=$(wc -l < "$HW_DIR/stream-$RUN.jsonl" 2>/dev/null || echo 0)
  HAWTHORNE_RUN="$RUN" HAWTHORNE_APPROVED="$copy" claude "${args[@]}" "$prompt" > >(tee -a "$HW_DIR/stream-$RUN.jsonl" | hw_fmt) 2>>"$HW_DIR/stream-$RUN.err" </dev/null &
  cpid=$!
  while kill -0 "$cpid" 2>/dev/null; do
    sleep "${HAWTHORNE_TICK:-15}" & wait $! 2>/dev/null
    hw_touch_alive
    now=$(hw_now)
    left=$(hw_deadline)
    [[ ! -f "$HW_DIR/stop" && -n "$left" ]] && (( ${left%.*} <= 0 )) && printf 'budget\n' > "$HW_DIR/stop"
    if (( HW_TERM )) && [[ ! -f "$HW_DIR/stop" ]]; then printf 'stopped\n' > "$HW_DIR/stop"; printf '0\n' > "$HW_DIR/stop.grace"; fi
    if [[ -f "$HW_DIR/stop" ]]; then
      # The lead can write this file, and arithmetic evaluates text: only plain digits get that far.
      grace=$(cat "$HW_DIR/stop.grace" 2>/dev/null)
      if [[ "$grace" =~ ^[0-9]{1,9}$ ]]; then grace=$((10#$grace)); else grace=1200; fi
      if (( killed == 0 && $(date +%s) - $(hw_mtime "$HW_DIR/stop") >= grace )); then
        killed=1; term_at=$(date +%s)
        st_update 'note("the lead did not stop within the grace period, so it was stopped")'
        kill -TERM "$cpid" 2>/dev/null
      elif (( killed == 1 && $(date +%s) - term_at >= 30 )); then
        killed=2; kill -KILL "$cpid" 2>/dev/null
      fi
    fi
    if (( HB_EVERY > 0 && now - HB_LAST >= HB_EVERY )); then hw_heartbeat running; HB_LAST=$now; fi
    hw_halftime_check time "$now"
  done
  wait "$cpid"; rc=$?
  hw_sane_numbers  # the lead's session is over: nothing it wrote is read before this
  now=$(hw_now)
  st_update '.used_seconds += (($n | tonumber) - (.segment_started // ($n | tonumber))) | .segment_started = null | note("lead session ended, exit \($c)")' --arg n "$now" --arg c "$rc"
  hw_classify_end "$off" "$rc"
  ( hw_record_session "$off" "$sn" ) || true
}
# The stream is the lead's to write and the CLI may not enforce the schema: this re-checks the shape (R28). A task id is
# capped at 200 characters so the record can't outgrow one argument.
HW_LEAD_RESULT_JQ='
  def ok_result: type == "object" and (keys == ["outcome", "summary", "tasks"])
    and (.outcome | type == "string" and IN("stop-said", "checkpoint", "halted", "context", "other"))
    and (.summary | type == "string" and length <= 500)
    and (.tasks | type == "array" and length <= 50 and all(.[]; type == "string" and length <= 200 and test("\\A[a-z0-9][a-z0-9-]*/T[0-9]+\\z")));'
hw_record_session() {  # hw_record_session <lines to skip> <session number>: records the lead's result; never decides anything
  local off=$1 n=$2 r sum stop="" why
  r=$(tail -n +"$((off + 1))" "$HW_DIR/stream-$RUN.jsonl" 2>/dev/null | jq -R -c 'fromjson? | select(type == "object" and .type == "result")' 2>/dev/null | tail -n 1 \
    | jq -c "$HW_LEAD_RESULT_JQ"'(if .structured_output != null then .structured_output
        elif (.result | type) == "string" then (.result | try fromjson catch null) else null end) as $o
        | if ($o | ok_result) then $o else null end' 2>/dev/null) || r=null
  [[ -n "$r" ]] || r=null
  if [[ "$r" == null ]]; then
    st_update '.sessions = ((.sessions | if type == "array" then . else [] end) + [{n: ($n | tonumber), ended: $at, outcome: "none"}])' --arg n "$n"
    return 0
  fi
  sum=$(jq -r .summary <<<"$r" | hw_note_clean)
  [[ -f "$HW_DIR/stop" ]] && stop=1
  why=$(jq -r --argjson r "$r" --arg stop "$stop" '
    ([.tasks[] | select(.status == "done") | "\(.slug)/\(.id)"]) as $done | . as $f
    | ([.tasks[] | select(.status == "done" or .status == "parked") | "\(.slug)/\(.id)"]) as $closed
    | (if .stop_reason or $stop != "" then false
       else any(.specs[] | select(.finished | not); . as $s | any($f.tasks[]; .slug == $s.slug
         and (.status == "running" or (.status == "pending" and all(.deps[]?; . as $d | "\($s.slug)/\($d)" | IN($done[])))))) end) as $ready
    | [(if $r.outcome == "stop-said" and $ready then "a task was ready" else empty end),
       ($r.tasks | map(select(IN($closed[]) | not)) | if length > 0 then "not done or parked: \(join(", "))" else empty end)]
    | join("; ")' "$RUN_JSON" 2>/dev/null) || why=""
  st_update '.sessions = ((.sessions | if type == "array" then . else [] end)
    + [{n: ($n | tonumber), ended: $at, outcome: $r.outcome, summary: ($s | .[:500]), tasks: $r.tasks, differs: (if $w == "" then null else $w end)}])' \
    --arg n "$n" --argjson r "$r" --arg s "$sum" --arg w "$why"
}
# The lead works on the ship branch in the main checkout. Leave the user where they started, on the base, unless
# something is uncommitted there: the ship branch is the review, and nothing on it is lost by switching away.
hw_restore_checkout() {  # prints one JSON object a repo: {repo, from, to} or {repo, from, kept}
  local r cur onto ships lab
  ships=$(st -r '[.specs[].ship] | join("\n")')
  while IFS= read -r r; do
    cur=$(git -C "$r" symbolic-ref --short -q HEAD) || continue
    grep -qxF -- "$cur" <<<"$ships" || continue
    if kc_multi; then onto=$(hw_base_of "$r"); lab=$(kc_repo_name "$r" "$MAIN"); else onto=$(st -r .base); lab=.; fi
    if ! git -C "$r" diff --quiet 2>/dev/null || ! git -C "$r" diff --cached --quiet 2>/dev/null; then
      jq -cn --arg r "$lab" --arg f "$cur" '{repo: $r, from: $f, kept: "uncommitted changes"}'
    elif git -C "$r" switch -q "$onto" 2>/dev/null; then
      jq -cn --arg r "$lab" --arg f "$cur" --arg t "$onto" '{repo: $r, from: $f, to: $t}'
    else
      jq -cn --arg r "$lab" --arg f "$cur" '{repo: $r, from: $f, kept: "git switch refused"}'
    fi
  done < <(hw_repos)
}
hw_finalize() {
  local base_now moved=false refs=false pushes=0 checkout
  hw_sane_numbers  # the report below evaluates some of these
  checkout=$(hw_restore_checkout | jq -cs .)
  base_now=$(hw_base_shas || true)
  [[ "$base_now" == "$(st -r '.base_sha // ""')" ]] || moved=true
  [[ "$(hw_refs_hash)" == "$(st -r '.refs_sha // ""')" ]] || refs=true
  pushes=$(awk -F'\t' '$2 == "allow" && $4 ~ /(^|[[:space:]])push([[:space:]]|$)/' "$HW_DIR/gate.log" 2>/dev/null | wc -l)
  if [[ -f "$HW_DIR/stop" && "$(st -r '.stop_reason // ""')" == "" ]]; then
    local sw; sw=$(cat "$HW_DIR/stop" 2>/dev/null); [[ -n "$sw" ]] || sw=stopped
    if hw_stop_reason_ok "$sw"; then st_update '.stop_reason = $r' --arg r "$sw"
    else st_update '.stop_reason = "other" | note("the stop file held an unknown reason; read as other")'; fi
  fi
  st_update '.stop_reason = (.stop_reason // "lead-stalled") | .finished_at = $at | .segment_started = null
    | .safety = {base_moved: ($m == "true"), remote_refs_moved: ($f == "true"), pushes_approved: ($p | tonumber), checkout: $co}
    | note("finished, stopped: \(.stop_reason)")' --arg m "$moved" --arg f "$refs" --arg p "$pushes" --argjson co "$checkout"
  rm -f "$HW_DIR/stop" "$HW_DIR/stop.grace"
  hw_heartbeat "stopped: $(st -r .stop_reason)"   # before the report, so the report counts it
  hw_write_report
  rm -f "$HW_DIR/pid" "$HW_DIR/alive"
  say "hawthorne: run $RUN finished, stopped: $(st -r .stop_reason). $(hw_counts)."
  say "report: ${HW_DIR#"$MAIN"/}/report-$RUN.md"
}
hw_supervise() {
  hw_run "${1:-}"
  cd "$MAIN" || die "can't enter $MAIN"
  local v; while IFS= read -r v; do unset "$v"; done < <(hw_weakened_vars)
  unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT
  echo $$ > "$HW_DIR/pid"; hw_touch_alive
  HW_TERM=0; trap 'HW_TERM=1' TERM INT HUP
  hw_sane_numbers
  HB_EVERY=$(hw_int .heartbeat_seconds); HB_LAST=$(hw_now)
  local stalls=0 before prompt action n
  while :; do
    hw_sane_numbers
    before=$(hw_progress)
    if (( $(hw_int .restarts) > 0 )); then prompt="/hawthorne resume $RUN"; else prompt="/hawthorne run $RUN"; fi
    hw_segment "$prompt"
    (( HW_TERM )) && break
    [[ "$(st -r '.stop_reason // ""')" != "" || -f "$HW_DIR/stop" ]] && break
    action=$(cmd_next "$RUN" | jq -r .action)
    [[ "$action" == stop ]] && break
    # Read from the run file, not from `action`: the session has ended, so next sees no segment and never says checkpoint (D-4 A).
    n=$(st -r "$HW_CHECKPOINT_JQ"'if hw_due then hw_since else empty end')
    if [[ -n "$n" ]]; then
      stalls=0
      st_update '.restarts += 1 | note("checkpoint after \($n) tasks; starting a fresh session")' --arg n "$n"
      sleep "${HAWTHORNE_TICK:-5}"
      continue
    fi
    # The lead ended its turn with work left. Start a fresh one, unless that keeps achieving nothing.
    if [[ "$before" == "$(hw_progress)" ]]; then stalls=$((stalls + 1)); else stalls=0; fi
    if (( stalls >= 3 )); then
      st_update '.stop_reason = "lead-stalled" | note("three lead sessions in a row made no progress")'
      break
    fi
    st_update '.restarts += 1 | note("lead ended with work left; starting a fresh one")'
    sleep "${HAWTHORNE_TICK:-5}"
  done
  hw_finalize
}

#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq programs and literal test text
# core-0-9-0-metrics, review fix round r1: the eleven findings of the S5 review, one or more cases each, every refusal
# with its nearest passing neighbour. Runs bin/kit-metrics and bin/kit-status by path on scratch repos the web mock has
# enabled, with synthetic data built here. Finding 5 and the unreadable-transcript case of finding 9 need a file the
# user can't read, so they print a note and skip when the test runs as root. KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW METRICS_FILE KIT_METRICS_TRANSCRIPTS
unset CORE_HOME KIT_ADAPTER WORKSPACE_MODE WORKSPACE_REPOS BRANCH_PREFIX GIT_DIR GIT_WORK_TREE KIT_STATUS_NOW MOAB_NOW
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
mkdir -p "$HOME" "$WORK/kit"
cp -R "$CORE/tests/mocks/web/kit/." "$WORK/kit/"
export KIT_ADAPTER="$WORK/kit/adapter.conf"
export KIT_METRICS_TRANSCRIPTS="$WORK/tr"
ROOT=0; [[ "$(id -u)" == 0 ]] && ROOT=1
HDR="date,spec,branch,commits,files,added,removed,change_level,review_findings_confirmed,review_minutes,escaped_defects"
RID=20261101T100000Z

web_repo() {  # web_repo <dir>: a repo the web mock has enabled
  new_git "$1"; mkdir -p "$1/.kit"; : > "$1/.kit/mock.conf"
  git -C "$1" add -A; git -C "$1" commit -qm enable
}
mkrepo() {  # mkrepo <name>: R is a fresh repo, transcripts root emptied
  R="$WORK/$1"; rm -rf "$R" "$WORK/tr"; mkdir -p "$WORK/tr"
  web_repo "$R"; mkdir -p "$R/.agent/hawthorne" "$R/docs/specs/demo"
}
runfile() {  # runfile <id> <created> <tasks json>
  jq -n --arg id "$1" --arg c "$2" --argjson t "$3" \
    '{id: $id, created: $c, campaign: null, spent_usd: 10, used_seconds: 7200, tasks: $t}' > "$R/.agent/hawthorne/run-$1.json"
}
donetask() {  # donetask <size> <minutes>
  jq -nc --arg s "$1" --argjson m "$2" '{id: "T", size: $s, status: "done", attempts: 0, parked: null,
    started: "2026-11-01T10:00:00Z", finished: (("2026-11-01T10:00:00Z" | fromdateiso8601) + $m * 60 | todate)}'
}
rep() {  # rep <args...>: kit-metrics report in $R
  ( cd "$R" && bash "$CORE/bin/kit-metrics" report "$@" ) > "$WORK/o" 2> "$WORK/e"; rc=$?
  out="exit $rc"$'\n'"$(cat "$WORK/o")"$'\n'"stderr: $(cat "$WORK/e")"
}
est() {  # est <args...>: kit-status estimate demo in $R
  ( cd "$R" && bash "$CORE/bin/kit-status" estimate demo "$@" ) > "$WORK/o" 2> "$WORK/e"; rc=$?
  out="exit $rc"$'\n'"$(cat "$WORK/o")"$'\n'"stderr: $(cat "$WORK/e")"
}
tasks_md() { printf '# demo tasks\n\n- [ ] T1 a\n- [ ] T2 b\n- [ ] T3 c\n- [ ] T4 d\n' > "$R/docs/specs/demo/tasks.md"; }
stdout() { cat "$WORK/o"; }
transcript() {  # transcript <file name> <session id>
  local enc d; enc=$(cd "$R" && pwd -P); enc=${enc//[^A-Za-z0-9]/-}; d="$KIT_METRICS_TRANSCRIPTS/$enc"; mkdir -p "$d"
  printf '%s\n' '{"type":"cost-state","sessionId":"'"$2"'","startTime":1793527200000,"totalCostUSD":2,"modelUsage":{"model-large-1":{"inputTokens":1,"outputTokens":1,"cacheReadInputTokens":0,"cacheCreationInputTokens":0,"costUSD":2}}}' > "$d/$1"
  TFILE="$d/$1"
}

# --- 1: a malformed rate_limit_info or a short METRICS_FILE is skipped, never fatal ---------------------------------
mkrepo f1
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
printf '%s\n' '{"type":"rate_limit_event","rate_limit_info":"x"}' > "$R/.agent/hawthorne/stream-$RID.jsonl"
rep
code "1: a string rate_limit_info doesn't abort the report" "$rc" 0
has "1: the run is still read" "2026-11-01"
printf '%s\n' '{"type":"rate_limit_event","rate_limit_info":{}}' > "$R/.agent/hawthorne/stream-$RID.jsonl"
rep
code "1 neighbour: rate_limit_info {} reads fine" "$rc" 0
mkdir -p "$R/.agent"
printf 'date,spec,branch\n2026-11-01,demo,ship/demo\n' > "$R/.agent/metrics.csv"
rep
code "1: a 3-column METRICS_FILE is counted and named, not fatal (exit 3)" "$rc" 3
has "1: the run is still read" "2026-11-01"
has "1: metrics named under Unreadable" "metrics +\| +1 +\| +not recognised"
printf '%s\n2026-11-01,demo,ship/demo,1,1,1,1,low,2,,\n' "$HDR" > "$R/.agent/metrics.csv"
rep
code "1 neighbour: the 11-field header and row read fine" "$rc" 0
printf 'a,b,c,d,e,f,g,h,i,j,k\n2026-11-01,demo,ship/demo,1,1,1,1,low,2,,\n' > "$R/.agent/metrics.csv"
rep
code "1: eleven columns under unknown names are bad too (exit 3)" "$rc" 3

# --- 2: size and parked kind are normalised ------------------------------------------------------------------------
mkrepo f2; tasks_md
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60 | jq -c '.size = null')]"
est
code "2: a done task with a null size doesn't abort the estimate" "$rc" 0
has "2: the estimate still prints" "tasks left: 4"
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60 | jq -c '.size = 7')]"
est
code "2: a numeric size doesn't abort the estimate" "$rc" 0
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
est
code "2 neighbour: size M" "$rc" 0
rep
code "2: report on a numeric-size file" "$rc" 0
parked() { jq -nc --argjson k "$1" '{id: "T", size: "M", status: "parked", attempts: 0, parked: {kind: $k}, started: null, finished: null}'; }
runfile "$RID" 2026-11-01T10:00:00Z "[$(parked '{"x":1}')]"
rep
code "2: an object parked.kind doesn't abort the report" "$rc" 0
runfile "$RID" 2026-11-01T10:00:00Z "[$(parked '"a|b"')]"
rep
code "2: a parked.kind with a pipe reports" "$rc" 0
hasnt "2: no raw kind in the table" 'a[|]b'
has "2: the kind shows as ?" '\? 100%'
runfile "$RID" 2026-11-01T10:00:00Z "[$(parked '"scope-creep"')]"
rep
has "2 neighbour: a clean kind is kept" 'scope-creep 100%'
rep --json
eq "2: --json parked_pct for the clean kind" "$(jq -c '.sizes[] | select(.size == "M") | .parked_pct' < "$WORK/o")" '{"scope-creep":100}'

# --- 3: no usable minutes never divides by zero ---------------------------------------------------------------------
mkrepo f3; tasks_md
nt=$(donetask M 60 | jq -c '.started = null | .finished = null')
runfile 20261101T100000Z 2026-11-01T10:00:00Z "[$nt,$nt]"
runfile 20261102T100000Z 2026-11-02T10:00:00Z "[$nt,$nt]"
runfile 20261103T100000Z 2026-11-03T10:00:00Z "[$nt]"
est
code "3: five untimed done tasks over three runs exit 0" "$rc" 0
has "3: time says too little history" "too little history for time"
hasnt "3: no divide error" "cannot be divided"
has "3: cost is still estimated" '\$'
est --json
eq "3: --json too_little_time_history" "$(jq -r '.too_little_time_history' < "$WORK/o")" true
eq "3: --json hawthorne minutes null" "$(jq -c '.modes.hawthorne.minutes' < "$WORK/o")" null
t1=$(donetask M 60)
runfile 20261101T100000Z 2026-11-01T10:00:00Z "[$t1,$t1]"
runfile 20261102T100000Z 2026-11-02T10:00:00Z "[$t1,$t1]"
runfile 20261103T100000Z 2026-11-03T10:00:00Z "[$t1]"
est
code "3 neighbour: timed history estimates" "$rc" 0
hasnt "3 neighbour: no time-history refusal" "too little history for time"
has "3 neighbour: the table prints" '\| Hawthorne \|'

# --- 4: streams with nothing readable are named ---------------------------------------------------------------------
mkrepo f4
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
printf '%s\n' '{"type":"result","session_id":"sess-a1","total_cost_usd":1.5,"usage":{"input_tokens":10}}' > "$R/.agent/hawthorne/stream-$RID.jsonl"
rep
code "4: streams with no readable result and no utilization exit 3" "$rc" 3
has "4: streams named" "streams +\| +1 +\| +not recognised"
printf '%s\n' '{"type":"result","session_id":"sess-a1","total_cost_usd":1.5,"usage":{"input_tokens":10}}' \
  '{"type":"rate_limit_event","rate_limit_info":{"unifiedWindows":{"seven_day":{"utilization":0.2}}}}' > "$R/.agent/hawthorne/stream-$RID.jsonl"
rep
code "4 neighbour: a readable utilization value keeps streams recognised" "$rc" 0

# --- 5: one reader's failure keeps the others' records ---------------------------------------------------------------
mkrepo f5
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
mkdir -p "$R/.agent"; printf '%s\n' "$HDR" > "$R/.agent/metrics.csv"
rep
has "5 neighbour: a readable METRICS_FILE shows the run" "2026-11-01"
if (( ROOT )); then
  echo "note: running as root, skipping the unreadable METRICS_FILE case (finding 5)"
else
  chmod 000 "$R/.agent/metrics.csv"
  rep
  chmod 644 "$R/.agent/metrics.csv"
  has "5: the run survives an unreadable METRICS_FILE" "2026-11-01"
  has "5: the unreadable METRICS_FILE is counted under metrics" "metrics +\| +1 +\|"
fi

# --- 6: de-duplication uses every result event's session id, never printed -------------------------------------------
mkrepo f6
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
printf '%s\n' '{"type":"result","session_id":"sess-r1","total_cost_usd":7}' > "$R/.agent/hawthorne/stream-$RID.jsonl"
transcript s1.jsonl sess-r1
rep --json
eq "6: a session with an unreadable result event isn't attended" "$(jq -c '.attended' < "$WORK/o")" '[]'
hasnt "6: the session id never reaches the output" "sess-r1"
transcript s1.jsonl sess-other
rep --json
eq "6 neighbour: another session is attended" "$(jq -c '.attended | length' < "$WORK/o")" 1

# --- 7: the plan-only path uses the Task index's tasks.md column -----------------------------------------------------
mkrepo f7
printf '# demo plan\n\n## Task index\n\n| id | size | deps | milestones | goal | tasks.md |\n|---|---|---|---|---|---|\n| T1 | L | - | - | a | 1.1, 1.2 |\n| T2 | S | - | - | b | 2.1 |\n' > "$R/docs/specs/demo/plan.md"
printf '# demo tasks\n\n- [x] 1.1 first half\n- [x] 1.2 second half\n- [ ] 2.1 other\n' > "$R/docs/specs/demo/tasks.md"
est --json
eq "7: T1 (both boxes ticked) is done: one task left" "$(jq -c '.tasks_left | [.count, .sizes.S, .sizes.L]' < "$WORK/o")" '[1,1,0]'
printf '# demo tasks\n\n- [x] 1.1 first half\n- [ ] 1.2 second half\n- [ ] 2.1 other\n' > "$R/docs/specs/demo/tasks.md"
est --json
eq "7 neighbour: one box unticked leaves both tasks" "$(jq -c '.tasks_left | [.count, .sizes.S, .sizes.L]' < "$WORK/o")" '[2,1,1]'

# --- 8: --json with nothing left is one object ------------------------------------------------------------------------
mkrepo f8
printf '# demo tasks\n\n- [x] T1 first\n' > "$R/docs/specs/demo/tasks.md"
est --json
eq "8: one JSON object with nothing_left" "$(jq -sc 'length == 1 and (.[0] | .nothing_left == true and .tasks_left.count == 0)' < "$WORK/o")" true
est
has "8: markdown keeps the line" "nothing left to estimate"
printf '# demo tasks\n\n- [ ] T1 first\n' > "$R/docs/specs/demo/tasks.md"
est --json
eq "8 neighbour: a task left has no nothing_left" "$(jq -c '.nothing_left // false' < "$WORK/o")" false

# --- 9: an empty run file and an unreadable transcript are counted ----------------------------------------------------
mkrepo f9
: > "$R/.agent/hawthorne/run-$RID.json"
rep
code "9: an empty run file exits 3" "$rc" 3
has "9: runs named under Unreadable" "runs +\| +1 +\| +not recognised"
printf 'not json\n' > "$R/.agent/hawthorne/run-$RID.json"
rep
code "9 neighbour: a non-JSON run file exits 3" "$rc" 3
mkrepo f9b
transcript s1.jsonl sess-a1
rep --json
eq "9 neighbour: a readable transcript is attended" "$(jq -c '.attended | length' < "$WORK/o")" 1
printf '%s\n' '{"type":"user"}' > "$TFILE"
rep --json
code "9 neighbour: a transcript with no cost-state line counts nothing" "$rc" 0
eq "9 neighbour: skipped transcripts 0" "$(jq -c '.unreadable.skipped.transcripts' < "$WORK/o")" 0
if (( ROOT )); then
  echo "note: running as root, skipping the unreadable transcript case (finding 9)"
else
  transcript s1.jsonl sess-a1
  chmod 000 "$TFILE"
  rep --json
  chmod 644 "$TFILE"
  eq "9: an unreadable transcript is skipped and counted" "$(jq -c '[.unreadable.skipped.transcripts, .unreadable.unrecognised]' < "$WORK/o")" '[1,["transcripts"]]'
fi

# --- 10: a big tasks.md is fed on stdin -------------------------------------------------------------------------------
mkrepo f10
printf '# demo plan\n\n## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | M | - | - | a |\n' > "$R/docs/specs/demo/plan.md"
pad=$(printf 'x%.0s' $(seq 1 200))
{ printf '# demo tasks\n\n- [ ] T1 a\n'; for i in $(seq 1 800); do printf -- '- [ ] note-%s %s\n' "$i" "$pad"; done; } > "$R/docs/specs/demo/tasks.md"
est
code "10: a 170 KB tasks.md estimates" "$rc" 0
has "10: one task left" "tasks left: 1 "
printf '# demo tasks\n\n- [ ] T1 a\n' > "$R/docs/specs/demo/tasks.md"
est
code "10 neighbour: a small tasks.md" "$rc" 0

finish

#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq programs and literal test text
# core-0-9-0-metrics, review fix round r2 (findings A to E of the S5 re-review). C: the 20 exit-code checks that
# tests/test-metrics-review-r1-0-9-0.sh wrote as `code "<name>" "$rc" <want>`, which tests/lib.sh reads as `code <name> <want>`
# and so compared $rc with itself; here each is written the right way, right after the command whose $rc it reads. A to E:
# one or more cases each, every refusal with its nearest passing neighbour. Runs bin/kit-metrics and bin/kit-status by path
# on scratch repos the web mock has enabled, with synthetic data built here. Cases that need a file the user can't read print
# a note and skip when the test runs as root. KEEP=1 keeps $WORK.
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
# A result event the report reads: a session id, a cost and one well-formed model.
GOOD='{"type":"result","session_id":"sess-a1","total_cost_usd":1,"modelUsage":{"model-large-1":{"inputTokens":1,"outputTokens":1,"cacheReadInputTokens":0,"cacheCreationInputTokens":0,"costUSD":1}}}'

web_repo() {  # web_repo <dir>: a repo the web mock has enabled
  new_git "$1"; mkdir -p "$1/.kit"; : > "$1/.kit/mock.conf"
  git -C "$1" add -A; git -C "$1" commit -qm enable
}
mkrepo() {  # mkrepo <name>: R is a fresh repo, transcripts root emptied
  R="$WORK/$1"; rm -rf "$R" "$WORK/tr"; mkdir -p "$WORK/tr"
  web_repo "$R"; mkdir -p "$R/.agent/hawthorne" "$R/docs/specs/demo"
}
runfile() {  # runfile <id> <created> <tasks json> [used_seconds]
  jq -n --arg id "$1" --arg c "$2" --argjson t "$3" --argjson s "${4:-7200}" \
    '{id: $id, created: $c, campaign: null, spent_usd: 10, used_seconds: $s, tasks: $t}' > "$R/.agent/hawthorne/run-$1.json"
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
stream() { printf '%s\n' "$@" > "$R/.agent/hawthorne/stream-$RID.jsonl"; }
transcript() {  # transcript <file name> <session id>
  local enc d; enc=$(cd "$R" && pwd -P); enc=${enc//[^A-Za-z0-9]/-}; d="$KIT_METRICS_TRANSCRIPTS/$enc"; mkdir -p "$d"
  printf '%s\n' '{"type":"cost-state","sessionId":"'"$2"'","startTime":1793527200000,"totalCostUSD":2,"modelUsage":{"model-large-1":{"inputTokens":1,"outputTokens":1,"cacheReadInputTokens":0,"cacheCreationInputTokens":0,"costUSD":2}}}' > "$d/$1"
  TFILE="$d/$1"
}
parked() { jq -nc --argjson k "$1" '{id: "T", size: "M", status: "parked", attempts: 0, parked: {kind: $k}, started: null, finished: null}'; }

# === C: the exit codes r1 meant to check =================================================================================
# 1: a malformed rate_limit_info or a short METRICS_FILE is skipped, never fatal.
mkrepo c1
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
stream '{"type":"rate_limit_event","rate_limit_info":"x"}'
rep
# The only stream has nothing readable, so R4 gives exit 3 (r1 wanted 0).
code "C1: a string rate_limit_info doesn't abort the report; the unreadable stream is named (exit 3)" 3
has "C1: the run is still read" "2026-11-01"
stream "$GOOD" '{"type":"rate_limit_event","rate_limit_info":{}}'
rep
# r1's fixture had no readable result event (so exit 3); this one does, so the neighbour really reads fine.
code "C1 neighbour: rate_limit_info {} beside a readable result reads fine" 0
mkdir -p "$R/.agent"
printf 'date,spec,branch\n2026-11-01,demo,ship/demo\n' > "$R/.agent/metrics.csv"
rep
code "C1: a 3-column METRICS_FILE is counted and named, not fatal (exit 3)" 3
printf '%s\n2026-11-01,demo,ship/demo,1,1,1,1,low,2,,\n' "$HDR" > "$R/.agent/metrics.csv"
rep
code "C1 neighbour: the 11-field header and row read fine" 0
printf 'a,b,c,d,e,f,g,h,i,j,k\n2026-11-01,demo,ship/demo,1,1,1,1,low,2,,\n' > "$R/.agent/metrics.csv"
rep
code "C1: eleven columns under unknown names are bad too (exit 3)" 3

# 2: size and parked kind are normalised.
mkrepo c2; tasks_md
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60 | jq -c '.size = null')]"
est
code "C2: a done task with a null size doesn't abort the estimate" 0
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60 | jq -c '.size = 7')]"
est
code "C2: a numeric size doesn't abort the estimate" 0
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
est
code "C2 neighbour: size M" 0
rep
code "C2: report on a clean file" 0
runfile "$RID" 2026-11-01T10:00:00Z "[$(parked '{"x":1}')]"
rep
code "C2: an object parked.kind doesn't abort the report" 0
runfile "$RID" 2026-11-01T10:00:00Z "[$(parked '"a|b"')]"
rep
code "C2: a parked.kind with a pipe reports" 0

# 3: no usable minutes never divides by zero.
mkrepo c3; tasks_md
nt=$(donetask M 60 | jq -c '.started = null | .finished = null')
runfile 20261101T100000Z 2026-11-01T10:00:00Z "[$nt,$nt]"
runfile 20261102T100000Z 2026-11-02T10:00:00Z "[$nt,$nt]"
runfile 20261103T100000Z 2026-11-03T10:00:00Z "[$nt]"
est
code "C3: five untimed done tasks over three runs exit 0" 0
t1=$(donetask M 60)
runfile 20261101T100000Z 2026-11-01T10:00:00Z "[$t1,$t1]"
runfile 20261102T100000Z 2026-11-02T10:00:00Z "[$t1,$t1]"
runfile 20261103T100000Z 2026-11-03T10:00:00Z "[$t1]"
est
code "C3 neighbour: timed history estimates" 0

# 4: streams with nothing readable are named.
mkrepo c4
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
stream '{"type":"result","session_id":"sess-a1","total_cost_usd":1.5,"usage":{"input_tokens":10}}'
rep
code "C4: streams with no readable result and no utilization exit 3" 3
stream '{"type":"result","session_id":"sess-a1","total_cost_usd":1.5,"usage":{"input_tokens":10}}' \
  '{"type":"rate_limit_event","rate_limit_info":{"unifiedWindows":{"seven_day":{"utilization":0.2}}}}'
rep
code "C4 neighbour: a readable utilization value keeps streams recognised" 0

# 9: an empty run file and a transcript with no cost-state line.
mkrepo c9
: > "$R/.agent/hawthorne/run-$RID.json"
rep
code "C9: an empty run file exits 3" 3
printf 'not json\n' > "$R/.agent/hawthorne/run-$RID.json"
rep
code "C9 neighbour: a non-JSON run file exits 3" 3
mkrepo c9b
transcript s1.jsonl sess-a1
printf '%s\n' '{"type":"user"}' > "$TFILE"
rep --json
code "C9 neighbour: a transcript with no cost-state line counts nothing" 0

# 10: a big tasks.md is fed on stdin.
mkrepo c10
printf '# demo plan\n\n## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | M | - | - | a |\n' > "$R/docs/specs/demo/plan.md"
pad=$(printf 'x%.0s' $(seq 1 200))
{ printf '# demo tasks\n\n- [ ] T1 a\n'; for i in $(seq 1 800); do printf -- '- [ ] note-%s %s\n' "$i" "$pad"; done; } > "$R/docs/specs/demo/tasks.md"
est
code "C10: a 170 KB tasks.md estimates" 0
printf '# demo tasks\n\n- [ ] T1 a\n' > "$R/docs/specs/demo/tasks.md"
est
code "C10 neighbour: a small tasks.md" 0

# === A: a run session that never wrote a result event is still the run's (R5) ===========================================
mkrepo repo-a
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
stream '{"type":"system","subtype":"init","session_id":"sess-r1"}' '{"type":"assistant","session_id":"sess-r1"}'
transcript s1.jsonl sess-r1
rep --json
eq "A: a session seen only on init and assistant lines isn't attended" "$(jq -c '.attended' < "$WORK/o")" '[]'
hasnt "A: the session id never reaches the output" "sess-r1"
transcript s1.jsonl sess-other
rep --json
eq "A neighbour: a session the stream never names is attended" "$(jq -c '.attended | length' < "$WORK/o")" 1
stream '{"type":"system","subtype":"init","session_id":7}' '{"type":"assistant","session_id":"sess-x"}'
transcript s1.jsonl sess-r1
rep --json
eq "A neighbour: a non-string session_id names no session" "$(jq -c '.attended | length' < "$WORK/o")" 1

# === B: what the release notes say is counted =============================================================================
# B1: a rate_limit_event whose info isn't an object, or whose seven-day utilization is present but not a number in [0, 1].
mkrepo b1
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
rl() { jq -nc --argjson i "$1" '{type: "rate_limit_event", rate_limit_info: $i}'; }
skipped_streams() { jq -c '.unreadable.skipped.streams' < "$WORK/o"; }
stream "$GOOD" "$(rl '"x"')"
rep --json
eq "B1: a string rate_limit_info beside a readable result is counted" "$(skipped_streams)" 1
code "B1: and the report still exits 0" 0
stream "$GOOD" "$(rl '{"unifiedWindows":{"seven_day":{"utilization":"high"}}}')"
rep --json
eq "B1: a string utilization is counted" "$(skipped_streams)" 1
stream "$GOOD" "$(rl '{"unifiedWindows":{"seven_day":{"utilization":1.5}}}')"
rep --json
eq "B1: a utilization above 1 is counted" "$(skipped_streams)" 1
stream "$GOOD" "$(rl '{"unifiedWindows":{"seven_day":{"utilization":-0.1}}}')"
rep --json
eq "B1: a negative utilization is counted" "$(skipped_streams)" 1
stream "$GOOD" "$(rl '{"unifiedWindows":{"five_hour":{"utilization":0.1}}}')"
rep --json
eq "B1 neighbour: an event with only a five-hour window isn't counted" "$(skipped_streams)" 0
stream "$GOOD" "$(rl '{}')"
rep --json
eq "B1 neighbour: an empty rate_limit_info isn't counted" "$(skipped_streams)" 0
stream "$GOOD" "$(rl '{"unifiedWindows":{"seven_day":{"utilization":0.5}}}')"
rep --json
eq "B1 neighbour: a utilization of 0.5 isn't counted" "$(skipped_streams)" 0

# B2: a stream file that can't be read is one bad stream record.
mkrepo b2
runfile 20261101T100000Z 2026-11-01T10:00:00Z "[$(donetask M 60)]"
runfile 20261102T100000Z 2026-11-02T10:00:00Z "[$(donetask M 60)]"
printf '%s\n' "$GOOD" > "$R/.agent/hawthorne/stream-20261101T100000Z.jsonl"
printf '%s\n' "$GOOD" > "$R/.agent/hawthorne/stream-20261102T100000Z.jsonl"
rep --json
eq "B2 neighbour: two readable streams count nothing" "$(skipped_streams)" 0
if (( ROOT )); then
  echo "note: running as root, skipping the unreadable stream case (B2)"
else
  chmod 000 "$R/.agent/hawthorne/stream-20261102T100000Z.jsonl"
  rep --json
  chmod 644 "$R/.agent/hawthorne/stream-20261102T100000Z.jsonl"
  eq "B2: an unreadable stream beside a readable one is counted" "$(skipped_streams)" 1
  code "B2: and the report still exits 0" 0
fi

# B3: a METRICS_FILE with the wrong header and no data row is one bad record.
mkrepo b3
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
mkdir -p "$R/.agent"
printf 'not,the,header\n' > "$R/.agent/metrics.csv"
rep --json
eq "B3: a wrong header and no row counts one bad metrics record" "$(jq -c '.unreadable.skipped.metrics' < "$WORK/o")" 1
code "B3: named as not recognised (exit 3)" 3
printf '%s\n' "$HDR" > "$R/.agent/metrics.csv"
rep --json
eq "B3 neighbour: the right header and no row counts nothing" "$(jq -c '.unreadable.skipped.metrics' < "$WORK/o")" 0
code "B3 neighbour: exit 0" 0

# === D: text-kept patterns refuse a trailing newline ===================================================================
mkrepo repo-d
dj() {  # dj <campaign name> <parked kind> <model id>, all as JSON strings: one run, one stream, report --json
  jq -n --argjson c "$1" --argjson k "$2" '{id: "x", created: "2026-11-01T10:00:00Z", campaign: {name: $c, stage: "S1"},
    spent_usd: 10, used_seconds: 7200, tasks: [{id: "T", size: "M", status: "parked", attempts: 0, parked: {kind: $k}, started: null, finished: null}]}' \
    > "$R/.agent/hawthorne/run-$RID.json"
  jq -nc --argjson m "$3" '{type: "result", session_id: "s1", total_cost_usd: 1,
    modelUsage: {($m): {inputTokens: 1, outputTokens: 1, cacheReadInputTokens: 0, cacheCreationInputTokens: 0, costUSD: 1}}}' > "$R/.agent/hawthorne/stream-$RID.jsonl"
  rep --json
}
dj '"camp"' '"scope-creep"' '"model-x"'
eq "D neighbour: a plain campaign name is kept" "$(jq -c '.runs.rows[0].campaign' < "$WORK/o")" '"camp"'
eq "D neighbour: a plain parked kind is kept" "$(jq -c '.sizes[] | select(.size == "M") | .parked_pct | keys' < "$WORK/o")" '["scope-creep"]'
eq "D neighbour: a plain model id is kept" "$(jq -c '.models[0].model' < "$WORK/o")" '"model-x"'
dj '"camp\n"' '"scope-creep\n"' '"model-x\n"'
eq "D: a trailing newline in a campaign name shows as ?" "$(jq -c '.runs.rows[0].campaign' < "$WORK/o")" '"?"'
eq "D: a trailing newline in a parked kind shows as ?" "$(jq -c '.sizes[] | select(.size == "M") | .parked_pct | keys' < "$WORK/o")" '["?"]'
eq "D: a trailing newline in a model id shows as other" "$(jq -c '.models[0].model' < "$WORK/o")" '"other"'
dj '"ca\nmp"' '"scope\ncreep"' '"model\nx"'
eq "D: a middle newline in a campaign name shows as ?" "$(jq -c '.runs.rows[0].campaign' < "$WORK/o")" '"?"'
eq "D: a middle newline in a parked kind shows as ?" "$(jq -c '.sizes[] | select(.size == "M") | .parked_pct | keys' < "$WORK/o")" '["?"]'
eq "D: a middle newline in a model id shows as other" "$(jq -c '.models[0].model' < "$WORK/o")" '"other"'
dj '"camp\n"' '"scope-creep\n"' '"model-x\n"'
rep
code "D: the markdown report with trailing newlines exits 0" 0
eq "D: no table row is cut short (every | row ends in |)" "$(grep -c '^|.*[^|]$' "$WORK/o")" 0

# === E: the time-history reason covers both causes =====================================================================
mkrepo repo-e; tasks_md
t1=$(donetask M 60)
runfile 20261101T100000Z 2026-11-01T10:00:00Z "[$t1,$t1]" 0
runfile 20261102T100000Z 2026-11-02T10:00:00Z "[$t1,$t1]" 0
runfile 20261103T100000Z 2026-11-03T10:00:00Z "[$t1]" 0
est
code "E: timed tasks over runs with no recorded night length exit 0" 0
has "E: it says too little history for time" "too little history for time"
has "E: the reason names the missing night length" "a recorded night length"
hasnt "E: the old, false reason is gone" "no finished task has start and finish times"
est --json
eq "E: --json too_little_time_history" "$(jq -r '.too_little_time_history' < "$WORK/o")" true
runfile 20261101T100000Z 2026-11-01T10:00:00Z "[$t1,$t1]"
runfile 20261102T100000Z 2026-11-02T10:00:00Z "[$t1,$t1]"
runfile 20261103T100000Z 2026-11-03T10:00:00Z "[$t1]"
est
hasnt "E neighbour: with night lengths the time-history refusal is gone" "too little history for time"
has "E neighbour: the table prints" '\| Hawthorne \|'

finish

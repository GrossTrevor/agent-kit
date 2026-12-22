#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq programs and literal test text
# core-0-9-0-metrics, review fix round r3 (findings G and H of the S5 re-review). G: the attended filter looks a
# transcript's session up in an object instead of scanning a list per transcript; these are correctness guards (they pass
# on the list version too), the speed-up is measured by the review's repro. H: the "too little history for time" reason says
# a positive total of timed minutes, because done tasks with equal start and finish times are timed but total 0. Runs
# bin/kit-metrics and bin/kit-status by path on scratch repos the web mock has enabled, with synthetic data built here.
# KEEP=1 keeps $WORK.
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
RID=20261101T100000Z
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
est() {  # est: kit-status estimate demo in $R
  ( cd "$R" && bash "$CORE/bin/kit-status" estimate demo ) > "$WORK/o" 2> "$WORK/e"; rc=$?
  out="exit $rc"$'\n'"$(cat "$WORK/o")"$'\n'"stderr: $(cat "$WORK/e")"
}
transcript() {  # transcript <file name> <session id>
  local enc d; enc=$(cd "$R" && pwd -P); enc=${enc//[^A-Za-z0-9]/-}; d="$KIT_METRICS_TRANSCRIPTS/$enc"; mkdir -p "$d"
  printf '%s\n' '{"type":"cost-state","sessionId":"'"$2"'","startTime":1793527200000,"totalCostUSD":2,"modelUsage":{"model-large-1":{"inputTokens":1,"outputTokens":1,"cacheReadInputTokens":0,"cacheCreationInputTokens":0,"costUSD":2}}}' > "$d/$1"
}

# === G: session lookup by object key ===================================================================================
mkrepo repo-g
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
printf '%s\n' '{"type":"assistant","session_id":"sess-only-assistant","message":{"content":"x"}}' "$GOOD" \
  > "$R/.agent/hawthorne/stream-$RID.jsonl"
transcript a.jsonl sess-only-assistant
transcript b.jsonl sess-a1
transcript c.jsonl att-unrelated
rep --json
code "G: the report exits 0" 0
eq "G: only the unrelated transcript is attended" "$(jq -c '[.attended[].sessions] | add' < "$WORK/o")" 1
eq "G: its cost is the unrelated transcript's" "$(jq -r '[.attended[].total_usd] | add'< "$WORK/o")" 2

# An empty session id on a stream line is a string, so it names a session like any other.
mkrepo repo-g2
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
printf '%s\n' '{"type":"assistant","session_id":"","message":{"content":"x"}}' "$GOOD" > "$R/.agent/hawthorne/stream-$RID.jsonl"
transcript att.jsonl att-1
rep --json
code "G empty id: the report exits 0" 0
eq "G empty id: an ordinary transcript is still attended" "$(jq -c '[.attended[].sessions] | add' < "$WORK/o")" 1
# Neighbour: a stream session id that is a name jq objects could mishandle excludes only its own transcript.
printf '%s\n' '{"type":"assistant","session_id":"__proto__","message":{"content":"x"}}' "$GOOD" > "$R/.agent/hawthorne/stream-$RID.jsonl"
transcript proto.jsonl __proto__
rep --json
eq "G __proto__: that transcript is excluded, the other stays" "$(jq -c '[.attended[].sessions] | add' < "$WORK/o")" 1

# === H: the time-history reason is true for zero-minute tasks ==========================================================
mkrepo repo-h
printf '# demo tasks\n\n- [ ] T1 a\n- [ ] T2 b\n- [ ] T3 c\n- [ ] T4 d\n' > "$R/docs/specs/demo/tasks.md"
t0=$(donetask M 0)
runfile 20261101T100000Z 2026-11-01T10:00:00Z "[$t0,$t0]"
runfile 20261102T100000Z 2026-11-02T10:00:00Z "[$t0,$t0]"
runfile 20261103T100000Z 2026-11-03T10:00:00Z "[$t0]"
est
code "H: zero-minute timed tasks exit 0" 0
has "H: the reason names a positive total of timed minutes" "too little history for time: no run has finished tasks with a positive total of timed minutes and a recorded night length; no time figure"
hasnt "H: the old wording is gone" "with start and finish times and a recorded"
t60=$(donetask M 60)
runfile 20261101T100000Z 2026-11-01T10:00:00Z "[$t60,$t60]"
runfile 20261102T100000Z 2026-11-02T10:00:00Z "[$t60,$t60]"
runfile 20261103T100000Z 2026-11-03T10:00:00Z "[$t60]"
est
hasnt "H neighbour: 60-minute tasks print no time refusal" "too little history for time"
has "H neighbour: the Hawthorne row prints a time range" '\| Hawthorne \| [0-9]'

finish

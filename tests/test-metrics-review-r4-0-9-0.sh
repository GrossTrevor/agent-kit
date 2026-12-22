#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq programs and literal test text
# core-0-9-0-metrics, review fix round r4 (finding L of the S5 re-review). design.md's failure modes say that when every
# run file is corrupt, `kit-status estimate` prints "too little history" and names the unrecognised source. Runs
# bin/kit-status by path on scratch repos the web mock has enabled, with synthetic data built here. KEEP=1 keeps $WORK.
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

web_repo() {  # web_repo <dir>: a repo the web mock has enabled
  new_git "$1"; mkdir -p "$1/.kit"; : > "$1/.kit/mock.conf"
  git -C "$1" add -A; git -C "$1" commit -qm enable
}
mkrepo() {  # mkrepo <name>: R is a fresh repo with a two-task spec, transcripts root emptied
  R="$WORK/$1"; rm -rf "$R" "$WORK/tr"; mkdir -p "$WORK/tr"
  web_repo "$R"; mkdir -p "$R/.agent/hawthorne" "$R/docs/specs/demo"
  printf '# demo tasks\n\n- [ ] T1 a\n- [ ] T2 b\n' > "$R/docs/specs/demo/tasks.md"
}
runfile() {  # runfile <id> <created> <tasks json>
  jq -n --arg id "$1" --arg c "$2" --argjson t "$3" \
    '{id: $id, created: $c, campaign: null, spent_usd: 10, used_seconds: 7200, tasks: $t}' > "$R/.agent/hawthorne/run-$1.json"
}
donetask() {  # donetask <size> <minutes>
  jq -nc --arg s "$1" --argjson m "$2" '{id: "T", size: $s, status: "done", attempts: 0, parked: null,
    started: "2026-11-01T10:00:00Z", finished: (("2026-11-01T10:00:00Z" | fromdateiso8601) + $m * 60 | todate)}'
}
est() {  # est [--json]: kit-status estimate demo in $R
  ( cd "$R" && bash "$CORE/bin/kit-status" estimate demo "$@" ) > "$WORK/o" 2> "$WORK/e"; rc=$?
  out="exit $rc"$'\n'"$(cat "$WORK/o")"$'\n'"stderr: $(cat "$WORK/e")"
}
line_after_basis() { sed -n '/^based on /{n;p;}' "$WORK/o"; }

# === L: every run file corrupt ==========================================================================================
mkrepo l-corrupt
for t in 20261101T100000Z 20261102T100000Z 20261103T100000Z; do printf '{not json' > "$R/.agent/hawthorne/run-$t.json"; done
est
code "L: all-corrupt runs exit 0" 0
has "L: the text still says too little history" "too little history: 0 finished tasks"
eq "L: the line after the basis names runs" "$(line_after_basis)" "history not recognised: runs (see kit-metrics report)"
est --json
code "L: --json exits 0" 0
eq "L: --json unrecognised holds runs" "$(jq -c '.unrecognised' < "$WORK/o")" '["runs"]'

# The nothing-left object carries the field too.
printf '# demo tasks\n\n- [x] T1 a\n' > "$R/docs/specs/demo/tasks.md"
est --json
eq "L: nothing-left --json names runs" "$(jq -c '.unrecognised' < "$WORK/o")" '["runs"]'

# Neighbour: readable runs print no such line and an empty list.
mkrepo l-ok
t60=$(donetask M 60)
runfile 20261101T100000Z 2026-11-01T10:00:00Z "[$t60,$t60]"
runfile 20261102T100000Z 2026-11-02T10:00:00Z "[$t60,$t60]"
runfile 20261103T100000Z 2026-11-03T10:00:00Z "[$t60]"
est
code "L neighbour: readable runs exit 0" 0
hasnt "L neighbour: no unrecognised line" "history not recognised"
est --json
eq "L neighbour: --json unrecognised is empty" "$(jq -c '.unrecognised' < "$WORK/o")" '[]'
# No history at all is not corruption either.
mkrepo l-none
est
hasnt "L none: an empty history prints no unrecognised line" "history not recognised"

# === L: only fixed source names print ====================================================================================
mkrepo l-streams
runfile "$RID" 2026-11-01T10:00:00Z "[$(donetask M 60)]"
printf '%s\n' '{"type":"result","session_id":"sess-a1","total_cost_usd":1.5,"usage":{"input_tokens":10}}' > "$R/.agent/hawthorne/stream-$RID.jsonl"
est
code "L streams: exit 0" 0
eq "L streams: the line names streams only" "$(line_after_basis)" "history not recognised: streams (see kit-metrics report)"
est --json
eq "L streams: --json" "$(jq -c '.unrecognised' < "$WORK/o")" '["streams"]'

mkrepo l-metrics
printf 'not,the,header\n' > "$R/.agent/metrics.csv"
est
code "L metrics: exit 0" 0
eq "L metrics: the line names metrics only" "$(line_after_basis)" "history not recognised: metrics (see kit-metrics report)"
est --json
eq "L metrics: --json" "$(jq -c '.unrecognised' < "$WORK/o")" '["metrics"]'

finish

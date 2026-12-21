#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq programs, the driver and hostile values that must stay literal
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-9-0-metrics T1 (R1 to R6): km_history <main checkout> [since], from lib/metrics/history.sh, the readers that
# `kit-metrics report` and `kit-status estimate` share. A driver sources lib/adapter.sh, lib/common.sh and
# lib/metrics/history.sh (as both callers have them loaded) and calls km_history; jq checks what it prints.
#
# The document km_history prints, one JSON object on stdout and nothing else there (diagnostics go to stderr):
#   {runs: [{id, date, campaign, stage, tasks: [{size, status, attempts, parked_kind, minutes}], spent_usd,
#            used_seconds, limit7: {first, last} | null, models: {<model id>: <usage>}}],
#    attended: [{date, usd, models: {<model id>: <usage>}}],
#    metrics: [{spec, findings, review_minutes, escaped_defects}],
#    skipped: {runs, streams, transcripts, metrics},   # integers, all four keys always present
#    unrecognised: [<"runs" | "streams" | "transcripts" | "metrics">]}
#   <usage> = {input_tokens, output_tokens, cache_read_tokens, cache_write_tokens, usd}, from modelUsage's inputTokens,
#   outputTokens, cacheReadInputTokens, cacheCreationInputTokens and costUSD, summed per model id. A model id that
#   doesn't match ^[A-Za-z0-9._:-]{1,80}$ is counted under "other".
#   run: id is the file name's run-<id>.json; date is created's YYYY-MM-DD; campaign and stage come from campaign
#   (null or {name, stage}), null when it's null; a task's parked_kind is parked.kind or null, and its minutes are
#   finished - started for status "done", else null. models: the last result event per session_id in
#   stream-<id>.jsonl, summed over sessions (none: {}); limit7: the first and last
#   rate_limit_info.unifiedWindows.seven_day.utilization, or null when the stream has none.
#   attended: one per transcript, from its last line holding "type":"cost-state" (selected with grep -F first): date is
#   startTime's (epoch ms) YYYY-MM-DD, usd is totalCostUSD. A transcript whose sessionId is a stream's session_id is
#   left out (it's that run's). A transcript with no such line counts nothing, skipped or read. Session ids, paths
#   and every other text from a stream or transcript never reach the output (stdout or stderr).
#   metrics: METRICS_FILE's rows (11 columns); findings is review_findings_confirmed; an empty review_minutes or
#   escaped_defects is null.
#   Readable numbers are JSON numbers (in METRICS_FILE, a cell holding a number), finite and in bounds: tokens 0..1e12,
#   $ 0..1e6, minutes 0..1e6, utilization 0..1, epoch ms 0..1e14. A run file, a result event, a cost-state record or a
#   METRICS_FILE row with an unreadable number it needs is left out and counted under skipped; so is a run file that
#   isn't JSON or has no tasks array, and a row with the wrong number of fields. A stream line that isn't JSON is
#   skipped silently. A source with files but no readable record is named in unrecognised; a missing directory or file
#   is empty, never unrecognised. since (YYYY-MM-DD) keeps runs by date, attended by date and rows by date, on or after.
#   Which transcript directories (under $KIT_METRICS_TRANSCRIPTS, else $HOME/.claude/projects): the encoding (every
#   character outside [A-Za-z0-9] becomes -) of the main checkout (or workspace root), of every path in git worktree
#   list for it (in a workspace, for each repo the kit lists), and of each path's pwd -P form, plus each encoding
#   followed by --claude-worktrees-<anything>. Only *.jsonl directly inside; never <session>/subagents/.
#
# Cases: R1 on both mocks (which run files and transcript directories are read); R2 [PROPERTY] markers planted in every
# text field of transcript and stream lines never reach the output; R3 [PROPERTY] hostile values in each numeric field
# never run a command and count as skipped, the rest still read; R4 corrupt and missing sources; R5 one count per
# session; R6 a 5 MB line isn't parsed and escaped cost-state text isn't selected; since on every source; km_history
# writes nothing. Synthetic fixtures only (tests/fixtures/metrics/history/); no git history needed. KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW METRICS_FILE KIT_METRICS_TRANSCRIPTS
unset CORE_HOME KIT_ADAPTER WORKSPACE_MODE WORKSPACE_REPOS BRANCH_PREFIX GIT_DIR GIT_WORK_TREE KIT_STATUS_NOW MOAB_NOW
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
mkdir -p "$HOME"
FIX="$CORE/tests/fixtures/metrics/history"
OUT="$WORK/out.json" ERR="$WORK/err.txt"
SEED=20261221

mkdir -p "$WORK/kits/web" "$WORK/kits/ws"
cp -R "$CORE/tests/mocks/web/kit" "$WORK/kits/web/kit"
cp -R "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws/kit"
WEB_A="$WORK/kits/web/kit/adapter.conf" WS_A="$WORK/kits/ws/kit/adapter.conf"   # both: METRICS_FILE .agent/metrics.csv

cat > "$WORK/driver" <<'EOF'
#!/usr/bin/env bash
# driver <core> <km_history's arguments...>: with the libs both callers have loaded.
set -uo pipefail
CORE_HOME=$1; shift
. "$CORE_HOME/lib/adapter.sh" && . "$CORE_HOME/lib/common.sh" || { echo "driver: can't source the core's libs" >&2; exit 9; }
[[ -f "$CORE_HOME/lib/metrics/history.sh" ]] || { echo "driver: there's no lib/metrics/history.sh" >&2; exit 9; }
. "$CORE_HOME/lib/metrics/history.sh" || { echo "driver: lib/metrics/history.sh failed to load" >&2; exit 9; }
declare -F km_history >/dev/null || { echo "driver: lib/metrics/history.sh defines no km_history" >&2; exit 9; }
km_history "$@"
EOF

enc() { printf '%s' "${1//[^A-Za-z0-9]/-}"; }  # Claude Code's project directory name for a path
# hist <adapter> <cwd> <km_history's arguments...>: stdout in $OUT, stderr in $ERR, the exit code in rc. NOTR=1 runs it
# with KIT_METRICS_TRANSCRIPTS unset.
hist() {
  local a=$1 d=$2; shift 2
  if [[ "${NOTR:-0}" == 1 ]]; then
    ( cd "$d" && env -u KIT_METRICS_TRANSCRIPTS KIT_ADAPTER="$a" bash "$WORK/driver" "$CORE" "$@" ) > "$OUT" 2> "$ERR"
  else
    ( cd "$d" && KIT_ADAPTER="$a" bash "$WORK/driver" "$CORE" "$@" ) > "$OUT" 2> "$ERR"
  fi
  rc=$?
  out="exit $rc; stdout: $(head -c 1500 "$OUT")"$'\n'"stderr: $(head -c 1500 "$ERR")"
  return 0
}
# q <jq args...>: a query on the last output, its numbers written the one way (4.0 and 4 compare equal, as in jq).
q() { local v; v=$(jq -c "$@" < "$OUT" 2>/dev/null) || return 0; jq -c 'walk(if type == "number" then . + 0 else . end)' <<<"$v" 2>/dev/null; }
one_doc() {  # one_doc <label>: the last output is exactly one JSON object with the five keys and all four counts
  local v
  v=$(jq -s -c 'length == 1 and (.[0] | type == "object" and (.runs | type) == "array" and (.attended | type) == "array"
        and (.metrics | type) == "array" and (.unrecognised | type) == "array"
        and ([.skipped.runs, .skipped.streams, .skipped.transcripts, .skipped.metrics] | all(type == "number")))' \
      < "$OUT" 2>/dev/null)
  eq "$1: one JSON object with runs, attended, metrics, skipped (four counts) and unrecognised" "$v" true
}
snap() {  # every path under <dir> but .git, and each file's hash
  ( cd "$1" || exit 1
    find . -path ./.git -prune -o -print | LC_ALL=C sort
    find . -path ./.git -prune -o -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum )
}
web_repo() {  # web_repo <dir>: a repo the web mock has enabled
  new_git "$1"; mkdir -p "$1/.kit"; : > "$1/.kit/mock.conf"
  git -C "$1" add -A; git -C "$1" commit -qm enable
}
put() { mkdir -p "$2"; cp "$FIX/$1" "$2/${3:-$1}"; }   # put <fixture> <dir> [<name>]
rnd() { RS=$(( (RS * 1103515245 + 12345) % 2147483648 )); RN=$(( (RS / 65536) % $1 )); }
ZERO='{"runs":0,"streams":0,"transcripts":0,"metrics":0}'
U() { printf '{"input_tokens":%s,"output_tokens":%s,"cache_read_tokens":%s,"cache_write_tokens":%s,"usd":%s}' "$@"; }

# ==== The web mock: one repo, a linked worktree, and transcript directories around it ===================================
R="$WORK/web" WT="$WORK/web-wt1" T="$WORK/tr"
web_repo "$R"
git -C "$R" worktree add -q -b task/wt1 "$WT"
web_repo "$WORK/other"
HWD="$R/.agent/hawthorne"
for id in 20261110T120000Z 20261120T120000Z; do put "run-$id.json" "$HWD"; put "stream-$id.jsonl" "$HWD"; done
put run-20261126T120000Z.json "$HWD"                           # a run with no stream
printf '# a run rendered as markdown: not a run file\n' > "$HWD/run-20261120T120000Z.md"
printf '20261120T120000Z\n' > "$HWD/current"; printf 'a synthetic stderr line\n' > "$HWD/stream-20261120T120000Z.err"
put metrics.csv "$R/.agent"
put run-20261120T120000Z.json "$WT/.agent/hawthorne" run-20261123T120000Z.json   # a worktree's run file: never read
E=$(enc "$R")
for f in att-1.jsonl att-old.jsonl in-run.jsonl escaped.jsonl; do put "$f" "$T/$E"; done
put decoy.jsonl "$T/$E/sess-t1/subagents" agent-1.jsonl        # a subagent's transcript: never read
put att-wt.jsonl "$T/$(enc "$WT")"                             # a linked worktree's
put att-x.jsonl "$T/$E--claude-worktrees-x"                    # a removed Claude Code worktree's
put decoy.jsonl "$T/$E-old"                                    # a name that only starts like this repo's
put decoy.jsonl "$T/$(enc "$WORK/other")"                      # another repo's
put att-1.jsonl "$HOME/.claude/projects/$E"                    # only read when KIT_METRICS_TRANSCRIPTS is unset
export KIT_METRICS_TRANSCRIPTS="$T"
r0=$(snap "$R") t0=$(snap "$T") w0=$(snap "$WT")

# ---- R1, R5, the shape: everything this repo has, and nothing else ---------------------------------------------------
hist "$WEB_A" "$R" "$R"
code "km_history <main>: exit 0" 0
one_doc "web mock"
eq "R1: the main checkout's run files, and not the linked worktree's" \
  "$(q '[.runs[].id] | sort')" '["20261110T120000Z","20261120T120000Z","20261126T120000Z"]'
eq "R1: a run's date, campaign and stage" \
  "$(q '.runs[] | select(.id == "20261120T120000Z") | [.date, .campaign, .stage, .spent_usd, .used_seconds]')" \
  '["2026-11-20","camp-a","S1",3.25,7200]'
eq "a run without a campaign: campaign and stage null" \
  "$(q '.runs[] | select(.id == "20261110T120000Z") | [.date, .campaign, .stage]')" '["2026-11-10",null,null]'
eq "tasks: size, status, attempts, parked kind, and minutes for done tasks only" \
  "$(q '[.runs[] | select(.id == "20261120T120000Z") | .tasks[] | [.size, .status, .attempts, .parked_kind, .minutes]] | sort_by(tostring)')" \
  "$(jq -c 'sort_by(tostring)' <<<'[["M","done",0,null,45],["S","done",1,null,20],["L","parked",0,"decision",null],["M","pending",0,null,null]]')"
eq "a parked task that started but never finished has no minutes" \
  "$(q '[.runs[] | select(.id == "20261126T120000Z") | .tasks[] | [.size, .status, .attempts, .parked_kind, .minutes]]')" \
  '[["S","parked",2,"hand",null]]'
eq "a task holds the five keys and nothing else (no goal text)" "$(q '[.runs[].tasks[] | keys] | unique')" \
  '[["attempts","minutes","parked_kind","size","status"]]'
eq "R5: the last result event per session, summed over sessions; a bad model id is other; a cut-off last line counts nothing" \
  "$(q --argjson e "{\"model-large-1\":$(U 300 30 3000 150 2.0),\"model.v2:mini\":$(U 20 2 0 0 0.5),\"model-small-1\":$(U 40 4 400 10 0.25),\"other\":$(U 7 1 0 0 0.5)}" \
       '.runs[] | select(.id == "20261120T120000Z") | .models == $e')" true
eq "limit7: the first and last seven-day utilization in the stream" \
  "$(q '.runs[] | select(.id == "20261120T120000Z") | .limit7 == {first: 0.2, last: 0.35}')" true
eq "a stream without rate-limit events: limit7 null; its one session's usage" \
  "$(q --argjson e "{\"model-small-1\":$(U 10 1 100 5 0.1)}" '.runs[] | select(.id == "20261110T120000Z") | .limit7 == null and .models == $e')" true
eq "a run with no stream: no models, limit7 null" \
  "$(q '.runs[] | select(.id == "20261126T120000Z") | .models == {} and .limit7 == null')" true
eq "R1, R5: attended from this repo's directory, its linked worktree's and --claude-worktrees-x; not -old, another repo's, subagents, the stream's session or escaped text" \
  "$(q '[.attended[].usd] | sort')" '[0.6,0.7,0.8,4]'
eq "attended: the last cost-state line of a transcript, its date from startTime" \
  "$(q --argjson e "{\"model-large-1\":$(U 500 50 5000 100 3.0),\"model-small-1\":$(U 50 5 0 0 1.0)}" \
       '[.attended[] | select(.usd == 4) | .date == "2026-11-21" and .models == $e] == [true]')" true
eq "attended dates" "$(q '[.attended[].date] | sort')" '["2026-11-05","2026-11-21","2026-11-23","2026-11-24"]'
eq "metrics: every row, findings, and empty minutes and defects as null" \
  "$(q '.metrics | sort_by(.spec)')" \
  '[{"spec":"beta","findings":0,"review_minutes":30,"escaped_defects":0},{"spec":"demo","findings":3,"review_minutes":null,"escaped_defects":null},{"spec":"old-spec","findings":1,"review_minutes":null,"escaped_defects":null}]'
eq "nothing skipped, nothing unrecognised" "$(q '[.skipped == '"$ZERO"', .unrecognised]')" '[true,[]]'
run cat "$OUT" "$ERR"
hasnt "R2: no session id in the output" 'sess-|uuid-'
hasnt "R2: no path or text from a stream or transcript" '/work/demo|synthetic|README'

# ---- since, on every source --------------------------------------------------------------------------------------------
hist "$WEB_A" "$R" "$R" 2026-11-15
code "km_history <main> 2026-11-15: exit 0" 0
one_doc "since 2026-11-15"
eq "since: runs created before it are left out" "$(q '[.runs[].id] | sort')" '["20261120T120000Z","20261126T120000Z"]'
eq "since: sessions that started before it are left out" "$(q '[.attended[].usd] | sort')" '[0.6,0.7,4]'
eq "since: METRICS_FILE rows dated before it are left out" "$(q '[.metrics[].spec] | sort')" '["beta","demo"]'
eq "since: nothing counted as skipped for what it leaves out" "$(q '.skipped == '"$ZERO")" true
hist "$WEB_A" "$R" "$R" 2026-11-22
eq "since is inclusive: a row dated that day stays, a run two days before goes" \
  "$(q '[([.runs[].id] | sort), ([.attended[].usd] | sort), ([.metrics[].spec] | sort)]')" \
  '[["20261126T120000Z"],[0.6,0.7],["beta","demo"]]'

# ---- writes nothing ----------------------------------------------------------------------------------------------------
eq "km_history wrote nothing in the main checkout" "$(snap "$R")" "$r0"
eq "km_history wrote nothing under the transcripts root" "$(snap "$T")" "$t0"
eq "km_history wrote nothing in the linked worktree" "$(snap "$WT")" "$w0"

# ---- KIT_METRICS_TRANSCRIPTS unset: $HOME/.claude/projects ------------------------------------------------------------
NOTR=1 hist "$WEB_A" "$R" "$R"
code "KIT_METRICS_TRANSCRIPTS unset: exit 0" 0
eq "unset: the transcripts under \$HOME/.claude/projects are read, and only those" "$(q '[.attended[].usd]')" '[4]'
eq "unset: the runs are still read" "$(q '.runs | length')" 3

# ---- the path as given and its pwd -P form --------------------------------------------------------------------------
ln -s "$R" "$WORK/web-link"
put cost-r6.jsonl "$T/$(enc "$WORK/web-link")" link.jsonl
hist "$WEB_A" "$WORK" "$WORK/web-link"
code "km_history through a symlink to the main checkout: exit 0" 0
eq "both the given path's directory and the physical path's are read" "$(q '[.attended[].usd] | sort')" '[0.6,0.7,0.8,1.25,4]'
rm -rf "${T:?}/$(enc "$WORK/web-link")"

# ==== R4: unreadable and missing sources =================================================================================
R4="$WORK/r4"
web_repo "$R4"
put run-20261120T120000Z.json "$R4/.agent/hawthorne"; put stream-20261120T120000Z.jsonl "$R4/.agent/hawthorne"
jq 'del(.tasks)' "$FIX/run-20261120T120000Z.json" > "$R4/.agent/hawthorne/run-20261201T120000Z.json"
jq '.spent_usd = "4.5"' "$FIX/run-20261120T120000Z.json" > "$R4/.agent/hawthorne/run-20261202T120000Z.json"
cp "$FIX/metrics.csv" "$R4/.agent/metrics.csv"
printf '2026-11-26,gamma,ship/gamma,1,1,1,1,LOW,2,5\n' >> "$R4/.agent/metrics.csv"     # ten fields: drifted
KIT_METRICS_TRANSCRIPTS="$WORK/no-such-root" hist "$WEB_A" "$R4" "$R4"
code "R4: corrupt files beside good ones: exit 0" 0
one_doc "R4 some corrupt"
eq "R4: a run file without tasks, and one with spent_usd as a string, are left out" "$(q '[.runs[].id]')" '["20261120T120000Z"]'
eq "R4: and counted under runs" "$(q '.skipped.runs')" 2
eq "R4: a METRICS_FILE row with the wrong field count is left out and counted" "$(q '[([.metrics[].spec] | sort), .skipped.metrics]')" \
  '[["beta","demo","old-spec"],1]'
eq "R4: a missing transcripts root: no attended sessions, nothing unrecognised" "$(q '[.attended, .skipped.transcripts, .unrecognised]')" '[[],0,[]]'

rm -f "$R4/.agent/hawthorne/run-20261120T120000Z.json" "$R4/.agent/hawthorne/stream-20261120T120000Z.jsonl"
printf '{not json\n' > "$R4/.agent/hawthorne/run-20261203T120000Z.json"
KIT_METRICS_TRANSCRIPTS="$WORK/no-such-root" hist "$WEB_A" "$R4" "$R4"
one_doc "R4 all corrupt"
eq "R4: every run file corrupt: no runs, all three counted" "$(q '[.runs, .skipped.runs]')" '[[],3]'
eq "R4: every run file corrupt: runs is unrecognised" "$(q '.unrecognised | index("runs") != null')" true
eq "R4: the other sources are still read" "$(q '.metrics | length')" 3

R4C="$WORK/r4c"
web_repo "$R4C"
KIT_METRICS_TRANSCRIPTS="$WORK/no-such-root" hist "$WEB_A" "$R4C" "$R4C"
code "R4: no .agent/hawthorne, no METRICS_FILE, no transcripts root: exit 0" 0
one_doc "R4 empty"
eq "R4: all empty, nothing skipped, nothing unrecognised" "$(q '[.runs, .attended, .metrics, (.skipped == '"$ZERO"'), .unrecognised]')" \
  '[[],[],[],true,[]]'
mkdir -p "$WORK/empty-root/$(enc "$R4C")"
KIT_METRICS_TRANSCRIPTS="$WORK/empty-root" hist "$WEB_A" "$R4C" "$R4C"
eq "R4: a transcripts directory with no transcripts: empty, not unrecognised" "$(q '[.attended, .unrecognised]')" '[[],[]]'

# ==== R6: a 5 MB line is never parsed; escaped cost-state text isn't selected =============================================
R6="$WORK/r6" T6="$WORK/tr6"
web_repo "$R6"
mkdir -p "$T6/$(enc "$R6")"
BIG="$T6/$(enc "$R6")/big.jsonl"
{ printf '{"type":"user","note":"cost-state '; printf '%*s' 5242880 '' | tr ' ' x; printf '\n'; cat "$FIX/cost-r6.jsonl"; } > "$BIG"
put escaped.jsonl "$T6/$(enc "$R6")"
big_len=$(head -n 1 "$BIG" | wc -c)
[[ "$big_len" -gt 5242880 ]] && ok || { out="first line: $big_len bytes"; bad "the fixture's first line is over 5 MB"; }
KIT_METRICS_TRANSCRIPTS="$T6" hist "$WEB_A" "$R6" "$R6"
code "R6: a transcript with a 5 MB line: exit 0" 0
one_doc "R6"
eq "R6: its cost-state line is read" "$(q '[.attended[].usd]')" '[1.25]'
eq "R6: nothing skipped for the big line, nothing for the escaped text" "$(q '.skipped.transcripts')" 0
eq "R6: cost-state text inside an escaped string isn't selected" "$(q '[.attended[] | select(.usd == 7.77)] | length')" 0

# ==== The workspace mock: the root's runs, its repos' transcripts ========================================================
W="$WORK/ws" TW="$WORK/trw"
mkdir -p "$W/.wskit"; : > "$W/.wskit/kit.conf"
new_git "$W/src/a"
git -C "$W/src/a" worktree add -q -b task/a1 "$WORK/ws-a-wt"
put run-20261120T120000Z.json "$W/.agent/hawthorne"; put stream-20261120T120000Z.jsonl "$W/.agent/hawthorne"
put run-20261126T120000Z.json "$W/src/a/.agent/hawthorne"     # a repo's own run file: not the workspace's
put metrics.csv "$W/.agent"
EW=$(enc "$W")
put att-1.jsonl "$TW/$EW"
put att-wt.jsonl "$TW/$(enc "$W/src/a")"
put att-x.jsonl "$TW/$(enc "$WORK/ws-a-wt")"
put att-old.jsonl "$TW/$EW--claude-worktrees-y"
put decoy.jsonl "$TW/$EW-old"
ws0=$(snap "$W")
KIT_METRICS_TRANSCRIPTS="$TW" hist "$WS_A" "$W" "$W"
code "workspace: km_history <root>: exit 0" 0
one_doc "workspace"
eq "workspace R1: the root's run files only" "$(q '[.runs[].id]')" '["20261120T120000Z"]'
eq "workspace R1: the root's, a repo's, the repo's worktree's and the root's --claude-worktrees- transcripts; not -old" \
  "$(q '[.attended[].usd] | sort')" '[0.6,0.7,0.8,4]'
eq "workspace: the root's METRICS_FILE" "$(q '[.metrics[].spec] | sort')" '["beta","demo","old-spec"]'
eq "workspace: nothing skipped or unrecognised" "$(q '[(.skipped == '"$ZERO"'), .unrecognised]')" '[true,[]]'
eq "workspace: km_history wrote nothing" "$(snap "$W")" "$ws0"

# ==== R2 [PROPERTY]: no text from a transcript or stream line reaches the output ==========================================
# Each case plants one marker, with awkward text around it, in every text field of a stream's lines and a transcript's
# lines, and in a model id that fails the pattern. The marker's core (letters and digits) must appear nowhere in stdout
# or stderr, and every case's records must still be read (so a reader that drops everything can't pass).
P2="$WORK/p2" T2="$WORK/tr2"
web_repo "$P2"
E2=$(enc "$P2")
DECO=('' ' ' '"' "\\" '$(''`' '|' '\n' '<b>' '{{x}}' '%s' "'" '"type":"cost-state"' $'\t' $'\n' ', ')
LET=abcdefghijklmnopqrstuvwxyz
RS=$SEED r2_cases=0 r2_bad=0 G2=20
for g in 0 1 2 3 4 5; do
  rm -rf "$P2/.agent" "$T2"; mkdir -p "$P2/.agent/hawthorne" "$T2/$E2"
  declare -A r2_val=()
  for ((i = 1; i <= G2; i++)); do
    n=$((g * G2 + i)) core="Qz${n}m"
    for k in 1 2 3 4 5 6 7 8; do rnd 26; core+=${LET:RN:1}; done
    rnd "${#DECO[@]}"; pre=${DECO[RN]}; rnd "${#DECO[@]}"; suf=${DECO[RN]}
    val="$pre$core$suf"
    rnd 3
    case $RN in 0) bm="bad/$core" ;; 1) bm="$core with spaces" ;; *) bm="mmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmmm$core" ;; esac
    r2_val[$core]="seed $SEED case $n: field value $(printf '%q' "$val"), model id $(printf '%q' "$bm")"
    rid=$(printf '20261120T12%04dZ' "$n")
    jq -nc --arg id "$rid" '{id: $id, created: "2026-11-20T12:00:00Z", campaign: null, spent_usd: 1, used_seconds: 600,
        tasks: [{size: "M", status: "done", attempts: 0, parked: null, started: "2026-11-20T12:00:00Z", finished: "2026-11-20T12:10:00Z"}]}' \
      > "$P2/.agent/hawthorne/run-$rid.json"
    jq -nc --arg m "$val" --arg bm "$bm" --arg sid "s-$val" '
      def u($c): {inputTokens: 10, outputTokens: 2, cacheReadInputTokens: 30, cacheCreationInputTokens: 4, costUSD: $c};
      {type: "system", subtype: "init", session_id: $sid, cwd: ("/work/" + $m), model: $m, tools: [$m], uuid: $m, title: $m},
      {type: "assistant", session_id: $sid, uuid: $m, message: {role: "assistant", model: $m,
        content: [{type: "text", text: $m}, {type: "tool_use", id: $m, name: $m, input: {command: $m, file_path: $m}}]}},
      {type: "user", session_id: $sid, uuid: $m, message: {role: "user", content: [{type: "tool_result", tool_use_id: $m, content: $m}]}},
      {type: "rate_limit_event", session_id: $sid, uuid: $m, rate_limit_info: {status: $m, overageStatus: $m,
        unifiedWindows: {seven_day: {utilization: 0.1, resetsAt: $m}}}},
      {type: "result", subtype: "success", session_id: $sid, uuid: $m, result: $m, unknown_key: $m, ($m): $m, total_cost_usd: 1.5,
        modelUsage: {"model-large-1": u(1), ($bm): u(0.5)}}' > "$P2/.agent/hawthorne/stream-$rid.jsonl"
    jq -nc --arg m "$val" --arg bm "$bm" --arg tid "t-$val" '
      def u($c): {inputTokens: 5, outputTokens: 1, cacheReadInputTokens: 0, cacheCreationInputTokens: 0, costUSD: $c};
      {type: "user", sessionId: $tid, uuid: $m, cwd: $m, gitBranch: $m, message: {role: "user", content: $m}},
      {type: "assistant", sessionId: $tid, uuid: $m, message: {model: $m, content: [{type: "text", text: $m},
        {type: "tool_use", name: $m, input: {command: $m, file_path: $m}}]}},
      {type: "user", sessionId: $tid, message: {content: [{type: "tool_result", content: $m}]}},
      {type: "summary", summary: $m, leafUuid: $m},
      {type: "user", sessionId: $tid, message: {content: ("{\"type\":\"cost-state\",\"note\":\"" + $m + "\"}")}},
      {type: "cost-state", sessionId: $tid, startTime: 1795262400000, totalCostUSD: 2.25, cwd: $m, uuid: $m, title: $m,
        unknown_key: $m, ($m): $m, modelUsage: {"model-small-1": u(2), ($bm): u(0.25)}}' > "$T2/$E2/t-$core.jsonl"
  done
  KIT_METRICS_TRANSCRIPTS="$T2" hist "$WEB_A" "$P2" "$P2"
  leaked=$(cat "$OUT" "$ERR" | grep -oE 'Qz[0-9]+m[a-z]{8}' | sort -u) || true
  read_ok=$(q --argjson n "$G2" '(.runs | length) == $n and (.attended | length) == $n
      and all(.runs[]; .models | has("model-large-1") and has("other"))
      and all(.attended[]; .models | has("model-small-1") and has("other"))')
  for core in "${!r2_val[@]}"; do
    r2_cases=$((r2_cases + 1))
    if grep -qx -- "$core" <<<"$leaked"; then r2_bad=$((r2_bad + 1)); printf '# R2 failing case: %s\n' "${r2_val[$core]}"; fi
  done
  if [[ "$rc" != 0 || "$read_ok" != true ]]; then
    r2_bad=$((r2_bad + 1)); printf '# R2 group %d (seed %s): exit %s, every record read: %s\n' "$g" "$SEED" "$rc" "${read_ok:-no JSON}"
    printf '%s\n' "$out" | head -n 8 | sed 's/^/#   /'
  fi
  unset r2_val
done
printf '# R2 property: seed %s, %d cases\n' "$SEED" "$r2_cases"
(( r2_cases >= 100 )) && ok || { out="$r2_cases cases"; bad "R2: at least 100 cases ran"; }
eq "R2: no marker reached the output, and every case's records were read (seed $SEED)" "$r2_bad" 0

# ==== R3 [PROPERTY]: hostile values in numeric fields run nothing and count as unreadable ==================================
# A group puts one value in each numeric field of a run file, a result event, a cost-state line and a METRICS_FILE row,
# one record per field, beside one good record of each. Groups 0-9 use the fixed values; later groups draw, from the
# seed, either a fixed value or a number past the field's bound.
P3="$WORK/p3" T3="$WORK/tr3" CANARY="$WORK/canary"
web_repo "$P3"
E3=$(enc "$P3")
VJ=("\"a[\$(touch $CANARY)]\"" "\"\$(touch $CANARY)\"" "\"\`touch $CANARY\`\"" 1e400 -1 '"12"' null '[]' '{}' '"NaN"')
VC=("a[\$(touch $CANARY)]" "\$(touch $CANARY)" "\`touch $CANARY\`" 1e400 -1 '"12"' null '[]' '{}' NaN)
# field: <source>:<name>:<bound kind or ->
FIELDS=(run:spent_usd:usd run:used_seconds:- run:attempts:-
  res:total_cost_usd:usd res:inputTokens:tok res:outputTokens:tok res:cacheReadInputTokens:tok res:cacheCreationInputTokens:tok res:costUSD:usd
  cs:startTime:ms cs:totalCostUSD:usd cs:inputTokens:tok cs:outputTokens:tok cs:cacheReadInputTokens:tok cs:cacheCreationInputTokens:tok cs:costUSD:usd
  csv:review_findings_confirmed:- csv:review_minutes:min csv:escaped_defects:- csv:commits:-)
RS=$SEED r3_cases=0 r3_bad=0
pick() {  # pick <group> <bound kind>: sets VJV and VCV, the value as JSON text and as a METRICS_FILE cell
  local d
  if (( $1 < ${#VJ[@]} )); then VJV=${VJ[$1]} VCV=${VC[$1]}; return; fi
  rnd 2
  if [[ "$2" != - ]] && (( RN == 0 )); then
    rnd 9; d=$((RN + 1))
    case $2 in
      tok) VJV="${d}e13" ;; usd) VJV="${d}e7" ;; ms) VJV="${d}e15" ;; min) VJV="${d}e7" ;;
    esac
    VCV="${d}0000000"   # past minutes' 1e6: only review_minutes, among the METRICS_FILE cells, has a bound
  else
    rnd "${#VJ[@]}"; VJV=${VJ[RN]} VCV=${VC[RN]}
  fi
}
num() { if [[ "$1" == "$2" ]]; then printf '%s' "$VJV"; else printf '%s' "$3"; fi; }   # num <field> <the hostile one> <good value>
c() { if [[ "$1" == "$name" ]]; then printf '%s' "$VCV"; else printf '%s' "$2"; fi; }    # c <column> <good value>: a METRICS_FILE cell
for ((g = 0; g < 14; g++)); do
  rm -rf "$P3/.agent" "$T3" "$CANARY"; mkdir -p "$P3/.agent/hawthorne" "$T3/$E3"
  H="$P3/.agent/hawthorne" desc=""
  printf '{"id":"20261120T120000Z","created":"2026-11-20T12:00:00Z","campaign":null,"spent_usd":2,"used_seconds":600,"tasks":[{"size":"M","status":"done","attempts":0,"parked":null,"started":"2026-11-20T12:00:00Z","finished":"2026-11-20T12:10:00Z"}]}\n' \
    > "$H/run-20261120T120000Z.json"
  good_res='{"type":"result","subtype":"success","session_id":"sess-g1","total_cost_usd":1,"modelUsage":{"model-large-1":{"inputTokens":100,"outputTokens":10,"cacheReadInputTokens":1000,"cacheCreationInputTokens":50,"costUSD":1}}}'
  res_lines=() k=0
  printf '{"type":"cost-state","sessionId":"sess-tg","startTime":1795262400000,"totalCostUSD":1,"modelUsage":{"model-small-1":{"inputTokens":5,"outputTokens":1,"cacheReadInputTokens":0,"cacheCreationInputTokens":0,"costUSD":1}}}\n' \
    > "$T3/$E3/t-good.jsonl"
  printf '%s\n' "date,spec,branch,commits,files,added,removed,change_level,review_findings_confirmed,review_minutes,escaped_defects" \
    "2026-11-22,demo,ship/demo,5,8,120,30,RISK,3,," > "$P3/.agent/metrics.csv"
  for fd in "${FIELDS[@]}"; do
    src=${fd%%:*} rest=${fd#*:}; name=${rest%%:*} bound=${rest#*:}
    pick "$g" "$bound"; k=$((k + 1))
    desc+="$src.$name=$VJV/$VCV; "
    case $src in
      run)
        rid=$(printf '20261121T1200%02dZ' "$k")
        printf '{"id":"%s","created":"2026-11-21T12:00:00Z","campaign":null,"spent_usd":%s,"used_seconds":%s,"tasks":[{"size":"S","status":"done","attempts":%s,"parked":null,"started":"2026-11-21T12:00:00Z","finished":"2026-11-21T12:20:00Z"}]}\n' \
          "$rid" "$(num spent_usd "$name" 2)" "$(num used_seconds "$name" 600)" "$(num attempts "$name" 0)" > "$H/run-$rid.json" ;;
      res)
        res_lines+=("$(printf '{"type":"result","subtype":"success","session_id":"sess-h-%s","total_cost_usd":%s,"modelUsage":{"model-h-%s":{"inputTokens":%s,"outputTokens":%s,"cacheReadInputTokens":%s,"cacheCreationInputTokens":%s,"costUSD":%s}}}' \
          "$name" "$(num total_cost_usd "$name" 1)" "$name" "$(num inputTokens "$name" 10)" "$(num outputTokens "$name" 1)" \
          "$(num cacheReadInputTokens "$name" 0)" "$(num cacheCreationInputTokens "$name" 0)" "$(num costUSD "$name" 1)")") ;;
      cs)
        printf '{"type":"cost-state","sessionId":"sess-t-%s","startTime":%s,"totalCostUSD":%s,"modelUsage":{"model-t-%s":{"inputTokens":%s,"outputTokens":%s,"cacheReadInputTokens":%s,"cacheCreationInputTokens":%s,"costUSD":%s}}}\n' \
          "$name" "$(num startTime "$name" 1795262400000)" "$(num totalCostUSD "$name" 1)" "$name" "$(num inputTokens "$name" 10)" \
          "$(num outputTokens "$name" 1)" "$(num cacheReadInputTokens "$name" 0)" "$(num cacheCreationInputTokens "$name" 0)" \
          "$(num costUSD "$name" 1)" > "$T3/$E3/t-$name.jsonl" ;;
      csv)
        printf '2026-11-23,h-%s,ship/h,%s,1,1,1,LOW,%s,%s,%s\n' "$name" "$(c commits 1)" "$(c review_findings_confirmed 2)" \
          "$(c review_minutes 10)" "$(c escaped_defects 0)" >> "$P3/.agent/metrics.csv" ;;
    esac
    r3_cases=$((r3_cases + 1))
  done
  rnd 7; pos=$RN; s="$H/stream-20261120T120000Z.jsonl"; : > "$s"
  for ((j = 0; j < ${#res_lines[@]}; j++)); do
    (( j == pos )) && printf '%s\n' "$good_res" >> "$s"
    printf '%s\n' "${res_lines[j]}" >> "$s"
  done
  (( pos >= ${#res_lines[@]} )) && printf '%s\n' "$good_res" >> "$s"
  KIT_METRICS_TRANSCRIPTS="$T3" hist "$WEB_A" "$P3" "$P3"
  why=""
  [[ ! -e "$CANARY" ]] || why+="the canary was created; "
  [[ "$rc" == 0 ]] || why+="exit $rc; "
  v=$(jq -r '
    def finite0: type == "number" and (isnan | not) and (isinfinite | not) and . >= 0;
    ([.runs[].id] | index("20261121T120003Z") != null) as $att
    | ([.metrics[].spec] | index("h-commits") != null) as $com
    | [ (if ([.runs[].id] | sort) == (["20261120T120000Z"] + (if $att then ["20261121T120003Z"] else [] end)) then empty else "runs \([.runs[].id])" end),
        (if all(.runs[].tasks[]; .attempts == null or (.attempts | finite0)) then empty else "an unreadable attempts was kept" end),
        (if .skipped.runs == (if $att then 2 else 3 end) then empty else "skipped.runs \(.skipped.runs)" end),
        (if (.runs[] | select(.id == "20261120T120000Z") | .models) == {"model-large-1": {input_tokens: 100, output_tokens: 10, cache_read_tokens: 1000, cache_write_tokens: 50, usd: 1}}
         then empty else "the good run models \([.runs[] | select(.id == "20261120T120000Z") | .models])" end),
        (if .skipped.streams == 6 then empty else "skipped.streams \(.skipped.streams)" end),
        (if [.attended[] | [.usd, (.models | keys)]] == [[1, ["model-small-1"]]] then empty else "attended \(.attended)" end),
        (if .skipped.transcripts == 7 then empty else "skipped.transcripts \(.skipped.transcripts)" end),
        (if ([.metrics[].spec] | sort) == (["demo"] + (if $com then ["h-commits"] else [] end) | sort) then empty else "metrics \([.metrics[].spec])" end),
        (if all(.metrics[]; [.findings, .review_minutes, .escaped_defects] | all(. == null or finite0)) then empty else "an unreadable METRICS_FILE number was kept" end),
        (if .skipped.metrics == (if $com then 3 else 4 end) then empty else "skipped.metrics \(.skipped.metrics)" end),
        (if .unrecognised == [] then empty else "unrecognised \(.unrecognised)" end) ] | join("; ")' < "$OUT" 2>/dev/null)
  [[ -n "$v" || "$(q 'type')" != '"object"' ]] && why+="${v:-no JSON on stdout}"
  if [[ -n "$why" ]]; then
    r3_bad=$((r3_bad + 1))
    printf '# R3 failing group %d (seed %s): %s\n#   values: %s\n' "$g" "$SEED" "$why" "$desc"
    printf '%s\n' "$out" | head -n 6 | sed 's/^/#   /'
  fi
done
rm -f "$CANARY"
printf '# R3 property: seed %s, %d cases\n' "$SEED" "$r3_cases"
(( r3_cases >= 100 )) && ok || { out="$r3_cases cases"; bad "R3: at least 100 cases ran"; }
eq "R3: no hostile value ran a command or was read, each was counted, and the good records were read (seed $SEED)" "$r3_bad" 0

finish

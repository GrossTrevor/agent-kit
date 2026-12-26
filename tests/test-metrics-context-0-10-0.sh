#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq programs and hostile values that must stay literal
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-10-0-measure T1 (R1 to R7, R27): `kit-metrics context [--since YYYY-MM-DD] [--json]`, run through
# $CORE/bin/kit-metrics by path on scratch repos for both mock kits. Every transcript is synthetic and built here.
#
# The contract this test pins (plan.md, "Defaults taken"):
#   --json: one JSON object, keys exactly rows and skipped (a count of files). A row: kind, count, and start, peak and
#   tool_result_tokens_estimate, each {median, p90}, nearest rank. Rows: main, then agent types by name.
#   Without --json: a line per row that starts with its kind (after an optional `| `) and holds the same numbers (thousands
#   commas allowed), and the word estimate somewhere. No other wording or layout is pinned.
#   A session is <project dir>/<id>.jsonl; a subagent <project dir>/<id>/subagents/agent-*.jsonl, its type agentType
#   in the agent-*.meta.json beside it, `other` unless it matches [A-Za-z0-9._:-]{1,80}. Links are skipped.
#   start and peak: input + cache-read + cache-write tokens of `assistant` lines; a sum of 0, or a field that isn't a
#   number from 0 to 1e12, makes the record unusable. Tool results: characters / 4 on `user` lines, content a string or
#   an array whose text parts count. isSidechain lines don't count in a main session, and do in a subagent's.
#   --since: by file, on the date of its first usable record; a file with no readable timestamp is then skipped.
#   Exit: 0; 3 when there are files and none is usable; 2 with empty stdout for bad arguments; 1 outside a kit repo.
# Left open on purpose, because the spec doesn't say: how a total that isn't a multiple of 4 rounds, a missing or null
# usage field, a missing .meta.json, and whether a kind with no sessions gets a row of zeros.
# KEEP=1 keeps $WORK. Needs no git history and no network.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW METRICS_FILE KIT_METRICS_TRANSCRIPTS
unset CORE_HOME KIT_ADAPTER WORKSPACE_MODE WORKSPACE_REPOS BRANCH_PREFIX GIT_DIR GIT_WORK_TREE KIT_STATUS_NOW MOAB_NOW
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
mkdir -p "$HOME"
KM="$CORE/bin/kit-metrics"
OUT="$WORK/out.txt" ERR="$WORK/err.txt"
SEED=20261225

mkdir -p "$WORK/kits/web" "$WORK/kits/ws"
cp -R "$CORE/tests/mocks/web/kit" "$WORK/kits/web/kit"
cp -R "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws/kit"
WEB_A="$WORK/kits/web/kit/adapter.conf" WS_A="$WORK/kits/ws/kit/adapter.conf"

enc() { printf '%s' "${1//[^A-Za-z0-9]/-}"; }  # Claude Code's project directory name for a path
snap() {  # every path under <dir> but .git, and each file's hash
  ( cd "$1" || exit 1
    find . -path ./.git -prune -o -print | LC_ALL=C sort
    find . -path ./.git -prune -o -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum )
}
web_repo() {  # web_repo <dir>: a repo the web mock has enabled
  new_git "$1"; mkdir -p "$1/.kit"; : > "$1/.kit/mock.conf"
  git -C "$1" add -A; git -C "$1" commit -qm enable
}
# km <adapter> <dir> <args...>: kit-metrics from <dir>; stdout in $OUT, stderr in $ERR, the exit code in rc, both in $out.
km() {
  local a=$1 d=$2; shift 2
  ( cd "$d" && KIT_ADAPTER="$a" "$KM" "$@" ) > "$OUT" 2> "$ERR"
  rc=$?
  out="exit $rc; stdout:"$'\n'"$(head -c 4000 "$OUT")"$'\n'"stderr: $(head -c 1500 "$ERR")"
  return 0
}
# q <jq args...>: a query on the last stdout, its numbers written the one way (4.0 and 4 compare equal, as in jq).
q() { local v; v=$(jq -c "$@" < "$OUT" 2>/dev/null) || return 0; jq -c 'walk(if type == "number" then . + 0 else . end)' <<<"$v" 2>/dev/null; }
one_doc() {  # one_doc <label>: the last stdout is exactly one JSON object of the pinned shape
  local v
  v=$(jq -s -c 'length == 1 and (.[0] | type == "object" and keys == ["rows", "skipped"] and (.skipped | type) == "number"
        and (.rows | type) == "array" and all(.rows[]; keys == ["count", "kind", "peak", "start", "tool_result_tokens_estimate"]
          and (.kind | type) == "string" and (.count | type) == "number"
          and all(.start, .peak, .tool_result_tokens_estimate; keys == ["median", "p90"])))' < "$OUT" 2>/dev/null)
  if [[ "$v" == true ]]; then ok; else bad "$1: one JSON object, keys rows and skipped, each row the pinned shape"; fi
}
# row <kind>: [count, start median, start p90, peak median, peak p90, tool median, tool p90]
row() {
  q --arg k "$1" '.rows[] | select(.kind == $k) | [.count, .start.median, .start.p90, .peak.median, .peak.p90,
    .tool_result_tokens_estimate.median, .tool_result_tokens_estimate.p90]'
}
# textrow <kind> <numbers...>: the line for <kind> without --json holds each number as a whole word, commas stripped
textrow() {
  local k=$1 l n miss=""; shift
  l=$(sed 's/\([0-9]\),\([0-9]\)/\1\2/g' "$OUT" | grep -E "^[|]?[[:space:]]*$k([^A-Za-z0-9._:-]|\$)")
  if [[ -z "$l" || "$l" == *$'\n'* ]]; then bad "text: exactly one line for $k"; return; fi
  for n in "$@"; do grep -qE "(^|[^0-9.])$n([^0-9.]|\$)" <<<"$l" || miss+=" $n"; done
  if [[ -z "$miss" ]]; then ok; else out="line: $l"$'\n'"missing:$miss"; bad "text: $k's line holds its numbers"; fi
}

D0=2026-11-20T12:00:00.000Z
# asst <message id> <input> <cache read> <cache write> [<timestamp>] [<isSidechain>]: one assistant line
asst() {
  printf '{"type":"assistant","isSidechain":%s,"sessionId":"sess-x","timestamp":"%s","message":{"id":"%s","role":"assistant","model":"model-large-1","content":[{"type":"text","text":"synthetic"}],"usage":{"input_tokens":%s,"cache_read_input_tokens":%s,"cache_creation_input_tokens":%s,"output_tokens":9999}}}\n' \
    "${6:-false}" "${5:-$D0}" "$1" "$2" "$3" "$4"
}
# tool <content as JSON> [<type>] [<isSidechain>]: one line holding a tool_result
tool() {
  printf '{"type":"%s","isSidechain":%s,"timestamp":"%s","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tu-1","content":%s}]}}\n' \
    "${2:-user}" "${3:-false}" "$D0" "$1"
}
xs() { printf '%*s' "$1" '' | tr ' ' x; }               # xs <n>: n characters
simple() { mkdir -p "$(dirname "$1")"; asst m1 "$2" 0 0 "${3:-$D0}" > "$1"; }   # simple <file> <tokens> [<timestamp>]
agent() {  # agent <session dir> <name> <agentType> <tokens> [<timestamp>]: a subagent's transcript and metadata
  mkdir -p "$1/subagents"
  asst m1 "$4" 0 0 "${5:-$D0}" true > "$1/subagents/agent-$2.jsonl"
  jq -nc --arg t "$3" '{agentType: $t, description: "synthetic"}' > "$1/subagents/agent-$2.meta.json"
}
rnd() { RS=$(( (RS * 1103515245 + 12345) % 2147483648 )); RN=$(( (RS / 65536) % $1 )); }

# ==== R2: what one session's numbers are =================================================================================
R="$WORK/web" T="$WORK/tr"
web_repo "$R"
P="$T/$(enc "$R")"
mkdir -p "$P"
export KIT_METRICS_TRANSCRIPTS="$T"
# one <label> <start> <peak> <tool tokens>: the only transcript, $P/s1.jsonl, gives these
one() {
  km "$WEB_A" "$R" context --json
  code "$1: exit 0" 0
  eq "$1: count, start, peak, tool tokens" "$(row main)" "[1,$2,$2,$3,$3,$4,$4]"
}
{ asst z 0 0 0; asst a 10 200 3000; asst b 1 5000 40; asst b 1 5000 40; asst b 1 5000 40; asst c 7 100 0; } > "$P/s1.jsonl"
one "R2: an all-zero record is passed over, start is the first usable one, peak the largest, a repeated id counts once" 3210 5041 0
one_doc "R2"

{ asst a 100 0 0; tool "\"$(xs 40)\""; tool "[{\"type\":\"text\",\"text\":\"$(xs 12)\"},{\"type\":\"image\",\"source\":{\"type\":\"base64\",\"data\":\"$(xs 4000)\"}},{\"type\":\"text\",\"text\":\"$(xs 8)\"}]"; } > "$P/s1.jsonl"
one "R2: tool results as a string and as an array, whose non-text part adds nothing: (40 + 12 + 8) / 4" 100 100 15

{ asst a 100 0 0; tool '"éééééééé"'; } > "$P/s1.jsonl"
one "R2: characters, not bytes" 100 100 2

{ asst a 100 0 0; tool "\"$(xs 40)\""; tool "\"$(xs 400)\"" api-request-blob; tool "\"$(xs 400)\"" progress; tool "\"$(xs 400)\"" assistant
  printf '{"type": "api-request-blob", "message": {"content": [{"type": "tool_result", "content": "%s"}], "usage": {"input_tokens": 90000, "cache_read_input_tokens": 0, "cache_creation_input_tokens": 0}}}\n' "$(xs 400)"
  asst u 80000 0 0 | sed 's/^{"type":"assistant"/{"type":"api-request-blob"/'
  asst u 70000 0 0 | sed 's/^{"type":"assistant"/{"type":"user"/'; } > "$P/s1.jsonl"
one "R2: only user lines give tool results and only assistant lines usage; an api-request-blob adds nothing" 100 100 10

ESC='"{\"type\":\"api-request-blob\"}"'                 # 27 characters once parsed, and one more makes 28
{ asst a 100 0 0; tool "${ESC%\"}x\""; } > "$P/s1.jsonl"
one "R2: a tool result that quotes an api-request-blob still counts" 100 100 7

{ asst s 9000 0 0 "$D0" true; asst a 100 0 0; asst s2 8000 0 0 "$D0" true; tool "\"$(xs 400)\"" user true; tool "\"$(xs 20)\""; } > "$P/s1.jsonl"
one "R2: isSidechain lines in a main session don't count" 100 100 5

{ asst a 100 0 0; printf '{"type":"assistant","message":{"usage":{"input_tok\n'; printf 'not json "usage"\n[1,"usage"]\n"usage"\n'; asst b 300 0 0; } > "$P/s1.jsonl"
one "R2: lines that aren't JSON objects are passed over" 100 300 0

{ asst a 100 0 0; printf '{"type":"user","message":{"content":[{"type":"tool_result","content":"'; xs 400000; printf '"}]}}\n'; } > "$P/s1.jsonl"
one "R2: a 400,000-character tool result" 100 100 100000

# ==== R1: medians and p90 by nearest rank, one row per kind ===============================================================
rm -rf "$T"; mkdir -p "$P"
# main: ten sessions. start 100..800, 9000, 100000 (average 11260): median rank 5 = 500, p90 rank 9 = 9000. peak is start + 7.
# tool tokens 10..80, 900, 10000: median 50, p90 900.
i=0
for v in 9000:900 300:30 100000:10000 800:80 100:10 600:60 200:20 700:70 500:50 400:40; do
  i=$((i + 1)); s=${v%:*} t=${v#*:}
  { asst a "$s" 0 0; tool "\"$(xs $((t * 4)))\""; asst b "$s" 7 0; } > "$P/s$i.jsonl"
done
# planner: four, 10 20 30 100 (average 40): median rank 2 = 20, p90 rank 4 = 100.
agent "$P/s1" p1 planner 100; agent "$P/s1" p2 planner 10; agent "$P/s2" p3 planner 30; agent "$P/s3" p4 planner 20
tool "\"$(xs 48)\"" user true >> "$P/s1/subagents/agent-p1.jsonl"
agent "$P/s1" i1 implementer 1500
agent "$P/s1" k1 kit:plan.v2-x_1 60
n80=$(xs 80)
agent "$P/s1" l1 "$n80" 70
agent "$P/s2" o1 "x$n80" 41; agent "$P/s2" o2 'bad name' 42; agent "$P/s2" o3 '' 43
km "$WEB_A" "$R" context --json
code "R1: exit 0" 0
one_doc "R1"
eq "R1: main first, then agent types by name; a bad type name is other, one of 80 characters is kept" "$(q '[.rows[].kind]')" \
  "[\"main\",\"implementer\",\"kit:plan.v2-x_1\",\"other\",\"planner\",\"$n80\"]"
eq "R1: main: count, medians and p90s by nearest rank" "$(row main)" '[10,500,9000,507,9007,50,900]'
eq "R1: planner: an even count takes the lower middle; isSidechain lines count in a subagent" "$(row planner)" '[4,20,100,20,100,0,12]'
eq "R1: implementer: one subagent" "$(row implementer)" '[1,1500,1500,1500,1500,0,0]'
eq "R4: type names of 81 characters, with a space and empty are one other row" "$(row other)" '[3,42,43,42,43,0,0]'
eq "R1: nothing skipped" "$(q .skipped)" 0
km "$WEB_A" "$R" context
code "R1, text: exit 0" 0
has "R2, text: tool-result tokens are labelled an estimate" '[Ee]stimate'
textrow main 10 500 9000 507 9007 50 900
textrow planner 4 20 100 0 12
textrow implementer 1 1500 0
textrow other 3 42 43
eq "R1, text: main's line is first, then the types by name" \
  "$(grep -oE '^[|]?[[:space:]]*(main|implementer|other|planner)([^A-Za-z0-9._:-]|$)' "$OUT" | grep -oE '[a-z]+' | tr '\n' ' ')" "main implementer other planner "

# ==== R3: which files are read, on the web mock ===========================================================================
R3="$WORK/r3" WT="$WORK/r3-wt1" T3="$WORK/tr3"
web_repo "$R3"; web_repo "$WORK/other"
git -C "$R3" worktree add -q -b task/wt1 "$WT"
E3="$T3/$(enc "$R3")"
simple "$E3/s1.jsonl" 100
simple "$T3/$(enc "$WT")/s2.jsonl" 200                         # a linked worktree's
simple "$E3--claude-worktrees-x/s3.jsonl" 300                  # a removed Claude Code worktree's
agent "$E3/s1" a1 planner 11
agent "$T3/$(enc "$WT")/s2" a2 planner 12
agent "$E3--claude-worktrees-x/s3" a3 planner 13
simple "$E3/with space.jsonl" 400
simple "$E3/new"$'\n'"line.jsonl" 500
# Never read, each with a number that would show in the peak:
simple "$E3-old/s4.jsonl" 900001                               # a name that only starts like this repo's
simple "$T3/$(enc "$WORK/other")/s5.jsonl" 900002              # another repo's
agent "$T3/$(enc "$WORK/other")/s5" a4 planner 900003
simple "$E3/s1/deep.jsonl" 900004                              # not directly inside the project directory
agent "$E3/s1/subagents/deep" a5 planner 900005                # deeper than <id>/subagents/
simple "$E3/s1/subagents/deep/agent-a6.jsonl" 900006
simple "$E3/s1/subagents/notes.jsonl" 900007                   # not agent-*.jsonl
simple "$E3/s1/tool-results/agent-a7.jsonl" 900008             # not under subagents/
simple "$E3/s1.jsonl.bak" 900009
mkdir -p "$WORK/away"
simple "$WORK/away/s6.jsonl" 900010; agent "$WORK/away/s6" a8 planner 900011
ln -s "$WORK/away/s6.jsonl" "$E3/linked.jsonl"
ln -s "$WORK/away/s6.jsonl" "$E3/s1/subagents/agent-linked.jsonl"
simple "$E3/s7.jsonl" 600; ln -s "$WORK/away/s6" "$E3/s7"      # a session directory that is a link
simple "$E3/s8.jsonl" 700; mkdir -p "$E3/s8"; ln -s "$WORK/away/s6/subagents" "$E3/s8/subagents"
ln -s "$WORK/away" "$E3--claude-worktrees-link"                # a project directory that is a link
r0=$(snap "$R3") t0=$(snap "$T3") w0=$(snap "$WT") h0=$(snap "$HOME")
KIT_METRICS_TRANSCRIPTS="$T3" km "$WEB_A" "$R3" context --json
code "R3: exit 0" 0
eq "R3: main sessions: this repo's, its linked worktree's and --claude-worktrees-x's; no link, no other repo's" \
  "$(row main)" '[7,400,700,400,700,0,0]'
eq "R3: subagents directly under <id>/subagents/ only" "$(row planner)" '[3,12,13,12,13,0,0]'
eq "R3: nothing else gives a row, or counts as skipped" "$(q '[[.rows[].kind], .skipped]')" '[["main","planner"],0]'
KIT_METRICS_TRANSCRIPTS="$T3" km "$WEB_A" "$R3" context
code "R3, text: exit 0" 0
eq "R1: context wrote nothing in the main checkout" "$(snap "$R3")" "$r0"
eq "R1: context wrote nothing in the linked worktree" "$(snap "$WT")" "$w0"
eq "R1: context wrote nothing under the transcripts root" "$(snap "$T3")" "$t0"
eq "R1: context wrote nothing under HOME" "$(snap "$HOME")" "$h0"

simple "$HOME/.claude/projects/$(enc "$R3")/s1.jsonl" 77
( unset KIT_METRICS_TRANSCRIPTS; km "$WEB_A" "$R3" context --json )
eq "R3: KIT_METRICS_TRANSCRIPTS unset: \$HOME/.claude/projects, and only that" "$(row main)" '[1,77,77,77,77,0,0]'
rm -rf "$HOME/.claude"

# ==== R3 on the workspace mock ============================================================================================
W="$WORK/ws" TW="$WORK/trw"
mkdir -p "$W/.wskit"; : > "$W/.wskit/kit.conf"
new_git "$W/src/a"
git -C "$W/src/a" worktree add -q -b task/a1 "$WORK/ws-a-wt"
EW="$TW/$(enc "$W")"
simple "$EW/s1.jsonl" 100; agent "$EW/s1" a1 planner 11
simple "$TW/$(enc "$W/src/a")/s2.jsonl" 200; agent "$TW/$(enc "$W/src/a")/s2" a2 planner 12
simple "$TW/$(enc "$WORK/ws-a-wt")/s3.jsonl" 300
simple "$EW--claude-worktrees-y/s4.jsonl" 400
simple "$EW-old/s5.jsonl" 900001
ws0=$(snap "$W") tw0=$(snap "$TW")
KIT_METRICS_TRANSCRIPTS="$TW" km "$WS_A" "$W" context --json
code "workspace: exit 0" 0
one_doc "workspace"
eq "workspace R3: the root's, a repo's, that repo's worktree's and --claude-worktrees-y's sessions" "$(row main)" '[4,200,400,200,400,0,0]'
eq "workspace R3: their subagents" "$(row planner)" '[2,11,12,11,12,0,0]'
eq "workspace: nothing skipped" "$(q .skipped)" 0
KIT_METRICS_TRANSCRIPTS="$TW" km "$WS_A" "$W" context
code "workspace, text: exit 0" 0
textrow main 4 200 400
textrow planner 2 11 12
eq "workspace: context wrote nothing in the workspace" "$(snap "$W")" "$ws0"
eq "workspace: context wrote nothing under the transcripts root" "$(snap "$TW")" "$tw0"

# ==== R6: files that can't be used ========================================================================================
R6="$WORK/r6" T6="$WORK/tr6"
web_repo "$R6"
E6="$T6/$(enc "$R6")"
simple "$E6/good.jsonl" 100; agent "$E6/good" g1 planner 10
printf '{not json\n' > "$E6/broken.jsonl"
KIT_METRICS_TRANSCRIPTS="$T6" km "$WEB_A" "$R6" context --json
code "R6: one unusable file among good ones: exit 0" 0
eq "R6: it's counted, and the good ones are read" "$(q '[.skipped, (.rows | map([.kind, .count]))]')" '[1,[["main",1],["planner",1]]]'
KIT_METRICS_TRANSCRIPTS="$T6" km "$WEB_A" "$R6" context
code "R6, text: exit 0" 0
has "R6, text: says how many were skipped" '(^|[^0-9])1([^0-9].*)?[Ss]kipped|[Ss]kipped(.*[^0-9])?1([^0-9]|$)'
: > "$E6/empty.jsonl"
asst z 0 0 0 > "$E6/zero.jsonl"
tool '"xxxx"' > "$E6/no-usage.jsonl"
simple "$E6/noperm.jsonl" 900001; chmod 000 "$E6/noperm.jsonl"
mkdir -p "$E6/good/subagents"; tool '"xxxx"' user true > "$E6/good/subagents/agent-bad.jsonl"
printf '{"agentType":"planner"}\n' > "$E6/good/subagents/agent-bad.meta.json"
want=6
if [[ -r "$E6/noperm.jsonl" ]]; then rm -f "$E6/noperm.jsonl"; want=5; fi      # root can read any file
KIT_METRICS_TRANSCRIPTS="$T6" km "$WEB_A" "$R6" context --json
code "R6: more unusable than good: exit 0" 0
eq "R6: empty, all-zero, no usage, unreadable and a subagent's: each counted once" "$(q .skipped)" "$want"
eq "R6: none of them is in a row" "$(q '.rows | map([.kind, .count, .peak.p90])')" '[["main",1,100],["planner",1,10]]'
rm -rf "$E6/good" "$E6/good.jsonl"
for form in "" --json; do
  KIT_METRICS_TRANSCRIPTS="$T6" km "$WEB_A" "$R6" context ${form:+"$form"}
  code "R6: files, and none usable${form:+ ($form)}: exit 3" 3
  has "R6: and says the format wasn't recognised${form:+ ($form)}" '[Rr]ecogni[sz]ed'
done
chmod -R u+rw "$T6"

# ==== No files: exit 0 ====================================================================================================
mkdir -p "$WORK/empty-root/$(enc "$R6")"
for tr in "$WORK/empty-root" "$WORK/no-such-root"; do
  KIT_METRICS_TRANSCRIPTS="$tr" km "$WEB_A" "$R6" context
  code "no files (${tr##*/}): exit 0" 0
  has "no files (${tr##*/}): says so" 'no sessions yet'
  KIT_METRICS_TRANSCRIPTS="$tr" km "$WEB_A" "$R6" context --json
  code "no files (${tr##*/}), --json: exit 0" 0
  one_doc "no files (${tr##*/}), --json"
  eq "no files (${tr##*/}), --json: no sessions, none skipped" "$(q '[([.rows[].count] | add // 0), .skipped]')" '[0,0]'
done

# ==== --since =============================================================================================================
RS7="$WORK/r7" T7="$WORK/tr7"
web_repo "$RS7"
E7="$T7/$(enc "$RS7")"
simple "$E7/old.jsonl" 100 2026-11-09T23:59:59.000Z
agent "$E7/old" a1 planner 11 2026-11-10T00:00:00.000Z          # its session started the day before
{ asst z 0 0 0 2026-11-08T12:00:00.000Z; asst a 200 0 0 2026-11-10T00:00:00.000Z; } > "$E7/first-usable.jsonl"
{ asst a 300 0 0 2026-11-09T12:00:00.000Z; asst b 900000 0 0 2026-11-12T12:00:00.000Z; } > "$E7/spans.jsonl"
simple "$E7/new.jsonl" 400 2026-11-12T12:00:00.000Z
asst a 500 0 0 | jq -c 'del(.timestamp)' > "$E7/no-time.jsonl"
simple "$E7/bad-time.jsonl" 600 'last tuesday'
export KIT_METRICS_TRANSCRIPTS="$T7"
km "$WEB_A" "$RS7" context --json
eq "without --since a missing timestamp doesn't matter" "$(q '[.rows[0].count, .skipped]')" '[6,0]'
km "$WEB_A" "$RS7" context --since 2026-11-10 --json
code "--since: exit 0" 0
one_doc "--since"
eq "--since: inclusive, on the date of the first usable record" "$(row main)" '[2,200,400,200,400,0,0]'
eq "--since: a subagent goes by its own date" "$(row planner)" '[1,11,11,11,11,0,0]'
eq "--since: files with no readable timestamp are skipped and counted; older ones aren't" "$(q .skipped)" 2
km "$WEB_A" "$RS7" context --json --since 2026-11-11
eq "--since, in the other order, a day later" "$(q '[.rows[] | select(.count > 0) | [.kind, .count, .start.median]]')" '[["main",1,400]]'
rm -f "$E7/no-time.jsonl" "$E7/bad-time.jsonl"
km "$WEB_A" "$RS7" context --since 2026-12-01 --json
code "--since after every session: usable files, so exit 0" 0
eq "--since after every session: no sessions, none skipped" "$(q '[([.rows[].count] | add // 0), .skipped]')" '[0,0]'

# ==== R7: bad arguments, and outside a kit repo ===========================================================================
usage2() {  # usage2 <label> <args...>: exit 2, nothing on stdout, something on stderr
  local l=$1; shift
  km "$WEB_A" "$RS7" "$@"
  code "R7: $l: exit 2" 2
  if [[ ! -s "$OUT" && -s "$ERR" ]]; then ok; else bad "R7: $l: empty stdout, and a reason on stderr"; fi
}
usage2 "month 13" context --since 2026-13-01
usage2 "February 30" context --since 2026-02-30
usage2 "month 13 with --json" context --json --since 2026-13-01
usage2 "a date with a time" context --since 2026-11-10T00:00:00Z
usage2 "an empty date" context --since ''
usage2 "--since with no value" context --since
usage2 "an unknown flag" context --bogus
usage2 "an extra argument" context extra
usage2 "an extra argument after a good flag" context --json extra
km "$WEB_A" "$RS7" context --since 2026-11-10
code "R7: the nearest good call: exit 0" 0
mkdir -p "$WORK/plain"
km "$WEB_A" "$WORK/plain" context
code "R7: outside a kit-enabled repo: exit 1" 1
km "$WS_A" "$WORK/plain" context --json
code "R7: outside a kit-enabled workspace: exit 1" 1

# ==== R27: --help =========================================================================================================
km "$WEB_A" "$WORK/plain" --help
code "R27: --help: exit 0" 0
has "R27: --help lists kit-metrics context" 'kit-metrics context'
has "R27: --help still lists report" 'kit-metrics report'

# ==== R4 [PROPERTY]: no text from a transcript reaches the output =========================================================
# Each case plants one marker, with awkward text around it, in every text field of a session, its subagent and the
# subagent's metadata, in an agentType that fails the pattern, and in a line that isn't JSON. The marker's letters and
# digits must appear nowhere on stdout or stderr, in either form, and every case must still be counted.
P4="$WORK/p4" T4="$WORK/tr4"
web_repo "$P4"
E4="$T4/$(enc "$P4")"
DECO=('' ' ' '"' "\\" '$(' '`' '|' '%s' '<b>' "'" '"usage"' '"type":"api-request-blob"' $'\t' $'\n' $'\e[31m' ', ')
LET=abcdefghijklmnopqrstuvwxyz
RS=$SEED r4_cases=0 r4_bad=0 G4=20
for g in 0 1 2 3 4 5; do
  rm -rf "$T4"; mkdir -p "$E4"
  declare -A r4_val=()
  for ((i = 1; i <= G4; i++)); do
    n=$((g * G4 + i)) core="Qz${n}m"
    for _ in 1 2 3 4 5 6 7 8; do rnd 26; core+=${LET:RN:1}; done
    rnd "${#DECO[@]}"; pre=${DECO[RN]}; rnd "${#DECO[@]}"; suf=${DECO[RN]}
    val="$pre$core$suf"
    case $(( (n - 1) % 8 )) in
      0) bt="bad/$core" ;; 1) bt="$core with spaces" ;; 2) bt="$core"$'\n' ;; 3) bt="planner"$'\n'"$core" ;;
      4) bt="$n80$core" ;; 5) bt="\$($core)" ;; 6) bt="$core|x" ;; *) bt="${core}é" ;;
    esac
    r4_val[$core]="case $n: field value $(printf '%q' "$val"), agentType $(printf '%q' "$bt")"
    f="$E4/s$n"
    mkdir -p "$f/subagents"
    jq -nc --arg m "$val" --arg bt "$bt" '
      def u($n): {input_tokens: $n, cache_read_input_tokens: 0, cache_creation_input_tokens: 0, output_tokens: 1, service_tier: $m, ($m): $m};
      def lines($side): {type: "user", isSidechain: $side, sessionId: $m, uuid: $m, cwd: $m, gitBranch: $m, message: {role: "user", content: $m}},
        {type: "assistant", isSidechain: $side, sessionId: $m, uuid: $m, requestId: $m, timestamp: "2026-11-20T12:00:00Z", agentType: $bt,
          message: {id: $m, model: $m, stop_reason: $m, usage: u(100), content: [{type: "text", text: $m}, {type: "thinking", thinking: $m},
            {type: "tool_use", id: $m, name: $m, input: {command: $m, file_path: $m, subagent_type: $bt}}]}},
        {type: "assistant", isSidechain: $side, timestamp: $m, message: {id: ("b" + $m), model: $bt, usage: (u(50) | .input_tokens = $m)}},
        {type: "user", isSidechain: $side, toolUseResult: $m, ($m): $m, message: {content: [{type: "tool_result", tool_use_id: $m, content: $m},
          {type: "tool_result", content: [{type: "text", text: $m}, {type: $m, text: $m}]}]}},
        {type: "api-request-blob", body: $m, message: {content: [{type: "tool_result", content: $m}]}},
        {type: $m, message: {usage: $m, content: $m}}, {type: "summary", summary: $m, usage: $m};
      {main: [lines(false)], sub: [lines(true)], meta: {agentType: $bt, description: $m, toolUseId: $m, ($m): $m}}' > "$WORK/case.json"
    jq -c '.main[]' "$WORK/case.json" > "$f.jsonl"
    printf '{"type":"assistant","usage" %s\n' "$core" >> "$f.jsonl"
    jq -c '.sub[]' "$WORK/case.json" > "$f/subagents/agent-a.jsonl"
    jq -c '.meta' "$WORK/case.json" > "$f/subagents/agent-a.meta.json"
    # A session that can't be used, so that whatever is said about skipped files is checked too.
    printf '{"type":"assistant","message":{"usage":"%s"}} %s\n' "$core" "$core" > "$E4/u$n.jsonl"
    r4_cases=$((r4_cases + 1))
  done
  why=""
  KIT_METRICS_TRANSCRIPTS="$T4" km "$WEB_A" "$P4" context --json
  cat "$OUT" "$ERR" > "$WORK/seen.txt"
  [[ "$rc" == 0 ]] || why+="--json: exit $rc; "
  v=$(q '[.skipped, (.rows | map([.kind, .count, .start.median, .peak.p90]))]')
  [[ "$v" == "[$G4,[[\"main\",$G4,100,100],[\"other\",$G4,100,100]]]" ]] || why+="--json read: ${v:-no JSON}; "
  KIT_METRICS_TRANSCRIPTS="$T4" km "$WEB_A" "$P4" context
  cat "$OUT" "$ERR" >> "$WORK/seen.txt"
  [[ "$rc" == 0 ]] || why+="text: exit $rc; "
  KIT_METRICS_TRANSCRIPTS="$T4" km "$WEB_A" "$P4" context --since 2026-11-01
  cat "$OUT" "$ERR" >> "$WORK/seen.txt"
  leaked=$(grep -aoE 'Qz[0-9]+m[a-z]{8}' "$WORK/seen.txt" | sort -u) || true
  for core in "${!r4_val[@]}"; do
    if grep -qx -- "$core" <<<"$leaked"; then r4_bad=$((r4_bad + 1)); printf '# R4 failing %s\n' "${r4_val[$core]}"; fi
  done
  if [[ -n "$why" ]]; then r4_bad=$((r4_bad + 1)); printf '# R4 group %d (seed %s): %s\n' "$g" "$SEED" "$why"; fi
  unset r4_val
done
printf '# R4 property: seed %s, %d cases\n' "$SEED" "$r4_cases"
(( r4_cases >= 100 )) && ok || { out="$r4_cases cases"; bad "R4: at least 100 cases ran"; }
eq "R4: no marker reached the output, and every case was counted (seed $SEED)" "$r4_bad" 0

# ==== R5 [PROPERTY]: hostile numbers run nothing and aren't read ==========================================================
# A case puts one value in one numeric field. Its session has the hostile record first and last, and good ones of 100 and 300 between
# them, so a hostile record that was read would move the start or the peak; a second session holds only the hostile
# record and must count as skipped. Under set -u an unset name's subscript never runs, so HOME[...] and x[...]=1 are here
# beside a[...]: those two run wherever the value reaches arithmetic. output_tokens isn't used by the meter: only the canary is checked for it.
P5="$WORK/p5" T5="$WORK/tr5" CANARY="$WORK/canary"
web_repo "$P5"
E5="$T5/$(enc "$P5")"
VALS=("\"a[\$(touch $CANARY)]\"" "\"\$(touch $CANARY)\"" "\"\`touch $CANARY\`\"" "\"x[\$(touch $CANARY)]=1\"" "\"HOME[\$(touch $CANARY)]\"" "\"1;touch $CANARY\""
  1e400 -1 1e13 '"12"' '[]' '{}' true nan "[\"a[\$(touch $CANARY)]\"]" "{\"a[\$(touch $CANARY)]\":1}")
RS=$SEED r5_cases=0 r5_bad=0
for ((g = 0; g < 30; g++)); do
  rm -rf "$T5" "$CANARY"; mkdir -p "$E5"
  desc="" used=0
  for name in input cread cwrite output; do
    if (( g < ${#VALS[@]} )); then v=${VALS[g]}
    else
      rnd 3
      case $RN in
        0) rnd 9; v="$((RN + 1))e$((13 + g % 7))" ;;
        1) rnd 900; v="-$((RN + 1))" ;;
        *) rnd "${#LET}"; v="\"${LET:RN:1}[\$(touch $CANARY)]=1\"" ;;
      esac
    fi
    desc+="$name=$v; "
    in=5 cr=6 cw=7 ot=8
    case $name in input) in=$v ;; cread) cr=$v ;; cwrite) cw=$v ;; output) ot=$v ;; esac
    h=$(printf '{"type":"assistant","timestamp":"%s","message":{"id":"h","usage":{"input_tokens":%s,"cache_read_input_tokens":%s,"cache_creation_input_tokens":%s,"output_tokens":%s}}}' "$D0" "$in" "$cr" "$cw" "$ot")
    r5_cases=$((r5_cases + 1))
    if [[ "$name" == output ]]; then
      mkdir -p "$E5/s-input/subagents"
      printf '%s\n' "$h" > "$E5/s-input/subagents/agent-o.jsonl"
      printf '{"agentType":"planner"}\n' > "$E5/s-input/subagents/agent-o.meta.json"
      continue
    fi
    used=$((used + 1))
    { printf '%s\n' "$h"; asst a 100 0 0; asst b 300 0 0; printf '%s\n' "$h"; } > "$E5/s-$name.jsonl"
    printf '%s\n' "$h" > "$E5/only-$name.jsonl"
  done
  why=""
  KIT_METRICS_TRANSCRIPTS="$T5" km "$WEB_A" "$P5" context --json
  [[ "$rc" == 0 ]] || why+="exit $rc; "
  v=$(row main)
  [[ "$v" == "[$used,100,100,300,300,0,0]" ]] || why+="main ${v:-no row}; "
  # The output_tokens subagent may be read or skipped, never both and never neither.
  v=$(q --argjson n "$used" '(.skipped - $n) + ([.rows[] | select(.kind == "planner") | .count] | add // 0)')
  [[ "$v" == 1 ]] || why+="skipped $(q .skipped); "
  KIT_METRICS_TRANSCRIPTS="$T5" km "$WEB_A" "$P5" context --since 2026-11-01
  [[ "$rc" == 0 ]] || why+="text: exit $rc; "
  [[ ! -e "$CANARY" ]] || why+="the canary was created; "
  if [[ -n "$why" ]]; then
    r5_bad=$((r5_bad + 1)); printf '# R5 failing group %d (seed %s): %s\n#   values: %s\n' "$g" "$SEED" "$why" "$desc"
  fi
done
printf '# R5 property: seed %s, %d cases\n' "$SEED" "$r5_cases"
(( r5_cases >= 100 )) && ok || { out="$r5_cases cases"; bad "R5: at least 100 cases ran"; }
eq "R5: no hostile number ran a command or was read, and each was counted (seed $SEED)" "$r5_bad" 0

rm -rf "$T5" "$CANARY"; mkdir -p "$E5"
simple "$E5/good.jsonl" 100
k=0
for v in "a[\$(touch $CANARY)]" "HOME[\$(touch $CANARY)]" "x[\$(touch $CANARY)]=1" "\$(touch $CANARY)" "\`touch $CANARY\`"; do
  k=$((k + 1)); simple "$E5/t$k.jsonl" 900001 "$v"
done
KIT_METRICS_TRANSCRIPTS="$T5" km "$WEB_A" "$P5" context --since 2026-11-01 --json
code "R5: hostile timestamps with --since: exit 0" 0
eq "R5: hostile timestamps are skipped and counted" "$(q '[.rows[0].count, .rows[0].peak.p90, .skipped]')" '[1,100,5]'
for v in "a[\$(touch $CANARY)]" "HOME[\$(touch $CANARY)]"; do
  KIT_METRICS_TRANSCRIPTS="$T5" km "$WEB_A" "$P5" context --since "$v"
  code "R5: a hostile --since, ${v%%\[*}[...]: exit 2" 2
done
[[ ! -e "$CANARY" ]] && ok || { out="$CANARY exists"; bad "R5: no timestamp or --since ran a command"; }

finish

#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # jq programs, and hostile text that must not expand here
# `tools/agent-eval.sh compare <before> <after> --rule diet|briefs` (core-0-10-0-measure T5: R22 to R25, R29).
#
# The limits are the user's (core-0-10-0 D-3 A). Each is pinned at its exact value and one step past it.
#
# The contract pinned here, which T7 writes files for:
#   A label is [a-z0-9][a-z0-9.-]{0,63}, read from .agent/eval/<label>.json of the checkout the script is in.
#   Verdict: stdout has one line that holds KEEP or DROP: "KEEP" alone, or "DROP" first, then "rule <n>" for each
#     rule that failed. Exit 0 or 1. A refusal: exit 2, the reason on stderr, and neither word anywhere.
#   Rows: one a task, starting with its id, and one starting with "total". In each, a before value comes ahead of its
#     after value. The total's cost is the median of the tasks' medians. Every median is nearest rank, over all tries.
#   The file, all fields required, any other field ignored:
#     schema 1 · label · core_commit, harness_commit (40 hex) · tasks_sum (sha256, 64 hex) · cli_version (one line)
#     models, tasks (lists of different ids, not empty) · text_bytes, tries (whole, 1 or more) · spent_usd (0 or more)
#     records: task · try (1 to tries) · state passed|failed|not-run · check ([a-z0-9-]{1,40} when failed, null when
#       passed) · usd (0 or more) · seconds, start_tokens, peak_tokens, tool_result_tokens (whole, 0 or more) · models
#       (as above; empty only when not-run)
#     Every number is a JSON number no larger than 1e12. A model id may end in [1m], as the CLI prints it.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN
WORK=$(cd "$WORK" && pwd -P)
canary="$WORK/canary"
T="$WORK/t"; mkdir -p "$T"   # the TMPDIR of what's under test, so leftovers show
err=""

# A plain directory with only tools/: compare needs no history and nothing else of the core (R29).
root="$WORK/plain"; mkdir -p "$root/.agent/eval"
cp -R "$CORE/tools" "$root/tools" || { out="copy failed"; bad "copy the tools"; finish; exit 1; }
AE="$root/tools/agent-eval.sh"
E="$root/.agent/eval"
B=sweep.b4 A=af-1
cd "$WORK" || exit 1

split() {  # split <cmd...>: stdout in $so, stderr in $err, both in $out, the status in $rc
  so=$(TMPDIR="$T" timeout 60 "$@" 2>"$WORK/err" </dev/null); rc=$?; err=$(<"$WORK/err"); out="$so"$'\n'"$err"
}

# ---- result files: ten tasks by three tries, all passed, then edited with jq
defs='
  def pass(t; n): .records |= map(if .task == t then
    (if .try <= n then .state = "passed" | .check = null else .state = "failed" | .check = "hidden-tests" end) else . end);
  def usd(t; a): .records |= map(if .task == t then .usd = a[.try - 1] else . end);
  def allusd(x): .records |= map(.usd = x);
  def five(x; y): .tasks[:5] as $low | .records |= map(.usd = (if .task | IN($low[]) then x else y end));
  def size(tasks; n): .tasks = tasks | .tries = n | .records[0] as $r
    | .records = [tasks[] as $t | range(1; n + 1) as $i | $r | .task = $t | .try = $i];
  def rec(t; n): (.records[] | select(.task == t and .try == n));
'
base=$(jq -n "$defs"'
  { schema: 1, label: "x", core_commit: ("ab" * 20), harness_commit: ("cd" * 20), tasks_sum: ("ef" * 32),
    cli_version: "2.1.358 (Claude Code)", models: ["model-a", "model-b[1m]"], text_bytes: 10000, spent_usd: 30.5,
    records: [{ state: "passed", check: null, usd: 1, seconds: 60, start_tokens: 20000, peak_tokens: 50000,
      tool_result_tokens: 9000, models: ["model-a", "model-b[1m]"] }] }
  | size([range(0; 10) | "task-" + ("abcdefghij"[.:. + 1])]; 3)') || { out="$base"; bad "the base result file"; finish; exit 1; }

put() {  # put <label> [<jq edit>]
  jq --arg l "$1" "$defs .label = \$l | ${2:-.}" <<<"$base" > "$E/$1.json" || { out="$2"; bad "the test's own edit works"; }
}
# after: 7,000 bytes and $0.90 a try, which sits exactly on both limits, so each rule passes until a case breaks it.
AFTER='.text_bytes = 7000 | allusd(0.9)'
both() { put "$B" "$1"; put "$A" "$AFTER | $2"; }

words() { grep -cE 'KEEP|DROP' <<<"$1"; }
compare() { split "$AE" compare "$B" "$A" --rule "$1"; }
always() { has "$1: says what 30 tries can show (R25)" '30 tries.*clear.*small'; }
keep() {  # keep <name> <rule>
  compare "$2"; code "$1 ($2) exits 0" 0
  if [[ "$(grep -E 'KEEP|DROP' <<<"$so")" == KEEP && "$(words "$out")" == 1 ]]; then ok; else bad "$1 ($2): one line, KEEP"; fi
  always "$1"
}
drop() {  # drop <name> <rule> <failed rules, as "1 3">
  local line; compare "$2"; code "$1 ($2) exits 1" 1
  line=$(grep -E 'KEEP|DROP' <<<"$so")
  if [[ "$line" == DROP* && "$line" != *KEEP* && "$(words "$out")" == 1 ]]; then ok; else bad "$1 ($2): one line, DROP"; fi
  if [[ "$(grep -oE 'rule [0-9]+' <<<"$line" | sort -u | cut -d' ' -f2 | paste -sd' ' -)" == "$3" ]]; then ok
  else bad "$1 ($2): names rules $3 and no other"; fi
  always "$1"
}
refused() {  # refused <name> <reason>: judges the last split
  code "$1 exits 2" 2
  if [[ "$(words "$out")" == 0 ]]; then ok; else bad "$1: neither verdict word"; fi
  if [[ -n "$err" ]] && grep -qiE -- "$2" <<<"$err" && ! grep -q 'unknown command' <<<"$err"; then ok; else bad "$1 says why (wanted /$2/ on stderr)"; fi
  if [[ -e "$canary" ]]; then bad "$1 ran something"; rm -f "$canary"; else ok; fi
}
refuse() { split "$AE" compare "$B" "$A" --rule diet; refused "$1" "$2"; }

# ---- help and usage
split "$AE" --help; code "--help exits 0" 0
has "--help names compare" 'agent-eval\.sh compare <before> <after> --rule diet\|briefs'
both . .
usage() {  # usage <name> <reason> <args...>
  local n=$1 r=$2; shift 2
  split "$AE" compare "$@"; refused "usage: $n" "$r"; eq "usage: $n prints nothing on stdout" "$so" ""
}
usage "no arguments" .
usage "one label" . "$B" --rule diet
usage "three labels" . "$B" "$A" "$A" --rule diet
usage "no --rule" rule "$B" "$A"
usage "--rule with no value" rule "$B" "$A" --rule
usage "an empty rule" rule "$B" "$A" --rule ""
usage "an unknown rule" rule "$B" "$A" --rule both
usage "a rule in capitals" rule "$B" "$A" --rule KEEP
usage "an unknown flag" . "$B" "$A" --rule diet --force

# Each bad label has a good file where the path would lead, so only the label itself can refuse it.
l64=$(printf 'a%.0s' {1..64})
mkdir -p "$E/sub" "$E/.."; cp "$E/$A.json" "$root/.agent/up.json"
for x in "sub/x" "-x" ".x" "Af" "a_b" "a b" "a${l64}" "DROP" $'af-1\n'; do cp "$E/$A.json" "$E/$x.json"; done
for x in "../up" "sub/x" "$E/$A" "-x" ".x" "Af" "a_b" "a b" "a${l64}" "DROP" $'af-1\n' "" "../eval/$A"; do
  usage "the label '$x' after" . "$B" "$x" --rule diet
  usage "the label '$x' before" . "$x" "$A" --rule diet
done
cp "$E/$A.json" "$E/$l64.json"; split "$AE" compare "$B" "$l64" --rule diet
hasnt "a label of 64 characters is a label" "not a label|bad label|invalid label"
put "$l64" "$AFTER"; split "$AE" compare "$B" "$l64" --rule diet; code "and compares" 0
put 0 "$AFTER"; split "$AE" compare "$B" 0 --rule diet; code "a label of one digit compares" 0
usage "no such file after" no-such "$B" no-such --rule diet
usage "no such file before" no-such no-such "$A" --rule diet

# ---- what it prints (R22): every value differs, tries differ within a task, records arrive in any order
both 'pass("task-c"; 2) | usd("task-c"; [7.77, 0.41, 0.12])
    | rec("task-c"; 1).start_tokens = 31001 | rec("task-c"; 2).start_tokens = 39009 | rec("task-c"; 3).start_tokens = 35005
    | rec("task-c"; 1).tool_result_tokens = 8108 | rec("task-c"; 2).tool_result_tokens = 1101 | rec("task-c"; 3).tool_result_tokens = 4104
    | .records |= (sort_by(.try) | reverse)' \
  'pass("task-c"; 1) | usd("task-c"; [0.05, 6.66, 0.32])
    | rec("task-c"; 1).start_tokens = 26006 | rec("task-c"; 2).start_tokens = 22002 | rec("task-c"; 3).start_tokens = 28008
    | rec("task-c"; 1).tool_result_tokens = 3303 | rec("task-c"; 2).tool_result_tokens = 9909 | rec("task-c"; 3).tool_result_tokens = 2202
    | .records |= map(if .task == "task-c" then . else .start_tokens = 15000 | .tool_result_tokens = 6000 end)'
keep "a full table" diet
table=$so
row() {  # row <name> <first word> <before> <after>
  out=$table
  if grep -E -- "^$2[[:space:]]" <<<"$table" | grep -qE -- "(^|[^0-9.])$3([^0-9.].*[^0-9.]|[^0-9.])$4([^0-9.]|$)"; then ok
  else bad "row $2: $1 (wanted $3, then $4)"; fi
}
row passes task-c 2 1; row "median cost" task-c '0\.410*' '0\.320*'
row "start tokens" task-c 35005 26006; row "tool-result tokens" task-c 4104 3303
row passes total 29 28; row "median cost" total '1(\.0+)?' '0\.90*'
row "start tokens" total 20000 15000; row "tool-result tokens" total 9000 6000
eq "one row a task" "$(grep -cE '^task-[a-j][[:space:]]' <<<"$table")" 10
eq "and one total" "$(grep -cE '^total[[:space:]]' <<<"$table")" 1

# ---- rule 1: total passes
two='pass("task-a"; 2) | pass("task-b"; 2)'
three="$two"' | pass("task-c"; 2)'
both . "$two"; keep "2 passes fewer" diet; keep "2 passes fewer" briefs
both . "$three"; drop "3 passes fewer" diet 1; drop "3 passes fewer" briefs 1
both "$three" "$three"' | pass("task-d"; 2) | pass("task-e"; 2)'; keep "2 fewer from 27" diet
both "$three" "$three"' | pass("task-d"; 2) | pass("task-e"; 2) | pass("task-f"; 2)'; drop "3 fewer from 27" diet 1
both "$three" .; keep "3 passes more" diet

# ---- rule 2: a task that passed 3 of 3
both . 'pass("task-j"; 2)'; keep "3 of 3 to 2" diet
both . 'pass("task-j"; 1)'; drop "3 of 3 to 1" diet 2; drop "3 of 3 to 1" briefs 2
both 'pass("task-a"; 2)' 'pass("task-j"; 0)'; drop "3 of 3 to none, one gained elsewhere" diet 2
both 'pass("task-j"; 2)' 'pass("task-j"; 0)'; keep "2 of 3 to none" diet
both 'pass("task-j"; 1)' 'pass("task-j"; 0)'; keep "1 of 3 to none" diet

# ---- rule 3: the kit's own text
text() {  # text <before> <largest after that keeps>
  both ".text_bytes = $1" ".text_bytes = $2"; keep "text $1 to $2" diet
  both ".text_bytes = $1" ".text_bytes = $(($2 + 1))"; drop "text $1 to $(($2 + 1))" diet 3
}
text 10000 7000; text 11942 8359; text 10001 7000; text 1290 903; text 1310 917
both . '.text_bytes = 10000'; drop "the same text" diet 3; keep "the same text" briefs
both . '.text_bytes = 20000'; drop "more text" diet 3; keep "more text" briefs

# ---- rule 4: median cost, or passes. No pass is gained here, so cost decides.
cost() {  # cost <name> <before> <dearest after that keeps> <cheapest that drops>
  both "allusd($2)" "allusd($3)"; keep "cost $1: $2 to $3" briefs
  both "allusd($2)" "allusd($4)"; drop "cost $1: $2 to $4" briefs 4
}
cost "exactly 10%" 1 0.9 0.900001
cost "a sum that isn't exact, before" 0.30000000000000004 0.27 0.270001
cost "a sum that isn't exact, after" 0.7 0.6300000000000001 0.630001
cost "times 0.9 is below the limit" 3.3 2.97 2.970001
cost "a millionth lost by cutting off" 4.1 3.69 3.690001
cost "10% isn't a whole millionth" 1.000001 0.9 0.900001
cost "less than a millionth is rounded" 1.0000004 0.9000004 0.9000006
cost "a few millionths" 0.000011 0.000009 0.00001
both . 'allusd(1)'; drop "the same cost" briefs 4; keep "the same cost" diet
both . 'allusd(2)'; drop "a higher cost" briefs 4; keep "a higher cost" diet

up2='pass("task-a"; 2) | pass("task-b"; 2)'
both "$up2" 'allusd(1)'; drop "no cheaper, 2 passes more" briefs 4
both "$three" 'allusd(1)'; keep "no cheaper, 3 passes more" briefs
both "$three" 'allusd(5)'; keep "much dearer, 3 passes more" briefs
both . "$two"; keep "cheaper, 2 passes fewer" briefs

# Nearest rank: of ten tasks the fifth, never the mean of the fifth and sixth. And it's the median of the tasks' medians.
both 'five(1; 5)' 'five(0.9; 5)'; keep "the fifth task's cost decides" briefs
both 'five(5; 1) | .tasks |= reverse | .records |= reverse' 'five(5; 0.9)'; keep "in any order" briefs
both 'five(1; 5) | (.records[] | select(.usd == 1 and .try == 3)).usd = 5' 'five(0.9; 5) | (.records[] | select(.usd == 0.9 and .try == 1)).usd = 5'
keep "the median of medians, not of every try" briefs
both . 'five(0.1; 1) | usd("task-a"; [1, 1, 1])'; drop "four tasks far cheaper" briefs 4
both . '.records |= map(.usd = [0.1, 0.9, 50][.try - 1])'; keep "one dear try in each task" briefs
both . '.records |= map(.usd = [0, 0.900001, 0][.try - 1]) | .records |= map(if .try == 3 then .usd = 9 else . end)'; drop "one free try in each task" briefs 4
both . 'pass("task-a"; 2) | (.records[] | select(.state == "failed")).usd = 0.9'; keep "a failed try's cost counts" briefs
both . '.records |= map(if .try > 2 then .usd = 0.1 else .usd = 0.95 end) | pass("task-a"; 2)'; drop "a failed try's cost doesn't stand alone" briefs 4

# ---- rules are independent: every one that failed is named
one='pass("task-a"; 1)'
r12='pass("task-a"; 1) | pass("task-b"; 2)'
both . "$r12"; drop "rules 1 and 2" diet "1 2"; drop "rules 1 and 2" briefs "1 2"
both . "$three | .text_bytes = 7001"; drop "rules 1 and 3" diet "1 3"; drop "rule 3 isn't for briefs" briefs 1
both . "$one | .text_bytes = 7001"; drop "rules 2 and 3" diet "2 3"
both . "$three | allusd(1)"; drop "rules 1 and 4" briefs "1 4"; drop "rule 4 isn't for the diet" diet 1
both . "$one | allusd(1)"; drop "rules 2 and 4" briefs "2 4"
both . "$r12 | .text_bytes = 7001 | allusd(1)"; drop "all that apply" diet "1 2 3"; drop "all that apply" briefs "1 2 4"
both . '.text_bytes = 7001 | allusd(1)'; drop "3 and 4 both broken" diet 3; drop "3 and 4 both broken" briefs 4

# ---- another CLI version warns, and changes nothing else (R24)
both . .; keep "the same CLI" diet; hasnt "the same CLI: no warning" '[Ww]arn'
both . '.cli_version = "2.1.360 (Claude Code)"'; keep "another CLI" diet
has "another CLI: a warning" '[Ww]arn'; has "another CLI: the one before" '2\.1\.358'; has "another CLI: the one after" '2\.1\.360'
both . '.cli_version = "2.1.360 (Claude Code)" | .text_bytes = 7001'; drop "another CLI" diet 3; has "another CLI: a warning beside a drop" '[Ww]arn'

# ---- what may differ
both . '.models |= reverse | .records |= map(.models |= reverse)'; keep "models in another order" diet
both . '.harness_commit = ("12" * 20) | .core_commit = ("34" * 20) | .spent_usd = 0'; keep "other commits, and another spend" diet
both . '.complete = false | .note = "KEEP" | .records[3].extra = "DROP"'; keep "fields it doesn't know, a stored flag among them" diet
both . '.records[4] += { usd: 0, seconds: 0, start_tokens: 0, peak_tokens: 0, tool_result_tokens: 0 }'; keep "a try of zeros" diet
split env CLAUDECODE=1 HAWTHORNE_RUN=x "$AE" compare "$B" "$A" --rule diet; code "compare works in a session, where the lead reads it" 0

# ---- not ten tasks by three tries: a note, not a refusal
note='limits were set for 30 tries'
both . .; keep "ten by three" diet; hasnt "ten by three: no note" "$note"
sized() { both "size($2; $3)" "size($2; $3) | allusd(0.9)"; keep "$1" diet; has "$1: a note" "$note"; }
sized "nine by three" '.tasks[:9]' 3
sized "ten by two" .tasks 2
sized "five by six, 30 tries another way" '.tasks[:5]' 6
sized "one by one" '["solo"]' 1
both 'size(["solo", "duo"]; 2)' 'size(["solo", "duo"]; 2) | .text_bytes = 7001'; drop "two by two" diet 3; has "a note beside a drop too" "$note"
both 'size(["solo", "duo"]; 2)' 'size(["solo", "duo"]; 2) | pass("solo"; 0)'; keep "2 of 2 to none isn't rule 2" diet
both 'size(["solo", "duo"]; 6) | pass("solo"; 3)' 'size(["solo", "duo"]; 6) | pass("solo"; 1)'; keep "3 of 6 to 1 isn't rule 2" diet
# Even counts: nearest rank takes the lower of two, for tries and for tasks.
both 'size(["solo", "duo"]; 2) | .records |= map(.usd = [1, 3][.try - 1])' 'size(["solo", "duo"]; 2) | .records |= map(.usd = [0.9, 9][.try - 1])'
keep "the lower of two tries" briefs

# ---- the sweeps differ, or one isn't complete (R24)
differ() { both . "$2"; refuse "after: $1" "$3"; put "$B" "$2"; put "$A" "$AFTER"; refuse "before: $1" "$3"; }
incomplete='incomplete|not complete|missing|not.run'
differ "a missing try" 'del(rec("task-j"; 3))' "$incomplete"
differ "no records" '.records = []' "$incomplete"
differ "a missing try, flagged complete" 'del(rec("task-e"; 2)) | .complete = true' "$incomplete"
notrun='.state = "not-run" | .check = null | .usd = 0 | .seconds = 0 | .start_tokens = 0 | .peak_tokens = 0 | .tool_result_tokens = 0 | .models = []'
differ "a try not run" "rec(\"task-b\"; 1) |= ($notrun)" "$incomplete"
differ "a try not run that cost something" '(rec("task-b"; 1)) |= (.state = "not-run" | .check = null)' "$incomplete"
differ "a task fewer" '.tasks[9] as $t | .tasks |= .[:9] | .records |= map(select(.task != $t))' task
differ "another task" '.tasks[9] = "task-z" | .records |= map(if .task == "task-j" then .task = "task-z" else . end)' task
differ "another number of tries" 'size(.tasks; 4)' 'tries'
differ "another tasks' checksum" '.tasks_sum = ("01" * 32)' 'sum'
differ "another model" '.models[0] = "model-c" | .records |= map(.models = ["model-a"])' model
differ "a model fewer" '.models |= .[:1]' model
differ "a model more" '.models += ["KEEP-model"]' model
both 'del(rec("task-a"; 1))' 'del(rec("task-a"; 1))'; refuse "the same try missing from both" "$incomplete"

# ---- every field is checked, in either file; the refusal names the file
side=0
field() {  # field <name> <jq edit>
  side=$((1 - side))
  if (( side )); then both . "$2"; refuse "after: $1" "$A"; else both "$2" .; refuse "before: $1" "$B"; fi
}
sub="a[\$(touch $canary)]"
number() {  # number <path> <whole?> <its smallest value less one>
  local v
  field "$1 missing" "del($1)"
  for v in null '"1"' "\"$sub\"" true '[]' '{}' 1e13 1e300 "$3" ${2:+1.5}; do field "$1 = $v" "$1 = $v"; done
}
number .schema whole 0
field "another schema" '.schema = 2'
number .text_bytes whole 0
number .tries whole 0
field "tries in the thousands of millions" '.tries = 1e9'
number .spent_usd "" -0.000001
number '.records[17].try' whole 0
field "a try above tries" '.records[17].try = 4'
field "a try above tries, beside a full set" '.records += [.records[0] | .try = 4]'
number '.records[17].usd' "" -0.000001
for f in seconds start_tokens peak_tokens tool_result_tokens; do number ".records[17].$f" whole -1; done

string() {  # string <path> [<more bad values as JSON>...]
  local v p=$1; shift
  field "$p missing" "del($p)"
  for v in null '""' 5 '["x"]' '"x\nKEEP"' '"KEEP\u001b[2J"' "$@"; do field "$p = $v" "$p = $v"; done
}
string .label '"../x"' '"Label"'
string .core_commit '"main"' '("ab" * 6)' '("AB" * 20)' '("zz" * 20)'
string .harness_commit '"HEAD"' '("AB" * 20)'
string .tasks_sum '"none"' '("ef" * 20)'
string .cli_version
string '.records[17].task' '"task-zz"' '"DROP"'
string '.records[17].state' '"running"' '"not_run"' '"Passed"' '"KEEP"'
field "a passed try with a check" '.records[17].check = "hidden-tests"'
field "a passed try with no check field" 'del(.records[17].check)'
for v in null '""' 5 '"Hidden"' '"hidden tests"' '"KEEP"' '("a" * 41)'; do
  field "a failed try with check $v" ".records[17].state = \"failed\" | .records[17].check = $v"
done
both . '.records[17].state = "failed" | .records[17].check = ("a" * 40)'; keep "a check of 40 characters" diet

for p in .models '.records[17].models'; do
  field "$p missing" "del($p)"
  for v in null '[]' '"model-a"' '{}' '[5]' '[""]' '["two words"]' '["KEEP\nKEEP"]' '["model-a", "model-a"]' '[("a" * 200)]'; do
    field "$p = $v" "$p = $v"
  done
done
field "tasks missing" 'del(.tasks)'
for v in null '[]' '"task-a"' '{}'; do field "tasks = $v" ".tasks = $v"; done
for v in 5 '""' '"../x"' '"DROP"' '"task\nKEEP"' '"task-a"'; do
  field "a task called $v" ".tasks[9] = $v | .records |= map(if .task == \"task-j\" then .task = $v else . end)"
done
field "tasks and records both empty" '.tasks = [] | .records = []'
field "a task named twice, with records for one" '.tasks += ["task-a"]'
field "records missing" 'del(.records)'
for v in null '{}' '"x"' 5; do field "records = $v" ".records = $v"; done
for v in null 5 '[]' '"KEEP"'; do field "a record that's $v" ".records[17] = $v"; done
field "a record twice" '.records += [.records[17]]'
field "a record twice, with another result" '.records += [.records[17] | .state = "failed" | .check = "hidden-tests"]'
field "a record twice in place of another" '.records[18] = .records[17]'
field "a record for a task that isn't listed" '.records += [.records[17] | .task = "task-zz"]'

# Numbers jq reads that aren't JSON's, or that overflow
raw() {  # raw <name> <text> <replacement>
  both . .
  if ! grep -qF -- "$2" "$E/$A.json"; then out=$2; bad "the test finds its own text"; fi
  local whole; whole=$(<"$E/$A.json"); printf '%s\n' "${whole/"$2"/"$3"}" > "$E/$A.json"; refuse "after: $1" "$A"
}
raw "a cost of nan" '"usd": 0.9' '"usd": nan'
raw "a cost of NaN" '"usd": 0.9' '"usd": NaN'
raw "a cost past what a number holds" '"usd": 0.9' '"usd": 1e1000'
raw "a text size of -nan" '"text_bytes": 7000' '"text_bytes": -nan'

whole_file() { both . .; printf '%s' "$2" > "$E/$A.json"; refuse "after: $1" "$A"; both . .; printf '%s' "$2" > "$E/$B.json"; refuse "before: $1" "$B"; }
whole_file "an empty file" ""
whole_file "a file that isn't JSON" "KEEP { not json"
whole_file "a file cut short" "${base:0:900}"
whole_file "a list" "[$base]"
whole_file "null" null
whole_file "two documents" "$base"$'\n'"$base"
whole_file "a document, then rubbish" "$base KEEP"
both . .; rm "$E/$A.json"; mkdir "$E/$A.json"; refuse "after: a directory" "$A"; rmdir "$E/$A.json"

# ---- it reads its own checkout's results, wherever it's called from (R29)
kitrepo="$WORK/kitrepo"; mkdir -p "$kitrepo/core/.agent/eval" "$kitrepo/.agent/eval"
git init -q -b main "$kitrepo"; cp -R "$CORE/tools" "$kitrepo/core/tools"
both . '.text_bytes = 7001'; cp "$E/$B.json" "$E/$A.json" "$kitrepo/.agent/eval/"   # a decoy that drops
both . .; cp "$E/$B.json" "$E/$A.json" "$kitrepo/core/.agent/eval/"
cd "$kitrepo" || exit 1
split "$kitrepo/core/tools/agent-eval.sh" compare "$B" "$A" --rule diet; code "a vendored core reads its own results, not the kit's" 0
split core/tools/agent-eval.sh compare "$B" "$A" --rule diet; code "called by a relative path too" 0
ln -s "$kitrepo/core/tools/agent-eval.sh" "$WORK/linked"
split "$WORK/linked" compare "$B" "$A" --rule diet; code "and through a link" 0
rm -r "$kitrepo/core/.agent"
split "$kitrepo/core/tools/agent-eval.sh" compare "$B" "$A" --rule diet; refused "no results in its own checkout" "$B|$A"
if [[ -e "$kitrepo/core/.agent" ]]; then bad "a refusal makes no .agent directory"; else ok; fi
cd "$WORK" || exit 1

# ---- it writes nothing
state() { find "$root" "$HOME" "$T" -printf '%p %y %s %T@\n' | LC_ALL=C sort; find "$root" -type f -exec cksum {} + | LC_ALL=C sort; }
unchanged() { eq "$1 writes nothing" "$(state)" "$before"; }
both . .; before=$(state); keep "a verdict that keeps" diet; unchanged "a verdict that keeps"
both . '.text_bytes = 7001'; before=$(state); drop "a verdict that drops" diet 3; unchanged "a verdict that drops"
both . 'del(.records[3])'; before=$(state); refuse "an incomplete sweep" "$incomplete"; unchanged "an incomplete sweep"
both . '.records[3].usd = "x"'; before=$(state); refuse "a bad file" "$A"; unchanged "a bad file"
eq "no temporary files are left" "$(find "$T" -mindepth 1 | head -n 3)" ""
finish

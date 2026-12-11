#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # jq programs and JSON paths in single quotes, never expanded by the shell
# The result schema and its checker (core-0-8-0-review T6, tasks.md T5: R9-R12, design §3 and §4). Calls the core's
# kit-info by path ("$CORE/bin/kit-info result-schema", "$CORE/bin/kit-info result-check <file>"), from $WORK, outside
# any repo; semgrep, gitleaks, bwrap, codex and the Claude CLI are stubs first on PATH, so nothing reaches the network
# or a model. Every document is synthetic, written by this script into $WORK.
#   - R9: result-schema prints lib/result/schema.json byte for byte: JSON Schema 2020-12, $id agent-kit-result/1.
#   - R10: valid review and verify documents, minimal and full, exit 0 and print nothing. Each rule broken alone exits
#     1 and prints one `<path>: <reason>` line, where <path> is jq-style: `.` for the root, else the path of the field
#     at fault, a missing one included (`.findings[0].severity`); a bad verdict word, or a kind of the wrong type, may
#     give more than one line, all at that path. Several problems print one a line, sorted. A skipped step with no
#     log passes. A missing file, a directory, an unreadable file, bad JSON, no argument and two arguments exit 2.
#     Both mocks' adapters (KIT_ADAPTER) check the same.
#   - R11 [PROPERTY]: 200 valid documents built from design §3's fields (fixed seed, printed on failure,
#     RESULT_SCHEMA_SEED overrides it) exit 0 with no output, and a one-rule mutation of each exits 1 with a line at
#     the mutated field's path. One jq call builds every mutation; each case is one kit-info call.
#   - R12: scratch copies of the core (vendored beside a copy of each mock's kit) whose schema.json adds uniqueItems,
#     or format, exit 2 naming the keyword, on a valid document and on an invalid one, and print no problem line. The
#     unedited copy checks as the core does. Nothing points kit-info at another schema: only the copy's file changes.
#   - A valid verify document over 200 KiB exits 0, and the same with one step's status broken exits 1 at its path.
#   - kit-info --help lists both verbs.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
KI="$CORE/bin/kit-info"
for t in semgrep gitleaks bwrap codex claude; do
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t" && chmod +x "$WORK/bin/$t" || exit 2
done
cd "$WORK" || exit 2
D="$WORK/docs"
mkdir -p "$D" "$WORK/prop" "$WORK/u" || exit 2
SCHEMA="$CORE/lib/result/schema.json"
SCHEMA_ID='agent-kit-result/1'

# ---- helpers ---------------------------------------------------------------------------------------------------
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
nlines() { if [[ -z "$out" ]]; then echo 0; else grep -c '' <<<"$out"; fi; }
chk() {  # chk <file> [<kit-info>]: result-check's combined output in $out, its exit in $rc
  run "${2:-$KI}" result-check "$1"
}
mk() {  # mk <name> <base file> <jq filter>: $D/<name>.json is the base with the filter applied; prints the path
  local f="$D/$1.json"
  jq -c "$3" < "$2" > "$f" || { echo "mk: jq failed on $1" >&2; return 2; }
  printf '%s\n' "$f"
}
valid() {  # valid <label> <file> [<kit-info>]: exit 0, nothing printed
  chk "$2" "${3:-}"
  code "$1: exits 0" 0
  eq "$1: prints nothing" "$out" ""
}
one() {  # one <label> <file> <path>: exit 1 and exactly one line, `<path>: <reason>` with a reason
  chk "$2"
  code "$1: exits 1" 1
  if [[ "$out" != *$'\n'* && "$out" == "$3: "?* ]]; then ok; else bad "$1: wanted one line \`$3: <reason>\`"; fi
}
at_path() {  # at_path <label> <file> <path>: exit 1, at least one line, every line `<path>: <reason>`
  chk "$2"
  code "$1: exits 1" 1
  local l n=0 stray=0
  while IFS= read -r l; do
    n=$((n + 1))
    [[ "$l" == "$3: "?* ]] || stray=$((stray + 1))
  done <<<"$out"
  if [[ -n "$out" ]] && (( n > 0 && stray == 0 )); then ok; else bad "$1: wanted only \`$3: <reason>\` lines"; fi
}
usage2() {  # usage2 <label> <args…>: exit 2, a message, and not the unknown-command refusal of a kit-info without the verb
  local label=$1; shift
  run "$KI" result-check "$@"
  code "$label: exits 2" 2
  if [[ -n "$out" ]]; then ok; else bad "$label: says why"; fi
  if grep -qF 'unknown command' <<<"$out"; then bad "$label: result-check is a known verb"; else ok; fi
  if grep -qE '^\.[^ ]*: ' <<<"$out"; then bad "$label: prints no problem line"; else ok; fi
}

# ---- the base documents (design §3) ----------------------------------------------------------------------------
cat > "$D/min-review.json" <<'EOF' || exit 2
{"schema":"agent-kit-result/1","kind":"review","verdict":"approve","summary":"approve: no findings",
 "findings":[],"second_opinion":{"name":"Codex","status":"run"}}
EOF
cat > "$D/min-verify.json" <<'EOF' || exit 2
{"schema":"agent-kit-result/1","kind":"verify","verdict":"pass","summary":"VERIFY fast: nothing to check",
 "findings":[],"steps":[]}
EOF
cat > "$D/full-review.json" <<'EOF' || exit 2
{
  "schema": "agent-kit-result/1",
  "kind": "review",
  "verdict": "fix-needed",
  "summary": "fix-needed: 1 confirmed, 1 dropped",
  "subject": {"slug": "demo-spec", "branch": "ship/demo-spec", "base": "main", "mode": "review", "repo": "web"},
  "findings": [
    {"status": "confirmed", "title": "Off-by-one in the pager", "source": "claude", "severity": "high",
     "file": "src/pager.ts", "line": 42, "evidence": ".agent/review/ship/demo-spec/pager.test.ts",
     "fix": "Compare with < rather than <="},
    {"status": "dropped", "title": "Unused import", "source": "codex", "why": "No failing test could be written",
     "file": "src/util.ts", "line": 1}
  ],
  "second_opinion": {"name": "Codex", "status": "not-run", "detail": "codex: command not found"}
}
EOF
cat > "$D/full-verify.json" <<'EOF' || exit 2
{
  "schema": "agent-kit-result/1",
  "kind": "verify",
  "verdict": "fail",
  "summary": "VERIFY full: FAIL (1 of 4 steps failed: test)",
  "subject": {"mode": "full", "repo": "web", "slug": "demo-spec", "branch": "ship/demo-spec", "base": "main"},
  "findings": [],
  "steps": [
    {"label": "lint", "kind": "lint", "status": "ok", "log": ".agent/logs/full-01-lint.log"},
    {"label": "test", "kind": "test", "status": "fail", "log": ".agent/logs/full-02-test.log"},
    {"label": "e2e", "kind": "e2e", "status": "skipped"},
    {"label": "secrets", "kind": "scan", "status": "skipped", "log": ".agent/logs/full-04-secrets.log"}
  ]
}
EOF
R="$D/full-review.json" V="$D/full-verify.json"

# ---- R9: result-schema -----------------------------------------------------------------------------------------
"$KI" result-schema > "$WORK/schema.out" 2> "$WORK/schema.err"; rc=$?
out=$(cat "$WORK/schema.err" "$WORK/schema.out")
code "R9: kit-info result-schema exits 0" 0
if [[ -f "$SCHEMA" ]] && cmp -s "$WORK/schema.out" "$SCHEMA"; then ok; else bad "R9: result-schema prints lib/result/schema.json as it is"; fi
if [[ -s "$WORK/schema.err" ]]; then out=$(<"$WORK/schema.err"); bad "R9: result-schema prints nothing on stderr"; else ok; fi
got=$(jq -r '."$id"' < "$WORK/schema.out" 2>&1)
eq "R9: the schema's \$id is $SCHEMA_ID" "$got" "$SCHEMA_ID"
got=$(jq -r '."$schema" // ""' < "$WORK/schema.out" 2>&1)
if [[ "$got" == *2020-12* ]]; then ok; else out=$got; bad "R9: the schema is JSON Schema 2020-12"; fi

# ---- R17: --help -----------------------------------------------------------------------------------------------
run "$KI" --help
code "kit-info --help exits 0" 0
hasf "--help lists result-schema" 'kit-info result-schema'
hasf "--help lists result-check" 'kit-info result-check <file>'

# ---- R10: valid documents --------------------------------------------------------------------------------------
valid "a minimal review" "$D/min-review.json"
valid "a minimal verify" "$D/min-verify.json"
valid "a full review" "$R"
valid "a full verify (a skipped step without a log among them)" "$V"
f=$(mk v-skip-nolog "$D/min-verify.json" '.verdict = "pass" | .steps = [{"label":"e2e","kind":"e2e","status":"skipped"}]') || exit 2
valid "a verify whose one step is skipped, with no log" "$f"
f=$(mk v-review-spec "$R" '.verdict = "spec-question"') || exit 2
valid "verdict spec-question on a review" "$f"
f=$(mk v-review-approve "$R" '.verdict = "approve" | .findings = []') || exit 2
valid "verdict approve on a review" "$f"
f=$(mk v-verify-pass "$V" '.verdict = "pass"') || exit 2
valid "verdict pass on a verify" "$f"
f=$(mk v-so-none "$R" '.second_opinion = {"name":"Codex","status":"none","detail":"not configured"}') || exit 2
valid "second_opinion none with its detail" "$f"
f=$(mk v-so-run "$R" '.second_opinion = {"name":"Other Tool","status":"run"}') || exit 2
valid "second_opinion run without a detail" "$f"
f=$(mk v-sev "$R" '.findings[0].severity = "medium" | .findings += [{"status":"confirmed","title":"t","source":"other","severity":"low"}]') || exit 2
valid "severity medium and low; a finding with only status, title, source and severity" "$f"
f=$(mk v-dropped-min "$R" '.findings = [{"status":"dropped","title":"t","source":"claude","why":"no repro"}]') || exit 2
valid "a dropped finding with only status, title, source and why" "$f"
f=$(mk v-nosubject "$R" 'del(.subject)') || exit 2
valid "a review without subject" "$f"
f=$(mk v-subject-part "$V" '.subject = {"mode":"full"}') || exit 2
valid "a subject with only mode" "$f"
f=$(mk v-line1 "$R" '.findings[0].line = 1') || exit 2
valid "line 1" "$f"
f=$(mk v-verify-findings "$V" '.findings = [{"status":"confirmed","title":"t","source":"claude","severity":"high"}]') || exit 2
valid "a verify with a finding" "$f"

# ---- R10: each rule broken alone -------------------------------------------------------------------------------
case_one() {  # case_one <label> <base> <jq filter> <path>: $D/c<n>.json, numbered from 1
  local f
  NC=$((NC + 1))
  f=$(mk "c$NC" "$2" "$3") || { bad "$1: jq built no document"; return 0; }
  one "$1" "$f" "$4"
}
case_at() {  # case_at <label> <base> <jq filter> <path>
  local f
  NC=$((NC + 1))
  f=$(mk "c$NC" "$2" "$3") || { bad "$1: jq built no document"; return 0; }
  at_path "$1" "$f" "$4"
}
NC=0
# A required field missing.
for k in schema kind verdict summary findings second_opinion; do
  case_one "missing .$k on a review" "$R" "del(.$k)" ".$k"
done
for k in schema kind verdict summary findings steps; do
  case_one "missing .$k on a verify" "$V" "del(.$k)" ".$k"
done
case_one "a finding without status" "$R" 'del(.findings[1].status)' '.findings[1].status'
case_one "a finding without title" "$R" 'del(.findings[0].title)' '.findings[0].title'
case_one "a finding without source" "$R" 'del(.findings[0].source)' '.findings[0].source'
case_one "a step without label" "$V" 'del(.steps[0].label)' '.steps[0].label'
case_one "a step without kind" "$V" 'del(.steps[1].kind)' '.steps[1].kind'
case_one "a step without status" "$V" 'del(.steps[3].status)' '.steps[3].status'
case_one "second_opinion without name" "$R" 'del(.second_opinion.name)' '.second_opinion.name'
case_one "second_opinion without status" "$R" 'del(.second_opinion.status)' '.second_opinion.status'
# An unknown field at each level.
case_one "an unknown field at the top" "$R" '.zz_extra = 1' '.zz_extra'
case_one "an unknown field at the top of a verify" "$V" '.zz_extra = "x"' '.zz_extra'
case_one "an unknown field in subject" "$R" '.subject.zz_extra = "x"' '.subject.zz_extra'
case_one "an unknown field in a finding" "$R" '.findings[1].zz_extra = "x"' '.findings[1].zz_extra'
case_one "an unknown field in a step" "$V" '.steps[2].zz_extra = "x"' '.steps[2].zz_extra'
case_one "an unknown field in second_opinion" "$R" '.second_opinion.zz_extra = "x"' '.second_opinion.zz_extra'
# A value outside its enum.
case_one "kind other" "$R" '.kind = "other"' '.kind'
case_at "verdict maybe on a review" "$R" '.verdict = "maybe"' '.verdict'
case_at "verdict maybe on a verify" "$V" '.verdict = "maybe"' '.verdict'
case_one "finding status maybe" "$R" '.findings[0].status = "maybe"' '.findings[0].status'
case_one "severity critical" "$R" '.findings[0].severity = "critical"' '.findings[0].severity'
case_one "step status passed" "$V" '.steps[0].status = "passed"' '.steps[0].status'
case_one "second_opinion status skipped (with a detail)" "$R" '.second_opinion.status = "skipped"' '.second_opinion.status'
case_one "schema agent-kit-result/2" "$R" '.schema = "agent-kit-result/2"' '.schema'
# A kind with the other kind's verdict.
case_one "a review with verdict pass" "$R" '.verdict = "pass"' '.verdict'
case_one "a review with verdict fail" "$R" '.verdict = "fail"' '.verdict'
case_one "a verify with verdict approve" "$V" '.verdict = "approve"' '.verdict'
case_one "a verify with verdict spec-question" "$V" '.verdict = "spec-question"' '.verdict'
# steps on a review, second_opinion on a verify.
case_one "steps on a review (empty)" "$R" '.steps = []' '.steps'
case_one "steps on a review" "$R" '.steps = [{"label":"lint","kind":"lint","status":"ok"}]' '.steps'
case_one "second_opinion on a verify" "$V" '.second_opinion = {"name":"Codex","status":"run"}' '.second_opinion'
# The conditional fields.
case_one "a confirmed finding without severity" "$R" 'del(.findings[0].severity)' '.findings[0].severity'
case_one "a dropped finding without why" "$R" 'del(.findings[1].why)' '.findings[1].why'
case_one "second_opinion not-run without detail" "$R" 'del(.second_opinion.detail)' '.second_opinion.detail'
case_one "second_opinion none without detail" "$R" '.second_opinion = {"name":"Codex","status":"none"}' '.second_opinion.detail'
# The value rules.
case_one "line 0" "$R" '.findings[0].line = 0' '.findings[0].line'
case_one "line -3" "$R" '.findings[1].line = -3' '.findings[1].line'
case_one "line 1.5" "$R" '.findings[0].line = 1.5' '.findings[0].line'
case_one "an empty title" "$R" '.findings[0].title = ""' '.findings[0].title'
case_one "an empty source" "$R" '.findings[1].source = ""' '.findings[1].source'
case_one "a two-line summary" "$R" '.summary = "fix-needed: 1 confirmed\nand a second line"' '.summary'
case_one "a two-line summary on a verify" "$V" '.summary = "VERIFY full: FAIL\n  logs: .agent/logs"' '.summary'
case_one "an empty summary" "$V" '.summary = ""' '.summary'
# A wrong type.
case_one "summary a number" "$R" '.summary = 7' '.summary'
case_one "findings a string" "$R" '.findings = "none"' '.findings'
case_one "steps an object" "$V" '.steps = {}' '.steps'
case_one "a finding a string" "$R" '.findings[0] = "x"' '.findings[0]'
case_one "a step a number" "$V" '.steps[1] = 3' '.steps[1]'
case_one "title a number" "$R" '.findings[0].title = 7' '.findings[0].title'
case_one "line a string" "$R" '.findings[0].line = "42"' '.findings[0].line'
case_one "file a number" "$R" '.findings[0].file = 7' '.findings[0].file'
case_one "evidence an array" "$R" '.findings[0].evidence = ["a"]' '.findings[0].evidence'
case_one "fix null" "$R" '.findings[0].fix = null' '.findings[0].fix'
case_one "why a boolean" "$R" '.findings[1].why = true' '.findings[1].why'
case_one "subject a string" "$R" '.subject = "web"' '.subject'
case_one "subject.repo a number" "$R" '.subject.repo = 5' '.subject.repo'
case_one "a step's log a number" "$V" '.steps[0].log = 5' '.steps[0].log'
case_one "a step's label a number" "$V" '.steps[0].label = 5' '.steps[0].label'
case_one "second_opinion a string" "$R" '.second_opinion = "Codex"' '.second_opinion'
case_one "second_opinion.name a number" "$R" '.second_opinion.name = 1' '.second_opinion.name'
case_one "second_opinion.detail a number" "$R" '.second_opinion.detail = 1' '.second_opinion.detail'
case_at "kind a number" "$R" '.kind = 1' '.kind'
printf '[]\n' > "$D/root-array.json"
one "the document an array" "$D/root-array.json" '.'
printf '"agent-kit-result/1"\n' > "$D/root-string.json"
one "the document a string" "$D/root-string.json" '.'

# Several problems: one a line, sorted.
f=$(mk several "$R" '.zz_extra = 1 | .summary = "" | .findings[0].line = 0 | del(.second_opinion.detail)') || exit 2
chk "$f"
code "several problems: exits 1" 1
eq "several problems: one line each" "$(nlines)" 4
for p in '.findings[0].line' '.second_opinion.detail' '.summary' '.zz_extra'; do
  if grep -qF -- "$p: " <<<"$out"; then ok; else bad "several problems: a line at $p"; fi
done
if [[ -n "$out" ]] && LC_ALL=C sort -c <<<"$out" 2>/dev/null; then ok; else bad "several problems: the lines are sorted"; fi

# ---- R10: exit 2 -----------------------------------------------------------------------------------------------
usage2 "a missing file" "$WORK/no-such-file.json"
mkdir -p "$WORK/a-dir" || exit 2
usage2 "a directory" "$WORK/a-dir"
printf '{"schema": "agent-kit-result/1", "kind": \n' > "$D/bad.json"
usage2 "bad JSON" "$D/bad.json"
printf 'not json at all\n' > "$D/bad2.json"
usage2 "text that isn't JSON" "$D/bad2.json"
usage2 "no argument"
usage2 "two arguments" "$D/min-review.json" "$D/min-verify.json"
cp "$D/min-review.json" "$D/unreadable.json" && chmod 000 "$D/unreadable.json"
if [[ -r "$D/unreadable.json" ]]; then ok; else usage2 "an unreadable file" "$D/unreadable.json"; fi
chmod 644 "$D/unreadable.json"

# ---- both mocks' adapters --------------------------------------------------------------------------------------
for m in web workspace; do
  K="$WORK/kits/$m/kit"
  mkdir -p "$K" && cp -R "$CORE/tests/mocks/$m/kit/." "$K/" || exit 2
  out=$(KIT_ADAPTER="$K/adapter.conf" "$KI" result-check "$R" 2>&1); rc=$?
  code "$m mock: a full review exits 0" 0
  eq "$m mock: a full review prints nothing" "$out" ""
  f=$(mk "mock-$m" "$V" '.steps[0].status = "passed"') || exit 2
  out=$(KIT_ADAPTER="$K/adapter.conf" "$KI" result-check "$f" 2>&1); rc=$?
  code "$m mock: a bad step status exits 1" 1
  if [[ "$out" == ".steps[0].status: "?* && "$out" != *$'\n'* ]]; then ok; else bad "$m mock: one line at .steps[0].status"; fi
done

# ---- a document over 200 KiB -----------------------------------------------------------------------------------
jq -c '.steps = [range(0; 4000) as $i | {"label": "step-\($i)-of-the-long-plan", "kind": "test",
  "status": (if $i % 3 == 0 then "ok" elif $i % 3 == 1 then "fail" else "skipped" end),
  "log": ".agent/logs/full-\($i)-step-of-the-long-plan.log"}]' < "$V" > "$D/big.json" || exit 2
size=$(wc -c < "$D/big.json")
if (( size > 204800 )); then ok; else out="size $size"; bad "fixture: the big document is over 200 KiB"; fi
valid "a valid document over 200 KiB" "$D/big.json"
jq -c '.steps[3999].status = "passed"' < "$D/big.json" > "$D/big-bad.json" || exit 2
one "a document over 200 KiB with one step's status broken" "$D/big-bad.json" '.steps[3999].status'

# ---- R11 [PROPERTY] --------------------------------------------------------------------------------------------
SEED=${RESULT_SCHEMA_SEED:-8080}
CASES=200
RANDOM=$SEED
ALPHA='abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_./:'
G=""
g_word() { local n=$((RANDOM % 10 + 1)) s=""; while (( n-- > 0 )); do s+=${ALPHA:RANDOM % ${#ALPHA}:1}; done; G=$s; }
g_text() { local n=$((RANDOM % 6 + 1)) s; g_word; s=$G; while (( --n > 0 )); do g_word; s+=" $G"; done; G=$s; }
g_pick() { local a=("$@"); G=${a[RANDOM % ${#a[@]}]}; }
DOC=""
gen_doc() {  # DOC: one valid document, from design §3's fields, as compact JSON (the alphabet needs no escaping)
  local kind d s k n i st f
  if (( RANDOM % 2 )); then kind=review; g_pick approve fix-needed spec-question; else kind=verify; g_pick pass fail; fi
  d="{\"schema\":\"$SCHEMA_ID\",\"kind\":\"$kind\",\"verdict\":\"$G\""
  g_text; d+=",\"summary\":\"$G\""
  if (( RANDOM % 2 )); then
    s=""
    for k in slug branch base mode repo; do
      (( RANDOM % 2 )) || continue
      g_word; s+="${s:+,}\"$k\":\"$G\""
    done
    d+=",\"subject\":{$s}"
  fi
  n=$((RANDOM % 4)) s=""
  for (( i = 0; i < n; i++ )); do
    g_pick confirmed dropped; st=$G
    g_text; f="{\"status\":\"$st\",\"title\":\"$G\""
    g_pick claude codex other-tool; f+=",\"source\":\"$G\""
    if [[ "$st" == confirmed ]]; then g_pick high medium low; f+=",\"severity\":\"$G\""; fi
    if (( RANDOM % 2 )); then g_word; f+=",\"file\":\"src/$G\""; fi
    if (( RANDOM % 2 )); then f+=",\"line\":$(( RANDOM % 3 ? RANDOM % 5000 + 1 : 1 ))"; fi
    if (( RANDOM % 2 )); then g_word; f+=",\"evidence\":\".agent/review/$G.test.sh\""; fi
    if (( RANDOM % 2 )); then g_text; f+=",\"fix\":\"$G\""; fi
    if [[ "$st" == dropped ]]; then g_text; f+=",\"why\":\"$G\""; fi
    s+="${s:+,}$f}"
  done
  d+=",\"findings\":[$s]"
  if [[ "$kind" == verify ]]; then
    n=$((RANDOM % 6)) s=""
    for (( i = 0; i < n; i++ )); do
      g_word; f="{\"label\":\"$G\""
      g_pick lint typecheck test build scan e2e; f+=",\"kind\":\"$G\""
      g_pick ok fail skipped; f+=",\"status\":\"$G\""
      if (( RANDOM % 3 )); then g_word; f+=",\"log\":\".agent/logs/fast-0$i-$G.log\""; fi
      s+="${s:+,}$f}"
    done
    d+=",\"steps\":[$s]"
  else
    g_word; f="{\"name\":\"$G\""
    g_pick run not-run none; f+=",\"status\":\"$G\""
    [[ "$G" == run ]] || { g_text; f+=",\"detail\":\"$G\""; }
    d+=",\"second_opinion\":$f}"
  fi
  DOC="$d}"
}
# One jq call turns each {"d": <valid doc>, "r": <random>} into `<path>\t<what>\t<the doc with that one rule broken>`.
# The candidates cover every rule R11 names, at every level the document has; r picks one.
MUTATE='
def pstr: if length == 0 then "." else map(if type == "number" then "[\(.)]" else ".\(.)" end) | join("") end;
def cands($d; $r):
  [ (((["schema","kind","verdict","summary","findings"][]), (if $d.kind == "review" then "second_opinion" else "steps" end))
      | {what: "missing", p: [.], del: true}),
    {what: "unknown field", p: ["zz_extra"], v: 1},
    {what: "kind outside its enum", p: ["kind"], v: "other"},
    {what: "verdict outside its enum", p: ["verdict"], v: "maybe"},
    {what: "a verdict of the other kind", p: ["verdict"],
       v: (if $d.kind == "review" then ["pass","fail"] else ["approve","fix-needed","spec-question"] end)[$r % 2]},
    {what: "schema not the const", p: ["schema"], v: "agent-kit-result/2"},
    {what: "empty summary", p: ["summary"], v: ""},
    {what: "two-line summary", p: ["summary"], v: ($d.summary + "\nsecond line")},
    {what: "summary wrong type", p: ["summary"], v: 7},
    {what: "findings wrong type", p: ["findings"], v: "none"},
    {what: "kind wrong type", p: ["kind"], v: 1},
    (if $d.kind == "review" then {what: "steps on a review", p: ["steps"], v: []}
     else {what: "second_opinion on a verify", p: ["second_opinion"], v: {name: "x", status: "run"}} end),
    (if $d.subject then
       {what: "unknown field in subject", p: ["subject","zz_extra"], v: "x"},
       {what: "subject wrong type", p: ["subject"], v: "x"},
       ($d.subject | keys[] | {what: "subject field wrong type", p: ["subject", .], v: 7})
     else empty end),
    ($d.findings | to_entries[] | .key as $i | .value as $f |
      ((("status","title","source") as $k | {what: "finding missing", p: ["findings",$i,$k], del: true}),
        {what: "unknown field in a finding", p: ["findings",$i,"zz_extra"], v: "x"},
        {what: "finding status outside its enum", p: ["findings",$i,"status"], v: "maybe"},
        {what: "severity outside its enum", p: ["findings",$i,"severity"], v: "critical"},
        {what: "empty title", p: ["findings",$i,"title"], v: ""},
        {what: "empty source", p: ["findings",$i,"source"], v: ""},
        {what: "title wrong type", p: ["findings",$i,"title"], v: 7},
        {what: "line 0", p: ["findings",$i,"line"], v: 0},
        {what: "line wrong type", p: ["findings",$i,"line"], v: "7"},
        (("file","evidence","fix","why") as $k | {what: "finding field wrong type", p: ["findings",$i,$k], v: 7}),
        {what: "finding wrong type", p: ["findings",$i], v: "x"},
        (if $f.status == "confirmed" then {what: "confirmed without severity", p: ["findings",$i,"severity"], del: true}
         else {what: "dropped without why", p: ["findings",$i,"why"], del: true} end))),
    (($d.steps // []) | to_entries[] | .key as $i |
      ((("label","kind","status") as $k | {what: "step missing", p: ["steps",$i,$k], del: true}),
        {what: "unknown field in a step", p: ["steps",$i,"zz_extra"], v: "x"},
        {what: "step status outside its enum", p: ["steps",$i,"status"], v: "passed"},
        (("label","kind","log") as $k | {what: "step field wrong type", p: ["steps",$i,$k], v: 7}),
        {what: "step wrong type", p: ["steps",$i], v: "x"})),
    (if $d.second_opinion then
       (("name","status") as $k | {what: "second_opinion missing", p: ["second_opinion",$k], del: true}),
       {what: "unknown field in second_opinion", p: ["second_opinion","zz_extra"], v: "x"},
       {what: "second_opinion status outside its enum", p: ["second_opinion","status"], v: "skipped"},
       (("name","detail") as $k | {what: "second_opinion field wrong type", p: ["second_opinion",$k], v: 7}),
       {what: "second_opinion wrong type", p: ["second_opinion"], v: "x"},
       (if $d.second_opinion.status != "run" then
          {what: "not run without detail", p: ["second_opinion","detail"], del: true} else empty end)
     else empty end)
  ];
.r as $r | .d as $d | cands($d; $r) as $c | $c[$r % ($c | length)] as $m
| (if $m.del then $d | delpaths([$m.p]) else $d | setpath($m.p; $m.v) end) as $bad
| if $bad == $d then error("mutation \($m.what) at \($m.p | pstr) left the document unchanged") else . end
| "\($m.p | pstr)\t\($m.what)\t\($bad | tojson)"'
: > "$WORK/prop/in.jsonl"
for (( i = 0; i < CASES; i++ )); do
  gen_doc
  printf '%s\n' "$DOC" > "$WORK/prop/v-$i.json"
  printf '{"d":%s,"r":%d}\n' "$DOC" "$(( RANDOM * 32768 + RANDOM ))" >> "$WORK/prop/in.jsonl"
done
if jq -r "$MUTATE" < "$WORK/prop/in.jsonl" > "$WORK/prop/mut.tsv" 2> "$WORK/prop/mut.err"; then ok
else out=$(<"$WORK/prop/mut.err"); bad "R11 (seed $SEED): the generator built every case (reproduce with RESULT_SCHEMA_SEED=$SEED)"; fi
mapfile -t MUT < "$WORK/prop/mut.tsv"
eq "R11 (seed $SEED): one mutation per case" "${#MUT[@]}" "$CASES"
p_bad=0
prop_bad() { p_bad=$((p_bad + 1)); bad "R11 case $1 (seed $SEED, RESULT_SCHEMA_SEED=$SEED to reproduce): $2"; }
for (( i = 0; i < CASES; i++ )); do
  chk "$WORK/prop/v-$i.json"
  if [[ "$rc" == 0 && -z "$out" ]]; then ok
  else out+=$'\n'"doc: $(<"$WORK/prop/v-$i.json")"; prop_bad "$i" "a valid document exits 0 with no output (exit $rc)"; fi
  [[ -n "${MUT[i]:-}" ]] || continue
  IFS=$'\t' read -r p what json <<<"${MUT[i]}"
  printf '%s\n' "$json" > "$WORK/prop/m-$i.json"
  chk "$WORK/prop/m-$i.json"
  well=1 hit=0
  while IFS= read -r l; do
    [[ "$l" =~ ^\.[^\ ]*:\ .+ ]] || well=0
    [[ "$l" == "$p: "?* ]] && hit=1
  done <<<"$out"
  if [[ "$rc" == 1 && -n "$out" ]] && (( well && hit )); then ok
  else out+=$'\n'"doc: $json"; prop_bad "$i" "$what at $p exits 1 with a \`$p: <reason>\` line, every line a problem (exit $rc)"; fi
done
(( p_bad == 0 )) || printf '# R11: %d failing cases; reproduce with RESULT_SCHEMA_SEED=%s\n' "$p_bad" "$SEED"

# ---- R12: a keyword the checker doesn't implement --------------------------------------------------------------
u_core() {  # u_core <dir> <mock>: a scratch copy of the core at <dir>/core, vendored beside a copy of the mock's kit
  local x
  mkdir -p "$1/core" "$1/kit" || return 2
  for x in VERSION bin lib hooks rules agents skills templates tools; do cp -R "$CORE/$x" "$1/core/$x" || return 2; done
  cp -R "$CORE/tests/mocks/$2/kit/." "$1/kit/" || return 2
}
u_core "$WORK/u/plain" web || exit 2
valid "R12 control: the unedited copy passes a valid document" "$R" "$WORK/u/plain/core/bin/kit-info"
chk "$D/c1.json" "$WORK/u/plain/core/bin/kit-info"
code "R12 control: the unedited copy refuses an invalid document" 1
for kw in uniqueItems format; do
  case "$kw" in
    uniqueItems) m=web; edit='(first(paths(type == "object" and .type == "array")) // []) as $p | setpath($p + ["uniqueItems"]; true)' ;;
    format) m=workspace; edit='(first(paths(type == "object" and .type == "string")) // []) as $p | setpath($p + ["format"]; "date-time")' ;;
  esac
  U="$WORK/u/$kw"
  u_core "$U" "$m" || exit 2
  S="$U/core/lib/result/schema.json"
  if jq "$edit" < "$SCHEMA" > "$S.new" 2>/dev/null && mv "$S.new" "$S"; then ok; else bad "R12 ($kw): the scratch schema is edited"; fi
  got=$(grep -c "\"$kw\"" "$S" 2>/dev/null)
  if [[ "${got:-0}" -ge 1 ]]; then ok; else bad "R12 ($kw): the scratch schema holds $kw"; fi
  for doc in "$R" "$V" "$D/c1.json"; do
    chk "$doc" "$U/core/bin/kit-info"
    code "R12 ($kw, ${doc##*/}): exits 2" 2
    hasf "R12 ($kw, ${doc##*/}): names the keyword" "result-check: the schema uses $kw, which the checker doesn't implement"
    if grep -qE '^\.[^ ]*: ' <<<"$out"; then bad "R12 ($kw, ${doc##*/}): prints no problem line, as if checked"; else ok; fi
  done
done

finish

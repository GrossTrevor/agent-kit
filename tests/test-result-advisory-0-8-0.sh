#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # jq programs and JSON paths in single quotes, never expanded by the shell
# The advisory finding status (core-0-8-0-lean T4: R3, R15, R16, design §2 "Schema"). Calls the core's kit-info by path
# ("$CORE/bin/kit-info result-check <file>", "result-schema"), from $WORK, outside any repo; semgrep, gitleaks, bwrap,
# codex and the Claude CLI are stubs first on PATH, so nothing reaches the network or a model. Every document is
# synthetic, written by this script into $WORK; no git history is read.
#   - R3: the finding's status enum is confirmed, dropped, advisory. A review holding one advisory, or several (status,
#     title and source only; or with file, line, evidence and fix), exits 0 and prints nothing, whatever the verdict.
#     An advisory without title, or without source, exits 1 with one `<path>: <reason>` line at
#     `.findings[<i>].title` or `.source`; an empty title or source, or an unknown field, is still refused at its path.
#     Both mocks' adapters (KIT_ADAPTER) check the same.
#   - R3, R16: every document test-result-schema-0-8-0.sh builds as valid (rebuilt here, not sourced) still exits 0;
#     a confirmed without severity and a dropped without why still exit 1 at that path, an advisory beside them or not.
#   - R15 [PROPERTY]: 200 valid reviews (fixed seed, printed on failure, RESULT_ADVISORY_SEED overrides it) plus 1-5
#     advisory findings at random places, titles and sources drawn from printable ASCII and a few multibyte letters,
#     exit 0 with no output; the same review with title or source dropped from one advisory exits 1, every line at
#     that path.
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
mkdir -p "$D" "$WORK/prop" || exit 2
SCHEMA_ID='agent-kit-result/1'

# ---- helpers ---------------------------------------------------------------------------------------------------
chk() {  # chk <file> [<kit-info>]: result-check's combined output in $out, its exit in $rc
  run "${2:-$KI}" result-check "$1"
}
mk() {  # mk <name> <base file> <jq filter>: $D/<name>.json is the base with the filter applied; prints the path
  local f="$D/$1.json"
  jq -c "$3" < "$2" > "$f" || { echo "mk: jq failed on $1" >&2; return 2; }
  printf '%s\n' "$f"
}
valid() {  # valid <label> <file>: exit 0, nothing printed
  chk "$2"
  code "$1: exits 0" 0
  eq "$1: prints nothing" "$out" ""
}
one() {  # one <label> <file> <path>: exit 1 and exactly one line, `<path>: <reason>` with a reason
  chk "$2"
  code "$1: exits 1" 1
  if [[ "$out" != *$'\n'* && "$out" == "$3: "?* ]]; then ok; else bad "$1: wanted one line \`$3: <reason>\`"; fi
}
NV=0 NC=0
case_valid() {  # case_valid <label> <base> <jq filter>
  local f
  NV=$((NV + 1))
  f=$(mk "v$NV" "$2" "$3") || { bad "$1: jq built no document"; return 0; }
  valid "$1" "$f"
}
case_one() {  # case_one <label> <base> <jq filter> <path>
  local f
  NC=$((NC + 1))
  f=$(mk "c$NC" "$2" "$3") || { bad "$1: jq built no document"; return 0; }
  one "$1" "$f" "$4"
}

# ---- the base documents (as test-result-schema-0-8-0.sh builds them) -------------------------------------------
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
R="$D/full-review.json" V="$D/full-verify.json" MR="$D/min-review.json"

# ---- R3: the schema's enum -------------------------------------------------------------------------------------
"$KI" result-schema > "$WORK/schema.out" 2> "$WORK/schema.err"; rc=$?
out=$(cat "$WORK/schema.err")
code "R3: kit-info result-schema exits 0" 0
got=$(jq -c '."$defs".finding.properties.status.enum' < "$WORK/schema.out" 2>&1)
eq "R3: the finding's status enum is confirmed, dropped, advisory" "$got" '["confirmed","dropped","advisory"]'
got=$(jq -c '."$defs".finding.required' < "$WORK/schema.out" 2>&1)
eq "R3: a finding still requires status, title and source" "$got" '["status","title","source"]'

# ---- R3: reviews holding advisories ----------------------------------------------------------------------------
ADV1='{"status":"advisory","title":"Reuse the pager helper","source":"claude"}'
ADV2='{"status":"advisory","title":"Drop the unused retry wrapper","source":"codex"}'
ADV3='{"status":"advisory","title":"The date parser duplicates the platform one","source":"other-tool"}'
ADVF='{"status":"advisory","title":"Reuse lib/format.ts","source":"claude","file":"src/report.ts","line":17,"evidence":"src/report.ts:17 and lib/format.ts:3","fix":"Call formatDate from lib/format.ts"}'
case_valid "R3: a minimal review with one advisory (status, title, source)" "$MR" ".findings = [$ADV1]"
case_valid "R3: a review with one advisory and its optional fields" "$MR" ".findings = [$ADVF]"
case_valid "R3: a review with several advisories" "$MR" ".findings = [$ADV1, $ADV2, $ADV3]"
case_valid "R3: several advisories, one with its optional fields" "$MR" ".findings = [$ADV1, $ADVF, $ADV2]"
case_valid "R3: advisories after a confirmed and a dropped finding" "$R" ".findings += [$ADV1, $ADVF]"
case_valid "R3: an advisory before the confirmed and dropped findings" "$R" ".findings = [$ADV2] + .findings"
case_valid "R3: an advisory with only file and line" "$MR" '.findings = [{"status":"advisory","title":"t","source":"claude","file":"src/a.ts","line":1}]'
for verdict in approve fix-needed spec-question; do
  case_valid "R3: verdict $verdict with an advisory" "$R" ".verdict = \"$verdict\" | .findings += [$ADV3]"
done
case_valid "R3: a review whose second opinion is none, with an advisory" "$MR" \
  ".second_opinion = {\"name\":\"Codex\",\"status\":\"none\",\"detail\":\"not configured\"} | .findings = [$ADV1]"

# ---- R3: an advisory missing title or source -------------------------------------------------------------------
case_one "R3: an advisory without title" "$MR" ".findings = [$ADV1] | del(.findings[0].title)" '.findings[0].title'
case_one "R3: an advisory without source" "$MR" ".findings = [$ADV1] | del(.findings[0].source)" '.findings[0].source'
case_one "R3: an advisory with its optional fields, without title" "$MR" ".findings = [$ADVF] | del(.findings[0].title)" '.findings[0].title'
case_one "R3: an advisory with its optional fields, without source" "$MR" ".findings = [$ADVF] | del(.findings[0].source)" '.findings[0].source'
case_one "R3: the third of several advisories without title" "$R" ".findings += [$ADV1, $ADV2] | del(.findings[3].title)" '.findings[3].title'
case_one "R3: the second of several advisories without source" "$MR" ".findings = [$ADV1, $ADV2, $ADV3] | del(.findings[1].source)" '.findings[1].source'
case_one "R3: an advisory with an empty title" "$MR" ".findings = [$ADV1] | .findings[0].title = \"\"" '.findings[0].title'
case_one "R3: an advisory with an empty source" "$MR" ".findings = [$ADV1] | .findings[0].source = \"\"" '.findings[0].source'
case_one "R3: an advisory with an unknown field" "$MR" ".findings = [$ADV1] | .findings[0].zz_extra = \"x\"" '.findings[0].zz_extra'
case_one "R3: an advisory with line 0" "$MR" ".findings = [$ADVF] | .findings[0].line = 0" '.findings[0].line'

# ---- R3, R16: what the 0.8.0 S4 schema accepted still passes ---------------------------------------------------
valid "R16: a minimal review" "$MR"
valid "R16: a minimal verify" "$D/min-verify.json"
valid "R16: a full review" "$R"
valid "R16: a full verify (a skipped step without a log among them)" "$V"
case_valid "R16: a verify whose one step is skipped, with no log" "$D/min-verify.json" '.verdict = "pass" | .steps = [{"label":"e2e","kind":"e2e","status":"skipped"}]'
case_valid "R16: verdict spec-question on a review" "$R" '.verdict = "spec-question"'
case_valid "R16: verdict approve on a review" "$R" '.verdict = "approve" | .findings = []'
case_valid "R16: verdict pass on a verify" "$V" '.verdict = "pass"'
case_valid "R16: second_opinion none with its detail" "$R" '.second_opinion = {"name":"Codex","status":"none","detail":"not configured"}'
case_valid "R16: second_opinion run without a detail" "$R" '.second_opinion = {"name":"Other Tool","status":"run"}'
case_valid "R16: severity medium and low; a finding with only status, title, source and severity" "$R" \
  '.findings[0].severity = "medium" | .findings += [{"status":"confirmed","title":"t","source":"other","severity":"low"}]'
case_valid "R16: a dropped finding with only status, title, source and why" "$R" '.findings = [{"status":"dropped","title":"t","source":"claude","why":"no repro"}]'
case_valid "R16: a review without subject" "$R" 'del(.subject)'
case_valid "R16: a subject with only mode" "$V" '.subject = {"mode":"full"}'
case_valid "R16: line 1" "$R" '.findings[0].line = 1'
case_valid "R16: a verify with a finding" "$V" '.findings = [{"status":"confirmed","title":"t","source":"claude","severity":"high"}]'
case_one "R16: a confirmed finding without severity" "$R" 'del(.findings[0].severity)' '.findings[0].severity'
case_one "R16: a dropped finding without why" "$R" 'del(.findings[1].why)' '.findings[1].why'
case_one "R16: a confirmed without severity, beside an advisory" "$R" ".findings += [$ADV1] | del(.findings[0].severity)" '.findings[0].severity'
case_one "R16: a dropped without why, beside an advisory" "$R" ".findings = [$ADV2] + .findings | del(.findings[2].why)" '.findings[2].why'
case_one "R16: finding status maybe is still refused" "$R" ".findings += [$ADV1] | .findings[2].status = \"maybe\"" '.findings[2].status'

# ---- both mocks' adapters --------------------------------------------------------------------------------------
GOOD=$(mk mock-good "$R" ".findings += [$ADV1, $ADVF]") || exit 2
NOSRC=$(mk mock-nosrc "$R" ".findings += [$ADV1] | del(.findings[2].source)") || exit 2
for m in web workspace; do
  K="$WORK/kits/$m/kit"
  mkdir -p "$K" && cp -R "$CORE/tests/mocks/$m/kit/." "$K/" || exit 2
  out=$(KIT_ADAPTER="$K/adapter.conf" "$KI" result-check "$GOOD" 2>&1); rc=$?
  code "$m mock: a review with advisories exits 0" 0
  eq "$m mock: a review with advisories prints nothing" "$out" ""
  out=$(KIT_ADAPTER="$K/adapter.conf" "$KI" result-check "$NOSRC" 2>&1); rc=$?
  code "$m mock: an advisory without source exits 1" 1
  if [[ "$out" == ".findings[2].source: "?* && "$out" != *$'\n'* ]]; then ok; else bad "$m mock: one line at .findings[2].source"; fi
done

# ---- R15 [PROPERTY] --------------------------------------------------------------------------------------------
SEED=${RESULT_ADVISORY_SEED:-8083}
CASES=200
RANDOM=$SEED
CH=()  # printable ASCII, space to tilde, and a few multibyte letters
for (( c = 32; c <= 126; c++ )); do
  printf -v o '%03o' "$c"
  printf -v ch '%b' "\\0$o"
  CH+=("$ch")
done
CH+=('é' 'ß' 'ñ' 'λ' 'ж' 'ø' 'ç' '中')
ALPHA='abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_./:'
G=""
g_word() { local n=$((RANDOM % 10 + 1)) s=""; while (( n-- > 0 )); do s+=${ALPHA:RANDOM % ${#ALPHA}:1}; done; G=$s; }
g_text() { local n=$((RANDOM % 6 + 1)) s; g_word; s=$G; while (( --n > 0 )); do g_word; s+=" $G"; done; G=$s; }
g_pick() { local a=("$@"); G=${a[RANDOM % ${#a[@]}]}; }
g_any() {  # G: 1-24 characters from CH, escaped for a JSON string (printable ASCII needs only \ and ")
  local n=$((RANDOM % 24 + 1)) s=""
  while (( n-- > 0 )); do s+=${CH[RANDOM % ${#CH[@]}]}; done
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  G=$s
}
DOC="" ADVIDX=()
gen_review() {  # DOC: a valid review with 0-3 confirmed or dropped findings and 1-5 advisories; ADVIDX: their indexes
  local d s k n i st f na pos
  local -a F=() ISADV=()
  g_pick approve fix-needed spec-question
  d="{\"schema\":\"$SCHEMA_ID\",\"kind\":\"review\",\"verdict\":\"$G\""
  g_text; d+=",\"summary\":\"$G\""
  if (( RANDOM % 2 )); then
    s=""
    for k in slug branch base mode repo; do
      (( RANDOM % 2 )) || continue
      g_word; s+="${s:+,}\"$k\":\"$G\""
    done
    d+=",\"subject\":{$s}"
  fi
  n=$((RANDOM % 4))
  for (( i = 0; i < n; i++ )); do
    g_pick confirmed dropped; st=$G
    g_text; f="{\"status\":\"$st\",\"title\":\"$G\""
    g_pick claude codex other-tool; f+=",\"source\":\"$G\""
    if [[ "$st" == confirmed ]]; then g_pick high medium low; f+=",\"severity\":\"$G\""; fi
    if (( RANDOM % 2 )); then g_word; f+=",\"file\":\"src/$G\""; fi
    if (( RANDOM % 2 )); then f+=",\"line\":$(( RANDOM % 5000 + 1 ))"; fi
    if [[ "$st" == dropped ]]; then g_text; f+=",\"why\":\"$G\""; fi
    F+=("$f}") ISADV+=(0)
  done
  na=$((RANDOM % 5 + 1))
  for (( i = 0; i < na; i++ )); do
    g_any; f="{\"status\":\"advisory\",\"title\":\"$G\""
    g_any; f+=",\"source\":\"$G\""
    if (( RANDOM % 2 )); then g_word; f+=",\"file\":\"src/$G\""; fi
    if (( RANDOM % 2 )); then f+=",\"line\":$(( RANDOM % 5000 + 1 ))"; fi
    if (( RANDOM % 3 == 0 )); then g_any; f+=",\"evidence\":\"$G\""; fi
    if (( RANDOM % 3 == 0 )); then g_any; f+=",\"fix\":\"$G\""; fi
    pos=$((RANDOM % (${#F[@]} + 1)))
    F=("${F[@]:0:pos}" "$f}" "${F[@]:pos}")
    ISADV=("${ISADV[@]:0:pos}" 1 "${ISADV[@]:pos}")
  done
  s="" ADVIDX=()
  for (( i = 0; i < ${#F[@]}; i++ )); do
    s+="${s:+,}${F[i]}"
    (( ISADV[i] )) && ADVIDX+=("$i")
  done
  d+=",\"findings\":[$s]"
  g_word; f="{\"name\":\"$G\""
  g_pick run not-run none; f+=",\"status\":\"$G\""
  [[ "$G" == run ]] || { g_text; f+=",\"detail\":\"$G\""; }
  DOC="$d,\"second_opinion\":$f}}"
}
: > "$WORK/prop/in.jsonl"
NADV=()
for (( i = 0; i < CASES; i++ )); do
  gen_review
  printf '%s\n' "$DOC" > "$WORK/prop/v-$i.json"
  NADV+=("${#ADVIDX[@]}")
  g_pick title source
  printf '{"d":%s,"p":["findings",%d,"%s"]}\n' "$DOC" "${ADVIDX[RANDOM % ${#ADVIDX[@]}]}" "$G" >> "$WORK/prop/in.jsonl"
done
# The generator's own check: every case parses, holds as many advisories as it placed, and the one to break is one.
got=$(jq -r '[.d.findings[] | select(.status == "advisory")] | length' < "$WORK/prop/in.jsonl" 2> "$WORK/prop/gen.err")
if [[ "$got" == "$(printf '%s\n' "${NADV[@]}")" ]]; then ok
else out=$(<"$WORK/prop/gen.err"); bad "R15 (seed $SEED): the generator built every case (reproduce with RESULT_ADVISORY_SEED=$SEED)"; fi
got=$(jq -r '.p as $p | .d | getpath($p[0:2]).status' < "$WORK/prop/in.jsonl" 2>&1 | sort -u)
eq "R15 (seed $SEED): every mutation targets an advisory" "$got" "advisory"
got=$(jq -r '[.d.findings[] | select(.status == "advisory") | .title, .source | test("[^\\u0000-\\u007f]")] | any' < "$WORK/prop/in.jsonl" 2>&1 | grep -c true)
if (( ${got:-0} > 0 )); then ok; else out="cases with a multibyte letter: ${got:-0}"; bad "R15 (seed $SEED): some titles or sources hold a multibyte letter"; fi
got=$(jq -r '[.d.findings[] | select(.status == "advisory") | .title, .source | test("[\"\\\\]")] | any' < "$WORK/prop/in.jsonl" 2>&1 | grep -c true)
if (( ${got:-0} > 0 )); then ok; else out="cases with a quote or backslash: ${got:-0}"; bad "R15 (seed $SEED): some titles or sources hold a quote or a backslash"; fi
if jq -c '.p as $p | "\($p | map(if type == "number" then "[\(.)]" else ".\(.)" end) | join(""))\t\(.d | delpaths([$p]) | tojson)"' -r \
     < "$WORK/prop/in.jsonl" > "$WORK/prop/mut.tsv" 2> "$WORK/prop/mut.err"; then ok
else out=$(<"$WORK/prop/mut.err"); bad "R15 (seed $SEED): every mutation was built (reproduce with RESULT_ADVISORY_SEED=$SEED)"; fi
mapfile -t MUT < "$WORK/prop/mut.tsv"
eq "R15 (seed $SEED): one mutation per case" "${#MUT[@]}" "$CASES"
p_bad=0
prop_bad() { p_bad=$((p_bad + 1)); bad "R15 case $1 (seed $SEED, RESULT_ADVISORY_SEED=$SEED to reproduce): $2"; }
for (( i = 0; i < CASES; i++ )); do
  chk "$WORK/prop/v-$i.json"
  if [[ "$rc" == 0 && -z "$out" ]]; then ok
  else out+=$'\n'"doc: $(<"$WORK/prop/v-$i.json")"; prop_bad "$i" "a valid review with advisories exits 0 with no output (exit $rc)"; fi
  [[ -n "${MUT[i]:-}" ]] || { prop_bad "$i" "no mutation was built"; continue; }
  IFS=$'\t' read -r p json <<<"${MUT[i]}"
  printf '%s\n' "$json" > "$WORK/prop/m-$i.json"
  chk "$WORK/prop/m-$i.json"
  n=0 stray=0
  if [[ -n "$out" ]]; then
    while IFS= read -r l; do
      n=$((n + 1))
      [[ "$l" == "$p: "?* ]] || stray=$((stray + 1))
    done <<<"$out"
  fi
  if [[ "$rc" == 1 ]] && (( n > 0 && stray == 0 )); then ok
  else out+=$'\n'"doc: $json"; prop_bad "$i" "an advisory without ${p##*.} exits 1, every line \`$p: <reason>\` (exit $rc)"; fi
done
(( p_bad == 0 )) || printf '# R15: %d failing cases; reproduce with RESULT_ADVISORY_SEED=%s\n' "$p_bad" "$SEED"

finish

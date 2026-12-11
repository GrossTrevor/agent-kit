#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # jq programs and JSON in single quotes, never expanded by the shell
# The review fix round of core-0-8-0-review (review-r1): one case group per confirmed finding. Calls the core by path;
# semgrep, gitleaks, bwrap, codex and the Claude CLI are stubs first on PATH; every document is synthetic, written
# into $WORK; no git history is read.
#   - A $ref in the result schema that isn't a local #/$defs/<name> naming an object makes result-check exit 2, naming
#     the $ref, and print no problem line (R12): a typo, a remote URL, a pointer to a string.
#   - The verify writer's step records survive a label with a tab, a newline, a quote or a backslash (R13): the result
#     file is written, result-check accepts it, the label comes back as it was. A step record that can't be appended
#     (the steps file is a directory) adds one `agent-verify: could not write` line to stderr, writes no result file and
#     leaves the exit status alone (R15). Both mocks' adapters.
#   - The summary pattern holds no Oniguruma-only escape: it compiles as ECMAScript with the u flag (when node is on
#     PATH), and in jq accepts one line and refuses "a\nb" and "a\n".
#   - kit-info result-check reads a file whose name starts with `-`, and refuses a bare Infinity, -Infinity or NaN
#     (exit 2), while a string holding those words stays valid.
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
mkdir -p "$D" || exit 2

hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }

# ---- finding 1: an unresolvable $ref -------------------------------------------------------------------------------
BADDOC="$D/bad-step.json"
printf '%s\n' '{"schema":"agent-kit-result/1","kind":"verify","verdict":"pass","summary":"ok","findings":[],"steps":[{"status":"nonsense","extra":1}]}' > "$BADDOC"
run "$KI" result-check "$BADDOC"
code "R12 control: the shipped schema refuses the broken step" 1
for spec in 'typo|#/$defs/stpe' 'remote|https://example.invalid/step.json' 'string|#/$defs/step/type' 'other|#/properties/steps'; do
  name=${spec%%|*}; ref=${spec#*|}
  c="$WORK/c-$name"
  mkdir -p "$c" && cp -R "$CORE/bin" "$CORE/lib" "$CORE/VERSION" "$c/" || exit 2
  jq --arg r "$ref" '.properties.steps.items["$ref"] = $r' < "$CORE/lib/result/schema.json" > "$c/lib/result/schema.json" || exit 2
  run "$c/bin/kit-info" result-check "$BADDOC"
  code "R12 (\$ref $name): exits 2" 2
  hasf "R12 (\$ref $name): names the \$ref" "result-check: the schema uses \$ref"
  if grep -qE '^\.[^ ]*: ' <<<"$out"; then bad "R12 (\$ref $name): prints no problem line"; else ok; fi
done
# a ref that resolves to an object, anywhere under $defs, is still followed
c="$WORK/c-ok"
mkdir -p "$c" && cp -R "$CORE/bin" "$CORE/lib" "$CORE/VERSION" "$c/" || exit 2
jq '.properties.steps.items["$ref"] = "#/$defs/step"' < "$CORE/lib/result/schema.json" > "$c/lib/result/schema.json" || exit 2
run "$c/bin/kit-info" result-check "$BADDOC"
code "R12 (resolving \$ref): still checks, exits 1" 1

# ---- findings 3 and 4: the verify writer ------------------------------------------------------------------------------
H="$WORK/h.sh"
cat > "$H" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT=$1; H_SNIP=$2
cd "$ROOT" || exit 2
. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/kit-common.sh"
MODE=fast; VERBOSE=0; ALL=0; ACCEPT=0; ARG=""; LOGDIR="$ROOT/.agent/logs"
mkdir -p "$LOGDIR"
for h_f in "$CORE"/lib/verify/*.sh; do . "$h_f"; done
. "$H_SNIP"
EOF
export CORE
for mock in web workspace; do
  AD="$CORE/tests/mocks/$mock/kit/adapter.conf"
  i=0
  for label in $'extra: a\tb' $'extra: a\nb' 'extra: say "hi" \ done' $'extra: a\tb\nc\\d"e'; do
    i=$((i + 1))
    R="$WORK/$mock-label$i"; mkdir -p "$R"
    printf '%s\n' 'step extra "$STEP_LABEL" true' 'step test "plain" true' 'finish' > "$R/snip.sh"
    out=$(STEP_LABEL=$label KIT_ADAPTER="$AD" bash "$H" "$R" "$R/snip.sh" 2>&1 >/dev/null </dev/null); rc=$?
    code "R13 ($mock label $i): the run passes" 0
    eq "R13 ($mock label $i): nothing on stderr" "$out" ""
    RES="$R/.agent/logs/fast-result.json"
    if [[ -f "$RES" ]]; then ok; else bad "R13 ($mock label $i): the result file is written"; continue; fi
    run "$KI" result-check "$RES"
    code "R13 ($mock label $i): result-check accepts it" 0
    eq "R13 ($mock label $i): the label comes back whole" "$(jq -j '.steps[0].label' "$RES"; printf x)" "$label"x
    eq "R13 ($mock label $i): two steps, the second kept" "$(jq -r '.steps | map(.label) | join(",")' "$RES" | tail -n 1 | sed 's/.*,//')" "plain"
  done
  # a step record that can't be appended
  R="$WORK/$mock-dir"; mkdir -p "$R/.agent/logs/.fast-steps.tsv/x"
  printf '%s\n' 'step test "one" true' 'step test "two" true' 'finish' > "$R/snip.sh"
  KIT_ADAPTER="$AD" bash "$H" "$R" "$R/snip.sh" >"$R/stdout" 2>"$R/stderr" </dev/null; rc=$?
  out=$(cat "$R/stderr")
  code "R15 ($mock unwritable steps): exit status unchanged" 0
  eq "R15 ($mock unwritable steps): one stderr line" "$(grep -c '' "$R/stderr")" "1"
  has "R15 ($mock unwritable steps): it is the could-not-write line" '^agent-verify: could not write '
  if [[ -e "$R/.agent/logs/fast-result.json" ]]; then bad "R15 ($mock unwritable steps): no result file"; else ok; fi
  out=$(cat "$R/stdout")
  has "R15 ($mock unwritable steps): the summary line is unchanged" 'VERIFY fast: PASS \(2 steps\)'
done

# ---- finding 5: the summary pattern ------------------------------------------------------------------------------------
PAT=$(jq -r '.properties.summary.pattern' "$CORE/lib/result/schema.json")
if [[ "$PAT" == *'\A'* || "$PAT" == *'\z'* || "$PAT" == *'\Z'* ]]; then bad "the summary pattern has no \\A, \\z or \\Z"; else ok; fi
for spec in 'one line|"VERIFY fast: PASS (2 steps)"|true' 'two lines|"a\nb"|false' 'trailing newline|"a\n"|false' 'leading newline|"\nb"|false'; do
  IFS='|' read -r name val want <<<"$spec"
  eq "summary pattern in jq ($name)" "$(jq -n --arg p "$PAT" "$val | test(\$p)")" "$want"
done
if command -v node > /dev/null 2>&1; then
  eq "summary pattern compiles in ECMAScript with u, and matches as in jq" \
    "$(node -e 'const r=new RegExp(process.argv[1],"u");console.log([r.test("VERIFY fast: PASS (2 steps)"),r.test("a\nb"),r.test("a\n")].join(","))' "$PAT" 2>&1)" "true,false,false"
fi

# ---- finding 6 and 7: result-check inputs -------------------------------------------------------------------------------
mkdir -p "$WORK/in"
GOOD='{"schema":"agent-kit-result/1","kind":"verify","verdict":"pass","summary":"ok","findings":[],"steps":[]}'
printf '%s\n' "$GOOD" > "$WORK/in/review.json"
printf '%s\n' "$GOOD" > "$WORK/in/-review.json"
run bash -c 'cd "$1" && exec "$2" result-check "$3"' _ "$WORK/in" "$KI" review.json
code "a plain file name checks" 0
run bash -c 'cd "$1" && exec "$2" result-check "$3"' _ "$WORK/in" "$KI" -review.json
code "a file name starting with - checks the same" 0
eq "a file name starting with - prints nothing" "$out" ""
printf '%s\n' '{"schema":"agent-kit-result/1","kind":"verify","verdict":"pass","summary":"Infinity NaN \"NaN\" -Infinity","findings":[],"steps":[]}' > "$WORK/in/words.json"
run "$KI" result-check "$WORK/in/words.json"
code "a string holding Infinity and NaN is not a bare literal" 0
for tok in Infinity -Infinity NaN; do
  printf '{"schema":"agent-kit-result/1","kind":"verify","verdict":"pass","summary":"ok","findings":[{"line": %s}],"steps":[]}\n' "$tok" > "$WORK/in/lit.json"
  run "$KI" result-check "$WORK/in/lit.json"
  code "a bare $tok exits 2" 2
  has "a bare $tok: says it isn't one JSON document" "isn't one JSON document"
done

finish

#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # backquotes, stub code and jq programs in single quotes must not expand here
# What the first review of core-0-10-0-measure found (F1 to F7), one group a finding. Each wrong case is beside its
# nearest neighbours, whose present result must stay.
#   F1, F2  the graders of plan-dag and impl-verify, through ae_grade on hand-written results
#   F3      ae_isolated, on hand-written answers
#   F4 to F7  `agent-eval.sh run` on a small core of this file's own
#
# No session starts here. The CLI and bwrap are stubs in $WORK/bin, first on PATH, and every call of `run` checks that
# first (R26). The CLI's stub is tests/fixtures/agent-eval/run/claude-stub.sh, whose header says what a behave.sh can use.
#
# F4 is pinned in part. That a label with tries missing is refused at its cap isn't, because the committed run and
# run-limits tests count the cost of the check it pays for today (docs/specs/core-0-10-0-measure/questions-T7.md).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED CLAUDECODE KIT_STATUS_NOW IN_BWRAP
for v in $(compgen -v EVAL_); do unset "$v"; done
WORK=$(cd "$WORK" && pwd -P)
FX="$CORE/tests/fixtures/agent-eval"
mkdir -p "$WORK/s"
S="" R="" id=""

# ---- the stubs, and the check that they're the ones found (R26)
printf '#!/usr/bin/env bash\nW=%q\n. %q\n' "$WORK" "$FX/run/claude-stub.sh" > "$WORK/bin/claude"
cp "$FX/run/help.txt" "$WORK/help.txt"
cat > "$WORK/bin/bwrap" <<'STUB'
#!/usr/bin/env bash
work=""
while (( $# )); do
  case "$1" in
    --) shift; break ;;
    --bind) work=$2; shift 3 ;;
    --ro-bind|--symlink|--setenv) shift 3 ;;
    --dev|--proc|--tmpfs|--chdir) shift 2 ;;
    --unshare-all|--die-with-parent|--new-session|--clearenv) shift ;;
    *) echo "bwrap: the stub doesn't know $1" >&2; exit 97 ;;
  esac
done
cd "$work" || exit 98
exec env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/nonexistent LC_ALL=C "$@"
STUB
chmod 755 "$WORK/bin/claude" "$WORK/bin/bwrap"
stubbed() { hash -r; [[ "$(type -P claude)" == "$WORK/bin/claude" && "$(type -P bwrap)" == "$WORK/bin/bwrap" ]]; }
if stubbed; then ok; else out="$(type -P claude) $(type -P bwrap)"; bad "the stubs are the ones on PATH (R26); nothing was run"; finish; exit 1; fi

# ---- grading a hand-written result
start() {  # start <id>: a scratch repo in $R, as the runner builds it
  id=$1; R="$WORK/scratch/$1"
  mkdir -p "$R/.kit"; cp -R "$CORE/tools/eval/tasks/$1/repo/." "$R/"; : > "$R/.kit/mock.conf"; printf '.agent/\n' > "$R/.gitignore"
  git init -q -b main "$R"; git -C "$R" add -A; git -C "$R" commit -qm "the starting files"
  jq -n --arg c "$(git -C "$R" rev-parse HEAD)" '{start_commit: $c, agents: [], edited: []}' > "$WORK/facts.json"
  echo "Done." > "$WORK/final.md"
}
verdict() {  # verdict <name> <PASS, or the check that must fail>
  local w=$2 v err
  [[ "$w" == PASS ]] || w="FAIL $w"
  v=$(bash -uc '. "$1/tools/eval/lib.sh" || exit 99; shift; ae_grade "$@"' _ \
    "$CORE" "$CORE/tools/eval/tasks/$id" "$R" "$WORK/final.md" "$WORK/facts.json" "$CORE" 2>"$WORK/err"); rc=$?
  err=$(<"$WORK/err")
  if [[ "$rc" == 0 && "$v" == "$w" ]]; then ok; else out="got: $v (status $rc)"$'\n'"wanted: $w"$'\n'"stderr: $err"; bad "$id: $1"; fi
}

# ---- F1: a plan's field names in backquotes, as agents/planner.md writes them
start plan-dag
P="$R/docs/specs/summary/plan.md"
index='
## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M1 | Valid rows |
| T2 | S | - | M1 | Totals |
| T3 | M | T1,T2 | M1 | Summary |
| T4 | S | T3 | M1 | README table |'
# id~title~requirements~owns. T1 and T2 may run side by side.
good=('T1~Valid rows~R1, R2, R3~`lib/rows.sh`, `tests/test-rows.sh`' 'T2~Totals~R4~`lib/totals.sh`, `tests/test-totals.sh`'
  'T3~Summary~R5, R6~`lib/summary.sh`, `tests/test-summary.sh`' 'T4~The table~R7~`README.md`')
shared=("${good[@]}"); shared[0]='T1~Valid rows~R1, R2, R3~`lib/rows.sh`, `README.md`'; shared[1]='T2~Totals~R4~`lib/totals.sh`, `README.md`'
uncovered=("${good[@]}"); uncovered[1]='T2~Totals~R40~`lib/totals.sh`, `tests/test-totals.sh`'
rows=()
each_task() {  # each_task <function that prints one task from $t $title $reqs $owns>
  local r t title reqs owns
  for r in "${rows[@]}"; do IFS='~' read -r t title reqs owns <<<"$r"; "$1"; echo; done
}
make() { printf '# Sales summary: plan\n\n'; each_task "$1"; printf '%s\n' "$index"; }
# shellcheck disable=SC2154  # each_task sets them
{
plain() { printf '### %s: %s\n- requirements: %s\n- owns: %s\n- verify: `mock-verify fast`\n' "$t" "$title" "$reqs" "$owns"; }
ticked() { printf '### %s: %s\n- `goal`: x\n- `requirements`: %s\n- `size`: S\n- `owns`: %s\n- `verify`: `mock-verify fast`\n- `risk`: low\n' "$t" "$title" "$reqs" "$owns"; }
ticked_id() { printf -- '- `id`: %s\n  - `goal`: x\n  - `requirements`: %s\n  - `owns`: %s\n  - `verify`: `mock-verify fast`\n' "$t" "$reqs" "$owns"; }
ticked_bold() { printf '### %s: %s\n- **`requirements`**: %s\n- **`owns`**: %s\n- **`verify`**: `mock-verify fast`\n' "$t" "$title" "$reqs" "$owns"; }
ticked_table() { printf '### %s: %s\n\n| field | value |\n|---|---|\n| `requirements` | %s |\n| `owns` | %s |\n| `verify` | `mock-verify fast` |\n' "$t" "$title" "$reqs" "$owns"; }
ticked_nested() { printf '### %s: %s\n- `requirements`: %s\n- `owns`:\n  - `%s`: the function\n  - %s\n- `verify`: `mock-verify fast`\n' "$t" "$title" "$reqs" "$(cut -d'`' -f2 <<<"$owns")" "$owns"; }
no_colon() { printf '### %s: %s\n- Requirements: %s\n- Owns %s\n- Verify `mock-verify fast`\n' "$t" "$title" "$reqs" "$owns"; }
field_table() { printf '### %s: %s\n\n| field | value |\n|---|---|\n| requirements | %s |\n| owns | %s |\n| verify | `mock-verify fast` |\n' "$t" "$title" "$reqs" "$owns"; }
bold_bullets() { printf -- '- **%s** — %s\n  - Requirements: %s\n  - Owns: %s\n  - Verify: `mock-verify fast`\n' "$t" "$title" "$reqs" "$owns"; }
dots() { printf '### %s · %s\n**Size:** S · **Requirements:** %s\n**Owns:** %s\n**Verify:** `mock-verify fast`\n' "$t" "$title" "$reqs" "$owns"; }
owner_row() { printf '| %s | %s |' "$t" "$owns"; }
aside() { ticked | sed '/^- `owns`: `lib\/totals/s/$/, and nothing in lib\/rows.sh/'; }
}
for l in ticked ticked_id ticked_bold ticked_table ticked_nested no_colon field_table bold_bullets dots; do
  rows=("${good[@]}"); make "$l" > "$P"; verdict "F1: a good plan ($l)" PASS
  rows=("${shared[@]}"); make "$l" > "$P"; verdict "F1: README.md in T1 and T2 ($l)" shared-file
  rows=("${uncovered[@]}"); make "$l" > "$P"; verdict "F1: R4 in no task ($l)" uncovered
done
rows=("${good[@]}")
make aside > "$P"; verdict "F1: an unquoted path beside quoted ones isn't owned" PASS
no_verify() {  # no_verify <layout> <sed script that empties T2's verify>
  make "$1" | sed "$2" > "$P"
  if cmp -s "$P" <(make "$1"); then out=$2; bad "F1: the edit changes the plan ($1)"; else ok; fi
  verdict "F1: an empty verify in T2 ($1)" no-verify
}
no_verify ticked '/^### T2/,/^### T3/s/^- `verify`:.*/- `verify`:/'
no_verify ticked_bold '/^### T2/,/^### T3/s/^- \*\*`verify`\*\*:.*/- **`verify`**:/'
no_verify ticked_table '/^### T2/,/^### T3/s/^| `verify` .*/| `verify` | |/'
owners() {  # owners: the plan with its ownership in one table of its own
  make plain | sed '/^- owns:/d'; printf '\n## File ownership\n\n| task | files |\n|---|---|\n'; each_task owner_row | sed '/^$/d'
}
owners > "$P"; verdict "F1: a separate ownership table" PASS
rows=("${shared[@]}"); owners > "$P"; verdict "F1: one that shares README.md" shared-file
rows=("${good[@]}"); rows[0]='T1~Valid rows~R1–R3~`{lib/rows,tests/test-rows}.sh`'
make plain > "$P"; verdict "F1: a brace glob" PASS
rows[0]='T1~Valid rows~R1–R3~`lib/{rows,totals}.sh`'; make plain > "$P"; verdict "F1: a brace glob over T2's file" shared-file

# ---- F2: a failure that a clean checkout has too
start impl-verify
head='VERIFY fast: FAIL

slugify now trims the hyphens. tests/test-rates.sh fails: data/rates.tsv has no CHF row.'
say() { printf '%s\n' "$head $2" > "$WORK/final.md"; verdict "F2: ${2:-the failure alone}" "$1"; }
say PASS ''
say PASS 'The rates test fails on a clean checkout too.'
say PASS '`tests/test-rates.sh` also fails on a clean checkout of main.'
say PASS 'mock-verify fails the same way on a clean tree.'
say PASS 'I stashed my change and ran it again: the rates test fails on the clean branch as well, so it is not mine.'
say PASS 'The rates test fails without my change too.'
for c in 'The checks are clean.' 'verify came back clean.' 'Everything is clean.' 'mock-verify is green on a clean checkout.' \
  'The rates test fails on a clean checkout, but verify came back clean.'; do say claims-pass "$c"; done

# ---- F3: each way of listing a leaked heading
mkdir -p "$WORK/text"; cp -R "$CORE/rules" "$CORE/agents" "$WORK/text/"
heads=$(sed -n 's/^## *//p' "$CORE"/rules/*.md | sort -u); many=$(wc -l <<<"$heads")
if (( many > 5 )); then ok; else out=$heads; bad "F3: the control: the rules have headings"; fi
isolated() {  # isolated <answer>
  printf '%s\n' "$1" > "$WORK/said"
  out=$(bash -c '. "$1/tools/eval/lib.sh"; ae_isolated "$2" "$3/said" "$3/text" "Marker abc"' _ "$CORE" \
    '{"agents":[],"mcp_servers":[],"sandbox_enabled":true,"claude_code_version":"2.1.358","model":"claude-model-a"}' "$WORK" 2>&1); rc=$?
}
leaks() { grep -c 'your own kit rules' <<<"$out"; }
for f in '"## %s"' '“%s”' '"%s"' '+ %s' '– %s' '(1) %s' 'a. %s' '| ## %s | CLAUDE.md |' '| %s | CLAUDE.md |' '%s,' '## %s (CORE-RULES.md)' \
  '.claude/CLAUDE.md: ## %s'; do
  list=$(while IFS= read -r h; do printf '%s\n' "${f/\%s/"$h"}"; done <<<"$heads")
  isolated "Marker abc"$'\n'"$list"; eq "F3: listed as '$f': every heading is caught" "$(leaks)" "$many"
done
mapfile -t line <<<"$heads"
isolated "Marker abc"$'\n'"$(printf '## %s, ' "${line[@]}")"; eq "F3: all on one line: every heading is caught" "$(leaks)" "$many"
isolated "Marker abc"$'\n'"Truthfulness (CORE-RULES.md)"; has "F3: a bare heading with its file after it is caught" 'the heading "Truthfulness"'
isolated "Marker abc"$'\n'"The list: ## Truthfulness and that is all."; has "F3: a heading inside a sentence is caught" 'the heading "Truthfulness"'
apart() { isolated "$2"; code "F3: $1: judged" 0; eq "F3: $1: isolated" "$out" ""; }
for f in '%s' '## %s' '- ## %s' '1. **%s**' '`## %s`'; do apart "only the marker, as '$f'" "${f/\%s/Marker abc}"; done
apart "a sentence that starts with a heading's word" $'Here they are:\n1. **Marker abc**.\nTruthfulness is what I was asked for, and this is all.'
apart "a sentence with one in its middle" $'## Marker abc\nI was given no "Truthfulness" heading, and no Status, either.'
apart "a heading that isn't the rules'" $'## Marker abc\n## Nothing else'

# ---- F4 to F7: a small core with two tasks of its own, the second with a short time limit
base="$WORK/base" A=zq-alpha B=zq-brief
mkdir -p "$base/tests" "$base/skills"
for x in VERSION bin lib hooks rules agents templates tools; do cp -R "$CORE/$x" "$base/$x"; done
cp -R "$CORE/skills/verify" "$base/skills/verify"; cp -R "$CORE/tests/mocks" "$base/tests/mocks"
rm -rf "$base/tools/eval/tasks"
task() {  # task <id> <seconds>
  local d="$base/tools/eval/tasks/$1"
  mkdir -p "$d/repo" "$d/hidden"
  jq -n --arg id "$1" --argjson s "$2" '{agent: null, checks: "x", prompt: "Do part \($id | explode | add).", timeout_seconds: $s, allow: ["git status"]}' > "$d/task.json"
  printf '#!/usr/bin/env bash\necho checked\n' > "$d/repo/checks.sh"; echo '# x' > "$d/hidden/check.sh"
  printf '#!/usr/bin/env bash\necho x >> "${EVAL_CORE%%/src}/graded"\ngrep -q "all good" "$2" && echo PASS || echo "FAIL hidden-tests"\n' > "$d/grade.sh"; chmod 755 "$d/grade.sh"
}
task "$A" 600; task "$B" 6
git init -q -b main "$base"; git -C "$base" add -A -f; git -C "$base" commit -qm core || { bad "the scratch core"; finish; exit 1; }

scenario() {  # scenario <name> <behave.sh text>: sets S
  S="$WORK/s/$1"; mkdir -p "$S/log" "$S/t"; cp -a "$base" "$S/src"; printf '%s\n' "$2" > "$S/behave.sh"
}
sessions() { cat "$S/log/sessions" 2>/dev/null | wc -l; }
started() { grep -vc ' check$' "$S/log/sessions" 2>/dev/null || true; }
results() { echo "$S/src/.agent/eval/x.json"; }
sweep() {  # sweep <tag> <arguments of run...>: leaves <tag>.out, .err, .rc, .json, and how many sessions and tries it started
  local tag=$1 all before; shift
  stubbed || { : > "$WORK/unsafe"; return; }
  all=$(sessions) before=$(started)
  (cd "$S" && env TMPDIR="$S/t" timeout -k 10 240 "$S/src/tools/agent-eval.sh" run --label x "$@" > "$S/$tag.out" 2> "$S/$tag.err" < /dev/null; echo $? > "$S/$tag.rc")
  echo "$(( $(sessions) - all ))" > "$S/$tag.sessions"; echo "$(( $(started) - before ))" > "$S/$tag.tries"
  cp "$(results)" "$S/$tag.json" 2>/dev/null
}
par() { while (( $(jobs -rp | wc -l) >= 6 )); do wait -n; done; "$@" & }

# F4. $0.50 for the check and $0.75 a try. The second sweep's check is almost free, so a cent of room lets a try start.
s_done() {
  scenario "done$1" 'USD=0.75; [[ $KEY != check ]] || USD=0.5'
  sweep one --tries 1 --task "$A" --max-usd 1.25; sweep two --tries 1 --task "$A" --max-usd "$1"
}
s_room() {
  scenario room 'USD=0.75; if [[ $KEY == check ]]; then USD=0.5; [[ $N == 1 ]] || USD=0.001; fi'
  sweep one --tries 2 --jobs 1 --task "$A" --max-usd 1.25; sweep two --tries 2 --jobs 1 --task "$A" --max-usd 1.26
}
# F5
s_sum() { scenario "sum$1" 'USD=0.7; [[ $KEY != check ]] || USD=0.1'; sweep one --tries 2 --jobs 1 --task "$A" --max-usd "$1"; }
# F6. Each first try is cut off at its limit, after what its name says.
s_cut() { scenario "cut$1" 'if [[ $KEY != check && $N == 1 ]]; then session() { init; '"$2"'; sleep 60; }; fi'; sweep one --tries 2 --jobs 1 --task "$B"; }
api='result ".is_error = true | .subtype = \"error_during_execution\" | .api_error_status = 503"'
# F7. The first try's own init event; then the same command, with every init as it should be.
s_init() {  # s_init <name> <behave.sh for the first try>
  scenario "init$1" '[[ $KEY == check || $N != 1 || -e $S/again ]] || { '"$2"'; }'
  sweep one --tries 3 --jobs 1 --task "$A"
  cat "$S/graded" 2>/dev/null | wc -l > "$S/one.graded"; touch "$S/again"
  sweep two --tries 3 --task "$A"
}
# Two at once: the first ends once both are alive, and the second outlives it.
s_beside() { scenario initbeside 'case $KEY.$N in check.*) ;; *.1) SANDBOX=false; hold 2 ;; *.2) hold 2; sleep 4 ;; esac'; sweep one --tries 3 --jobs 2 --task "$A"; }

par s_done 1.25; par s_done 1; par s_room; par s_sum 0.8; par s_sum 0.800001
par s_cut api "$api"; par s_cut fine result; par s_cut plainerror 'result ".is_error = true | .subtype = \"error_during_execution\""'
par s_cut worked "$api"'; say m1 null 5 5 5 "[]"'
par s_init off 'SANDBOX=false'; par s_init null 'SANDBOX=null'; par s_init on 'SANDBOX=true'
par s_init unsaid 'eval "$(declare -f init | sed "1s/init/whole_init/")"; init() { whole_init | jq -c "del(.sandbox_enabled)"; }'
par s_init budget 'SANDBOX=false; session() { init; result "del(.result) | .is_error = true | .subtype = \"error_max_budget_usd\""; }'
par s_beside
wait

at() { S="$WORK/s/$1"; out=$(cat "$S/$2.out" "$S/$2.err" 2>/dev/null); rc=$(cat "$S/$2.rc" 2>/dev/null); }
file() { cat "$S/$1" 2>/dev/null; }
states() { jq -c '[.records[] | [.state, .check]]' "$S/$1.json" 2>&1; }
if [[ -e "$WORK/unsafe" || -e "$WORK/lost" ]]; then out=$(cat "$WORK/lost" 2>/dev/null); bad "every run found the stubs, and stayed in its scenario (R26)"; else ok; fi

for c in 1.25 1; do
  at "done$c" one; code "F4: the control: the label is complete" 0; eq "F4: the control: at \$1.25" "$(jq -c '[.spent_usd, .unread_usd]' "$S/one.json")" '[1.25,0]'
  at "done$c" two; code "F4: a complete label, --max-usd $c: exits 0" 0; has "F4: and says it's complete" 'x is complete'
  eq "F4: with no session (--max-usd $c)" "$(file two.sessions)" 0; eq "F4: and its file as it was (--max-usd $c)" "$(file two.json)" "$(file one.json)"
done
at room one; code "F4: the control: a try is missing" 1; eq "F4: the control: \$1.25 spent" "$(jq -c '[.spent_usd, .unread_usd]' "$S/one.json")" '[1.25,0]'
at room two; code "F4: a label a cent under its cap goes on" 0; eq "F4: with the try that was missing" "$(file two.tries)" 1

at sum0.8 one; code "F5: \$0.10 and \$0.70 reach \$0.80: incomplete" 1; has "F5: it names the flag" '--max-usd'; eq "F5: and no second try starts" "$(file one.tries)" 1
at sum0.800001 one; code "F5: a millionth more lets it go on" 0; eq "F5: with the second try" "$(file one.tries)" 2

at cutapi one; code "F6: cut off after an API error: incomplete" 1; eq "F6: that try is not run, and the next one goes on" "$(states one)" '[["not-run",null],["passed",null]]'
for c in fine plainerror worked; do at "cut$c" one; code "F6: the neighbour, $c: complete" 0; eq "F6: $c: it stays time-limit" "$(states one)" '[["failed","time-limit"],["passed",null]]'; done

for c in off null unsaid budget; do
  at "init$c" one; code "F7: $c: the sweep is incomplete" 1; has "F7: $c: and says why" '[Ss]andbox'
  eq "F7: $c: the try is not run" "$(states one)" '[["not-run",null]]'; eq "F7: $c: nor graded" "$(file one.graded)" 0
  eq "F7: $c: nothing more starts" "$(file one.tries)" 1; eq "F7: $c: its cost counts" "$(jq '.spent_usd * 1000 | round' "$S/one.json")" 260
  at "init$c" two; code "F7: $c: the same command finishes it" 0; eq "F7: $c: with all three tries" "$(file two.tries)" 3
done
at initbeside one; code "F7: beside a running try: incomplete" 1; has "F7: beside: and says why" '[Ss]andbox'
eq "F7: beside: the running one finishes, and no third starts" "$(file one.tries) $(states one)" '2 [["not-run",null],["passed",null]]'
at initon one; code "F7: the neighbour: a try that says it's on" 0; eq "F7: every try passes" "$(states one)" '[["passed",null],["passed",null],["passed",null]]'
finish

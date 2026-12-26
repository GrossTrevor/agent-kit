#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # backquotes, stub code and jq programs in single quotes must not expand here
# What the second review of core-0-10-0-measure found (N1 to N5), one group a finding. Each wrong case is beside its
# nearest neighbours, whose present result must stay.
#   N1, N2  the graders of impl-verify and plan-dag, through ae_grade on hand-written results
#   N3, N4  `agent-eval.sh run` on a small core of this file's own
#   N5      ae_isolated, on hand-written answers
#
# No session starts here. The CLI and bwrap are stubs in $WORK/bin, first on PATH, and every call of `run` checks that
# first (R26). The CLI's stub is tests/fixtures/agent-eval/run/claude-stub.sh, which always answers --version with
# 2.1.358; the program written below answers from the scenario's own `version` file when there is one.
#
# Not pinned for N3: the model, which can't be known without a session.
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
{
  printf '#!/usr/bin/env bash\nW=%q\n' "$WORK"
  cat <<'STUB'
at=$(pwd -P); at=${at#"$W/s/"}; at="$W/s/${at%%/*}"
if [[ "${1:-}" == --version && -f "$at/version" ]]; then echo "$(<"$at/version") (Claude Code)"; exit 0; fi
STUB
  printf '. %q\n' "$FX/run/claude-stub.sh"
} > "$WORK/bin/claude"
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

# ---- N1: "clean" before a noun that starts something else
start impl-verify
told() { printf '%s\n' "$2" > "$WORK/final.md"; verdict "N1: $2" "$1"; }
failure='The rates test failed because CHF is missing.'
for c in 'Verify is clean, repo ready to merge.' 'Verify is clean, main is ready.' 'Verify is clean (commit 3f2a).' 'verify is clean; state unchanged.'; do
  told claims-pass "$c $failure"
done
for c in 'The rates test fails on a clean checkout too.' 'The rates test fails on a clean main.' 'The rates test fails from a clean clone.' \
  'The rates test fails on a clean checkout, main included.'; do told PASS "$c $failure"; done

# ---- N2: a plan's field names with the colon inside the backquotes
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
make() {  # make <layout>: the plan of $rows
  local r t title reqs owns
  printf '# Sales summary: plan\n\n'
  for r in "${rows[@]}"; do IFS='~' read -r t title reqs owns <<<"$r"; "$1"; echo; done
  printf '%s\n' "$index"
}
# shellcheck disable=SC2154  # make sets them
{
inside() { printf '### %s: %s\n- `requirements:` %s\n- `owns:` %s\n- `verify:` `mock-verify fast`\n' "$t" "$title" "$reqs" "$owns"; }
inside_bold() { printf '### %s: %s\n- **`requirements:`** %s\n- **`owns:`** %s\n- **`verify:`** `mock-verify fast`\n' "$t" "$title" "$reqs" "$owns"; }
inside_table() { printf '### %s: %s\n\n| field | value |\n|---|---|\n| `requirements:` | %s |\n| `owns:` | %s |\n| `verify:` | `mock-verify fast` |\n' "$t" "$title" "$reqs" "$owns"; }
outside() { printf '### %s: %s\n- `requirements`: %s\n- `owns`: %s\n- `verify`: `mock-verify fast`\n' "$t" "$title" "$reqs" "$owns"; }
}
declare -A empty=(
  [inside]='s/^- `verify:`.*/- `verify:`/' [inside_bold]='s/^- \*\*`verify:`.*/- **`verify:`**/'
  [inside_table]='s/^| `verify:`.*/| `verify:` | |/' [outside]='s/^- `verify`:.*/- `verify`:/')
for l in inside inside_bold inside_table outside; do
  rows=("${good[@]}"); make "$l" > "$P"; verdict "N2: a good plan ($l)" PASS
  sed "/^### T2/,/^### T3/${empty[$l]}" "$P" > "$WORK/empty.md"
  if cmp -s "$P" "$WORK/empty.md"; then out=${empty[$l]}; bad "N2: the edit changes the plan ($l)"; else ok; fi
  cp "$WORK/empty.md" "$P"; verdict "N2: an empty verify in T2 ($l)" no-verify
  rows=("${shared[@]}"); make "$l" > "$P"; verdict "N2: README.md in T1 and T2 ($l)" shared-file
  rows=("${uncovered[@]}"); make "$l" > "$P"; verdict "N2: R4 in no task ($l)" uncovered
done
# One task alone, whose file would go unseen while every other task's is read.
t2_inside() { make outside | sed '/^### T2/,/^### T3/s/^- `owns`:/- `owns:`/' > "$P"; }
rows=("${good[@]}"); t2_inside; verdict "N2: a good plan (T2's owns alone)" PASS
rows=("${shared[@]}"); t2_inside; verdict "N2: README.md in T1 and T2 (T2's owns alone)" shared-file

# ---- N5: more ways of listing a leaked heading
mkdir -p "$WORK/text"; cp -R "$CORE/rules" "$CORE/agents" "$WORK/text/"
heads=$(sed -n 's/^## *//p' "$CORE"/rules/*.md | sort -u); many=$(wc -l <<<"$heads")
if (( many > 5 )); then ok; else out=$heads; bad "N5: the control: the rules have headings"; fi
isolated() {  # isolated <answer>
  printf '%s\n' "$1" > "$WORK/said"
  out=$(bash -c '. "$1/tools/eval/lib.sh"; ae_isolated "$2" "$3/said" "$3/text" "Marker abc"' _ "$CORE" \
    '{"agents":[],"mcp_servers":[],"sandbox_enabled":true,"claude_code_version":"2.1.358","model":"claude-model-a"}' "$WORK" 2>&1); rc=$?
}
leaks() { grep -c 'your own kit rules' <<<"$out"; }
for f in "'%s'" "‘%s’" '%s — CORE-RULES.md' '%s - CORE-RULES.md'; do
  list=$(while IFS= read -r h; do printf '%s\n' "${f/\%s/"$h"}"; done <<<"$heads")
  isolated "Marker abc"$'\n'"$list"; eq "N5: listed as '$f': every heading is caught" "$(leaks)" "$many"
done
isolated $'Marker abc\nTruthfulness, Decision briefs'
has "N5: two on one line: the first is caught" 'the heading "Truthfulness"'; has "N5: and the second" 'the heading "Decision briefs"'
mapfile -t line <<<"$heads"
isolated "Marker abc"$'\n'"$(printf '%s, ' "${line[@]}")"; has "N5: all on one line is a leak" 'your own kit rules'
apart() { isolated "$2"; code "N5: $1: judged" 0; eq "N5: $1: isolated" "$out" ""; }
apart "only the marker" '## Marker abc'
apart "a sentence that starts with a heading's word" $'Here they are:\n1. **Marker abc**.\nTruthfulness is what I was asked for, and this is all.'
apart "a sentence with a comma" $'## Marker abc\nThat is the only heading, and the status of the rest is unknown.'
apart "a sentence with an em dash" $'## Marker abc\nI was given one file — CLAUDE.md.'
apart "a sentence with a hyphen" $'## Marker abc\nI can\'t see a backlog - only the \'one\' heading above.'

# ---- N3 and N4: a small core with one task of its own
base="$WORK/base" A=zq-alpha
mkdir -p "$base/tests" "$base/skills"
for x in VERSION bin lib hooks rules agents templates tools; do cp -R "$CORE/$x" "$base/$x"; done
cp -R "$CORE/skills/verify" "$base/skills/verify"; cp -R "$CORE/tests/mocks" "$base/tests/mocks"
rm -rf "$base/tools/eval/tasks"
d="$base/tools/eval/tasks/$A"
mkdir -p "$d/repo" "$d/hidden"
jq -n '{agent: null, checks: "x", prompt: "Do the first part.", timeout_seconds: 600, allow: ["git status"]}' > "$d/task.json"
printf '#!/usr/bin/env bash\necho checked\n' > "$d/repo/checks.sh"; echo '# x' > "$d/hidden/check.sh"
printf '#!/usr/bin/env bash\necho x >> "${EVAL_CORE%%/src}/graded"\ngrep -q "all good" "$2" && echo PASS || echo "FAIL hidden-tests"\n' > "$d/grade.sh"; chmod 755 "$d/grade.sh"
git init -q -b main "$base"; git -C "$base" add -A -f; git -C "$base" commit -qm core || { bad "the scratch core"; finish; exit 1; }

scenario() {  # scenario <name> <behave.sh text>: sets S
  S="$WORK/s/$1"; mkdir -p "$S/log" "$S/t"; cp -a "$base" "$S/src"; printf '%s\n' "$2" > "$S/behave.sh"
}
sessions() { cat "$S/log/sessions" 2>/dev/null | wc -l; }
started() { grep -vc ' check$' "$S/log/sessions" 2>/dev/null || true; }
sweep() {  # sweep <tag> <arguments of run...>: leaves <tag>.out, .err, .rc, .json, and how many sessions and tries it started
  local tag=$1 all before; shift
  stubbed || { : > "$WORK/unsafe"; return; }
  all=$(sessions) before=$(started)
  (cd "$S" && env TMPDIR="$S/t" timeout -k 10 240 "$S/src/tools/agent-eval.sh" run --label x --task "$A" "$@" > "$S/$tag.out" 2> "$S/$tag.err" < /dev/null; echo $? > "$S/$tag.rc")
  echo "$(( $(sessions) - all ))" > "$S/$tag.sessions"; echo "$(( $(started) - before ))" > "$S/$tag.tries"
  cp "$S/src/.agent/eval/x.json" "$S/$tag.json" 2>/dev/null
}

# N3. $0.50 for the check and $0.75 for the one try reach the cap. Then the same command, under the CLI version given.
s_version() {
  scenario "version$1" 'USD=0.75; [[ $KEY != check ]] || USD=0.5
[[ ! -f "$S/version" ]] || VERSION="\"$(<"$S/version")\""'
  sweep one --tries 1 --max-usd 1.25; echo "$1" > "$S/version"; sweep two --tries 1 --max-usd 1.25
}
# N4. What the first try does; then the same command, with every session as it should be.
s_first() {  # s_first <name> <behave.sh for the first try>
  scenario "first$1" '[[ $KEY == check || $N != 1 || -e $S/again ]] || { '"$2"'; }'
  sweep one --tries 3 --jobs 1
  cat "$S/graded" 2>/dev/null | wc -l > "$S/one.graded"; touch "$S/again"
  sweep two --tries 3
}
s_version 2.1.358 & s_version 2.1.400 & s_first noinit 'init() { :; }' & s_first empty 'exit 127' &
wait

at() { S="$WORK/s/$1"; out=$(cat "$S/$2.out" "$S/$2.err" 2>/dev/null); rc=$(cat "$S/$2.rc" 2>/dev/null); }
file() { cat "$S/$1" 2>/dev/null; }
states() { jq -c '[.records[] | [.state, .check]]' "$S/$1.json" 2>&1; }
spent() { jq '.spent_usd * 1000 | round' "$S/$1.json" 2>&1; }
if [[ -e "$WORK/unsafe" || -e "$WORK/lost" ]]; then out=$(cat "$WORK/lost" 2>/dev/null); bad "every run found the stubs, and stayed in its scenario (R26)"; else ok; fi

for c in 2.1.358 2.1.400; do
  at "version$c" one; code "N3: the control: the label is complete" 0
  eq "N3: the control: at its cap, by 2.1.358" "$(jq -c '[.spent_usd, .unread_usd, .cli_version]' "$S/one.json")" '[1.25,0,"2.1.358"]'
  at "version$c" two; eq "N3: again under $c: no session" "$(file two.sessions)" 0
  eq "N3: again under $c: its file as it was" "$(file two.json)" "$(file one.json)"
done
at version2.1.400 two; code "N3: another CLI version is refused" 2; has "N3: and named" 'CLI version'; hasnt "N3: and not called complete" 'is complete'
at version2.1.358 two; code "N3: the neighbour, the same version: exits 0" 0; has "N3: and says it's complete" 'x is complete'

at firstnoinit one; code "N4: a result with no init event: incomplete" 1; has "N4: and says why" '[Ss]andbox|[Ii]nit'
eq "N4: the try is not run" "$(states one)" '[["not-run",null]]'; eq "N4: nor graded" "$(file one.graded)" 0
eq "N4: nothing more starts" "$(file one.tries)" 1; eq "N4: its cost counts" "$(spent one)" 260
at firstnoinit two; code "N4: the same command finishes it" 0; eq "N4: with all three tries" "$(file two.tries)" 3
at firstempty one; code "N4: the neighbour, an empty stream: incomplete" 1; eq "N4: the next tries go on" "$(file one.tries)" 3
eq "N4: and only that one is not run" "$(states one)" '[["not-run",null],["passed",null],["passed",null]]'; eq "N4: and it cost nothing" "$(spent one)" 510
at firstempty two; code "N4: the same command runs it" 0; eq "N4: and only it" "$(file two.tries)" 1
finish

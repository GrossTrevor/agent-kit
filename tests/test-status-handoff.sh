#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold template text, markdown and regexes with backticks and $
# core-pipeline-places T9 (R15-R17, R19, R23, R25, R26): kit-status handoff <slug>, and the morning renderer it shares.
# - R16: on a web-mock scratch with HANDOFF_TEMPLATE set and a ship branch, the steps are numbered from 1, with
#   {{SHIP}}, {{BASE}}, {{SLUG}}, {{TITLE}} (quotes, $, backticks and backslashes removed), {{REVIEW_UNIT}} and
#   {{REPO}} (".") filled in; a note: line is prose, and a step with no command and no note is "Do this by hand.";
#   {{?EVIDENCE}} and {{!EVIDENCE}} lines follow the evidence file, {{EVIDENCE}} is its absolute path and
#   {{EVIDENCE_Q}} that path shell-quoted (the scratch repo's path holds a space).
# - R16: on a workspace scratch with the ship branch in two of three repos: two groups, each headed "### <repo>",
#   numbered across both, each with a "Go to <repo>" cd step and its own base in {{BASE}}, no group for the third
#   repo, and a last "Go back to the workspace root" step (plan.md, Settled: hw_section_actions' shape).
# - R16: exit 2 naming HANDOFF_TEMPLATE when the key is empty and when its file is missing; exit 1 for an unknown slug
#   and for a slug whose ship branch is in no repo (plan.md, Settled); the same output from a linked worktree, and
#   nothing written (.agent/ unchanged).
# - R17: every output passes steps_lint --generated and ends with steps_end's "---" (also as a property, over random
#   templates from the morning-actions grammar); steps_from_template leaves nothing behind but STEPS_N, and reports a
#   missing template by its return code with no output (plan.md, Settled).
# - R19: a template's text is never run: `touch` lines, $(...) and backticks in it leave no file. Health FAILs when
#   HANDOFF_TEMPLATE names a missing file, and has no FAIL naming it when it's empty or the file exists.
# - R17: the morning report's "## Morning actions" section is byte for byte tests/fixtures/morning-actions-0.4.0.txt,
#   on both mocks. How the fixture is made, so it can be reproduced: morning_section below builds the scratch (a
#   hand-written run file, no lead: two specs, alpha with an evidence path and beta without, every task done, ship
#   and task branches made with git), runs `$CORE/bin/hawthorne report` there, keeps the lines from "## Morning
#   actions" up to the next "## " heading, and replaces every $WORK (also in its `pwd -P` spelling) by @WORK@. The
#   fixture holds one "@@ <mock>" line before each mock's section; lines before the first are commentary.
#   SHOW_MORNING=1 prints what this run computes, in the fixture's format. It was taken from the code as it was when
#   T9 started, before the renderer moved into lib/steps.sh.
# Synthetic data only; no git history needed. Scratch repos are never on a branch named main. SHOW=1 prints each
# command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset HANDOFF_TEMPLATE MORNING_ACTIONS_TEMPLATE REVIEW_UNIT AGENT_ISOLATION SPECS_TRACKED KIT_STATUS_NOW HAWTHORNE_NOW

LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"

KS="$CORE/bin/kit-status"
KI="$CORE/bin/kit-info"
HW="$CORE/bin/hawthorne"
FIX="$CORE/tests/fixtures/morning-actions-0.4.0.txt"
WP=$(cd "$WORK" && pwd -P) || exit 2
mkdir -p "$WORK/scratch"

# norm_work <file>: the file with $WORK, in both spellings (the longer first), replaced by @WORK@. Literal (awk index).
norm_work() {
  N_W=$WORK N_WP=$WP awk '
    function rep(s, f, t,   o, i) { if (f == "") return s; o = ""
      while ((i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } return o s }
    { s = $0
      if (length(ENVIRON["N_WP"]) >= length(ENVIRON["N_W"])) s = rep(rep(s, ENVIRON["N_WP"], "@WORK@"), ENVIRON["N_W"], "@WORK@")
      else s = rep(rep(s, ENVIRON["N_W"], "@WORK@"), ENVIRON["N_WP"], "@WORK@")
      print s }' "$1"
}
# A scratch kit: a copy of a mock's kit directory with lines appended to adapter.conf (the last line of a key wins).
scratch_kit() {  # scratch_kit <name> <mock: web|workspace> [lines...]; prints the adapter.conf path
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
commit_file() {  # commit_file <repo> <file> <text>: one commit on the current branch
  printf '%s\n' "$3" > "$1/$2"; git -C "$1" add "$2"; git -C "$1" commit -qm "$2"
}
branch_at() {  # branch_at <repo> <branch> <from>: a branch with one commit of its own, back on <from> after
  git -C "$1" switch -q -c "$2" "$3" || exit 2
  commit_file "$1" "${2//\//-}.txt" "synthetic work on $2"
  git -C "$1" switch -q "$3" || exit 2
}

# ================================================================================================================
# The morning report's Morning actions section (R17): how the fixture is made
# ================================================================================================================
run_file() {  # run_file <main> <base> <specs json> <tasks json>: a finished run's file, as hawthorne init writes it
  local d="$1/.agent/hawthorne"; mkdir -p "$d"
  jq -n --arg base "$2" --argjson specs "$3" --argjson tasks "$4" '
    {schema: 1, id: "20261129T010000Z", created: "2026-11-29T01:00:00Z", base: $base, base_sha: null, refs_sha: null,
     approved: null, campaign: null, budget_seconds: 3600, used_seconds: 1800, retries: 3, max_usd: null, spent_usd: 0,
     heartbeat_seconds: 7200, delegation: "## May decide\nnaming\n## Must park\nschema\n", specs: $specs, tasks: $tasks,
     decisions: [], stop_reason: "everything in scope finished", stop_detail: null, finished_at: "2026-11-29T01:30:00Z",
     segment_started: null, session: null, restarts: 0, safety: null, log: [{at: "2026-11-29T01:00:00Z", text: "run created"}]}' \
    > "$d/run-20261129T010000Z.json" || exit 2
  printf '20261129T010000Z\n' > "$d/current"
}
spec_row() {  # spec_row <slug> <title> <ship> <evidence or ->
  jq -cn --arg s "$1" --arg t "$2" --arg b "$3" --arg e "$4" '{slug: $s, title: $t, ship: $b, from: null, scoped: false,
    finished: true, verify_line: "VERIFY full: PASS (1 steps)", evidence: (if $e == "-" then null else $e end), level: "LOW",
    change_report: null, partial: false}'
}
task_row() {  # task_row <slug> <id> <branch>
  jq -cn --arg s "$1" --arg i "$2" --arg b "$3" '{slug: $s, id: $i, goal: "synthetic goal", size: "S", deps: [], verify: null,
    status: "done", attempts: 1, failures: [], parked: null, branch: $b, verify_line: "VERIFY fast: PASS (1 steps)",
    started: "2026-11-29T01:05:00Z", finished: "2026-11-29T01:10:00Z"}'
}
MW_TITLE='Alpha "quoted" $HOME `tick` change'
morning_section() {  # morning_section <mock>: the normalized section into $WORK/morning-<mock>.txt; rc and out as run's
  local m=$1 R a specs tasks sec="$WORK/morning-$1.txt"
  if [[ "$m" == web ]]; then
    a="$CORE/tests/mocks/web/kit/adapter.conf"
    R="$WORK/mw/repo"; new_git "$R" trunk
    mkdir -p "$R/.kit"; printf 'BASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"
    printf '.agent/\n' >> "$R/.git/info/exclude"
    git -C "$R" add .kit; git -C "$R" commit -qm kit
    git init -q --bare "$WORK/mw/remote.git"; git -C "$R" remote add origin "$WORK/mw/remote.git"
    branch_at "$R" task/alpha-T1 trunk; git -C "$R" branch ship/alpha task/alpha-T1
    branch_at "$R" task/beta-T1 trunk; git -C "$R" branch ship/beta task/beta-T1
    specs=$(jq -sc . <<<"$(spec_row alpha "$MW_TITLE" ship/alpha .agent/evidence/ship/alpha.md; spec_row beta 'Beta change' ship/beta -)")
    tasks=$(jq -sc . <<<"$(task_row alpha T1 task/alpha-T1; task_row beta T1 task/beta-T1)")
    run_file "$R" trunk "$specs" "$tasks"
  else
    a="$CORE/tests/mocks/workspace/kit/adapter.conf"
    R="$WORK/mws"; mkdir -p "$R/.wskit" "$R/src"; printf 'BASE_BRANCH=trunk\n' > "$R/.wskit/kit.conf"
    new_git "$R/src/pkga" trunk; new_git "$R/src/pkgb" trunk
    git init -q --bare "$WORK/mws-pkga.git"; git -C "$R/src/pkga" remote add origin "$WORK/mws-pkga.git"
    branch_at "$R/src/pkga" task/alpha-T1 trunk; git -C "$R/src/pkga" branch feature/alpha task/alpha-T1
    branch_at "$R/src/pkgb" task/alpha-T2 trunk; git -C "$R/src/pkgb" branch feature/alpha task/alpha-T2
    branch_at "$R/src/pkga" task/beta-T1 trunk; git -C "$R/src/pkga" branch feature/beta task/beta-T1
    specs=$(jq -sc . <<<"$(spec_row alpha "$MW_TITLE" feature/alpha .agent/evidence/feature/alpha.md; spec_row beta 'Beta change' feature/beta -)")
    tasks=$(jq -sc . <<<"$(task_row alpha T1 task/alpha-T1; task_row alpha T2 task/alpha-T2; task_row beta T1 task/beta-T1)")
    run_file "$R" trunk "$specs" "$tasks"
  fi
  out=$(cd "$R" && KIT_ADAPTER="$a" "$HW" report 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne report (%s)\n%s\n' "$m" "$out"; fi
  awk '/^## Morning actions$/ {on = 1; print; next} on && /^## / {exit} on' <<<"$out" > "$WORK/morning-$m.raw"
  norm_work "$WORK/morning-$m.raw" > "$sec"
}
fixture_section() {  # fixture_section <mock>: that mock's section of the fixture, exactly, into $WORK/fixture-<mock>.txt
  awk -v m="$1" '/^@@ / { on = ($2 == m); next } on' "$FIX" > "$WORK/fixture-$1.txt"
}
for m in web workspace; do
  morning_section "$m"
  code "R17 ($m): hawthorne report runs on the scratch run" 0
  if [[ -s "$WORK/morning-$m.txt" ]]; then ok; else bad "R17 ($m): the report has a Morning actions section"; fi
done
if [[ "${SHOW_MORNING:-0}" == 1 ]]; then
  for m in web workspace; do printf '@@ %s\n' "$m"; cat "$WORK/morning-$m.txt"; done
fi
if [[ ! -f "$FIX" ]]; then
  out="no such file: $FIX"; bad "tests/fixtures/morning-actions-0.4.0.txt exists (R17)"
else
  for m in web workspace; do
    fixture_section "$m"
    if [[ -s "$WORK/fixture-$m.txt" ]]; then ok; else out=""; bad "R17: the fixture has a section for $m"; fi
    if cmp -s "$WORK/fixture-$m.txt" "$WORK/morning-$m.txt"; then ok
    else out=$(diff "$WORK/fixture-$m.txt" "$WORK/morning-$m.txt"); bad "R17 ($m): Morning actions is byte for byte the fixture (0.4.0's output)"; fi
  done
fi
# The fixture is worth something only if it holds what the shared renderer makes: steps from the template, a note,
# the evidence prefixes and the workspace's per-repo groups.
out=$(cat "$WORK/morning-web.txt")
has "R17 (web): the fixture's section has template steps" '^git push -u origin ship/alpha$'
has "R17 (web): with the title's quotes and \$ stripped" '--title "Alpha quoted HOME tick change" --body-file \.agent/evidence/ship/alpha\.md$'
has "R17 (web): and the no-evidence variant for beta" '^gh pr create --base trunk --head ship/beta --title "Beta change" --fill$'
out=$(cat "$WORK/morning-workspace.txt")
has "R17 (workspace): a group for the repo with a remote" '^wsctl review create --repo src/pkga --branch feature/alpha --onto trunk'
has "R17 (workspace): the local review for the repo without one" '^git diff trunk\.\.\.feature/alpha$'
has "R17 (workspace): the evidence line" '^# attach \.agent/evidence/feature/alpha\.md to the CR$'

# ================================================================================================================
# kit-status handoff on a web-mock scratch
# ================================================================================================================
# ho <adapter> <dir> <args...>: kit-status handoff from <dir>; stdout in $HO, stderr in $HOE, both in $out, exit in rc
HO="$WORK/ho.out" HOE="$WORK/ho.err"
ho() {
  local a=$1 d=$2; shift 2
  (cd "$d" && KIT_ADAPTER="$a" "$KS" handoff "$@") > "$HO" 2> "$HOE"; rc=$?
  out=$(cat "$HO" "$HOE")
  if (( SHOW )); then printf '\n$ kit-status handoff %s (%s, in %s)\n%s\n' "$*" "$a" "$d" "$out"; fi
  return 0
}
headers() { LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" "$1"; }
step_of() {  # step_of <file> <ERE>: the first step whose header matches, from its header to the --- that ends it
  H=$STEPS_HEADER_ERE RE=$2 LC_ALL=C awk 'f && /^---$/ {exit} !f && $0 ~ ENVIRON["H"] && $0 ~ ENVIRON["RE"] {f = 1} f' "$1"
}
block_of() {  # block_of <file> <ERE>: the lines inside that step's fence
  step_of "$1" "$2" | awk '/^```(bash|text)$/ {f = 1; next} f && /^```$/ {exit} f'
}
ends_with_end() {  # ends_with_end <file>: the last bytes are steps_end's "\n---\n\n"
  local t; t=$(tail -c 6 "$1"; printf x)
  [[ "$t" == $'\n---\n\nx' ]]
}
lint_ok() {  # lint_ok <label> <file>: R17 on one output
  local lint
  if lint=$(steps_lint --generated "$2"); then ok; else out="$lint"$'\n'"$(cat "$2")"; bad "$1: steps_lint --generated passes (R17)"; fi
  if ends_with_end "$2"; then ok; else out=$(tail -n 5 "$2" | od -c | tail -n 3); bad "$1: the output ends with steps_end's --- (R17)"; fi
}
numbered() {  # numbered <label> <file>: the headers are Step 1 to n, in order, and there is at least one
  local nums n
  n=$(steps_count "$2")
  if (( n > 0 )); then ok; else out=$(cat "$2"); bad "$1: the output holds steps"; return; fi
  nums=$(headers "$2" | LC_ALL=C sed -E 's/^\*\*Step ([0-9]+) .*/\1/' | paste -sd' ')
  out=$(cat "$2"); eq "$1: steps numbered from 1 to $n" "$nums" "$(seq -s' ' 1 "$n")"
}

# The scratch repo's path holds a space, so {{EVIDENCE_Q}} has something to quote.
R="$WORK/hand off/web"; new_git "$R" trunk
mkdir -p "$R/.kit"; printf 'BASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"
printf '.agent/\n' >> "$R/.git/info/exclude"
git -C "$R" add .kit; git -C "$R" commit -qm kit
WEB_PLAIN=$(scratch_kit web-plain web)
WEB_MOCK=$(scratch_kit web-mock web 'HANDOFF_TEMPLATE=@KIT@/kit/handoff.txt')
TPL="$WORK/kits/fills.txt"
WEB_FILLS=$(scratch_kit web-fills web "HANDOFF_TEMPLATE=$TPL")
TITLE_IN='Alpha "quoted" $HOME `tick` \back change'
TITLE_OUT='Alpha quoted HOME tick back change'
run env KIT_ADAPTER="$WEB_MOCK" bash -c 'cd "$1" && "$2" init alpha --title "$3"' _ "$R" "$KS" "$TITLE_IN"; code "web: kit-status init alpha" 0
run env KIT_ADAPTER="$WEB_MOCK" bash -c 'cd "$1" && "$2" init nobranch' _ "$R" "$KS"; code "web: kit-status init nobranch" 0
branch_at "$R" ship/alpha trunk
EV="$R/.agent/evidence/ship/alpha.md"

# ---- the mock's own template: two steps, a note, and a step with no command ------------------------------------------
ho "$WEB_MOCK" "$R" alpha
code "R16: kit-status handoff exits 0 with the key set and a ship branch" 0
numbered "R16 (web mock template)" "$HO"
lint_ok "R16 (web mock template)" "$HO"
out=$(headers "$HO")
eq "R16: the mock template's two steps, numbered from 1, {{SHIP}} and {{REVIEW_UNIT}} filled" "$out" \
  "**Step 1 — Send ship/alpha to the mock review queue**"$'\n'"**Step 2 — Open the PR in the mock review queue**"
out=$(block_of "$HO" 'Send ship/alpha to the mock review queue')
eq "R16: {{SHIP}}, {{BASE}} and {{TITLE}} (quotes, \$, backticks and backslashes stripped) in the block" "$out" \
  "mock-review submit --branch ship/alpha --base trunk --title \"$TITLE_OUT\""
out=$(step_of "$HO" 'Send ship/alpha to the mock review queue')
has "R16: the note: line is prose under its step" '^The mock review system has no remote branches: it reads the ship branch from this checkout\.$'
out=$(block_of "$HO" 'Send ship/alpha to the mock review queue')
hasnt "R16: the note isn't in the block" 'mock review system'
out=$(step_of "$HO" 'Open the PR in the mock review queue')
has "R16: a step with no command and no note says to do it by hand" '^Do this by hand\.$'
hasnt "R16: and has no block" '^```'
out=$(cat "$HO")
hasnt "R16: no step: or note: prefix is printed" '^(step|note):'
hasnt "R16: no placeholder is left" '\{\{'

# ---- every placeholder, with and without an evidence file --------------------------------------------------------------
printf '%s\n' \
  'step: Push {{SHIP}} onto {{BASE}}' \
  'git -C {{REPO}} push -u origin {{SHIP}}' \
  'step: Describe {{SLUG}} in the {{REVIEW_UNIT}}' \
  'review-tool describe --title "{{TITLE}}"' \
  '{{?EVIDENCE}}review-tool attach {{EVIDENCE_Q}}' \
  '{{?EVIDENCE}}note: The evidence is {{EVIDENCE}}.' \
  '{{!EVIDENCE}}note: There is no evidence file for {{SLUG}}.' \
  '{{!EVIDENCE}}review-tool describe --fill' > "$TPL"
rm -f "$EV"
ho "$WEB_FILLS" "$R" alpha
code "R16: handoff with no evidence file exits 0" 0
numbered "R16 (fills, no evidence)" "$HO"
lint_ok "R16 (fills, no evidence)" "$HO"
out=$(headers "$HO")
eq "R16: {{SHIP}}, {{BASE}}, {{SLUG}} and {{REVIEW_UNIT}} in the titles" "$out" \
  "**Step 1 — Push ship/alpha onto trunk**"$'\n'"**Step 2 — Describe alpha in the PR**"
out=$(block_of "$HO" 'Push ship/alpha onto trunk')
eq "R16: {{REPO}} is . in a single repo" "$out" 'git -C . push -u origin ship/alpha'
out=$(block_of "$HO" 'Describe alpha in the PR')
eq "R16: no evidence: the {{!EVIDENCE}} lines stay and the {{?EVIDENCE}} lines go" "$out" \
  "review-tool describe --title \"$TITLE_OUT\""$'\n''review-tool describe --fill'
out=$(step_of "$HO" 'Describe alpha in the PR')
has "R16: no evidence: the {{!EVIDENCE}} note is prose" '^There is no evidence file for alpha\.$'
hasnt "R16: no evidence: no {{?EVIDENCE}} note" 'The evidence is'

mkdir -p "${EV%/*}"; printf 'READY\nsynthetic evidence\n' > "$EV"
EVQ=$(printf '%q' "$EV")
ho "$WEB_FILLS" "$R" alpha
code "R16: handoff with an evidence file exits 0" 0
numbered "R16 (fills, evidence)" "$HO"
lint_ok "R16 (fills, evidence)" "$HO"
out=$(block_of "$HO" 'Describe alpha in the PR')
eq "R16: evidence: the {{?EVIDENCE}} lines stay, {{EVIDENCE_Q}} is the absolute path shell-quoted" "$out" \
  "review-tool describe --title \"$TITLE_OUT\""$'\n'"review-tool attach $EVQ"
if [[ "$EVQ" != "$EV" ]]; then ok; else out=$EVQ; bad "the evidence path needs quoting (it holds a space)"; fi
out=$(step_of "$HO" 'Describe alpha in the PR')
if grep -qxF -- "The evidence is $EV." <<<"$out"; then ok; else bad "R16: evidence: {{EVIDENCE}} is the absolute path, as it is (wanted the line 'The evidence is $EV.')"; fi
hasnt "R16: evidence: no {{!EVIDENCE}} line" 'There is no evidence file|--fill'
cp "$HO" "$WORK/main.out"

# ---- linked worktree: the same, and nothing written ---------------------------------------------------------------------
git -C "$R" worktree add -q -b agent-wt "$WORK/wt" trunk 2>/dev/null || { out=""; bad "a linked worktree of the scratch repo"; }
snap() { (cd "$R" && find .agent -printf '%p %s %T@\n' | LC_ALL=C sort); }
before=$(snap)
ho "$WEB_FILLS" "$WORK/wt" alpha
code "R16: handoff runs from a linked worktree" 0
if cmp -s "$WORK/main.out" "$HO"; then ok; else out=$(diff "$WORK/main.out" "$HO"); bad "R16: from a linked worktree the output is the main checkout's"; fi
ho "$WEB_FILLS" "$R" alpha
out="before:"$'\n'"$before"$'\n'"after:"$'\n'"$(snap)"
eq "R16: handoff writes nothing (.agent/ in the main checkout unchanged)" "$(snap)" "$before"
if [[ ! -e "$WORK/wt/.agent" ]]; then ok; else out=$(find "$WORK/wt/.agent"); bad "R16: handoff writes nothing in the worktree"; fi

# ---- exits ------------------------------------------------------------------------------------------------------------
ho "$WEB_PLAIN" "$R" alpha
code "R16: an empty HANDOFF_TEMPLATE exits 2" 2
out=$(cat "$HOE"); has "R16: and the message names HANDOFF_TEMPLATE" 'HANDOFF_TEMPLATE'
out=$(cat "$HO"); eq "R16: and prints no steps" "$out" ""
WEB_GONE=$(scratch_kit web-gone web "HANDOFF_TEMPLATE=$WORK/no-such-handoff.txt")
ho "$WEB_GONE" "$R" alpha
code "R16: a HANDOFF_TEMPLATE file that's missing exits 2" 2
out=$(cat "$HOE"); has "R16: and the message names HANDOFF_TEMPLATE" 'HANDOFF_TEMPLATE'
out=$(cat "$HO"); eq "R16: and prints no steps" "$out" ""
ho "$WEB_MOCK" "$R" nosuch
code "R16: an unknown slug exits 1" 1
out=$(cat "$HO"); eq "R16: and prints no steps" "$out" ""
ho "$WEB_MOCK" "$R" nobranch
code "R16: a slug with no ship branch anywhere exits 1 (plan.md, Settled)" 1
out=$(cat "$HOE"); has "R16: and the message names the branch" 'ship/nobranch'
out=$(cat "$HO"); eq "R16: and prints no steps" "$out" ""

# ---- R19: the template's text is never run ---------------------------------------------------------------------------
printf '%s\n' \
  'step: Do not run me' \
  "touch $WORK/ran" \
  "echo \$(touch $WORK/ran-sub)" \
  "echo \`touch $WORK/ran-tick\`" \
  "note: \$(touch $WORK/ran-note)" > "$TPL"
ho "$WEB_FILLS" "$R" alpha
code "R19: handoff prints a template of commands" 0
lint_ok "R19" "$HO"
out=$(cat "$HO"); has "R19: the touch line is printed" "^touch $WORK/ran\$"
for f in ran ran-sub ran-tick ran-note; do
  if [[ ! -e "$WORK/$f" ]]; then ok; else out=""; bad "R19: nothing ran the template's text ($f exists)"; fi
done

# ---- R17 as a property: random templates from the morning-actions grammar always lint ----------------------------------
RANDOM=4242
P_TITLES=('Push it' '' 'Open the {{REVIEW_UNIT}} for {{SLUG}}' 'Check {{SHIP}} onto {{BASE}}' 'Send *it* now' 'Read "{{TITLE}}"')
P_CMDS=('git switch {{SHIP}}' 'git push -u origin {{SHIP}}' 'review-tool attach {{EVIDENCE_Q}}' '# a comment line'
  'echo "{{TITLE}}"' '  indented {{REPO}} line' '   ' '' 'review-tool open --base {{BASE}} {{SLUG}}')
# `note: <text>` (ADAPTER.md): a note has text. An empty one prints a blank line that counts as the step's prose, in
# 0.4.0's renderer too, so a step holding only that has nothing to do; that edge is outside the grammar sampled here.
P_NOTES=('Read {{EVIDENCE}} first.' 'For {{SLUG}} on {{SHIP}}.' '{{TITLE}}')
P_PRE=('' '' '' '{{?EVIDENCE}}' '{{!EVIDENCE}}')
prop_fail=0
for (( i = 1; i <= 16; i++ )); do
  n=$(( RANDOM % 9 ))
  : > "$TPL"
  for (( j = 0; j < n; j++ )); do
    p=${P_PRE[RANDOM % ${#P_PRE[@]}]}
    case $(( RANDOM % 3 )) in
      0) printf '%sstep: %s\n' "$p" "${P_TITLES[RANDOM % ${#P_TITLES[@]}]}" >> "$TPL" ;;
      1) printf '%s%s\n' "$p" "${P_CMDS[RANDOM % ${#P_CMDS[@]}]}" >> "$TPL" ;;
      2) printf '%snote: %s\n' "$p" "${P_NOTES[RANDOM % ${#P_NOTES[@]}]}" >> "$TPL" ;;
    esac
  done
  if (( RANDOM % 2 )); then rm -f "$EV"; else printf 'READY\n' > "$EV"; fi
  ho "$WEB_FILLS" "$R" alpha
  if (( rc != 0 )) || ! lint=$(steps_lint --generated "$HO") || ! ends_with_end "$HO"; then
    prop_fail=1
    out="case $i (seed 4242), exit $rc:"$'\n'"template:"$'\n'"$(cat "$TPL")"$'\n'"lint:"$'\n'"${lint:-}"$'\n'"output:"$'\n'"$(cat "$HO" "$HOE")"
    bad "R17 property: a random template's hand-off exits 0, passes steps_lint --generated and ends with ---"
    break
  fi
done
(( prop_fail )) || ok

# ---- steps_from_template keeps lib/steps.sh's contract (plan.md, Settled) ------------------------------------------------
printf '%s\n' 'step: One' 'git switch {{SHIP}}' 'step: Two' 'note: by hand' > "$WORK/sft.txt"
run bash --noprofile --norc -c '
  set -uo pipefail
  v1="" v2=""
  . "$1"
  declare -F steps_from_template >/dev/null || { echo "missing function: steps_from_template"; exit 0; }
  v1=$(compgen -v | LC_ALL=C sort)
  steps_reset
  steps_from_template "$2" alpha "A title" ship/alpha trunk - . PR > "$3"; echo "rc=$?"
  v2=$(compgen -v | LC_ALL=C sort)
  LC_ALL=C comm -13 <(printf "%s\n" "$v1") <(printf "%s\n" "$v2") | while read -r v; do
    case $v in STEPS_N|BASH_REMATCH|_) ;; *) echo "calling leaves: $v" ;; esac
  done
  echo "STEPS_N=$STEPS_N"
  steps_from_template "$4" alpha "A title" ship/alpha trunk - . PR > "$5"; echo "missing rc=$?"
' _ "$LIB" "$WORK/sft.txt" "$WORK/sft.out" "$WORK/no-such-sft.txt" "$WORK/sft-missing.out"
hasnt "steps_from_template is defined by lib/steps.sh" '^missing function: '
has "steps_from_template returns 0 on a template" '^rc=0$'
hasnt "calling steps_from_template leaves no variable but STEPS_N" '^calling leaves: '
has "and STEPS_N counts its steps, in the caller's shell" '^STEPS_N=2$'
if [[ "$out" =~ missing\ rc=([0-9]+) ]] && (( BASH_REMATCH[1] != 0 )); then ok; else bad "a missing template is a non-zero return code"; fi
if [[ -f "$WORK/sft-missing.out" && ! -s "$WORK/sft-missing.out" ]]; then ok; else out=$(cat "$WORK/sft-missing.out" 2>/dev/null); bad "and prints nothing"; fi

# ================================================================================================================
# kit-status handoff in a workspace: the ship branch in two of three repos
# ================================================================================================================
X="$WORK/hws"; mkdir -p "$X/.wskit" "$X/src"; printf '# synthetic workspace config: each repo keeps its own base\n' > "$X/.wskit/kit.conf"
new_git "$X/src/pkga" master    # its base: master, the first BASE_BRANCH_FALLBACKS default it has
new_git "$X/src/pkgb" trunk     # its base: trunk, from origin/HEAD
git -C "$X/src/pkgb" update-ref refs/remotes/origin/trunk HEAD
git -C "$X/src/pkgb" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/trunk
new_git "$X/src/pkgc" trunk     # no ship branch here
WS_TPL="$WORK/kits/ws-handoff.txt"
printf '%s\n' \
  'step: Send {{SHIP}} in {{REPO}} onto {{BASE}}' \
  'wsctl review create --repo {{REPO}} --branch {{SHIP}} --onto {{BASE}} --title "{{TITLE}}"' > "$WS_TPL"
WS_SET=$(scratch_kit ws-set workspace "HANDOFF_TEMPLATE=$WS_TPL")
run env KIT_ADAPTER="$WS_SET" bash -c 'cd "$1" && "$2" init alpha --title "Alpha change"' _ "$X" "$KS"; code "workspace: kit-status init alpha" 0
run env KIT_ADAPTER="$WS_SET" bash -c 'cd "$1" && "$2" init lonely' _ "$X" "$KS"; code "workspace: kit-status init lonely" 0
branch_at "$X/src/pkga" feature/alpha master
branch_at "$X/src/pkgb" feature/alpha trunk
ho "$WS_SET" "$X" alpha
code "R16 (workspace): handoff exits 0" 0
numbered "R16 (workspace)" "$HO"
lint_ok "R16 (workspace)" "$HO"
out=$(cat "$HO")
has "R16 (workspace): a group headed by src/pkga" '^### src/pkga$'
has "R16 (workspace): a group headed by src/pkgb" '^### src/pkgb$'
hasnt "R16 (workspace): no group for src/pkgc, which has no ship branch" 'pkgc'
eq "R16 (workspace): exactly two group headings" "$(grep -c '^### ' "$HO")" 2
ga=$(grep -n '^### src/pkga$' "$HO" | cut -d: -f1); gb=$(grep -n '^### src/pkgb$' "$HO" | cut -d: -f1)
if [[ -n "$ga" && -n "$gb" ]] && (( ga < gb )); then ok; else bad "R16 (workspace): src/pkga's group comes first, in kc_repos order"; fi
# The steps in each group, from its heading to the next.
awk '/^### src\/pkga$/ {on = 1; next} /^### / {on = 0} on' "$HO" > "$WORK/ga.md"
awk '/^### src\/pkgb$/ {on = 1; next} /^### / {on = 0} on' "$HO" > "$WORK/gb.md"
out=$(headers "$WORK/ga.md")
has "R16 (workspace): src/pkga's group starts with Go to src/pkga" '^\*\*Step 1 — Go to src/pkga\*\*$'
has "R16 (workspace): then the template's step, with src/pkga's own base" '^\*\*Step 2 — Send feature/alpha in src/pkga onto master\*\*$'
out=$(block_of "$WORK/ga.md" 'Go to src/pkga'); eq "R16 (workspace): its cd" "$out" "cd $(printf '%q' "$X/src/pkga")"
out=$(block_of "$WORK/ga.md" 'Send feature/alpha in src/pkga')
eq "R16 (workspace): {{REPO}}, {{BASE}} and {{TITLE}} for src/pkga" "$out" \
  'wsctl review create --repo src/pkga --branch feature/alpha --onto master --title "Alpha change"'
out=$(headers "$WORK/gb.md")
has "R16 (workspace): src/pkgb's group goes on numbering (Step 3 — Go to src/pkgb)" '^\*\*Step 3 — Go to src/pkgb\*\*$'
has "R16 (workspace): then the template's step, with src/pkgb's own base" '^\*\*Step 4 — Send feature/alpha in src/pkgb onto trunk\*\*$'
out=$(block_of "$WORK/gb.md" 'Send feature/alpha in src/pkgb')
eq "R16 (workspace): {{REPO}}, {{BASE}} and {{TITLE}} for src/pkgb" "$out" \
  'wsctl review create --repo src/pkgb --branch feature/alpha --onto trunk --title "Alpha change"'
last=$(headers "$HO" | tail -n 1)
eq "R16 (workspace): the last step goes back to the workspace root" "$last" '**Step 5 — Go back to the workspace root**'
out=$(block_of "$HO" 'Go back to the workspace root'); eq "R16 (workspace): its cd" "$out" "cd $(printf '%q' "$X")"
ho "$WS_SET" "$X" lonely
code "R16 (workspace): a slug whose ship branch is in no repo exits 1" 1
out=$(cat "$HOE"); has "R16 (workspace): naming the branch" 'feature/lonely'
ho "$WS_SET" "$X/src/pkgb" alpha
code "R16 (workspace): handoff runs from inside a repo of the workspace" 0
out=$(cat "$HO"); has "R16 (workspace): with the same groups" '^### src/pkga$'

# ================================================================================================================
# R19: health
# ================================================================================================================
health() {  # health <adapter>: kit-info health --no-verify from a scratch directory outside any repo
  out=$(cd "$WORK/scratch" && KIT_ADAPTER="$1" "$KI" health --no-verify 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-info health (%s)\n%s\n' "$1" "$out"; fi
}
health "$WEB_GONE"
has "R19: health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
has "R19: health FAILs a HANDOFF_TEMPLATE that names a missing file" '^FAIL [^ ]+ .*HANDOFF_TEMPLATE'
code "R19: health exits 1 for it" 1
health "$WEB_PLAIN"
has "R19: health ran its adapter checks (empty)" '^(PASS|WARN|FAIL) adapter '
hasnt "R19: no FAIL naming HANDOFF_TEMPLATE when it's empty" '^FAIL .*HANDOFF_TEMPLATE'
health "$WEB_MOCK"
hasnt "R19: no FAIL naming HANDOFF_TEMPLATE when its file exists" '^FAIL .*HANDOFF_TEMPLATE'
health "$CORE/tests/mocks/workspace/kit/adapter.conf"
hasnt "R19: no FAIL naming HANDOFF_TEMPLATE on the workspace mock as committed" '^FAIL .*HANDOFF_TEMPLATE'

# R23: the verb is in --help (no range pinned here: tests/test-release-files.sh checks the ranges).
run env KIT_ADAPTER="$WEB_MOCK" "$KS" --help
has "R23: kit-status --help lists handoff" 'kit-status handoff <slug>'

finish

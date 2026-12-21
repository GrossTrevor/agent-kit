#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold templates, jq, and hostile values meant literally
# core-0-9-0-report T5 (B-138): review units. On both mock kits, a finished run's file (synthetic, as hawthorne init
# writes it: alpha and beta each with a done task on their ship branch, gamma with nothing done), the real
# `hawthorne report`, `kit-status handoff`, `kit-info` and `kit-info render`, with templates in scratch copies of the
# mock kits. The mocks' kit_review_units answers from the file MOCK_REVIEW_UNITS names, exits MOCK_REVIEW_UNITS_EXIT
# when set, and exits 3 otherwise; scratch kits without adapter.sh have it undefined, and scratch kits whose adapter.sh
# this test writes give a broken adapter.sh (99) and a hang.
# - R21: two units: `unit-step: Open {{UNIT_TITLE}}` repeats once per unit with that unit's fields, printf %q'd on the
#   command line (`gh pr create --head {{UNIT_BRANCH}} --base {{UNIT_ONTO}} --title {{UNIT_TITLE}}`), {{UNIT}} and
#   {{UNIT_REPO}} on its note line; a unit step ends at the next step:, unit-step: or spec-step:.
# - R22: `spec-step:` and unit steps print once per spec: in a single repo in the template's order, in a workspace
#   after "Go back to the workspace root", never per repo. `kit-status handoff` does the same.
# - R23: exit 0 with no lines: no unit step, one prose line ("no review unit"), before the spec's first step.
# - R24: exit 1, exit 99 (a broken adapter.sh), a 4-field line, a 6-field line, an empty <branch>, a <repo> not in the
#   run, `bad..branch`, a field with ESC, and (web only) a hang past 10 s: the template's steps without unit steps, and
#   one prose line ("couldn't be read"). Each bad file also holds a valid line: one bad line spoils the lot.
# - R25: `kit-info render` accepts {{UNIT}}, {{UNIT_REPO}}, {{UNIT_BRANCH}}, {{UNIT_ONTO}}, {{UNIT_TITLE}} and passes
#   unit-step: and spec-step: lines through; {{UNITS}} and {{UNIT_X}} are still unknown (exit 2).
# - KA_FUNCTIONS lists kit_review_units once; kit-info shows it defined on both mocks (not defined without adapter.sh);
#   MIGRATION.md's "New adapter.sh functions" names it; the mocks' function never writes MOCK_CALL_LOG.
# - Hostile titles (`---`, `**Step 9 — x**`, three backticks, `$(touch <canary>)`) forge no structure.
# Green before the change, pinned (R20): with the function undefined or exiting 3 (with or without lines), a template
# without the new prefixes prints the same Morning actions and handoff. Red before the change: a template with them,
# undefined or exit 3, prints as the same template with `spec-step:` read as `step:` and its unit steps left out.
# Every section checked passes steps_lint --generated. Synthetic data only; no git history needed.
# SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME ACTIONS_DIR
unset MORNING_ACTIONS_TEMPLATE HANDOFF_TEMPLATE REVIEW_UNIT MOCK_REVIEW_UNITS MOCK_REVIEW_UNITS_EXIT MOCK_CALL_LOG
umask 022
mkdir -p "$HOME/.claude" "$WORK/kits"
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info" LIB="$CORE/lib/steps.sh"
# shellcheck source=../lib/steps.sh
. "$LIB"
ID=20261221T010000Z
D='—'
# No session runs here; the stub only answers --help, recording nothing.
printf '%s\n' '#!/usr/bin/env bash' 'if [[ "${1:-}" == --help ]]; then echo "--settings --permission-mode --disallowedTools"; fi' 'exit 0' \
  > "$WORK/bin/claude"
chmod +x "$WORK/bin/claude"

# ---- Helpers -----------------------------------------------------------------------------------------------------------
show() { if (( SHOW )); then printf '\n$ %s\n%s\n' "$1" "$out"; fi; return 0; }
lint_ok() {  # lint_ok <label> <text>
  local l
  if l=$(steps_lint --generated - <<<"$2"); then ok; else out="$l"$'\n'"$2"; bad "$1: passes steps_lint --generated"; fi
}
lno_re() {  # lno_re <text> <ERE>: the number of the first line matching it, or 0
  local n; n=$(grep -n -m1 -E -- "$2" <<<"$1" | cut -d: -f1); echo "${n:-0}"
}
count_re() { local n; n=$(grep -c -E -- "$2" <<<"$1"); echo "${n:-0}"; }  # count_re <text> <ERE>
first_step() {  # first_step <text>: the number of the first step header line, or 0
  awk 'index($0, "**Step ") == 1 {print NR; f = 1; exit} END {if (!f) print 0}' <<<"$1"
}
titles() { LC_ALL=C sed -n 's/^\*\*Step [0-9][0-9]* — \([^*]*\)\*\*.*$/\1/p' <<<"$1"; }  # every step's title
head_titles() { titles "$1" | awk '/^(Record that|Once it)/ {exit} 1'; }  # the titles before the core's own mark steps
step_of() {  # step_of <text> <exact title>: that first step, from its header to the --- after it
  T=$2 LC_ALL=C awk -v d="$D" '!on && $0 ~ /^\*\*Step [0-9]+ / && index($0, " " d " " ENVIRON["T"] "**") {on = 1; print; next}
    on && $0 == "---" {exit} on' <<<"$1"
}
block_of() {  # block_of <step text>: the lines inside its fence
  awk 'index($0, "```") == 1 { if (on) exit; on = 1; next } on' <<<"$1"
}
q2() { LC_ALL=C bash -c 'printf %q "$1"' _ "$1"; }  # printf %q in the C locale, for values with non-ASCII bytes
scratch_kit() {  # scratch_kit <name> <mock> [lines...]: a copy of the mock's kit with lines appended; prints adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
no_sh() { rm -f "${1%/*}/adapter.sh"; [[ ! -e "${1%/*}/adapter.sh" ]] || exit 2; }  # no_sh <adapter.conf>: undefined
branch_at() {  # branch_at <repo> <branch> <from>: a branch with one commit of its own, back on <from> after
  git -C "$1" switch -q -c "$2" "$3" || exit 2
  printf 'synthetic work on %s\n' "$2" > "$1/${2//\//-}.txt"; git -C "$1" add "${2//\//-}.txt"; git -C "$1" commit -qm "$2"
  git -C "$1" switch -q "$3" || exit 2
}
spec_row() {  # spec_row <slug> <title> <ship> <evidence or ->
  jq -cn --arg s "$1" --arg t "$2" --arg b "$3" --arg e "$4" '{slug: $s, title: $t, ship: $b, from: null, scoped: false,
    finished: true, verify_line: "VERIFY full: PASS (1 steps)", evidence: (if $e == "-" then null else $e end), level: "LOW",
    change_report: null, partial: false}'
}
task_row() {  # task_row <slug> <id> <status> <branch or ->
  jq -cn --arg s "$1" --arg i "$2" --arg st "$3" --arg b "$4" '{slug: $s, id: $i, goal: "synthetic goal", size: "S",
    deps: [], verify: null, status: $st, attempts: 1, failures: [], parked: null, branch: (if $b == "-" then null else $b end),
    verify_line: "VERIFY fast: PASS (1 steps)", started: "2026-12-21T01:05:00Z", finished: "2026-12-21T01:10:00Z"}'
}
run_file() {  # run_file <ship prefix>: the finished run's file, as hawthorne init writes it, in $RJ
  local p=$1 specs tasks
  mkdir -p "$HWD" || exit 2
  specs=$(jq -sc . <<<"$(spec_row alpha 'Alpha change' "${p}alpha" -; spec_row beta 'Beta change' "${p}beta" -; spec_row gamma 'Gamma change' "${p}gamma" -)")
  tasks=$(jq -sc . <<<"$(task_row alpha T1 "done" "task/alpha-T1"; task_row beta T1 "done" "task/beta-T1"; task_row gamma T1 pending -)")
  jq -n --arg base trunk --arg id "$ID" --argjson specs "$specs" --argjson tasks "$tasks" '
    {schema: 1, id: $id, created: "2026-12-21T01:00:00Z", base: $base, base_sha: null, refs_sha: null,
     approved: null, campaign: null, budget_seconds: 3600, used_seconds: 1800, retries: 3, max_usd: null, spent_usd: 0,
     heartbeat_seconds: 7200, delegation: "## May decide\nnaming\n## Must park\nschema\n", specs: $specs, tasks: $tasks,
     decisions: [], stop_reason: "all-done", stop_detail: null, finished_at: "2026-12-21T01:30:00Z",
     segment_started: null, session: null, restarts: 0, safety: null, log: [{at: "2026-12-21T01:00:00Z", text: "run created"}]}' \
    > "$RJ" || exit 2
  printf '%s\n' "$ID" > "$HWD/current"
}
edit_run() { jq "$@" "$RJ" > "$WORK/rj.tmp" && cat "$WORK/rj.tmp" > "$RJ"; }  # edit_run <jq args>
report() {  # report <label> <adapter.conf> [VAR=value...]: hawthorne report; $SEC is its Morning actions, linted
  local L=$1 a=$2; shift 2
  REP=$(cd "$MAIN" && env "$@" KIT_ADAPTER="$a" "$HW" report 2>&1); rc=$?; out=$REP; show "hawthorne report ($L)"
  code "$L: hawthorne report exits 0" 0
  SEC=$(awk '/^## Morning actions$/ {on = 1; print; next} on && /^## / {exit} on' <<<"$REP")
  if [[ -n "$SEC" ]]; then ok; else bad "$L: the report has a Morning actions section"; fi
  lint_ok "$L: Morning actions" "$SEC"
}
handoff() {  # handoff <label> <adapter.conf> [VAR=value...]: kit-status handoff alpha into $HO, linted
  local L=$1 a=$2; shift 2
  HO=$(cd "$MAIN" && env "$@" KIT_ADAPTER="$a" "$KS" handoff alpha 2>&1); rc=$?; out=$HO; show "kit-status handoff ($L)"
  code "$L: kit-status handoff exits 0" 0
  lint_ok "$L: handoff" "$HO"
}
spec_sec() {  # spec_sec <slug>: that spec's part of $SEC, from its ### heading to the next ###
  T="### $1" awk '$0 == ENVIRON["T"] {on = 1; print; next} on && /^### / {exit} on' <<<"$SEC"
}
eq_titles() {  # eq_titles <label> <got titles> <wanted titles>
  if [[ "$2" == "$3" ]]; then ok; else out="got:"$'\n'"$2"$'\n'"wanted:"$'\n'"$3"; bad "$1"; fi
}
prose_once() {  # prose_once <label> <section> <ERE>: exactly one line matches it, before the section's first step
  local n f
  n=$(count_re "$2" "$3"); f=$(first_step "$2")
  if [[ "$n" == 1 ]] && (( $(lno_re "$2" "$3") < f )); then ok
  else out="matches: $n, first at line $(lno_re "$2" "$3"), first step at line $f"$'\n'"$2"; bad "$1: one line /$3/, before the first step"; fi
}
NONE_RE='[Nn]o review units?\b'
BAD_RE="(couldn't|could not|can't|cannot) be read"
no_unit_prose() {  # no_unit_prose <label> <text>
  if grep -qE -e "$NONE_RE" -e "$BAD_RE" <<<"$2"; then out=$2; bad "$1: no review-unit prose line"; else ok; fi
}

# ==== KA_FUNCTIONS, kit-info, MIGRATION.md =============================================================================
run env KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" bash -c 'set -uo pipefail; . "$1" || exit 9; printf "%s\n" "${KA_FUNCTIONS[@]}"' _ "$CORE/lib/adapter.sh"
code "KA_FUNCTIONS: lib/adapter.sh sources" 0
eq "KA_FUNCTIONS lists kit_review_units once" "$(grep -cx kit_review_units <<<"$out")" 1
for m in web workspace; do
  run env KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" bash -c 'cd "$1" && "$2"' _ "$WORK" "$KI"
  code "kit-info ($m): exits 0" 0
  has "kit-info ($m): kit_review_units is defined by the mock's adapter.sh" 'kit_review_units\(\) +adapter +defined'
  A=$(scratch_kit "nosh-$m" "$m"); no_sh "$A"
  run env KIT_ADAPTER="$A" bash -c 'cd "$1" && "$2"' _ "$WORK" "$KI"
  has "kit-info ($m, no adapter.sh): kit_review_units is listed, not defined" 'kit_review_units\(\) +- +not defined'
done
out=$(awk '/^## New adapter.sh functions/ {on = 1; next} on && /^## / {exit} on' "$CORE/MIGRATION.md")
has "MIGRATION.md: New adapter.sh functions names kit_review_units" '\bkit_review_units\b'

# ==== kit-info render (R25) ============================================================================================
printf '%s\n' 'unit-step: Open [{{UNIT_TITLE}}]' 'gh pr create --head [{{UNIT_BRANCH}}] --base [{{UNIT_ONTO}}] [{{UNIT}}] [{{UNIT_REPO}}]' \
  'spec-step: Check it' 'step: Plain' > "$WORK/render-units.txt"
printf '%s\n' 'a [{{UNITS}}] b' > "$WORK/render-units-word.txt"
printf '%s\n' 'a [{{UNIT_X}}] b' > "$WORK/render-unit-x.txt"
for m in web workspace; do
  A="$CORE/tests/mocks/$m/kit/adapter.conf"
  run env KIT_ADAPTER="$A" bash -c 'cd "$1" && "$2" render "$3"' _ "$WORK" "$KI" "$WORK/render-units.txt"
  code "R25 ($m): render accepts the five UNIT names" 0
  eq "R25 ($m): four lines out" "$(wc -l <<<"$out" | tr -d ' ')" 4
  if [[ "$(sed -n 1p <<<"$out")" == "unit-step: Open ["*"]" ]]; then ok; else bad "R25 ($m): the unit-step: line passes through"; fi
  if [[ "$(sed -n 2p <<<"$out")" == "gh pr create --head ["*"] --base ["*"] ["*"] ["*"]" ]]; then ok; else bad "R25 ($m): the command line keeps its text"; fi
  eq "R25 ($m): the spec-step: line passes through" "$(sed -n 3p <<<"$out")" 'spec-step: Check it'
  hasnt "R25 ($m): no UNIT name left" '\{\{UNIT'
  run env KIT_ADAPTER="$A" bash -c 'cd "$1" && "$2" render "$3"' _ "$WORK" "$KI" "$WORK/render-units-word.txt"
  code "R25 ($m): {{UNITS}} is still unknown (exit 2)" 2
  run env KIT_ADAPTER="$A" bash -c 'cd "$1" && "$2" render "$3"' _ "$WORK" "$KI" "$WORK/render-unit-x.txt"
  code "R25 ($m): {{UNIT_X}} is still unknown (exit 2)" 2
done

# ==== The two mocks ====================================================================================================
# The template with the new prefixes, and the same template as 0.8.3 would read it with no units (R20): spec-step: as
# step:, the unit steps (up to the next step:, unit-step: or spec-step:) left out.
TPL="$WORK/kits/units.txt" TEQ="$WORK/kits/units-eq.txt" HPLAIN="$WORK/kits/handoff-plain.txt"
printf '%s\n' 'step: Review {{SHIP}}' 'git log --oneline {{BASE}}..{{SHIP}}' 'unit-step: Open {{UNIT_TITLE}}' \
  'note: Unit {{UNIT}} in {{UNIT_REPO}}: {{UNIT_TITLE}}' 'gh pr create --head {{UNIT_BRANCH}} --base {{UNIT_ONTO}} --title {{UNIT_TITLE}}' \
  'spec-step: Check the spec {{SLUG}}' 'echo spec-once {{SLUG}}' 'unit-step: Label {{UNIT}}' \
  'gh pr edit {{UNIT_BRANCH}} --add-label {{UNIT}}' 'step: After the units' 'echo after {{SHIP}}' > "$TPL"
printf '%s\n' 'step: Review {{SHIP}}' 'git log --oneline {{BASE}}..{{SHIP}}' \
  'step: Check the spec {{SLUG}}' 'echo spec-once {{SLUG}}' 'step: After the units' 'echo after {{SHIP}}' > "$TEQ"
printf '%s\n' 'step: Hand off {{SHIP}}' 'git push origin {{SHIP}}' > "$HPLAIN"

make_web() {  # one repo with a remote, so the kit's template is used; ship/alpha and ship/beta
  MAIN="$WORK/web/repo"; new_git "$MAIN" trunk
  mkdir -p "$MAIN/.kit"; printf 'BASE_BRANCH=trunk\n' > "$MAIN/.kit/mock.conf"
  printf '.agent/\n' >> "$MAIN/.git/info/exclude"
  git -C "$MAIN" add .kit; git -C "$MAIN" commit -qm kit
  git init -q --bare "$WORK/web/remote.git"; git -C "$MAIN" remote add origin "$WORK/web/remote.git"
  branch_at "$MAIN" task/alpha-T1 trunk; git -C "$MAIN" branch ship/alpha task/alpha-T1
  branch_at "$MAIN" task/beta-T1 trunk; git -C "$MAIN" branch ship/beta task/beta-T1
  PFX=ship/ R=. RBAD=nosuch
}
make_workspace() {  # two repos with remotes, feature/alpha in both, feature/beta in pkga
  local p
  MAIN="$WORK/ws"; mkdir -p "$MAIN/.wskit" "$MAIN/src"; printf 'BASE_BRANCH=trunk\n' > "$MAIN/.wskit/kit.conf"
  for p in pkga pkgb; do
    new_git "$MAIN/src/$p" trunk
    git init -q --bare "$WORK/ws-$p.git"; git -C "$MAIN/src/$p" remote add origin "$WORK/ws-$p.git"
    branch_at "$MAIN/src/$p" "task/alpha-$p" trunk; git -C "$MAIN/src/$p" branch feature/alpha "task/alpha-$p"
  done
  branch_at "$MAIN/src/pkga" task/beta-T1 trunk; git -C "$MAIN/src/pkga" branch feature/beta task/beta-T1
  PFX=feature/ R=src/pkga RBAD=src/nosuch
}
kits() {  # the scratch kits for mock $M
  KP=$(scratch_kit "plain-$M" "$M" "HANDOFF_TEMPLATE=$HPLAIN")
  KPU=$(scratch_kit "plain-undef-$M" "$M" "HANDOFF_TEMPLATE=$HPLAIN"); no_sh "$KPU"
  KN=$(scratch_kit "new-$M" "$M" "MORNING_ACTIONS_TEMPLATE=$TPL" "HANDOFF_TEMPLATE=$TPL")
  KNU=$(scratch_kit "new-undef-$M" "$M" "MORNING_ACTIONS_TEMPLATE=$TPL" "HANDOFF_TEMPLATE=$TPL"); no_sh "$KNU"
  KEU=$(scratch_kit "eq-undef-$M" "$M" "MORNING_ACTIONS_TEMPLATE=$TEQ" "HANDOFF_TEMPLATE=$TEQ"); no_sh "$KEU"
  KB=$(scratch_kit "broken-$M" "$M" "MORNING_ACTIONS_TEMPLATE=$TPL" "HANDOFF_TEMPLATE=$TPL")
  # A broken adapter.sh: it defines kit_review_units, then fails to load, so ka_call answers 99.
  printf '%s\n' '# shellcheck shell=bash' \
    "kit_review_units() { printf 'u1\\t%s\\tunit/one\\t%s\\tFirst part\\n' '$R' '${PFX}alpha'; }" 'return 1' > "${KB%/*}/adapter.sh"
}
# The units files: two good units; their onto is the ship branch, then the first unit's branch.
units_files() {
  local sa="${PFX}alpha" g
  g=$(printf 'u1\t%s\tunit/one\t%s\tFirst part\nu2\t%s\tunit/two\tunit/one\tSecond part' "$R" "$sa" "$R")
  printf '%s\n' "$g" > "$WORK/units-$M.txt"
  : > "$WORK/units-empty-$M.txt"
  printf '%s\nu3\t%s\tunit/three\t%s\n' "$g" "$R" "$sa" > "$WORK/units-4f-$M.txt"
  printf '%s\nu3\t%s\tunit/three\t%s\tThird\textra\n' "$g" "$R" "$sa" > "$WORK/units-6f-$M.txt"
  printf '%s\nu3\t%s\t\t%s\tThird\n' "$g" "$R" "$sa" > "$WORK/units-nobranch-$M.txt"
  printf '%s\nu3\t%s\tunit/three\t%s\tThird\n' "$g" "$RBAD" "$sa" > "$WORK/units-norepo-$M.txt"
  printf '%s\nu3\t%s\tbad..branch\t%s\tThird\n' "$g" "$R" "$sa" > "$WORK/units-dotdot-$M.txt"
  printf '%s\nu3\t%s\tunit/three\t%s\tThi\033[31mrd\n' "$g" "$R" "$sa" > "$WORK/units-esc-$M.txt"
  CANARY="$WORK/canary-$M"
  printf 'h1\t%s\tunit/h1\t%s\t---\nh2\t%s\tunit/h2\t%s\t**Step 9 — x**\nh3\t%s\tunit/h3\t%s\t```\nh4\t%s\tunit/h4\t%s\t$(touch %s)\n' \
    "$R" "$sa" "$R" "$sa" "$R" "$sa" "$R" "$sa" "$CANARY" > "$WORK/units-hostile-$M.txt"
}
# What each spec's template steps are, with the two good units.
want_titles() {  # want_titles <slug>
  local s=$1 ship="$PFX$1"
  if [[ "$M" == web ]]; then
    printf '%s\n' "Review $ship" 'Open First part' 'Open Second part' "Check the spec $s" 'Label u1' 'Label u2' 'After the units'
  elif [[ "$s" == alpha ]]; then
    printf '%s\n' 'Go to src/pkga' "Review $ship" 'After the units' 'Go to src/pkgb' "Review $ship" 'After the units' \
      'Go back to the workspace root' 'Open First part' 'Open Second part' "Check the spec $s" 'Label u1' 'Label u2'
  else
    printf '%s\n' 'Go to src/pkga' "Review $ship" 'After the units' 'Go back to the workspace root' \
      'Open First part' 'Open Second part' "Check the spec $s" 'Label u1' 'Label u2'
  fi
}
want_no_units() { want_titles "$1" | grep -vE '^(Open|Label) '; }

pinned() {  # R20, green before the change: a template without the new prefixes, undefined or exit 3
  local L="pinned R20 ($M)" sec0 ho0
  report "$L: undefined" "$KPU"; sec0=$SEC
  no_unit_prose "$L: undefined" "$sec0"
  report "$L: exit 3" "$KP"
  eq "$L: exit 3 prints as undefined" "$SEC" "$sec0"
  report "$L: exit 3 with lines" "$KP" MOCK_REVIEW_UNITS="$WORK/units-$M.txt" MOCK_REVIEW_UNITS_EXIT=3
  eq "$L: exit 3 with lines printed prints as undefined" "$SEC" "$sec0"
  handoff "$L: handoff undefined" "$KPU"; ho0=$HO
  handoff "$L: handoff exit 3" "$KP"
  eq "$L: handoff, exit 3 prints as undefined" "$HO" "$ho0"
  handoff "$L: handoff exit 3 with lines" "$KP" MOCK_REVIEW_UNITS="$WORK/units-$M.txt" MOCK_REVIEW_UNITS_EXIT=3
  eq "$L: handoff, exit 3 with lines prints as undefined" "$HO" "$ho0"
}

r20_new() {  # R20 with the new prefixes: spec-step: reads as step:, unit steps aren't printed
  local L="R20 ($M)" seq hoq
  report "$L: the 0.8.3 reading" "$KEU"; seq=$SEC
  report "$L: undefined" "$KNU"
  eq "$L: undefined: as the template with spec-step: as step: and no unit steps" "$SEC" "$seq"
  no_unit_prose "$L: undefined" "$SEC"
  report "$L: exit 3" "$KN"
  eq "$L: exit 3: the same" "$SEC" "$seq"
  report "$L: exit 3 with lines" "$KN" MOCK_REVIEW_UNITS="$WORK/units-$M.txt" MOCK_REVIEW_UNITS_EXIT=3
  eq "$L: exit 3 with lines: the same" "$SEC" "$seq"
  handoff "$L: handoff, the 0.8.3 reading" "$KEU"; hoq=$HO
  handoff "$L: handoff undefined" "$KNU"
  eq "$L: handoff undefined: the same" "$HO" "$hoq"
  handoff "$L: handoff exit 3" "$KN"
  eq "$L: handoff exit 3: the same" "$HO" "$hoq"
}

r21_r22() {
  local L="R21 ($M)" s sec st q
  report "$L: two units" "$KN" MOCK_REVIEW_UNITS="$WORK/units-$M.txt" MOCK_CALL_LOG="$WORK/calls-$M.log"
  if [[ ! -e "$WORK/calls-$M.log" ]] || ! grep -q kit_review_units "$WORK/calls-$M.log"; then ok
  else out=$(cat "$WORK/calls-$M.log"); bad "$L: the mock's kit_review_units never writes MOCK_CALL_LOG"; fi
  no_unit_prose "$L: two units" "$SEC"
  for s in alpha beta; do
    sec=$(spec_sec "$s")
    eq_titles "R22 ($M, $s): unit and spec steps once per spec, in order" "$(head_titles "$sec")" "$(want_titles "$s")"
  done
  sec=$(spec_sec alpha)
  st=$(step_of "$sec" 'Open First part')
  eq "$L: unit 1's note line has {{UNIT}} and {{UNIT_REPO}}" "$(sed -n 2p <<<"$st")" "Unit u1 in $R: First part"
  eq "$L: unit 1's command line, its fields printf %q'd" "$(block_of "$st")" \
    "gh pr create --head unit/one --base ${PFX}alpha --title $(printf %q 'First part')"
  st=$(step_of "$sec" 'Open Second part')
  eq "$L: unit 2's note line" "$(sed -n 2p <<<"$st")" "Unit u2 in $R: Second part"
  eq "$L: unit 2's command line (the unit step ends at spec-step:)" "$(block_of "$st")" \
    "gh pr create --head unit/two --base unit/one --title $(printf %q 'Second part')"
  eq "$L: the spec step's block (it ends at unit-step:)" "$(block_of "$(step_of "$sec" 'Check the spec alpha')")" 'echo spec-once alpha'
  eq "$L: Label u1 (the unit step ends at step:)" "$(block_of "$(step_of "$sec" 'Label u1')")" 'gh pr edit unit/one --add-label u1'
  eq "$L: Label u2" "$(block_of "$(step_of "$sec" 'Label u2')")" 'gh pr edit unit/two --add-label u2'
  eq "$L: After the units" "$(block_of "$(step_of "$sec" 'After the units')")" "echo after ${PFX}alpha"
  out=$SEC; hasnt "$L: no template name left" '\{\{'

  handoff "R22 handoff ($M): two units" "$KN" MOCK_REVIEW_UNITS="$WORK/units-$M.txt"
  eq_titles "R22 handoff ($M): the same steps, once per spec" "$(titles "$HO")" "$(want_titles alpha)"
  eq "R22 handoff ($M): unit 2's command line" "$(block_of "$(step_of "$HO" 'Open Second part')")" \
    "gh pr create --head unit/two --base unit/one --title $(printf %q 'Second part')"
  handoff "R24 handoff ($M): exit 1" "$KN" MOCK_REVIEW_UNITS="$WORK/units-$M.txt" MOCK_REVIEW_UNITS_EXIT=1
  eq_titles "R24 handoff ($M): exit 1: no unit step" "$(titles "$HO")" "$(want_no_units alpha)"

  # Hostile titles forge nothing.
  report "$L: hostile titles" "$KN" MOCK_REVIEW_UNITS="$WORK/units-hostile-$M.txt"
  sec=$(spec_sec alpha)
  eq "$L: hostile: four Open steps" "$(titles "$sec" | grep -cE '^Open( |$)')" 4
  eq "$L: hostile: four Label steps" "$(titles "$sec" | grep -cE '^Label h[1-4]$')" 4
  out=$SEC; hasnt "$L: hostile: no forged step header" '^\*\*Step 9 — x\*\*'
  if [[ -e "$CANARY" ]]; then out=$(ls -l "$CANARY"); bad "$L: hostile: the canary never appears"; else ok; fi
  local v n=0 l good=1 lines
  lines=$(grep -E '^gh pr create ' <<<"$sec" || true)
  for v in '---' '**Step 9 — x**' '```' "\$(touch $CANARY)"; do
    n=$((n + 1)); q=$(printf %q "$v")
    l=$(grep -F -- "--head unit/h$n " <<<"$lines" || true)
    [[ "$l" == "gh pr create --head unit/h$n --base ${PFX}alpha --title $q" || "$l" == "gh pr create --head unit/h$n --base ${PFX}alpha --title $(q2 "$v")" ]] || good=0
  done
  if (( good )); then ok; else out=$lines; bad "$L: hostile: each title printf %q'd on its command line"; fi
}

r23() {
  local L="R23 ($M)" s sec
  report "$L: exit 0, no lines" "$KN" MOCK_REVIEW_UNITS="$WORK/units-empty-$M.txt" MOCK_REVIEW_UNITS_EXIT=0
  for s in alpha beta; do
    sec=$(spec_sec "$s")
    eq_titles "$L ($s): no unit step; the spec step still once" "$(head_titles "$sec")" "$(want_no_units "$s")"
    prose_once "$L ($s): says the kit lists no review unit left" "$sec" "$NONE_RE"
    if grep -qE "$BAD_RE" <<<"$sec"; then out=$sec; bad "$L ($s): doesn't say the units couldn't be read"; else ok; fi
  done
}

r24_case() {  # r24_case <label> <adapter.conf> [VAR=value...]
  local L="R24 ($M): $1" a=$2 s sec; shift 2
  report "$L" "$a" "$@"
  for s in alpha beta; do
    sec=$(spec_sec "$s")
    eq_titles "$L ($s): the template's steps, no unit step" "$(head_titles "$sec")" "$(want_no_units "$s")"
    prose_once "$L ($s): says the units couldn't be read" "$sec" "$BAD_RE"
    if grep -qE "$NONE_RE" <<<"$sec"; then out=$sec; bad "$L ($s): doesn't say there's no unit left"; else ok; fi
  done
}
r24() {
  local f
  r24_case "exit 1" "$KN" MOCK_REVIEW_UNITS="$WORK/units-$M.txt" MOCK_REVIEW_UNITS_EXIT=1
  r24_case "exit 99, a broken adapter.sh" "$KB"
  for f in 4f 6f nobranch norepo dotdot esc; do
    r24_case "a bad line ($f)" "$KN" MOCK_REVIEW_UNITS="$WORK/units-$f-$M.txt"
  done
}

r24_hang() {  # web only: a function that hangs past 10 s, with one spec to read (beta's task pending for this case)
  local L="R24 ($M): a hang" KH t0 el sec
  KH=$(scratch_kit "hang-$M" "$M" "MORNING_ACTIONS_TEMPLATE=$TPL")
  printf '%s\n' '# shellcheck shell=bash' 'kit_review_units() { sleep 45; }' > "${KH%/*}/adapter.sh"
  edit_run '.tasks |= map(if .slug == "beta" then .status = "pending" else . end)'
  t0=$SECONDS
  report "$L" "$KH"
  el=$((SECONDS - t0))
  if (( el < 30 )); then ok; else out="took ${el}s"; bad "$L: the report doesn't wait past the 10 s limit"; fi
  sec=$(spec_sec alpha)
  eq_titles "$L: the template's steps, no unit step" "$(head_titles "$sec")" "$(want_no_units alpha)"
  prose_once "$L: says the units couldn't be read" "$sec" "$BAD_RE"
  edit_run '.tasks |= map(if .slug == "beta" then .status = "done" else . end)'
}

suite() {  # suite <mock> <make function>
  M=$1
  "$2"
  HWD="$MAIN/.agent/hawthorne"; RJ="$HWD/run-$ID.json"
  run_file "$PFX"
  kits
  units_files
  run env KIT_ADAPTER="$KP" bash -c 'cd "$1" && "$2" init alpha --title "Alpha change"' _ "$MAIN" "$KS"
  code "fixture ($M): kit-status init alpha" 0
  pinned
  r20_new
  r21_r22
  r23
  r24
  [[ "$M" != web ]] || r24_hang
}
suite web make_web
suite workspace make_workspace

cd "$CORE" || exit 2
finish

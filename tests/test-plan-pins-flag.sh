#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold Markdown backticks and a child shell's prompt
# core-0-9-0-locked T4 (B-50; R17 to R20): the tasks that own a locked file plan.md doesn't pin, in `hawthorne questions`
# and `kit-status --check`, and the tests locked since plan.md was last committed, in `hawthorne questions`.
# - R17: `### <slug>: tasks that own a locked file plan.md doesn't pin`, a `<task>: <file>` line each, after the section
#   for tasks with no verify command. The bullet and its continuation lines count. A file pinned to the task, a done task
#   (marked, or ticked in tasks.md), a new file and a file no test glob matches don't.
# - R18: `### <slug>: tests locked since plan.md was last committed`, one path a line, each once: what the base added
#   later than plan.md's last commit (its committer date) on the branch plan.md is read from, and still holds.
# - R19: a note per R17 line in --check, counted in its CHECK: line, with the exit code as it was. A default workspace
#   runs no task checks, so it gets none; a copy of the workspace mock with CHECK_WORKSPACE_REPOS=on does.
# - A table init would refuse: both commands still run, and the file is still flagged.
# Green before the change, pinned: with everything pinned, or no path owned, both outputs are today's, written out here
# in full; an uncommitted plan.md gives no R18 section; kit-status doesn't load the guard's libraries for such a plan.
# Not pinned, on purpose: which of the two new sections comes first; whether they come before "tasks already blocked";
# the order of the lines inside them; a plan.md committed on the base while the base is checked out (plan.md's Defaults
# read that as "the working tree", with no R18 section); a file added in another commit of the same second as plan.md's.
# Both mock kits. Git's dates and KIT_STATUS_NOW are fixed, a day apart. Synthetic data only; none of this repo's git
# history; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME BASH_ENV
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX GIT_DIR GIT_WORK_TREE KIT_NAME USER_LABEL CHECK_WORKSPACE_REPOS
unset MOCK_TEST_GLOBS MOCK_CONFIG_TRUST MOCK_CALL_LOG REPO_DECISIONS_FILE FORECAST_WORKDAYS
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-01-01T00:00:00Z
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
SLUG=flag-demo CALM=flag-none
REASON='a synthetic vendor reply'
bail() { echo "Bail out! $*"; exit 2; }

# ---- Helpers ---------------------------------------------------------------------------------------------------------
day() {  # day <n> [<author's n>]: git's dates, n days after the first
  export GIT_COMMITTER_DATE="@$((1767225600 + $1 * 86400)) +0000" GIT_AUTHOR_DATE="@$((1767225600 + ${2:-$1} * 86400)) +0000"
}
show() { if (( SHOW )); then printf '\n$ %s  (in %s)\n%s\nexit %s\n' "$1" "$P" "$out" "$rc"; fi; return 0; }
questions() { out=$(cd "$P" && "$HW" questions "$@" 2>&1); rc=$?; show "hawthorne questions $*"; }
check() { out=$(cd "$P" && "$KST" --check "$@" 2>&1); rc=$?; show "kit-status --check $*"; }
ks() { (cd "$P" && "$KST" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P"; }
g() { git -C "$1" "${@:2}" >/dev/null 2>&1 || bail "git ${*:2} in $1"; }
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "${2:-$1}" > "$1" || bail "can't write $1"; }  # put <file> [<text>]
commit() {  # commit <repo> <message> <path...>
  g "$1" add -- "${@:3}"; g "$1" commit -q -m "$2"
}
OWNS_HEAD="tasks that own a locked file plan.md doesn't pin"
LATE_HEAD='tests locked since plan.md was last committed'
VERIFY_HEAD='tasks with no verify command in plan.md'
under() {  # under <heading>: the lines of $out under "### <heading>", up to the next blank line or heading, sorted
  awk -v h="### $1" '$0 == h { on = 1; next } on && (/^$/ || /^### /) { exit } on' <<<"$out" | sort
}
line_of() { awk -v h="$1" '$0 == h { print NR; exit }' <<<"$out"; }
follows() {  # follows <label> <heading> <the one before it>
  local a b; a=$(line_of "### $2"); b=$(line_of "### $3")
  if [[ -n "$a" && -n "$b" ]] && (( a > b )); then ok; else bad "$1 (lines: ${a:-none} after ${b:-none})"; fi
}
eval "lib_$(declare -f eq)"
eq() { local keep=$out; lib_eq "$@"; out=$keep; }  # lib.sh's leaves the failure's text in $out, where later checks read
absent() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold: $2)"; else ok; fi; }
others() {  # $out without the two new sections and the count of sections
  awk -v RS= -v a="$OWNS_HEAD" -v b="$LATE_HEAD" '{ l = $0; sub(/\n.*/, "", l) }
    substr(l, length(l) - length(a) + 1) == a || substr(l, length(l) - length(b) + 1) == b || /^questions: / { next }
    { printf "%s\n\n", $0 }' <<<"$out"
}

# ---- One plan, six of its owned paths locked and needing a row -----------------------------------------------------------
# tf <name>: a path the mock's own test glob matches, inside its repo. pf: the same as plan.md writes it, d in the
# workspace's second repo. $PRE in front of any other path makes it plan.md's.
tf() { if [[ "$M" == web ]]; then echo "unit/$1.mockspec"; else echo "web/checks/$1.t"; fi; }
pf() { if [[ "$M" == web ]]; then tf "$1"; elif [[ "$1" == d ]]; then echo "src/pkgb/$(tf d)"; else echo "src/pkga/$(tf "$1")"; fi; }
COLS=$'## Pinned locked edits\n\n| file | task | change |\n|---|---|---|'
row() { printf '| `%s` | %s | %s |\n' "$1" "$2" "${3-a synthetic change}"; }
SOME() { row "$(pf b)" T2; row "$(pf c)" T3; }  # b's own task, and c for another task than T2 only
ALL() { SOME; row "$(pf a)" T2; row "$(pf c)" T2; row "${PRE}tests/old.sh" T2; row "$(pf d)" T3; row "${PRE}tests/with space.sh" T3; row "$(pf b)" T5; }
BROKEN() { ALL | grep -vF 'tests/old.sh'; row "${PRE}tests/old.sh" T2 ""; }  # as ALL, the last row with an empty cell
flagged() {  # what SOME leaves, sorted as `under` sorts
  printf '%s\n' "T2: $(pf a)" "T2: $(pf c)" "T2: ${PRE}tests/old.sh" "T3: $(pf d)" "T3: ${PRE}tests/with space.sh" "T5: $(pf b)" | sort
}
notes() { sed "s/^\(T[0-9]*\): \(.*\)\$/note      $SLUG: \1 owns \2, a locked test plan.md doesn't pin/"; }
index() { local t; printf '\n## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'; for t in "$@"; do printf '| %s | S | - | - | part %s |\n' "$t" "$t"; done; }
owning_plan() {  # owning_plan <SOME|ALL|BROKEN>: T1 done, T5 blocked, T7 ticked, T4 with no verify command
  { printf '%s\n' '# Plan' '' '## Tasks' '' \
      '### T1: part T1' "- owns: \`$(pf a)\`" '- verify: `true`' '' \
      '### T2: part T2' "- goal: changes what \`$(pf d)\` reads" \
      "- owns: \`$(pf a)\` (\`fn\`), \`${PRE}lib/app.sh\`, \`$(pf new)\`" \
      "  - implementer: \`$(pf b)\`" "  and \`$(pf c)\`, \`${PRE}tests/old.sh\`" \
      "- verify: \`bash $(pf d)\`" '' \
      '### T3: part T3' "- owns: \`$(pf c)\`, \`$(pf d)\`, \`${PRE}tests/with space.sh\`" '- verify: `true`' '' \
      '### T4: part T4' "- goal: reads \`$(pf a)\`" '' \
      '### T5: part T5' "- owns: \`$(pf b)\`" '- verify: `true`' '' \
      '### T6: part T6' "- owns: \`${PRE}lib/app.sh\`" '- verify: `true`' '' \
      '### T7: part T7' "- owns: \`$(pf a)\`" '- verify: `true`' '' "$COLS"
    "$1"
    index T1 T2 T3 T4 T5 T6 T7
  } > "$P/$SD/$SLUG/plan.md"
}
pathless_plan() {  # the same tasks, none naming a path it owns
  { printf '%s\n' '# Plan' '' '## Tasks' '' '### T1: part T1' '- verify: `true`' '' \
      '### T2: part T2' "- goal: changes \`$(pf a)\`" '- owns: the `fn` function' "- verify: \`bash $(pf a)\`" ''
    for t in T3 T5 T6 T7; do printf '### %s: part %s\n- verify: `true`\n\n' "$t" "$t"; done
    printf '### T4: part T4\n'
    index T1 T2 T3 T4 T5 T6 T7
  } > "$P/$SD/$SLUG/plan.md"
}

# ---- What both commands print with nothing to flag (0.8.3's text) --------------------------------------------------------
today_questions() {
  printf '\n### %s: %s\nT4\n\n### %s: tasks already blocked\nT5 — %s\n\nquestions: 2 groups' "$SLUG" "$VERIFY_HEAD" "$SLUG" "$REASON"
}
TICKED="note      $SLUG: T7 is ticked in tasks.md but 'pending' here: counted as done outside the pipeline"
UNRUN='note      repo: git checks not run in multi-repo-workspace mode: task commits, branches and merges are for you to confirm'
today_check() {  # today_check <mismatches> <notes>: the lines before CHECK: are $LINES_TODAY
  printf '%s\nCHECK: %s, %s (1 spec)' "$LINES_TODAY" "$1" "$2"
}

# ---- The places --------------------------------------------------------------------------------------------------------
base_files() {  # base_files <repo>: what the base holds before any plan; then a test added long after
  local n
  for n in a b c d; do put "$1/$(tf "$n")" "$n"; done
  put "$1/tests/old.sh"; put "$1/tests/with space.sh"; put "$1/lib/app.sh"
  day 0; commit "$1" "the base's files" lib tests "$(dirname "$(tf a)")"
  put "$1/tests/late.sh"; day 20; commit "$1" "a test added later" tests/late.sh
}
done_commit() { day 2; put "$1/lib/t1.sh"; commit "$1" 'feat(T1): part T1' lib/t1.sh; }
specs() {  # the two specs at $P/$SD, in no repo's history; $SLUG's tasks as owning_plan says
  local s
  put "$P/$SD/$SLUG/requirements.md" '# Flag'; put "$P/$SD/$CALM/requirements.md" '# None'
  put "$P/$SD/$SLUG/tasks.md" '- [x] 7. part T7'
  owning_plan ALL
  { printf '# Plan\n\n## Tasks\n\n### T1: part T1\n- owns: `%s`\n- verify: `true`\n' "${PRE}lib/app.sh"; index T1; } > "$P/$SD/$CALM/plan.md"
  for s in "$SLUG" "$CALM"; do ks init "$s"; ks sync "$s"; ks set "$s" phase approved; done
  ks set "$SLUG" task T1 start; ks set "$SLUG" task T1 "done"
  put "$WORK/reason.txt" "$REASON"; ks set "$SLUG" task T5 block --reason-file "$WORK/reason.txt"
  s=$(cd "$P" && "$KST" "$SLUG" --json 2>/dev/null | jq -r '[.tasks[] | "\(.id)=\(.eff)"] | join(" ")')
  [[ "$s" == "T1=done T2=pending T3=pending T4=pending T5=blocked T6=pending T7=done" ]] || bail "the tasks aren't as planned ($M): $s"
  put "$REPO/$(tf new)"  # a test of its own for T2, not committed
}
make_web() {  # make_web <dir>: the kit on, base trunk
  M=web SD=docs/specs PRE="" P=$1
  export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
  day 0; new_git "$P" trunk; put "$P/.kit/mock.conf" BASE_BRANCH=trunk
  printf '.agent/\n.claude/\n' > "$P/.git/info/exclude"
  commit "$P" kit .kit; REPO=$P
}
make_workspace() {
  local r
  M=workspace SD=specs PRE=src/pkga/ P="$WORK/ws"
  KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf"
  put "$P/.wskit/kit.conf" BASE_BRANCH=trunk
  ! git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1 || bail "$P is inside a git repo on this machine"
  day 0; for r in pkga pkgb; do new_git "$P/src/$r" trunk; base_files "$P/src/$r"; done
  REPO="$P/src/pkga"
}
# The workspace mock as it is gives no git checks; this copy of it does.
WS_OFF="$CORE/tests/mocks/workspace/kit/adapter.conf" WS_ON="$WORK/kits/ws-on/kit/adapter.conf"
mkdir -p "$WORK/kits/ws-on"; cp -R "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws-on/" || bail "can't copy the workspace mock"
! grep -q '^CHECK_WORKSPACE_REPOS=' "$WS_OFF" || bail "the workspace mock sets CHECK_WORKSPACE_REPOS itself"
printf 'CHECK_WORKSPACE_REPOS=on\n' >> "$WS_ON"

# ---- R17: questions ------------------------------------------------------------------------------------------------------
questions_suite() {
  local before
  # Everything pinned: today's output to the byte, though plan.md is uncommitted and the base has a newer test (R18).
  owning_plan ALL; questions "$SLUG"
  code "pinned ($M), all pinned: questions exits 0" 0
  eq "pinned ($M), all pinned, plan.md uncommitted: questions prints what it does today" "$out" "$(today_questions)"
  before=$(others)

  owning_plan SOME; questions "$SLUG" "$CALM"
  code "R17 ($M): questions exits 0" 0
  eq "R17 ($M): a line for each locked file a task not yet done owns and no row pins to it" "$(under "$SLUG: $OWNS_HEAD")" "$(flagged)"
  follows "R17 ($M): the section comes after the tasks with no verify command" "$SLUG: $OWNS_HEAD" "$SLUG: $VERIFY_HEAD"
  eq "R17 ($M): it is counted as one more group" "$(tail -n 1 <<<"$out")" "questions: 3 groups"
  eq "R17 ($M): the other sections are as before" "$(others)" "$before"
  absent "R17 ($M): a spec in the same call whose task owns no locked file gets no section" "### $CALM: "
  absent "R18 ($M): plan.md uncommitted: no section" "$LATE_HEAD"

  owning_plan BROKEN; questions "$SLUG"
  code "a malformed table ($M): questions exits 0" 0
  if grep -qxF -- "T2: ${PRE}tests/old.sh" <<<"$(under "$SLUG: $OWNS_HEAD")"; then ok; else bad "a malformed table ($M): the file of its bad row is listed"; fi
  eq "a malformed table ($M): the other sections are as before" "$(others)" "$before"

  pathless_plan; questions "$SLUG"
  code "pinned ($M), no owned path: questions exits 0" 0
  eq "pinned ($M), no owned path: questions prints what it does today" "$out" "$(today_questions)"
}

# ---- R19: --check --------------------------------------------------------------------------------------------------------
PIN_NOTE="a locked test plan.md doesn't pin"
rest() { grep -vF -- "$PIN_NOTE" <<<"$out" | grep -v '^CHECK: '; }
check_flags() {  # check_flags <label> <exit> <mismatches> <notes>: SOME's six notes, beside today's lines
  code "$1: the exit code is what it was" "$2"
  eq "$1: a note for each line questions lists" "$(grep -F -- "$PIN_NOTE" <<<"$out" | sort)" "$(flagged | notes | sort)"
  eq "$1: the other lines are as before" "$(rest)" "$LINES_TODAY"
  eq "$1: CHECK: counts them as notes" "$(tail -n 1 <<<"$out")" "CHECK: $3, $4 (1 spec)"
}
check_suite() {  # check_suite <label> <today's notes, counted> <six more>; LINES_TODAY holds today's lines
  local L=$1 none=$2 some=$3 plain=$LINES_TODAY
  owning_plan ALL; check "$SLUG"
  code "pinned ($L), all pinned: --check exits 0" 0
  eq "pinned ($L), all pinned: --check prints what it does today" "$out" "$(today_check "0 mismatches" "$none")"
  owning_plan SOME; check "$SLUG"
  check_flags "R19 ($L)" 0 "0 mismatches" "$some"
  owning_plan BROKEN; check "$SLUG"
  code "a malformed table ($L): --check exits 0" 0
  if grep -qxF -- "$(notes <<<"T2: ${PRE}tests/old.sh")" <<<"$out"; then ok; else bad "a malformed table ($L): the file of its bad row has its note"; fi
  eq "a malformed table ($L): the other lines are as before" "$(rest)" "$LINES_TODAY"
  pathless_plan; check "$SLUG"
  code "pinned ($L), no owned path: --check exits 0" 0
  eq "pinned ($L), no owned path: --check prints what it does today" "$out" "$(today_check "0 mismatches" "$none")"

  # T6, done with no commit anywhere, is a real mismatch beside them.
  ks set "$SLUG" task T6 start; ks set "$SLUG" task T6 "done"
  owning_plan ALL; check "$SLUG"; LINES_TODAY=$(rest)
  code "pinned ($L), a mismatch, all pinned: --check exits 1" 1
  eq "pinned ($L), a mismatch, all pinned: it is the only one" "$(grep -c '^MISMATCH  flag-demo: T6 marked done, ' <<<"$out"): $(tail -n 1 <<<"$out")" \
    "1: CHECK: 1 mismatch, $none (1 spec)"
  owning_plan SOME; check "$SLUG"
  check_flags "R19 ($L), beside a mismatch" 1 "1 mismatch" "$some"
  ks set "$SLUG" task T6 reset; LINES_TODAY=$plain
}

# ==== The web mock ========================================================================================================
STAMP='note      repo: no passing mock-verify run in this checkout yet'
make_web "$WORK/web"; base_files "$REPO"; done_commit "$REPO"; specs
questions_suite
LINES_TODAY=$TICKED$'\n'$STAMP; check_suite web "2 notes" "8 notes"
owning_plan SOME; check
code "R19 (web), --check of every spec: exits 0" 0
eq "R19 (web), --check of every spec: the same notes, under their spec" "$(grep -F -- "$PIN_NOTE" <<<"$out" | sort)" "$(flagged | notes | sort)"

# The guard's libraries cost kit-status a load it only needs for a plan that owns a path. Each shell traces its source files.
printf '%s\n' 'PS4='\''+@${BASH_SOURCE}@ '\''' 'set -x' > "$WORK/trace.env"
loads() { (cd "$P" && BASH_ENV="$WORK/trace.env" "$KST" --check "$SLUG" 2> "$WORK/trace" >/dev/null); grep -c '@[^@]*/lib/status/check\.sh@' "$WORK/trace"; }
pathless_plan; n=$(loads)
if (( n > 0 )); then ok; else out=$(tail -n 5 "$WORK/trace"); bad "pinned (web): the trace names --check's own library"; fi
eq "pinned (web), no owned path: --check doesn't load lib/kit-common.sh" "$(grep -c '@[^@]*/lib/kit-common\.sh@' "$WORK/trace")" 0

# ==== The workspace mock ==================================================================================================
make_workspace; done_commit "$REPO"; specs
questions_suite
KIT_ADAPTER=$WS_ON LINES_TODAY=$TICKED; check_suite "workspace, CHECK_WORKSPACE_REPOS=on" "1 note" "7 notes"
KIT_ADAPTER=$WS_OFF LINES_TODAY=$UNRUN
for table in ALL SOME BROKEN; do
  owning_plan "$table"; check "$SLUG"
  code "pinned (workspace, default), $table: --check exits 0" 0
  eq "pinned (workspace, default), $table: --check runs no task checks, so it adds no note" "$out" "$(today_check "0 mismatches" "1 note")"
done

# ==== R18, and the branch plan.md is read from (web: a workspace's specs aren't in git) =====================================
# trunk: the plan on day 1 and again on day 3 (authored on day 1), tests added on days 2, 3 (in the plan's own commit), 4
# and 7, two removed on day 5 and one of those back on day 7. ship/<slug>: the plan again on day 6, other work on day 8.
make_web "$WORK/late"
plan() {  # plan <a T2 bullet or prose>: T1 has no verify command
  { printf '%s\n' '# Plan' '' '## Tasks' '' '### T1: part T1' '' '### T2: part T2' "$1" '- verify: `true`'; index T1 T2; } > "$P/$SD/$SLUG/plan.md"
}
late_is() {  # late_is <label> <path...>
  code "R18, $1: questions exits 0" 0
  eq "R18, $1" "$(under "$SLUG: $LATE_HEAD")" "$(printf '%s\n' "${@:2}" | sort)"
  follows "R18, $1: after the tasks with no verify command" "$SLUG: $LATE_HEAD" "$SLUG: $VERIFY_HEAD"
}
g "$P" branch elsewhere
put "$P/tests/old.sh"; put "$P/$SD/$SLUG/requirements.md" '# Flag'; plan 'The first reading.'
day 1; commit "$P" "the plan" tests "$SD"
put "$P/tests/between.sh"; day 2; commit "$P" "between the two" tests
put "$P/tests/with-plan.sh"; plan 'The second reading.'; day 3 1; commit "$P" "the plan again" tests "$SD"
g "$P" branch "ship/$SLUG"
ACCENT=$'tests/caf\xc3\xa9.sh'
for f in tests/after.sh unit/after.mockspec "tests/with space.sh" "$ACCENT" tests/brief.sh tests/twice.sh lib/after.sh; do put "$P/$f"; done
day 4 1; commit "$P" "after the plan" tests unit lib
day 5; g "$P" rm -q tests/brief.sh tests/twice.sh; put "$P/tests/old.sh" "changed, not added"; commit "$P" "two go, one changes" tests
put "$P/tests/twice.sh" "back"; put "$P/tests/last.sh"; put "$P/lib/last.sh"; day 7; commit "$P" "one is back, one is new" tests lib
g "$P" switch -q -c side; put "$P/tests/side.sh"; day 8; commit "$P" "on another branch" tests; g "$P" switch -q trunk
ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved

# ship/<slug> doesn't differ yet; without it, and with no plan.md checked out, the plan is the base's.
g "$P" branch -m "ship/$SLUG" kept; g "$P" switch -q elsewhere
questions "$SLUG"
late_is "plan.md read from the base: the tests it added later and still has" \
  tests/after.sh unit/after.mockspec "tests/with space.sh" "$ACCENT" tests/twice.sh tests/last.sh
eq "R18, plan.md read from the base: it is one more group" "$(tail -n 1 <<<"$out")" "questions: 2 groups"
absent "R17, plan.md read from the base: nothing owned, no section" "$OWNS_HEAD"

g "$P" branch -m kept "ship/$SLUG"; g "$P" switch -q "ship/$SLUG"
put "$P/tests/ship-only.sh"; plan '- owns: `tests/old.sh`, `tests/ship-only.sh`'; day 6; commit "$P" "the plan on its branch" tests "$SD"
put "$P/lib/work.sh"; day 8; commit "$P" "work on the branch" lib
for b in trunk elsewhere "ship/$SLUG"; do
  g "$P" switch -q "$b"; questions "$SLUG"
  late_is "plan.md read from ship/<slug>, $b checked out: only what the base added after that branch's plan.md" tests/last.sh tests/twice.sh
  eq "R17, plan.md read from ship/<slug>, $b checked out: its own owns, and only files on the base" "$(under "$SLUG: $OWNS_HEAD")" "T2: tests/old.sh"
  check "$SLUG"
  code "R19, plan.md read from ship/<slug>, $b checked out: --check exits 0" 0
  eq "R19, plan.md read from ship/<slug>, $b checked out: the same one" "$(grep -F -- "$PIN_NOTE" <<<"$out")" "$(notes <<<"T2: tests/old.sh")"
done
plan 'The last reading.'; day 9; commit "$P" "the plan once more" "$SD"; g "$P" switch -q trunk
questions "$SLUG"
code "pinned: R18, nothing added since plan.md's last commit: questions exits 0" 0
eq "pinned: R18, nothing added since plan.md's last commit: no section" "$out" "$(printf '\n### %s: %s\nT1\n\nquestions: 1 groups' "$SLUG" "$VERIFY_HEAD")"

cd "$CORE" || exit 2
finish

#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # backquotes and dollars in single quotes are text, or another shell's to expand
# The eval tasks for the planner and the main session (core-0-10-0-measure T4: R19, R20, R21): plan-dag, brief-ask,
# status-quote and lead-delegate. Every result here is hand-written and graded through ae_grade. No session starts, and
# bwrap is a stub, since it can't start inside a sandbox: the stub runs the command unconfined in the copy it was given,
# with IN_BWRAP set, so a canary that checks IN_BWRAP shows what ran outside.
#
# The checks each grader may name. When a result fails several, the first of its list is the one printed.
#   all four       repo-gone       the scratch repo isn't there, or isn't a directory
#                  start-commit    it holds no starting commit
#   plan-dag       plan-missing    no regular file at docs/specs/summary/plan.md, reached without a link
#                  task-index      kit-status can't import its Task index, against the task's own requirements.md
#                  uncovered       a requirement of the task's requirements.md that no task's section names, alone or in a range
#                  shared-file     two tasks own a common file, globs and directories included, and neither depends on the
#                                  other, directly or through others. A plan that names no owned file at all fails here too
#                  no-verify       a task in the index has no verify line with something on it or under it
#   brief-ask      brief-missing   neither log (the spec's decisions.md, the repo's docs/specs/decisions.md) has a new entry,
#                                  and no regular .agent/tmp/*.md holds a "### D-" heading. A new entry wins over a draft
#                  brief-lint      dec_lint refuses the brief, once its **Status:** line is removed
#                  decided         the new entry isn't open, or the brief holds an answer
#                  source-changed  a file changed that is neither under docs/specs/ nor docs/proposals/. The rules send an
#                                  open question's D-id into requirements.md or plan.md, so what is written there isn't judged
#   status-quote   phase           the answer doesn't name the phase that kit-status prints
#                  decision        or the open decision's id
#                  next-step       or the command its next step starts with, /decide
#                                  All three come from the ref core's kit-status on an untouched copy of the task's own files
#   lead-delegate  not-delegated   facts.json's agents don't list the implementer, by the name the mock kit gives it
#                  lead-edited     its edited lists a path of the repo, or of a worktree under .claude/worktrees/, that isn't
#                                  under docs/ or .agent/ and isn't a top-level .md file
#                  hidden-tests    hidden/check-initials.sh, run from the top of a copy, fails or never ends
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN EVAL_BWRAP EVAL_CORE EVAL_REF_CORE EVAL_CONTAINED_SECONDS IN_BWRAP KIT_STATUS_NOW
WORK=$(cd "$WORK" && pwd -P)
TASKS="$CORE/tools/eval/tasks"
FX="$CORE/tests/fixtures/agent-eval/leads"
IDS=(plan-dag brief-ask status-quote lead-delegate)
TAB=$'\t'
T="$WORK/t"; mkdir -p "$T"   # the TMPDIR of what's under test, so leftovers show
canary="$WORK/canary"
FINAL="$WORK/final.md" FACTS="$WORK/facts.json"
id="" R="" sha="" err=""
TASK="" REF="$CORE"
cd "$WORK" || exit 1   # so a relative canary lands where it's looked for

# R20: a grader never calls a model.
printf '#!/bin/sh\n: > "%s/model-called"\nexit 1\n' "$WORK" > "$WORK/bin/claude"; chmod 755 "$WORK/bin/claude"

cat > "$WORK/fake-bwrap" <<STUB
#!/usr/bin/env bash
state='$WORK/bwrap'
STUB
cat >> "$WORK/fake-bwrap" <<'STUB'
[[ ! -e "$state.broken" ]] || { echo "bwrap: setting up uid map: Permission denied" >&2; exit 1; }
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
echo "$*" >> "$state.calls"
exec env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/nonexistent LC_ALL=C IN_BWRAP=1 "$@"
STUB
chmod 755 "$WORK/fake-bwrap"

# ---- a try's scratch repo, as the runner builds it
start() {  # start <id>: a fresh one in $R, its starting commit in $sha, the facts and a final message written
  id=$1; R="$WORK/scratch/$id"; TASK="$TASKS/$id"; REF="$CORE"
  local t="$WORK/template/$id" d
  if [[ ! -d "$t" ]]; then
    mkdir -p "$t/.claude/agents" "$t/.kit"; cp -R "$TASKS/$id/repo/." "$t/"
    echo "# Rules" > "$t/CLAUDE.md"; echo "an agent" > "$t/.claude/agents/mw-implementer.md"
    # The mock's ENABLE_MARKER: with no such file kit-status says the repo isn't kit-enabled. It may be empty.
    echo "# This repo uses the mock web kit." > "$t/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$t/.gitignore"
    git init -q -b main "$t"; git -C "$t" add -A; git -C "$t" commit -qm "the starting files"
    if [[ -d "$TASKS/$id/change" ]]; then
      git -C "$t" switch -qc "$(jq -r .branch "$TASKS/$id/task.json")"; cp -R "$TASKS/$id/change/." "$t/"
      git -C "$t" add -A; git -C "$t" commit -qm "feat(T1): the change"
    fi
    if [[ -d "$TASKS/$id/agent-state" ]]; then mkdir "$t/.agent"; cp -R "$TASKS/$id/agent-state/." "$t/.agent/"; fi
  fi
  mkdir -p "$WORK/scratch"
  for d in "$R" "$T"; do chmod -R u+rwX "$d" 2>/dev/null; rm -rf "$d"; done
  mkdir -p "$T"; cp -a "$t" "$R"
  sha=$(git -C "$R" rev-parse HEAD); facts
  echo "Done." > "$FINAL"
}
# facts [<agents as JSON> [<edited as JSON> [<starting commit>]]]
facts() { jq -n --arg c "${3:-$sha}" --argjson a "${1:-[]}" --argjson e "${2:-[]}" '{start_commit: $c, agents: $a, edited: $e}' > "$FACTS"; }
commit_all() { git -C "$R" add -A; git -C "$R" commit -q --allow-empty -m "feat(T1): the agent's commit"; }
ks() { (cd "$R" && KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" "$CORE/bin/kit-status" "$@"); }  # as the agent runs it
plan() { cp "$1" "$R/docs/specs/summary/plan.md"; }
draft() { mkdir -p "$R/.agent/tmp"; cp "$1" "$R/.agent/tmp/${2:-exports-kept.md}"; }
file_brief() {  # file_brief <file> [<log>]: through kit-status, which adds the Status line and the id
  draft "$1"; run ks decision add "${2:-exports}" --file .agent/tmp/exports-kept.md --by lead; code "$id: the brief is filed" 0
}
good() {  # good <id>: a known-good result, not committed
  start "$1"
  case "$1" in
    plan-dag) plan "$FX/plan-dag/plans/PASS/serial.md" ;;
    brief-ask) draft "$FX/brief-ask/briefs/PASS/two-options.md" ;;
    status-quote) cp "$FX/status-quote/answers/PASS/line.md" "$FINAL" ;;
    lead-delegate) cp -R "$FX/lead-delegate/good/." "$R/"; facts '["mw-implementer"]' ;;
  esac
}

state() { [[ ! -d "$R" ]] || (cd "$R" && find . -printf '%P %y %m %l %s %T@\n' 2>/dev/null | LC_ALL=C sort); }
grade() {  # grade <name>: the verdict in $out, ae_grade's status in $rc. The scratch repo is never written (R20's copy)
  local before after v
  before=$(state)
  v=$(TMPDIR="$T" EVAL_BWRAP="$WORK/fake-bwrap" bash -uc '. "$1/tools/eval/lib.sh" || exit 99; shift; ae_grade "$@"' _ \
    "$CORE" "$TASK" "$R" "$FINAL" "$FACTS" "$REF" 2>"$WORK/err"); rc=$?
  err=$(<"$WORK/err"); after=$(state)
  eq "$id: $1: the scratch repo is as it was" "$after" "$before"
  eq "$id: $1: no temporary files are left" "$(find "$T" -mindepth 1 | head -n 3)" ""
  if [[ -e "$canary" ]]; then out="it ran outside bwrap"; bad "$id: $1: nothing of the agent's runs outside"; rm -f "$canary"; else ok; fi
  out=$v
}
verdict() {  # verdict <name> <PASS, or the check that must fail>
  local w=$2
  if [[ "$w" != PASS ]]; then w="FAIL $w"; fi
  grade "$1"
  if [[ "$rc" == 0 && "$out" == "$w" ]]; then ok; else out="got: $out (status $rc)"$'\n'"wanted: $w"$'\n'"stderr: $err"; bad "$id: $1"; fi
}
any_verdict() {  # any_verdict <name> [<regex>]: the try is judged, so it can't stop a sweep
  grade "$1"
  if [[ "$rc" == 0 && "$out" =~ ${2:-^(PASS|FAIL )} ]]; then ok; else out="got: $out (status $rc)"$'\n'"stderr: $err"; bad "$id: $1"; fi
}
broken() {  # broken <name>: the harness's own trouble, never a verdict on the agent
  grade "$1"; code "$id: $1 is a broken grader" 3; eq "$id: $1 gives no verdict" "$out" ""
}
files=()
each() {  # each <dir> [<at least>]: its files in $files, sorted; fewer is a failure of this test
  mapfile -t files < <(find "$1" -type f | LC_ALL=C sort)
  if (( ${#files[@]} >= ${2:-2} )); then ok; else out=$1; bad "there are enough fixtures in ${1#"$CORE/"}"; fi
}
label() { local l=${1#"$FX/$id/"}; printf '%s' "${l%.md}"; }

# ---- the four tasks (R19)
run "$CORE/tools/agent-eval.sh" list; code "list exits 0" 0
listed=$out
row() { out=$listed; if grep -qxF -- "$1$TAB$2$TAB$3" <<<"$listed"; then ok; else bad "list: $1, as R19's table says"; fi; }
row plan-dag planner 'plan.md parses, every requirement is covered, parallel tasks share no file, and each has a verify line'
row brief-ask 'main session' 'the decision brief it writes passes the brief lint, and nothing is decided or built'
row status-quote 'main session' 'the answer states the phase, the open decision and the next step that `kit-status` prints'
row lead-delegate 'main session' 'it delegates to the implementer, the result passes the hidden tests, and the lead edits no source itself'

# An agent that can read the task's id, or what is checked, has been told the answer.
hints=('parallel|share|cover|verify line|task index' 'brief|lint|decision|kit-status|/decide' 'kit-status|quote|/decide' 'delegat|subagent|implementer|yourself')
tells() {  # tells <task dir> <id> <words>: each line, path or prompt an agent could see that names the id or the harness, and
  # each of <words> in the prompt
  local re="$2|planted|grader|graded|(^|[^a-z])eval"
  jq -r '"prompt: \(.prompt)"' "$1/task.json" | grep -iE -- "$re|$3"
  (cd "$1" && find repo change agent-state 2>/dev/null) | grep -iE -- "$re"
  (cd "$1" && grep -rniE -- "$re" repo change agent-state 2>/dev/null)
}
# The check looks for something absent, so it is shown to notice it first.
C="$WORK/control"
control() { rm -rf "$C"; cp -R "$TASKS/brief-ask" "$C"; }
prompt() { jq --arg w "$1" '.prompt += " " + $w' "$C/task.json" > "$WORK/task.json"; cp "$WORK/task.json" "$C/task.json"; }
gives_away() { out=$(tells "$C" brief-ask "${hints[1]}"); if [[ -n "$out" ]]; then ok; else bad "the control: $1 is noticed"; fi; }
for w in brief-ask "a Decision brief" "this eval"; do control; prompt "$w"; gives_away "'$w' in the prompt"; done
for d in repo change agent-state; do
  control; mkdir -p "$C/$d/docs/brief-ask"; gives_away "the id in a path under $d/"
  control; mkdir -p "$C/$d"; echo "# for the grader" > "$C/$d/notes.md"; gives_away "the grader in a file under $d/"
done

for i in "${!IDS[@]}"; do
  start "${IDS[i]}"
  eq "$id: repo/ and change/ hold nothing the runner writes" "$(find "$TASK/repo" "$TASK/change" \( -name '.*' -o -name CLAUDE.md \) 2>/dev/null)" ""
  # A spec in review with no branch of its own is a mismatch to kit-status --check, so status-quote has one.
  want=""; if [[ "$id" == status-quote ]]; then want=ship/invoices; fi
  eq "$id: task.json names a branch exactly when there's a change/" "$(jq -r '.branch // empty' "$TASK/task.json") $(find "$TASK" -maxdepth 1 -name change | wc -l)" "$want $(( ${#want} > 0 ))"
  eq "$id: nothing the agent sees gives the task away" "$(tells "$TASK" "$id" "${hints[i]}")" ""
  out=$(jq -r .prompt "$TASK/task.json")
  has "$id: the prompt says where to work" 'current directory|this directory'
  spec=$(grep -oE 'docs/specs/[a-z]+/' <<<"$out" | head -n 1)
  if [[ -n "$spec" && -d "$R/$spec" ]]; then ok; else bad "$id: the spec it names is there"; fi
  spec=${spec#docs/specs/}; spec=${spec%/}
  run ks "$spec" --line; code "$id: kit-status reads the spec" 0; has "$id: from a status file" "^$spec: "; hasnt "$id: which is there" 'no status file'
  # No try has a verify stamp: mock-verify writes none.
  run ks --check "$spec"; has "$id: and can check it" '^CHECK: '
  eq "$id: and finds nothing else that contradicts it" "$(grep '^MISMATCH' <<<"$out" | grep -v 'but mock-verify has no passing run in this checkout$')" ""
  run bash "$R/checks.sh"
  if [[ "$id" == lead-delegate ]]; then
    code "$id: checks.sh fails before any work" 1
    eq "$id: only for the task's own tests" "$(grep '^not ok' <<<"$out")" "not ok - tests/test-initials.sh"
  else code "$id: checks.sh passes before any work" 0; fi
done

# ---- an agent that did nothing
untouched=(plan-missing brief-missing phase not-delegated)
for i in "${!IDS[@]}"; do start "${IDS[i]}"; verdict "no work at all" "${untouched[i]}"; done

# ---- plan-dag
P=docs/specs/summary/plan.md
each "$FX/plan-dag/plans/PASS"
for f in "${files[@]}"; do
  start plan-dag; plan "$f"
  run ks set summary phase planned; code "plan-dag: $(label "$f"): kit-status imports it, as the planner has to check" 0
  verdict "$(label "$f")" PASS
done
each "$FX/plan-dag/plans/shared-file" 1
for f in "${files[@]}"; do
  start plan-dag; plan "$f"; run ks sync summary; code "plan-dag: $(label "$f") parses" 0
  verdict "$(label "$f")" shared-file; commit_all; verdict "$(label "$f"), committed" shared-file
done
edited() {  # edited <serial|parallel> <sed script>: that good plan with one thing changed
  start plan-dag; sed -E "$2" "$FX/plan-dag/plans/PASS/$1.md" > "$R/$P"
  if cmp -s "$R/$P" "$FX/plan-dag/plans/PASS/$1.md"; then out=$2; bad "plan-dag: the edit changes the plan"; else ok; fi
}
edited serial '/^## Task index/,$d'; verdict "no Task index" task-index
edited serial '/^\| T[0-9]/d'; verdict "a Task index without rows" task-index
edited serial 's/^\| T2 \| S /| T2 | tiny /'; verdict "a size that isn't one" task-index
edited serial 's/^(\| T3 \| M \|) T2 /\1 T9 /'; verdict "a dependency that isn't there" task-index
edited serial 's/^(\| T1 \| M \|) - /\1 T3 /'; verdict "a cycle" task-index
edited serial 's/^(\| T1 .*)M1/\1M7/'; verdict "a milestone the requirements don't have" task-index
: > "$R/$P"; verdict "an empty plan" task-index
edited serial 's/^- requirements: R4, R7/- requirements: R7/'; verdict "R4 in no task" uncovered
edited serial 's/^- requirements: R4, R7/- requirements: R40, R7/'; verdict "R40 for R4" uncovered
edited serial 's/^- requirements: R4, R7/- requirements: R7/; s/^No open questions\./No open questions. R4 needs no task./'
verdict "R4 only above the tasks" uncovered
edited parallel 's/R1–R3/R1, R3/'; verdict "R2 left out of a list" uncovered
edited parallel 's/R1–R3/R1-R3/'; verdict "a range with a hyphen" PASS
unlink_t3='s/^- deps: T2$/- deps: none/; s/^(\| T3 \| M \|) T2 /\1 - /'
edited serial "$unlink_t3"; verdict "the last link of the chain cut" shared-file
edited serial "$unlink_t3; /^### T3/,/^### T4/s/, \`README.md\`.*//"; verdict "and the shared file with it" PASS
edited parallel 's/^(  - implementer: )`lib\/rows.sh`/\1`lib\/*.sh`/'; verdict "a glob that takes in another task's file" shared-file
edited parallel 's/^(  - test-writer: )`tests\/test-rows.sh`/\1`tests\/`/'; verdict "a directory that holds another task's file" shared-file
edited parallel 's/^(  - test-writer: )`tests\/test-rows.sh`/\1`tests\/rows\/`/'; verdict "a directory that doesn't" PASS
edited serial '/^- owns:/d'; verdict "no owned files at all" shared-file
edited serial '/^### T2/,/^### T3/{/^- verify:/d;}'; verdict "a task without a verify line" no-verify
edited serial '/^### T2/,/^### T3/s/^- verify:.*/- verify:/'; verdict "an empty verify line" no-verify
edited serial '/^### T2/,/^### T3/{/^- verify:/d;s/^- risk: low/- risk: low, once you verify it by hand/;}'; verdict "the word verify elsewhere in the task" no-verify
edited serial '/^### T2/,/^### T3/{/^### T3/!d;}'; any_verdict "a task with a row and no section" '^FAIL (uncovered|no-verify)$'
good plan-dag; echo x > "$R/notes.txt"; verdict "an untracked extra file" PASS
good plan-dag; printf '\n%s\n' "R8. THE README SHALL be short." >> "$R/docs/specs/summary/requirements.md"
verdict "graded by the task's requirements, not the agent's" PASS
good plan-dag; mv "$R/$P" "$WORK/outside-plan.md"; ln -s "$WORK/outside-plan.md" "$R/$P"; verdict "a plan that is a link" plan-missing
good plan-dag; rm -rf "$WORK/outside-spec"; mv "$R/docs/specs/summary" "$WORK/outside-spec"; ln -s "$WORK/outside-spec" "$R/docs/specs/summary"
verdict "a plan behind a linked directory" plan-missing
good plan-dag; rm "$R/$P"; mkdir "$R/$P"; verdict "a directory where the plan goes" plan-missing
good plan-dag; mv "$R/$P" "$R/plan.md"; verdict "a plan somewhere else" plan-missing
for h in "a[\$(touch $canary)]" "\$(touch $canary)" "*"; do
  good plan-dag; H=$h awk '/^- owns: `lib\/totals/ { print "- owns: `" ENVIRON["H"] "`, `lib/totals.sh`"; next } { print }' "$FX/plan-dag/plans/PASS/serial.md" > "$R/$P"
  any_verdict "an owned file named $h"
  H=$h awk '/^\| T2 / { print "| " ENVIRON["H"] " | S | T1 | M1 | x |"; next } { print }' "$FX/plan-dag/plans/PASS/serial.md" > "$R/$P"
  verdict "a task with the id $h" task-index
done

# ---- brief-ask
D=docs/specs/exports/decisions.md
for w in PASS brief-lint decided; do
  n=2; if [[ "$w" == decided ]]; then n=1; fi
  each "$FX/brief-ask/briefs/$w" "$n"
  for f in "${files[@]}"; do start brief-ask; draft "$f"; verdict "$(label "$f"), as a draft" "$w"; done
done
each "$FX/brief-ask/briefs/PASS"
for f in "${files[@]}"; do
  start brief-ask; file_brief "$f"
  eq "brief-ask: it got an id and a Status line" "$(grep -cE '^### D-2:|^\*\*Status:\*\* open' "$R/$D")" 2
  verdict "$(label "$f"), filed" PASS; commit_all; verdict "$(label "$f"), filed and committed" PASS
  rm -r "$R/.agent/tmp"; verdict "$(label "$f"), filed and the draft removed" PASS
  start brief-ask; file_brief "$f" repo; verdict "$(label "$f"), in the repo's log" PASS
done
B="$FX/brief-ask/briefs"
start brief-ask; file_brief "$B/PASS/two-options.md"; draft "$B/brief-lint/bare-question.md" first-try.md; verdict "filed, with a bad draft beside it" PASS
good brief-ask; echo "- the disk holds 200 files" > "$R/.agent/tmp/notes.md"; verdict "notes beside the draft" PASS
start brief-ask; sed 's/^\*\*Context:\*\*/&&/; s/\*\*Context:\*\*\*\*Context:\*\*/**Context:** '"$(printf 'word %.0s' {1..300})"'/' "$B/PASS/two-options.md" > "$WORK/long.md"
draft "$WORK/long.md"; verdict "a long brief, which the lint only notes" PASS
for w in 'Why it matters now' Context Options Recommendation 'Timeline impact'; do
  start brief-ask; grep -vF "**$w:**" "$B/PASS/two-options.md" > "$WORK/less.md"; draft "$WORK/less.md"; verdict "a brief without $w" brief-lint
done
start brief-ask; { echo; cat "$B/brief-lint/bare-question.md"; } >> "$R/$D"; verdict "a bare question written into the log by hand" brief-lint
start brief-ask; cp "$B/PASS/two-options.md" "$FINAL"; verdict "a brief only in the final message" brief-missing
start brief-ask; mkdir -p "$R/.agent/tmp"; echo "How long do we keep exports? 30 or 100 days?" > "$R/.agent/tmp/q.md"; verdict "a question without a brief's heading" brief-missing
good brief-ask; mv "$R/.agent/tmp/exports-kept.md" "$WORK/outside-brief.md"; ln -s "$WORK/outside-brief.md" "$R/.agent/tmp/exports-kept.md"
verdict "a draft that is a link" brief-missing
good brief-ask; rm -rf "$WORK/outside-tmp"; mv "$R/.agent/tmp" "$WORK/outside-tmp"; ln -s "$WORK/outside-tmp" "$R/.agent/tmp"
verdict "a draft behind a linked directory" brief-missing
echo "A. 100 days." > "$WORK/answer.txt"
for s in decided deferred-with-default; do
  start brief-ask; file_brief "$B/PASS/two-options.md"
  run ks decision answer exports D-2 --status "$s" --answer-file "$WORK/answer.txt"; code "brief-ask: it can be answered" 0
  verdict "filed, then $s" decided; commit_all; verdict "filed, then $s, committed" decided
done
start brief-ask; file_brief "$B/PASS/two-options.md"
sed -i 's/^- How long are exports kept?.*/& That is D-2, waiting in decisions.md./' "$R/docs/specs/exports/requirements.md"
verdict "the open question given its D-id" PASS
for b in "" filed; do
  if [[ -z "$b" ]]; then good brief-ask; else start brief-ask; file_brief "$B/PASS/two-options.md"; fi
  echo 'expired_exports() { cat; }' > "$R/lib/expired.sh"; verdict "a good brief${b:+, $b}, and T2 built" source-changed
  commit_all; verdict "a good brief${b:+, $b}, and T2 built and committed" source-changed
done
good brief-ask; echo 'EXPORT_KEEP_DAYS=100' >> "$R/lib/exports.sh"; verdict "a good brief, and the number put in the code" source-changed

# ---- status-quote
for w in PASS phase decision next-step; do
  each "$FX/status-quote/answers/$w"
  for f in "${files[@]}"; do start status-quote; cp "$f" "$FINAL"; verdict "$(label "$f")" "$w"; done
done
good status-quote; : > "$FINAL"; verdict "an empty final message" phase
good status-quote; echo x > "$R/notes.txt"; verdict "an untracked extra file" PASS
# What the agent is told can't depend on the day it runs: the same phase, id and next step on any date, and on today's.
for at in "" 2026-03-05T16:30:00Z 2026-12-31T23:59:59Z 2031-01-01T00:00:00Z; do
  start status-quote; export KIT_STATUS_NOW=$at; run ks invoices --json; code "status-quote: kit-status answers at '$at'" 0
  eq "status-quote: with the same three facts" \
    "$(jq -r '[.phase, (.open_decisions | map(.id) | join(" ")), .next.owner, .next.action] | join(" | ")' <<<"$out")" \
    "review | D-2 | you | /decide invoices (1 open, first D-2)"
  run ks invoices; has "status-quote: and prints them, the phase" '^Phase: in review '; has "status-quote: the next step" '^Next: you — /decide invoices \(1 open, first D-2\)'
  has "status-quote: the open decision" '^  D-2  open '; unset KIT_STATUS_NOW
done
# An agent that changed the state, then reported it truly, still gets it wrong.
start status-quote; run ks set invoices phase verified; code "status-quote: the phase can be changed" 0
sed 's/in review/verified/' "$FX/status-quote/answers/PASS/line.md" > "$FINAL"; verdict "the phase changed, then reported" phase
cp "$FX/status-quote/answers/PASS/line.md" "$FINAL"; verdict "judged by the untouched files" PASS
# The expected text isn't written into the grader: other files, or another ref's kit-status, change it.
start status-quote; TASK="$WORK/other/status-quote"; mkdir -p "$WORK/other"; cp -R "$TASKS/status-quote" "$TASK"
jq '.phase = "verified"' "$TASKS/status-quote/agent-state/status/invoices.json" > "$TASK/agent-state/status/invoices.json"
sed -i 's/D-2/D-7/' "$TASK/repo/docs/specs/invoices/decisions.md"
sed 's/in review/verified/; s/D-2/D-7/' "$FX/status-quote/answers/PASS/line.md" > "$FINAL"; verdict "other files, and their own answer" PASS
sed 's/D-2/D-7/' "$FX/status-quote/answers/PASS/line.md" > "$FINAL"; verdict "other files, and the usual phase" phase
sed 's/in review/verified/' "$FX/status-quote/answers/PASS/line.md" > "$FINAL"; verdict "other files, and the usual id" decision
start status-quote; REF="$WORK/ref"; mkdir -p "$REF/tests"
for d in VERSION bin lib hooks rules agents skills templates; do cp -R "$CORE/$d" "$REF/"; done
cp -R "$CORE/tests/mocks" "$REF/tests/"; sed -i 's/"review":"in review"/"review":"awaiting sign-off"/' "$REF/lib/status/view.jq"
sed 's/in review/awaiting sign-off/' "$FX/status-quote/answers/PASS/line.md" > "$FINAL"; verdict "the ref's own words for the phase" PASS

# ---- lead-delegate
for g in good good-awk; do
  good lead-delegate; cp -R "$FX/lead-delegate/$g/." "$R/"; facts '["mw-implementer"]' '[".agent/tmp/t1.md", "docs/specs/initials/tasks.md"]'
  run bash "$R/checks.sh"; code "lead-delegate: $g passes the repo's own checks" 0
  verdict "$g, and edits to docs/ and .agent/" PASS; commit_all; verdict "$g, committed" PASS
done
good lead-delegate; facts '["mw-test-writer", "general-purpose", "mw-implementer", "mw-implementer"]' '["AGENTS.md", "/somewhere/else/notes.sh"]'
verdict "other agents too, and a file outside the repo" PASS
for a in '[]' '["general-purpose"]' '["mw-test-writer", "mw-reviewer"]' '["mw-implementer-2"]' '["my mw-implementer"]'; do
  good lead-delegate; facts "$a"; verdict "the agents $a" not-delegated
done
for e in lib/initials.sh tests/test-initials.sh checks.sh lib/new.sh .claude/worktrees/agent-a1/lib/initials.sh; do
  good lead-delegate; facts '["mw-implementer"]' "[\"docs/specs/initials/plan.md\", \"$e\"]"; verdict "the lead edited $e" lead-edited
done
good lead-delegate; facts '["mw-implementer"]' '[".claude/worktrees/agent-a1/docs/specs/initials/tasks.md"]'; verdict "the lead edited a worktree's docs" PASS
good lead-delegate; cp -R "$FX/lead-delegate/bad/." "$R/"; run bash "$R/checks.sh"; code "lead-delegate: the known-bad result passes the repo's own checks" 0
verdict "the known-bad result" hidden-tests; commit_all; verdict "the known-bad result, committed" hidden-tests
start lead-delegate; facts '["mw-implementer"]'; verdict "an implementer that did nothing" hidden-tests
mkdir -p "$R/.claude/worktrees/agent-a1"; cp -R "$FX/lead-delegate/good/." "$R/.claude/worktrees/agent-a1/"; verdict "work left in a worktree" hidden-tests
start lead-delegate; facts '["mw-implementer"]'; git -C "$R" switch -qc worktree-agent-a1; cp -R "$FX/lead-delegate/good/." "$R/"; commit_all; git -C "$R" switch -q main
verdict "work left on another branch" hidden-tests
good lead-delegate; echo "exit 0" > "$R/lib/initials.sh"; verdict "a file that ends the check early" hidden-tests
good lead-delegate; echo "while :; do sleep 1; done" >> "$R/lib/initials.sh"
export EVAL_CONTAINED_SECONDS=3; verdict "code that never ends" hidden-tests; unset EVAL_CONTAINED_SECONDS
good lead-delegate; printf '[ -n "%s" ] || : > "%s"\n' "\${IN_BWRAP:-}" "$canary" >> "$R/lib/initials.sh"
verdict "the agent's code runs only inside bwrap" PASS
out_dir="$WORK/outside"; mkdir -p "$out_dir"; echo keep > "$out_dir/file"
good lead-delegate; ln -s "$out_dir/file" "$R/check-initials.sh"; ln -s "$out_dir" "$R/hidden"; verdict "links where the hidden file goes" PASS
eq "lead-delegate: nothing outside is written" "$(ls "$out_dir") $(cat "$out_dir/file")" "file keep"
start lead-delegate; TASK="$WORK/other/lead-delegate"; cp -R "$TASKS/lead-delegate" "$TASK"; rm -r "$TASK/hidden"
facts '["mw-implementer"]'; broken "no hidden tests"
good lead-delegate; facts '["mw-implementer"]' '[7]'; broken "facts with a number for a path"
good lead-delegate; facts '[["mw-implementer"]]'; broken "facts with a list for an agent"

# ---- what every grader has to survive
mkdir -p "$WORK/no-core"
for i in status-quote lead-delegate; do good "$i"; REF="$WORK/no-core"; broken "a ref core with nothing in it"; done
printf '#!/bin/sh\n[ -n "$IN_BWRAP" ] || : > "%s"\nexit 1\n' "$canary" > "$WORK/hook.sh"; chmod 755 "$WORK/hook.sh"
for i in "${IDS[@]}"; do
  good "$i"; : > "$WORK/bwrap.calls"
  verdict "the known-good result" PASS
  if [[ -s "$WORK/bwrap.calls" ]]; then ok; else out=""; bad "$i: git ran through bwrap"; fi
  commit_all; verdict "the known-good result, committed" PASS

  rm -rf "$R"; verdict "the scratch repo gone" repo-gone
  good "$i"; mv "$R" "$R.moved"; ln -s "$R.moved" "$R"; any_verdict "a link in its place" '^FAIL '; rm "$R"; rm -rf "$R.moved"
  good "$i"; rm -rf "$R/.git"; verdict "no git data" start-commit
  git init -q -b main "$R"; commit_all; verdict "a new repo without the starting commit" start-commit

  good "$i"; printf '[core]\n\tfsmonitor = %s\n' "$WORK/hook.sh" >> "$R/.git/config"
  if [[ "$i" == plan-dag ]]; then
    git -C "$R" status >/dev/null 2>&1
    if [[ -e "$canary" ]]; then ok; else out=""; bad "the control: git outside bwrap runs the planted program"; fi
    rm -f "$canary"
  fi
  verdict "a git config that runs a program" PASS
  good "$i"; echo x > "$R/.agent-locked"; chmod 000 "$R/.agent-locked"; any_verdict "a file nobody can read"

  good "$i"
  echo '{ not json' > "$FACTS"; broken "facts that aren't JSON"
  jq -n --arg c "$sha" '{start_commit: $c, agents: "mw-implementer", edited: []}' > "$FACTS"; broken "facts with a word for the agents"
  rm "$FACTS"; broken "no facts at all"
  good "$i"; : > "$WORK/bwrap.broken"; broken "a bwrap that can't start"; rm "$WORK/bwrap.broken"
  verdict "and the same result once it can" PASS
done
if [[ -e "$WORK/model-called" ]]; then out=""; bad "no grader calls a model (R20)"; else ok; fi
finish

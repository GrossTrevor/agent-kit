#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# core-pipeline T4 (R1, R4, R6-R14, R16, R18-R21, R23, R24; capability-slots R32-R35): the five agent templates,
# agents/{planner,test-writer,implementer,reviewer,verifier}.md. They render under the three adapters every render
# test uses (the web mock, the workspace mock, and a copy of the web mock with E2E_FRAMEWORK set); their frontmatter
# starts with the rendered name and keeps model, tools, isolation and skills; the e2e text reads the repo's slot at run
# time and names the kit's default only on a {{?E2E_FRAMEWORK}} line; the planner's Needs attention and none wording,
# the test-writer's no-framework wording and the verifier's NEEDS ATTENTION item are there; the step-format and lead
# lines; the strings kit-status and Hawthorne read (R19, R20) are exact; paths come from keys (R21, R23); the change
# report follows RISK_REPORT_CMD (R24); the kit lines follow their keys; and the sources pass the word, path, D-18,
# slash-command and framework-name greps (R7, R8, capability-slots T8). Phrases are read from flattened text, as
# tests/test-steps-docs.sh does. Synthetic data only. Needs no git history, and never reads another kit's repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset KIT_ADAPTER WORKSPACE_MODE E2E_FRAMEWORK RISK_REPORT_CMD REVIEW_UNIT VERIFY_CMD TEST_STACK_HINTS \
  WORKTREE_DEPS_NOTE REVIEW_CHECKS

LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists (user-steps)"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"

AG=(planner test-writer implementer reviewer verifier)
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes
mkdir -p "$WORK/scratch" "$WORK/out" "$WORK/webe2e"
cd "$WORK/scratch" || exit 2

# Phrase checks read flattened text (newlines and runs of blanks as one space), because prose wraps mid-phrase.
flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
short() { local o=$out; out="${o:0:300}..."; bad "$1"; out=$o; }  # bad, showing only the start of a flattened text
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else short "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qiF -- "$2" <<<"$out"; then short "$1 (must not hold '$2', any case)"; else ok; fi; }
hasE() { if grep -qiE -- "$2" <<<"$out"; then ok; else short "$1 (wanted /$2/, any case)"; fi; }
lint_ok() {  # lint_ok <name> <file>: steps_lint (no --generated) passes, silently
  run steps_lint "$2"; code "$1: steps_lint exits 0" 0; eq "$1: steps_lint prints nothing" "$out" ""
}
# fm <file>: the frontmatter, between the first line's --- and the next ---
fm() { awk 'NR == 1 { if ($0 != "---") exit; next } $0 == "---" { exit } { print }' "$1"; }
# step_lists <file> <prefix>: writes each step list in <file> to <prefix>.<n>.md and prints how many it found
# (copied from tests/test-steps-docs.sh: from the --- before a "**Step 1 — " header to the --- after its last step)
step_lists() {
  LC_ALL=C S1="**Step 1 $D " awk -v pre="$2" '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
    function ticks(s,   n) { s = trim(s); n = 0; while (substr(s, n + 1, 1) == "`") n++; return n }
    { L[NR] = $0 }
    END {
      s1 = ENVIRON["S1"]; n = 0
      for (i = 1; i <= NR; i++) {
        if (index(trim(L[i]), s1) != 1) continue
        ind = substr(L[i], 1, index(L[i], "*") - 1)
        start = i
        for (j = i - 1; j >= 1; j--) { if (trim(L[j]) == "") continue; if (trim(L[j]) == "---") start = j; break }
        last = NR; m = 0
        for (j = i + 1; j <= NR; j++) {
          t = trim(L[j]); f = ticks(L[j])
          if (m) { if (f >= m && f == length(t)) m = 0; continue }
          if (f >= 3) { m = f; continue }
          if (L[j] ~ /^#+ /) { last = j - 1; break }
          if (t == "---") {
            for (k = j + 1; k <= NR && trim(L[k]) == ""; k++) ;
            if (k > NR || index(trim(L[k]), "**Step ") != 1) { last = j; break }
          }
        }
        n++; f = pre "." n ".md"
        for (j = start; j <= last; j++) {
          l = L[j]; if (ind != "" && index(l, ind) == 1) l = substr(l, length(ind) + 1)
          print l > f
        }
        close(f); i = last
      }
      print n
    }' "$1"
}
header_lines() { LC_ALL=C grep -cE '^[[:space:]]*\*\*Step ' "$1"; }  # every line that starts like a step header

missing=()
for t in "${AG[@]}"; do [[ -f "$CORE/agents/$t.md" ]] || missing+=("agents/$t.md"); done
if (( ${#missing[@]} )); then
  out="missing: ${missing[*]}"; bad "the five agent templates exist (R1)"; finish; exit 1
fi

# ---- The three adapters (R4) ---------------------------------------------------------------------------------------
cp -R "$CORE/tests/mocks/web/kit" "$WORK/webe2e/kit" || exit 2
printf '%s\n' 'E2E_FRAMEWORK=playwright' >> "$WORK/webe2e/kit/adapter.conf"
E2E="$WORK/webe2e/kit/adapter.conf"

# What this test reads from the mocks, so a changed mock fails here, by name, and not as a phrase further down.
pin() {  # pin <adapter> <key> <value>
  run env KIT_ADAPTER="$1" kit-info get "$2"
  eq "$(basename "$(dirname "$(dirname "$1")")") mock's $2 (what this test pins)" "$(paste -sd'|' <<<"$out")" "$3"
}
pin "$WEB" AGENT_PLANNER mw-planner;           pin "$WS" AGENT_PLANNER ws-planner
pin "$WEB" AGENT_TEST_WRITER mw-test-writer;   pin "$WS" AGENT_TEST_WRITER test-writer
pin "$WEB" AGENT_IMPLEMENTER mw-implementer;   pin "$WS" AGENT_IMPLEMENTER ws-implementer
pin "$WEB" AGENT_REVIEWER mw-reviewer;         pin "$WS" AGENT_REVIEWER reviewer
pin "$WEB" AGENT_VERIFIER mw-verifier;         pin "$WS" AGENT_VERIFIER verifier
pin "$WEB" SKILL_VERIFY verify;                pin "$WS" SKILL_VERIFY verify
pin "$WEB" SPECS_DIR docs/specs;               pin "$WS" SPECS_DIR specs
pin "$WEB" PROPOSALS_DIR docs/proposals;       pin "$WS" PROPOSALS_DIR docs/proposals
pin "$WEB" BRANCH_PREFIX ship/;                pin "$WS" BRANCH_PREFIX feature/
pin "$WEB" ENABLE_MARKER .kit/mock.conf;       pin "$WS" ENABLE_MARKER .wskit/kit.conf
pin "$WEB" VERIFY_CMD mock-verify;             pin "$WS" VERIFY_CMD ws-verify
pin "$WEB" VERIFY_FAST_MODE fast;              pin "$WS" VERIFY_FAST_MODE quick
pin "$WEB" VERIFY_FULL_MODE full;              pin "$WS" VERIFY_FULL_MODE release
pin "$WEB" RISK_REPORT_CMD 'mock-verify diff'; pin "$WS" RISK_REPORT_CMD ''
pin "$WEB" RISK_REPORT_FILE .agent/change-report.md
pin "$WEB" REVIEW_UNIT PR;                     pin "$WS" REVIEW_UNIT CR
pin "$WEB" REVIEW_PATHS '.agent/review/{branch}.md';     pin "$WS" REVIEW_PATHS '.agent/review/{branch}.md'
pin "$WEB" EVIDENCE_PATHS '.agent/evidence/{branch}.md'; pin "$WS" EVIDENCE_PATHS '.agent/evidence/{branch}.md'
HINTS='mocktest or mockunit; mockprop for properties'
DEPS="In a worktree, fast links the main checkout's mock_deps on first run (same lockfile)."
pin "$WEB" TEST_STACK_HINTS "$HINTS";          pin "$WS" TEST_STACK_HINTS ''
pin "$WEB" WORKTREE_DEPS_NOTE "$DEPS";         pin "$WS" WORKTREE_DEPS_NOTE ''
CHECKS=('authorization gaps (client and server side)' 'data loss in migrations' 'injection' 'secrets in output or logs'
  'cross-package breakage' 'races' 'tests that assert implementation details')
pin "$WEB" REVIEW_CHECKS "$(IFS='|'; printf '%s' "${CHECKS[*]}")|mock bundle leaks"
pin "$WS" REVIEW_CHECKS "$(IFS='|'; printf '%s' "${CHECKS[*]}")"
pin "$WEB" E2E_FRAMEWORK '';                   pin "$WS" E2E_FRAMEWORK bats
pin "$E2E" E2E_FRAMEWORK playwright

declare -A R=()
for a in web:"$WEB" ws:"$WS" webe2e:"$E2E"; do
  n=${a%%:*} f=${a#*:}
  for t in "${AG[@]}"; do
    run env KIT_ADAPTER="$f" kit-info render "$CORE/agents/$t.md"
    code "$n: kit-info render agents/$t.md exits 0 (R4)" 0
    [[ -n "$out" ]] && ok || bad "$n: the $t render isn't empty (R4)"
    hasnt "$n: no {{ is left in the $t render (R4)" '\{\{'
    R[$n,$t]="$WORK/out/$n-$t.md"
    env KIT_ADAPTER="$f" kit-info render "$CORE/agents/$t.md" "${R[$n,$t]}" 2>/dev/null
    [[ -s "${R[$n,$t]}" ]] || : > "${R[$n,$t]}"
  done
done
# Only the test-writer names the kit's default framework (the key table, capability-slots §7), so the other four
# render the same with E2E_FRAMEWORK set.
for t in planner implementer reviewer verifier; do
  out=$(diff "${R[web,$t]}" "${R[webe2e,$t]}" 2>&1); eq "webe2e: the $t render is the web mock's, byte for byte" "$out" ""
done

# ---- Frontmatter and names (R1, R6) --------------------------------------------------------------------------------
declare -A NAME=([web,planner]=mw-planner [web,test-writer]=mw-test-writer [web,implementer]=mw-implementer
  [web,reviewer]=mw-reviewer [web,verifier]=mw-verifier [ws,planner]=ws-planner [ws,test-writer]=test-writer
  [ws,implementer]=ws-implementer [ws,reviewer]=reviewer [ws,verifier]=verifier)
declare -A KEY=([planner]=AGENT_PLANNER [test-writer]=AGENT_TEST_WRITER [implementer]=AGENT_IMPLEMENTER
  [reviewer]=AGENT_REVIEWER [verifier]=AGENT_VERIFIER)
for t in "${AG[@]}"; do
  src="$CORE/agents/$t.md"
  eq "$t source: line 1 is ---" "$(sed -n 1p "$src")" "---"
  eq "$t source: line 2 is name: {{${KEY[$t]}}} (R1)" "$(sed -n 2p "$src")" "name: {{${KEY[$t]}}}"
  for n in web ws; do
    r=${R[$n,$t]}
    eq "$n: $t starts with ---" "$(sed -n 1p "$r")" "---"
    eq "$n: $t's second line is its rendered name (R6)" "$(sed -n 2p "$r")" "name: ${NAME[$n,$t]}"
    front=$(fm "$r")
    c=$(grep -cE '^description: .+' <<<"$front"); eq "$n: $t's frontmatter has one description: line" "$c" 1
    c=$(grep -cxF -- "---" "$r"); (( c >= 2 )) && ok || bad "$n: $t's frontmatter is closed by a second ---"
    case $t in
      implementer) want_model=sonnet ;;
      *) want_model=opus ;;
    esac
    c=$(grep -cxF "model: $want_model" <<<"$front"); eq "$n: $t keeps model: $want_model" "$c" 1
    case $t in
      planner|reviewer|verifier)
        c=$(grep -cxF 'tools: Read, Grep, Glob, Bash, Write' <<<"$front")
        eq "$n: $t keeps tools: Read, Grep, Glob, Bash, Write" "$c" 1
        c=$(grep -cE '^(isolation|skills):' <<<"$front"); eq "$n: $t has no isolation: or skills: line" "$c" 0 ;;
      *)
        c=$(grep -cxF 'isolation: worktree' <<<"$front"); eq "$n: $t keeps isolation: worktree" "$c" 1
        c=$(grep -cxF 'skills: [verify]' <<<"$front"); eq "$n: $t's skills: names the rendered SKILL_VERIFY" "$c" 1
        c=$(grep -cE '^tools:' <<<"$front"); eq "$n: $t has no tools: line, as its source kit has none" "$c" 0 ;;
    esac
  done
  case $t in
    test-writer|implementer)
      c=$(grep -cxF 'skills: [{{SKILL_VERIFY}}]' "$src"); eq "$t source: skills: [{{SKILL_VERIFY}}] (R1)" "$c" 1 ;;
  esac
done

# ---- Run-time e2e slot (R9, capability-slots R32) ------------------------------------------------------------------
for n in web ws; do
  for t in planner test-writer verifier; do
    out=$(flat < "${R[$n,$t]}")
    hasF "$n: $t reads the repo's e2e slot at run time (R9)" 'kit-info slots e2e'
    hasF "$n: $t says the slot wins over the kit's default (R9)" "wins over the kit's default"
    hasF "$n: $t names the slot's \`none\` state" '`none`'
  done
done

# ---- The kit's default framework (R10) -----------------------------------------------------------------------------
tw_default() { grep -F "This kit's default is" "$1"; }  # the {{?E2E_FRAMEWORK}} line, as rendered
out=$(tw_default "${R[webe2e,test-writer]}")
if grep -qw 'playwright' <<<"$out"; then ok; else bad "webe2e: the test-writer names playwright on the line with 'This kit's default is' (R10)"; fi
out=$(tw_default "${R[ws,test-writer]}")
if grep -qw 'bats' <<<"$out"; then ok; else bad "ws: the test-writer names bats on the line with 'This kit's default is' (R10)"; fi
out=$(cat "${R[web,test-writer]}")
if grep -qiwE '(playwright|mockwright|bats|hurl|maestro)' <<<"$out"; then
  short "web: the test-writer names no framework when the kit sets none (R10)"
else ok; fi
hasntF "web: no 'This kit's default is' line when E2E_FRAMEWORK is unset (R10)" "This kit's default is"
out=$(flat < "${R[web,test-writer]}")
hasF "web: the test-writer takes the kind of test from the slot's tests: line (R10)" '`tests:`'
# Every line of every source that names {{E2E_FRAMEWORK}} is a {{?E2E_FRAMEWORK}} line (capability-slots §7).
for t in "${AG[@]}"; do
  out=$(grep -nF '{{E2E_FRAMEWORK}}' "$CORE/agents/$t.md" | grep -vE '^[0-9]+:\{\{\?E2E_FRAMEWORK\}\}')
  eq "$t source: {{E2E_FRAMEWORK}} only on {{?E2E_FRAMEWORK}} lines" "$out" ""
done
c=$(grep -cE '^\{\{\?E2E_FRAMEWORK\}\}' "$CORE/agents/test-writer.md")
(( c >= 1 )) && ok || bad "test-writer source: a {{?E2E_FRAMEWORK}} line (the kit's default)"

# ---- The planner: Needs attention, none (R11, R12, capability-slots R33) -------------------------------------------
for n in web ws; do
  out=$(flat < "${R[$n,planner]}")
  hasF "$n: planner names the ## Needs attention heading (R11)" '## Needs attention'
  hasF "$n: planner names the ## Open questions heading (R11)" '## Open questions'
  hasF "$n: planner holds the literal 'e2e: no framework chosen' (R11)" 'e2e: no framework chosen'
  hasF "$n: planner files the repo's e2e decision from the slot's brief (R11)" 'kit-info slots brief e2e'
  hasF "$n: planner files it in the repo log (R11)" 'decision add repo'
  hasE "$n: planner quotes the slot's reason for none in plan.md (R12)" "quote (its|the slot's) reason in plan\.md"
done
out=$(flat < "${R[web,planner]}"); hasF "web: planner files decisions --by mw-planner" '--by mw-planner'
out=$(flat < "${R[ws,planner]}"); hasF "ws: planner files decisions --by ws-planner" '--by ws-planner'

# ---- The test-writer: no framework chosen (R13, capability-slots R34) ----------------------------------------------
for n in web ws webe2e; do
  out=$(flat < "${R[$n,test-writer]}")
  hasE "$n: test-writer says not to pick a framework (R13)" "(don't|do not|never) pick"
  hasF "$n: test-writer says to name the missing e2e test (R13)" 'name the missing e2e test'
  hasF "$n: test-writer covers no framework chosen (R13)" 'no framework'
done

# ---- The verifier: e2e (R14, capability-slots R35) -----------------------------------------------------------------
out=$(flat < "${R[web,verifier]}")
hasF "web: verifier runs mock-verify e2e (R14)" 'mock-verify e2e'
out=$(flat < "${R[ws,verifier]}")
hasF "ws: verifier runs ws-verify e2e (R14)" 'ws-verify e2e'
for n in web ws; do
  out=$(flat < "${R[$n,verifier]}")
  hasF "$n: verifier lists 'e2e: no framework chosen' (R14)" 'e2e: no framework chosen'
  # The same instruction says where it goes, so the two phrases sit close together (not just the first-line form).
  if grep -qE 'e2e: no framework chosen.{0,120}NEEDS ATTENTION|NEEDS ATTENTION.{0,120}e2e: no framework chosen' \
    <<<"$out"; then ok; else short "$n: verifier puts 'e2e: no framework chosen' among the NEEDS ATTENTION items (R14)"; fi
  hasE "$n: verifier quotes the slot's reason for none (R14)" "quot[a-z]* (its|the slot's) reason"
done

# ---- Copy-ready steps (R16, R18) -----------------------------------------------------------------------------------
for n in web ws; do
  r=${R[$n,verifier]}
  out=$(flat < "$r"); hasF "$n: verifier says CORE-RULES.md's step format (R16)" "CORE-RULES.md's step format"
  k=$(step_lists "$r" "$WORK/$n-verifier-steps"); in_lists=0
  for ((i = 1; i <= k; i++)); do
    lint_ok "$n: verifier step list $i (R16)" "$WORK/$n-verifier-steps.$i.md"
    in_lists=$((in_lists + $(steps_count "$WORK/$n-verifier-steps.$i.md")))
  done
  eq "$n: every step header in the verifier is in a list that passes steps_lint (R16)" "$(header_lines "$r")" "$in_lists"
  for t in test-writer implementer; do
    out=$(flat < "${R[$n,$t]}")
    hasF "$n: $t says the lead writes the steps (R18)" 'the lead writes the steps'
    eq "$n: $t holds no step list of its own; it lists commands for the lead (R18)" "$(header_lines "${R[$n,$t]}")" 0
  done
done

# ---- Strings other parts read, exact (R19, R20) --------------------------------------------------------------------
for n in web ws; do
  out=$(flat < "${R[$n,test-writer]}"); hasF "$n: test-writer's commit subject (R19)" 'test(<task-id>): <summary>'
  out=$(flat < "${R[$n,implementer]}"); hasF "$n: implementer's commit subject (R19)" 'feat(<task-id>): <summary>'
  out=$(flat < "${R[$n,planner]}")
  hasF "$n: planner names the ## Task index table (R20)" '## Task index'
  hasF "$n: planner's Task index columns, exact (R20)" '| id | size | deps | milestones | goal |'
  hasF "$n: planner's last step (R20)" 'kit-status set <slug> phase planned'
  out=$(flat < "${R[$n,reviewer]}")
  for w in '`approve`' '`fix-needed`' '`spec-question`' '`- [confirmed]`' '`- [dropped]`'; do
    hasF "$n: reviewer keeps $w exactly (R20)" "$w"
  done
  hasF "$n: reviewer keeps the Codex second opinion" 'codex review --base <base>'
  hasF "$n: reviewer never skips Codex silently" 'Codex second opinion: NOT RUN'
  out=$(flat < "${R[$n,verifier]}")
  for w in '`READY`' "\`READY $D NEEDS ATTENTION:" '`NOT READY:' 'kit-status set <slug> phase verified'; do
    hasF "$n: verifier keeps $w exactly (R20)" "$w"
  done
  hasF "$n: verifier links the evidence (R20, R23)" 'kit-status set <slug> link evidence .agent/evidence/{branch}.md'
  hasF "$n: verifier links the review (R20, R23)" 'kit-status set <slug> link review .agent/review/{branch}.md'
done

# ---- Paths from keys (R21, R23) -------------------------------------------------------------------------------------
for n in web ws; do
  case $n in web) bp='ship/' other='feature/' ;; *) bp='feature/' other='ship/' ;; esac
  for t in reviewer verifier; do
    out=$(flat < "${R[$n,$t]}")
    hasF "$n: $t renders the review path (R23)" '.agent/review/{branch}.md'
    hasE "$n: $t says what {branch} is: ${bp}<slug> (R21)" "\{branch\}\`? (is|stands for|means) \`?${bp}<slug>"
    hasntF "$n: $t names no ${other}<slug>" "${other}<slug>"
  done
  out=$(flat < "${R[$n,verifier]}")
  hasF "$n: verifier renders the evidence path (R23)" '.agent/evidence/{branch}.md'
  hasF "$n: verifier runs on the integration branch ${bp}<slug>" "${bp}<slug>"
  out=$(flat < "${R[$n,implementer]}")
  hasF "$n: implementer's proposals path (R21)" 'docs/proposals/<task-id>.md'
done
for t in planner test-writer; do
  out=$(flat < "${R[web,$t]}"); hasF "web: $t has docs/specs/<slug>/ (R21)" 'docs/specs/<slug>/'
  out=$(flat < "${R[ws,$t]}"); hasF "ws: $t has specs/<slug>/ (R21)" 'specs/<slug>/'
done
out=$(flat < "${R[web,test-writer]}"); hasF "web: test-writer's questions path" 'docs/specs/<slug>/questions-<task-id>.md'
out=$(flat < "${R[ws,test-writer]}"); hasF "ws: test-writer's questions path" 'specs/<slug>/questions-<task-id>.md'
out=$(flat < "${R[web,planner]}"); hasF "web: planner says the repo's SPECS_DIR in the marker wins" '.kit/mock.conf'
out=$(flat < "${R[ws,planner]}"); hasF "ws: planner says the repo's SPECS_DIR in the marker wins" '.wskit/kit.conf'
for t in "${AG[@]}"; do
  out=$(flat < "${R[ws,$t]}")
  hasntF "ws: $t has no docs/specs (SPECS_DIR is specs)" 'docs/specs'
  out=$(cat "${R[ws,$t]}")
  if grep -qwE 'PRs?' <<<"$out"; then short "ws: $t has no PR anywhere (REVIEW_UNIT is CR)"; else ok; fi
  for n in web ws; do
    out=$(cat "${R[$n,$t]}"); hasntF "$n: $t names agent-verify only as the kit's VERIFY_CMD" 'agent-verify'
  done
done
for t in reviewer verifier; do  # "before it becomes a {{REVIEW_UNIT}}", "before a {{REVIEW_UNIT}}"
  out=$(cat "${R[web,$t]}"); if grep -qw 'PR' <<<"$out"; then ok; else short "web: $t names the PR (REVIEW_UNIT)"; fi
  out=$(cat "${R[ws,$t]}"); if grep -qw 'CR' <<<"$out"; then ok; else short "ws: $t names the CR (REVIEW_UNIT)"; fi
done

# ---- Modes, by key ---------------------------------------------------------------------------------------------------
out=$(flat < "${R[web,implementer]}"); hasF "web: implementer runs mock-verify fast" 'mock-verify fast'
out=$(flat < "${R[ws,implementer]}"); hasF "ws: implementer runs ws-verify quick" 'ws-verify quick'
out=$(flat < "${R[web,verifier]}"); hasF "web: verifier runs mock-verify full" 'mock-verify full'
hasF "web: verifier runs mock-verify formal" 'mock-verify formal'
out=$(flat < "${R[ws,verifier]}"); hasF "ws: verifier runs ws-verify release" 'ws-verify release'
for t in planner reviewer; do
  out=$(flat < "${R[web,$t]}"); hasF "web: $t runs mock-verify paths" 'mock-verify paths'
  out=$(flat < "${R[ws,$t]}"); hasF "ws: $t runs ws-verify paths" 'ws-verify paths'
done
for t in "${AG[@]}"; do
  out=$(flat < "${R[ws,$t]}")
  hasntF "ws: $t has no fast mode (it's quick)" 'ws-verify fast'
  hasntF "ws: $t has no full mode (it's release)" 'ws-verify full'
done

# ---- The change report follows RISK_REPORT_CMD (R24) ---------------------------------------------------------------
for t in reviewer verifier; do
  out=$(flat < "${R[web,$t]}")
  hasF "web: $t runs mock-verify diff (R24)" 'mock-verify diff'
  hasF "web: $t reads the change report file (R21)" '.agent/change-report.md'
  hasntF "web: $t has a change report, so no 'no change report' line" 'This kit has no change report'
  out=$(flat < "${R[ws,$t]}")
  hasF "ws: $t says this kit has no change report (R24)" 'This kit has no change report'
  hasntF "ws: $t has no diff command (R24)" 'verify diff'
  hasntF "ws: $t reads no change report file (R24)" '.agent/change-report.md'
  src="$CORE/agents/$t.md"
  c=$(grep -cE '^\{\{\?RISK_REPORT_CMD\}\}' "$src"); (( c >= 1 )) && ok || bad "$t source: a {{?RISK_REPORT_CMD}} line"
  c=$(grep -cE '^\{\{!RISK_REPORT_CMD\}\}' "$src"); (( c >= 1 )) && ok || bad "$t source: a {{!RISK_REPORT_CMD}} line"
  out=$(grep -nE '\{\{RISK_REPORT_(CMD|FILE)\}\}' "$src" | grep -vE '^[0-9]+:\{\{\?RISK_REPORT_CMD\}\}')
  eq "$t source: {{RISK_REPORT_CMD}} and {{RISK_REPORT_FILE}} only on {{?RISK_REPORT_CMD}} lines" "$out" ""
done

# ---- Kit lines -------------------------------------------------------------------------------------------------------
out=$(flat < "${R[web,test-writer]}")
hasF "web: test-writer has 'In this kit that's usually'" "In this kit that's usually"
hasF "web: test-writer has the mock's TEST_STACK_HINTS" "$HINTS"
out=$(flat < "${R[ws,test-writer]}")
hasntF "ws: no stack hint line (TEST_STACK_HINTS is unset)" "In this kit that's usually"
out=$(flat < "${R[web,implementer]}"); hasF "web: implementer has the mock's WORKTREE_DEPS_NOTE" "$DEPS"
out=$(flat < "${R[ws,implementer]}"); hasntF "ws: no worktree deps note (WORKTREE_DEPS_NOTE is unset)" 'mock_deps'
look() { local IFS='|'; local s="${*}"; printf 'Look for: %s' "${s//|/, }"; }
out=$(flat < "${R[web,reviewer]}")
hasF "web: reviewer's Look for: is the seven defaults and the mock's item, in order" "$(look "${CHECKS[@]}" 'mock bundle leaks')"
out=$(flat < "${R[ws,reviewer]}")
hasF "ws: reviewer's Look for: is the seven defaults, in order" "$(look "${CHECKS[@]}")"
hasntF "ws: reviewer has no mock item" 'mock bundle leaks'
W="each \`owns\` path starts with its repo's directory"
out=$(flat < "${R[ws,planner]}"); hasF "ws: planner's workspace line" "$W"
out=$(flat < "${R[web,planner]}"); hasntF "web: no workspace line" "$W"
for pair in test-writer:TEST_STACK_HINTS implementer:WORKTREE_DEPS_NOTE planner:WORKSPACE; do
  t=${pair%%:*} k=${pair#*:}
  c=$(grep -cE "^\{\{\?$k\}\}" "$CORE/agents/$t.md"); (( c >= 1 )) && ok || bad "$t source: a {{?$k}} line"
  out=$(grep -nF "{{$k}}" "$CORE/agents/$t.md" | grep -vE "^[0-9]+:\{\{\?$k\}\}")
  eq "$t source: {{$k}} only on {{?$k}} lines" "$out" ""
done

# ---- The keys the sources name (R5's table, R21) -------------------------------------------------------------------
TABLE=(AGENT_PLANNER AGENT_TEST_WRITER AGENT_IMPLEMENTER AGENT_REVIEWER AGENT_VERIFIER SKILL_SPEC SKILL_SHIP SKILL_VERIFY
  SKILL_ONBOARD SKILL_STATUS KIT_NAME SPECS_DIR PROPOSALS_DIR BRANCH_PREFIX ENABLE_MARKER ENABLE_HINT VERIFY_CMD
  VERIFY_FAST_MODE VERIFY_FULL_MODE RISK_REPORT_CMD RISK_REPORT_FILE REVIEW_UNIT METRICS_FILE WORKSPACE REVIEW_PATH
  EVIDENCE_PATH TEST_STACK_HINTS WORKTREE_DEPS_NOTE REVIEW_CHECKS ONBOARD_STEPS_FILE TOOLS_CHECK_CMD E2E_FRAMEWORK
  CLIENT_EXPOSED_PREFIXES DENY_COMMANDS_FILE ALLOW_COMMANDS_FILE)
ADDED_050=(AGENT_IN_WORKTREE AGENT_IN_PLACE AGENT_BY_PLACE SPECS_UNTRACKED HANDOFF_TEMPLATE)  # core-pipeline-places D-2 A: 0.5.0's names, forward check only
ADDED_060=(PROJECT_NOTES_FILE NOTES_IN_AGENTS)  # core-enable-personal D-1 A: 0.6.0's names, forward check only
ADDED_080=(SECOND_OPINION_NAME SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD TASK_SIZE_NOTE)  # core-0-8-0-review (S4 check-in), core-0-8-0-lean (S5 check-in): 0.8.0's names, forward check only
declare -A NEED=(
  [planner]='AGENT_PLANNER SPECS_DIR ENABLE_MARKER VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE WORKSPACE'
  [test-writer]='AGENT_TEST_WRITER SKILL_VERIFY SPECS_DIR TEST_STACK_HINTS E2E_FRAMEWORK'
  [implementer]='AGENT_IMPLEMENTER SKILL_VERIFY SPECS_DIR PROPOSALS_DIR VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE WORKTREE_DEPS_NOTE'
  [reviewer]='AGENT_REVIEWER BRANCH_PREFIX VERIFY_CMD RISK_REPORT_CMD RISK_REPORT_FILE REVIEW_UNIT REVIEW_PATH REVIEW_CHECKS'
  [verifier]='AGENT_VERIFIER BRANCH_PREFIX VERIFY_CMD VERIFY_FULL_MODE RISK_REPORT_CMD RISK_REPORT_FILE REVIEW_UNIT REVIEW_PATH EVIDENCE_PATH')
for t in "${AG[@]}"; do
  got=$(grep -oE '\{\{[?!]?[A-Z][A-Z0-9_]*\}\}' "$CORE/agents/$t.md" | sed -E 's/^\{\{[?!]?//; s/\}\}$//' | LC_ALL=C sort -u)
  extra=$(LC_ALL=C comm -23 <(printf '%s\n' "$got") <(printf '%s\n' "${TABLE[@]}" "${ADDED_050[@]}" "${ADDED_060[@]}" "${ADDED_080[@]}" | LC_ALL=C sort -u))
  eq "$t source: every key it names is in design.md's template-key table (R5)" "$extra" ""
  # shellcheck disable=SC2086  # the list is words
  lack=$(LC_ALL=C comm -13 <(printf '%s\n' "$got") <(printf '%s\n' ${NEED[$t]} | LC_ALL=C sort -u))
  eq "$t source: names every key the table lists for it" "$lack" ""
done

# ---- The sources: words, paths, D-18 names, slash commands, framework names (R7, R8, capability-slots T8) -----------
# design.md, "Words a template must not hold": stack- and tool-specific words, whole words, any case.
WORDS=(playwright vitest jest pytest fast-check hypothesis node_modules 'package\.json' pnpm npm yarn tsconfig eslint
  ruff semgrep prisma drizzle supabase firebase nuxt astro svelte vite turbo docker chromium 'test:e2e' NEXT_PUBLIC_
  VITE_ REACT_APP_ EXPO_PUBLIC_ 'enable-repo\.sh' 'check-tools\.sh' 'verify\.env')
D18=(/web-spec /web-ship /web-onboard /web-verify /web-status web-planner web-test-writer web-implementer web-reviewer
  web-verifier)
for t in "${AG[@]}"; do
  src="$CORE/agents/$t.md"
  ere=$(IFS='|'; printf '%s' "${WORDS[*]}")
  out=$(grep -niwE -- "($ere)" "$src"); eq "$t source: no stack- or tool-specific word (R8)" "$out" ""
  # -w can't see a prefix that runs into a variable name (NEXT_PUBLIC_URL), so the prefixes get a plain grep too.
  out=$(grep -nE -- '(NEXT_PUBLIC|VITE|REACT_APP|EXPO_PUBLIC)_' "$src"); eq "$t source: no client-exposed prefix (R8)" "$out" ""
  out=$(grep -nE -- '(docs/specs|docs/proposals|\.kit/|\.agent/(review|evidence)/|change-report\.md)' "$src")
  eq "$t source: no path that must come from a key (R8, R21)" "$out" ""
  ere=$(IFS='|'; printf '%s' "${D18[*]}")
  out=$(grep -nE -- "($ere)" "$src"); eq "$t source: no pre-D-18 name (R7)" "$out" ""
  out=$(grep -nE -- '(^|[^A-Za-z0-9_{}.-])/(spec|ship|verify|onboard|status)\b' "$src")
  eq "$t source: no literal slash command for a renamed skill (R7)" "$out" ""
  out=$(grep -niwE -- '(playwright|hurl|bats|maestro)' "$src" | grep -vF '{{E2E_FRAMEWORK}}')
  eq "$t source: no framework name outside a {{E2E_FRAMEWORK}} line (capability-slots T8)" "$out" ""
done

finish

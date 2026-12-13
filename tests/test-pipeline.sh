#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# core-pipeline T7 (R4-R8 across all eleven templates; core-workflow S3a's exit criteria): the cross-template checks
# and the README. The eleven layout files exist and agents/ holds nothing else (design.md "Layout"). Every template
# renders under the three adapters every render test uses, with no {{ left (R4). The keys the sources name equal
# design.md's template-key table, both ways, and the table is pinned here (R5). Every rendered name: is the mock's
# value, or the D-18 default where the mock leaves the key unset (R6). The campaign's D-18 grep prints nothing over
# its directories and over agents/, and the literal-slash-command ERE prints nothing over agents, skills, templates
# and rules (R7). The word and path greps pass over the eleven sources (R8). README.md names agents/, the five skills
# and WORKFLOW-RULES.md, in its layout block and in one "What it holds" bullet. Synthetic data only. Needs no git
# history, and never reads another kit's repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset KIT_ADAPTER WORKSPACE_MODE E2E_FRAMEWORK RISK_REPORT_CMD VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE \
  SKILL_SPEC SKILL_SHIP SKILL_VERIFY SKILL_ONBOARD SKILL_STATUS AGENT_PLANNER AGENT_TEST_WRITER AGENT_IMPLEMENTER \
  AGENT_REVIEWER AGENT_VERIFIER ONBOARD_STEPS_FILE TOOLS_CHECK_CMD ENABLE_HINT ENABLE_MARKER

# ---- Layout (design.md "Layout") -----------------------------------------------------------------------------------
AGENTS=(planner test-writer implementer reviewer verifier)
SKILLS=(spec ship verify onboard formal-model)
SRC=()
for a in "${AGENTS[@]}"; do SRC+=("agents/$a.md"); done
for s in "${SKILLS[@]}"; do SRC+=("skills/$s/SKILL.md"); done
SRC+=(rules/WORKFLOW-RULES.md)
eq "the layout has eleven template files" "${#SRC[@]}" 11
missing=()
for f in "${SRC[@]}"; do [[ -f "$CORE/$f" ]] || missing+=("$f"); done
eq "the eleven layout files exist" "${missing[*]}" ""
if (( ${#missing[@]} )); then finish; exit 1; fi
others=$(cd "$CORE" && find agents -name '*.md' | LC_ALL=C sort)
want=$(for a in "${AGENTS[@]}"; do printf 'agents/%s.md\n' "$a"; done | LC_ALL=C sort)
eq "agents/ holds the five agent templates and no other .md" "$others" "$want"

mkdir -p "$WORK/scratch" "$WORK/out" "$WORK/webe2e"
cd "$WORK/scratch" || exit 2

# ---- The three adapters (R4) ---------------------------------------------------------------------------------------
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
cp -R "$CORE/tests/mocks/web/kit" "$WORK/webe2e/kit" || exit 2
printf '%s\n' 'E2E_FRAMEWORK=playwright' >> "$WORK/webe2e/kit/adapter.conf"
E2E="$WORK/webe2e/kit/adapter.conf"

# What this test reads from the mocks, so a changed mock fails here, by name, and not as a name check further down.
pin() {  # pin <label> <adapter> <key> <value>
  run env KIT_ADAPTER="$2" kit-info get "$3"
  eq "$1 mock's $3 (what this test pins)" "$(paste -sd'|' <<<"$out")" "$4"
}
pin web "$WEB" AGENT_PLANNER mw-planner;           pin ws "$WS" AGENT_PLANNER ws-planner
pin web "$WEB" AGENT_TEST_WRITER mw-test-writer;   pin ws "$WS" AGENT_TEST_WRITER test-writer
pin web "$WEB" AGENT_IMPLEMENTER mw-implementer;   pin ws "$WS" AGENT_IMPLEMENTER ws-implementer
pin web "$WEB" AGENT_REVIEWER mw-reviewer;         pin ws "$WS" AGENT_REVIEWER reviewer
pin web "$WEB" AGENT_VERIFIER mw-verifier;         pin ws "$WS" AGENT_VERIFIER verifier
pin web "$WEB" SKILL_SPEC mw-spec;                 pin ws "$WS" SKILL_SPEC spec
pin web "$WEB" SKILL_SHIP mw-ship;                 pin ws "$WS" SKILL_SHIP ws-ship
pin web "$WEB" SKILL_VERIFY verify;                pin ws "$WS" SKILL_VERIFY verify
pin web "$WEB" SKILL_ONBOARD onboard;              pin ws "$WS" SKILL_ONBOARD onboard
pin webe2e "$E2E" AGENT_PLANNER mw-planner;        pin webe2e "$E2E" E2E_FRAMEWORK playwright

declare -A R=()
for ad in web:"$WEB" ws:"$WS" webe2e:"$E2E"; do
  n=${ad%%:*} f=${ad#*:}
  for t in "${SRC[@]}"; do
    R[$n,$t]="$WORK/out/$n-${t//\//_}"
    # The render (stdout) goes to its file, for the name checks; stderr is shown when a check fails.
    env KIT_ADAPTER="$f" kit-info render "$CORE/$t" > "${R[$n,$t]}" 2> "$WORK/out/err"; rc=$?
    out=$(cat "$WORK/out/err")
    code "$n: kit-info render $t exits 0 (R4)" 0
    [[ -s "${R[$n,$t]}" ]] && ok || bad "$n: the $t render isn't empty (R4)"
    if grep -qF '{{' "${R[$n,$t]}"; then
      out=$(grep -nF '{{' "${R[$n,$t]}"); bad "$n: no {{ is left in the $t render (R4: no unknown {{KEY}})"
    else ok; fi
  done
done

# ---- The keys the sources name, both ways (R5) ---------------------------------------------------------------------
# design.md's template-key table, pinned: 35 rows (design.md lines 64-98), AGENT_PLANNER to ALLOW_COMMANDS_FILE.
TABLE=(AGENT_PLANNER AGENT_TEST_WRITER AGENT_IMPLEMENTER AGENT_REVIEWER AGENT_VERIFIER SKILL_SPEC SKILL_SHIP SKILL_VERIFY
  SKILL_ONBOARD SKILL_STATUS KIT_NAME SPECS_DIR PROPOSALS_DIR BRANCH_PREFIX ENABLE_MARKER ENABLE_HINT VERIFY_CMD
  VERIFY_FAST_MODE VERIFY_FULL_MODE RISK_REPORT_CMD RISK_REPORT_FILE REVIEW_UNIT METRICS_FILE WORKSPACE REVIEW_PATH
  EVIDENCE_PATH TEST_STACK_HINTS WORKTREE_DEPS_NOTE REVIEW_CHECKS ONBOARD_STEPS_FILE TOOLS_CHECK_CMD E2E_FRAMEWORK
  CLIENT_EXPOSED_PREFIXES DENY_COMMANDS_FILE ALLOW_COMMANDS_FILE)
ADDED_050=(AGENT_IN_WORKTREE AGENT_IN_PLACE AGENT_BY_PLACE SPECS_UNTRACKED HANDOFF_TEMPLATE)  # core-pipeline-places D-2 A: 0.5.0's names, forward check only
ADDED_060=(PROJECT_NOTES_FILE NOTES_IN_AGENTS)  # core-enable-personal D-1 A: 0.6.0's names, forward check only
ADDED_080=(SECOND_OPINION_NAME SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD TASK_SIZE_NOTE)  # core-0-8-0-review (S4 check-in), core-0-8-0-lean (S5 check-in): 0.8.0's names, forward check only
eq "the pinned template-key table has design.md's 35 rows" "${#TABLE[@]}" 35
table=$(printf '%s\n' "${TABLE[@]}" | LC_ALL=C sort -u)
eq "the pinned table has no key twice" "$(grep -c . <<<"$table")" 35
got=$(cd "$CORE" && grep -ohE '\{\{[?!]?[A-Z][A-Z0-9_]*\}\}' "${SRC[@]}" | sed -E 's/^\{\{[?!]?//; s/\}\}$//' | LC_ALL=C sort -u)
extra=$(LC_ALL=C comm -23 <(printf '%s\n' "$got") <(printf '%s\n' "$table" "${ADDED_050[@]}" "${ADDED_060[@]}" "${ADDED_080[@]}" | LC_ALL=C sort -u))
eq "every key the eleven sources name is in design.md's table (R5)" "$extra" ""
unused=$(LC_ALL=C comm -13 <(printf '%s\n' "$got") <(printf '%s\n' "$table"))
eq "every key in design.md's table is named by one of the eleven sources (R5)" "$unused" ""
# Anything else that looks like a placeholder would slip past the list above, so none may exist.
odd=$(cd "$CORE" && grep -nE '\{\{' "${SRC[@]}" | sed -E 's/\{\{[?!]?[A-Z][A-Z0-9_]*\}\}//g' | grep -F '{{')
eq "the sources hold no {{ other than {{KEY}}, {{?KEY}} and {{!KEY}} (R5)" "$odd" ""

# ---- Rendered names (R6) -------------------------------------------------------------------------------------------
declare -A SRCNAME=([agents/planner.md]='{{AGENT_PLANNER}}' [agents/test-writer.md]='{{AGENT_TEST_WRITER}}'
  [agents/implementer.md]='{{AGENT_IMPLEMENTER}}' [agents/reviewer.md]='{{AGENT_REVIEWER}}'
  [agents/verifier.md]='{{AGENT_VERIFIER}}' [skills/spec/SKILL.md]='{{SKILL_SPEC}}' [skills/ship/SKILL.md]='{{SKILL_SHIP}}'
  [skills/verify/SKILL.md]='{{SKILL_VERIFY}}' [skills/onboard/SKILL.md]='{{SKILL_ONBOARD}}'
  [skills/formal-model/SKILL.md]='formal-model')
declare -A NAME=(
  [web,agents/planner.md]=mw-planner [web,agents/test-writer.md]=mw-test-writer
  [web,agents/implementer.md]=mw-implementer [web,agents/reviewer.md]=mw-reviewer [web,agents/verifier.md]=mw-verifier
  [web,skills/spec/SKILL.md]=mw-spec [web,skills/ship/SKILL.md]=mw-ship [web,skills/verify/SKILL.md]=verify
  [web,skills/onboard/SKILL.md]=onboard [web,skills/formal-model/SKILL.md]=formal-model
  [ws,agents/planner.md]=ws-planner [ws,agents/test-writer.md]=test-writer
  [ws,agents/implementer.md]=ws-implementer [ws,agents/reviewer.md]=reviewer [ws,agents/verifier.md]=verifier
  [ws,skills/spec/SKILL.md]=spec [ws,skills/ship/SKILL.md]=ws-ship [ws,skills/verify/SKILL.md]=verify
  [ws,skills/onboard/SKILL.md]=onboard [ws,skills/formal-model/SKILL.md]=formal-model)
VERIFY_NAME=verify   # SKILL_VERIFY in every adapter here (pinned above)
for t in "${SRC[@]}"; do
  [[ $t == rules/* ]] && continue   # a rules file, with no name:
  eq "$t source: line 1 is ---" "$(sed -n 1p "$CORE/$t")" "---"
  eq "$t source: line 2 is name: ${SRCNAME[$t]} (R1, R2)" "$(sed -n 2p "$CORE/$t")" "name: ${SRCNAME[$t]}"
  for n in web ws webe2e; do
    k=$n; [[ $n == webe2e ]] && k=web   # the webe2e copy changes only E2E_FRAMEWORK
    r=${R[$n,$t]}
    eq "$n: $t renders with ---" "$(sed -n 1p "$r")" "---"
    eq "$n: $t's rendered name: is the kit's value (R6)" "$(sed -n 2p "$r")" "name: ${NAME[$k,$t]}"
    c=$(awk 'NR == 1 { next } $0 == "---" { exit } /^name:/ { n++ } END { print n + 0 }' "$r")
    eq "$n: $t's frontmatter has one name: line" "$c" 1
    sk=$(awk 'NR == 1 { next } $0 == "---" { exit } /^skills:/ { print }' "$r")
    if [[ -n "$sk" ]]; then eq "$n: $t's skills: names the rendered SKILL_VERIFY (R1)" "$sk" "skills: [$VERIFY_NAME]"; fi
  done
done

# ---- D-18 names and literal slash commands (R7) --------------------------------------------------------------------
# The campaign's definition-of-done grep (core-workflow S3a), exactly. grep exits 1 when it matches nothing and 2
# when it can't read a directory, so the exit code is checked too.
d18() { out=$(cd "$CORE" && grep -rnE '/web-(spec|ship|onboard|verify|status)\b|web-(planner|test-writer|implementer|reviewer|verifier)\b' "$@" 2>&1); rc=$?; }
d18 bin lib hooks skills templates rules
eq "the campaign's D-18 grep over bin lib hooks skills templates rules prints nothing (R7, S3a)" "$out" ""
code "the campaign's D-18 grep over bin lib hooks skills templates rules finds no match and reads every directory" 1
d18 agents
eq "the D-18 grep over agents prints nothing (R7)" "$out" ""
code "the D-18 grep over agents finds no match and reads the directory" 1
# A slash command for a renamed skill must come through its key. This also covers the core's existing skills under
# skills/ and templates/ (checked on the branch before pinning: they hold none).
out=$(cd "$CORE" && grep -rnE '(^|[^A-Za-z0-9_{}.-])/(spec|ship|verify|onboard|status)\b' agents skills templates rules 2>&1); rc=$?
eq "the literal-slash-command grep over agents skills templates rules prints nothing (R7)" "$out" ""
code "the literal-slash-command grep finds no match and reads every directory" 1

# ---- Words and paths a template must not hold (R8) -----------------------------------------------------------------
# design.md, "Words a template must not hold": stack- and tool-specific words, whole words, any case.
WORDS=(playwright vitest jest pytest fast-check hypothesis node_modules 'package\.json' pnpm npm yarn tsconfig eslint
  ruff semgrep prisma drizzle supabase firebase nuxt astro svelte vite turbo docker chromium 'test:e2e' NEXT_PUBLIC_
  VITE_ REACT_APP_ EXPO_PUBLIC_ 'enable-repo\.sh' 'check-tools\.sh' 'verify\.env')
ere=$(IFS='|'; printf '%s' "${WORDS[*]}")
for t in "${SRC[@]}"; do
  out=$(grep -niwE -- "($ere)" "$CORE/$t"); eq "$t source: no stack- or tool-specific word (R8)" "$out" ""
  # -w can't see a prefix that runs into a variable name (NEXT_PUBLIC_URL), so the prefixes get a plain grep too.
  out=$(grep -nE -- '(NEXT_PUBLIC|VITE|REACT_APP|EXPO_PUBLIC)_' "$CORE/$t"); eq "$t source: no client-exposed prefix (R8)" "$out" ""
  out=$(grep -nE -- '(docs/specs|docs/proposals|\.kit/|\.agent/(review|evidence)/|change-report\.md)' "$CORE/$t")
  eq "$t source: no path that must come from a key (R8)" "$out" ""
done

# ---- README.md: agents/, the five skills, WORKFLOW-RULES.md (T7) ---------------------------------------------------
README="$CORE/README.md"
# The layout block: the fenced block after "## Layout".
layout=$(awk '/^## Layout/ { s = 1; next } s && /^```/ { if (f) exit; f = 1; next } f { print }' "$README")
[[ -n "$layout" ]] && ok || bad "README.md has a fenced layout block under ## Layout"
out=$layout
has "README layout: an agents/ line" '^agents/[[:space:]]'
# The skills/ entry: its line and the indented lines that continue it.
skl=$(awk '/^skills\// { s = 1; print; next } s && /^[[:space:]]/ { print; next } s { exit }' <<<"$layout")
out=$skl
for s in "${SKILLS[@]}"; do has "README layout: the skills/ entry names $s/" "(^|[^A-Za-z0-9_-])$s/"; done
for s in hawthorne moab decide status; do has "README layout: the skills/ entry still names $s/" "(^|[^A-Za-z0-9_-])$s/"; done
rl=$(awk '/^rules\// { s = 1; print; next } s && /^[[:space:]]/ { print; next } s { exit }' <<<"$layout")
out=$rl
has "README layout: the rules/ entry names WORKFLOW-RULES.md" 'WORKFLOW-RULES\.md'
has "README layout: the rules/ entry still names CORE-RULES.md" 'CORE-RULES\.md'
# "What it holds": one bullet names agents/, the five skills and WORKFLOW-RULES.md.
bullets=$(awk '/^What it holds:/ { s = 1; next } s && /^## / { exit }
  s && /^- / { if (b != "") print b; b = $0; next } s && /^[[:space:]]+[^[:space:]]/ && b != "" { sub(/^[[:space:]]+/, " "); b = b $0; next }
  END { if (b != "") print b }' "$README")
[[ -n "$bullets" ]] && ok || bad "README.md has a What it holds: list"
one=$(grep -F 'agents/' <<<"$bullets" | grep -F 'WORKFLOW-RULES.md')
for s in "${SKILLS[@]}"; do one=$(grep -E "(^|[^A-Za-z0-9_-])$s([^A-Za-z0-9_-]|$)" <<<"$one"); done
c=$(grep -c . <<<"$one")
out=$bullets
(( c >= 1 )) && ok || bad "README What it holds: one bullet names agents/, spec, ship, verify, onboard, formal-model and WORKFLOW-RULES.md"

finish

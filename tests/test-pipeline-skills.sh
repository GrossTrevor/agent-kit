#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# core-pipeline T5 (R2, R4, R6-R9, R16, R20, R21, R24): the spec, verify and formal-model skills,
# skills/{spec,verify,formal-model}/SKILL.md. They render under the three adapters every render test uses (the web
# mock, the workspace mock, and a copy of the web mock with E2E_FRAMEWORK set); their frontmatter starts with the
# rendered name (formal-model keeps its literal one) and their headings follow it; the spec skill takes its path from
# SPECS_DIR, names CORE-RULES.md's step format, keeps the Milestones table and the task lines kit-status reads, and
# says "some editors do"; the verify skill's mode table follows the mode keys, its change report follows
# RISK_REPORT_CMD (R24), it reads the e2e slot at run time (R9), names the verifier by key and points to CORE-RULES.md
# for what never to loosen; formal-model runs the kit's verify command; and the sources pass the word, path, D-18 and
# slash-command greps (R7, R8). Phrases are read from flattened text, as tests/test-steps-docs.sh does. Synthetic
# data only. Needs no git history, and never reads another kit's repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset KIT_ADAPTER WORKSPACE_MODE E2E_FRAMEWORK RISK_REPORT_CMD RISK_REPORT_FILE VERIFY_CMD VERIFY_FAST_MODE \
  VERIFY_FULL_MODE SKILL_SPEC SKILL_VERIFY AGENT_VERIFIER

LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists (user-steps)"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"

SK=(spec verify formal-model)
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
# title <file>: the first non-blank line after the frontmatter
title() { awk 'NR == 1 && $0 == "---" { infm = 1; next } infm { if ($0 == "---") infm = 0; next } NF { print; exit }' "$1"; }
# cells <file>: the first cell of every table row, backticks dropped and blanks trimmed
cells() {
  awk -F'|' 'index($0, "|") == 1 { c = $2; gsub(/`/, "", c); sub(/^[ \t]+/, "", c); sub(/[ \t]+$/, "", c); print c }' "$1"
}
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
for s in "${SK[@]}"; do [[ -f "$CORE/skills/$s/SKILL.md" ]] || missing+=("skills/$s/SKILL.md"); done
if (( ${#missing[@]} )); then
  out="missing: ${missing[*]}"; bad "the spec, verify and formal-model skill templates exist (R2)"; finish; exit 1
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
pin "$WEB" SKILL_SPEC mw-spec;                 pin "$WS" SKILL_SPEC spec
pin "$WEB" SKILL_VERIFY verify;                pin "$WS" SKILL_VERIFY verify
pin "$WEB" AGENT_VERIFIER mw-verifier;         pin "$WS" AGENT_VERIFIER verifier
pin "$WEB" SPECS_DIR docs/specs;               pin "$WS" SPECS_DIR specs
pin "$WEB" VERIFY_CMD mock-verify;             pin "$WS" VERIFY_CMD ws-verify
pin "$WEB" VERIFY_FAST_MODE fast;              pin "$WS" VERIFY_FAST_MODE quick
pin "$WEB" VERIFY_FULL_MODE full;              pin "$WS" VERIFY_FULL_MODE release
pin "$WEB" RISK_REPORT_CMD 'mock-verify diff'; pin "$WS" RISK_REPORT_CMD ''
pin "$WEB" RISK_REPORT_FILE .agent/change-report.md
pin "$WEB" E2E_FRAMEWORK '';                   pin "$WS" E2E_FRAMEWORK bats
pin "$E2E" E2E_FRAMEWORK playwright

declare -A R=()
for a in web:"$WEB" ws:"$WS" webe2e:"$E2E"; do
  n=${a%%:*} f=${a#*:}
  for s in "${SK[@]}"; do
    run env KIT_ADAPTER="$f" kit-info render "$CORE/skills/$s/SKILL.md"
    code "$n: kit-info render skills/$s/SKILL.md exits 0 (R4)" 0
    [[ -n "$out" ]] && ok || bad "$n: the $s render isn't empty (R4)"
    hasnt "$n: no {{ is left in the $s render (R4)" '\{\{'
    R[$n,$s]="$WORK/out/$n-$s.md"
    env KIT_ADAPTER="$f" kit-info render "$CORE/skills/$s/SKILL.md" "${R[$n,$s]}" 2>/dev/null
    [[ -s "${R[$n,$s]}" ]] || : > "${R[$n,$s]}"
  done
done
# None of the three names the kit's default framework (the key table: only the test-writer does), so they render the
# same with E2E_FRAMEWORK set.
for s in "${SK[@]}"; do
  out=$(diff "${R[web,$s]}" "${R[webe2e,$s]}" 2>&1); eq "webe2e: the $s render is the web mock's, byte for byte" "$out" ""
done

# ---- Frontmatter, names and headings (R2, R6) ----------------------------------------------------------------------
declare -A NAME=([web,spec]=mw-spec [web,verify]=verify [web,formal-model]=formal-model
  [ws,spec]=spec [ws,verify]=verify [ws,formal-model]=formal-model)
declare -A SRCNAME=([spec]='{{SKILL_SPEC}}' [verify]='{{SKILL_VERIFY}}' [formal-model]='formal-model')
for s in "${SK[@]}"; do
  src="$CORE/skills/$s/SKILL.md"
  eq "$s source: line 1 is ---" "$(sed -n 1p "$src")" "---"
  eq "$s source: line 2 is name: ${SRCNAME[$s]} (R2)" "$(sed -n 2p "$src")" "name: ${SRCNAME[$s]}"
  for n in web ws; do
    r=${R[$n,$s]}
    eq "$n: $s starts with ---" "$(sed -n 1p "$r")" "---"
    eq "$n: $s's second line is its rendered name (R6)" "$(sed -n 2p "$r")" "name: ${NAME[$n,$s]}"
    front=$(fm "$r")
    c=$(grep -cE '^description: .+' <<<"$front"); eq "$n: $s's frontmatter has one description: line" "$c" 1
    c=$(grep -cxF -- "---" "$r"); (( c >= 2 )) && ok || bad "$n: $s's frontmatter is closed by a second ---"
  done
done
eq "web: spec's heading (R6)" "$(title "${R[web,spec]}")" '# /mw-spec <feature or bug>'
eq "ws: spec's heading (R6)" "$(title "${R[ws,spec]}")" '# /spec <feature or bug>'
for n in web ws; do
  eq "$n: formal-model's heading keeps its literal name (R2)" "$(title "${R[$n,formal-model]}")" '# /formal-model <area>'
  t=$(title "${R[$n,verify]}")
  [[ "$t" == '# '* ]] && ok || { out="got: $t"; bad "$n: verify's first line after the frontmatter is a # heading"; }
  case $t in
    '# /'*) [[ "$t" == '# /verify'* ]] && ok || { out="got: $t"; bad "$n: a slash heading in verify names the rendered SKILL_VERIFY"; } ;;
  esac
done
for n in web ws; do
  for s in spec verify; do
    out=$(flat < "${R[$n,$s]}"); hasntF "$n: $s says kit-enabled repo, not a web repo" 'kit-enabled web repo'
  done
done

# ---- The spec skill (R16, R20, R21) ----------------------------------------------------------------------------------
out=$(flat < "${R[web,spec]}"); hasF "web: spec produces docs/specs/<slug>/ (R21)" 'docs/specs/<slug>/'
out=$(flat < "${R[ws,spec]}");  hasF "ws: spec produces specs/<slug>/ (R21)" 'specs/<slug>/'
hasntF "ws: spec has no docs/specs (SPECS_DIR is specs)" 'docs/specs'
for n in web ws; do
  r=${R[$n,spec]}
  out=$(flat < "$r")
  hasF "$n: spec says the repo's own SPECS_DIR wins (R21)" 'SPECS_DIR'
  hasF "$n: spec says CORE-RULES.md's step format for production actions (R16)" "CORE-RULES.md's step format"
  hasF "$n: spec keeps the ## Milestones heading (R20)" '## Milestones'
  hasF "$n: spec keeps the Milestones table's columns, which kit-status reads (R20)" '| id | milestone | target |'
  hasF "$n: spec keeps the task lines' form (R20)" '- [ ] T1:'
  hasF "$n: spec says a box can be ticked outside the pipeline, as some editors do" 'some editors do'
  hasntF "$n: spec names no editor product" 'Kiro'
  hasF "$n: spec keeps /formal-model, which isn't renamed" '/formal-model'
  hasF "$n: spec starts tracking with kit-status init" 'kit-status init <slug>'
  hasF "$n: spec syncs the status file" 'kit-status sync <slug>'
  hasF "$n: spec records the approval" 'kit-status set <slug> phase approved'
  c=$(grep -cE '^[[:space:]]*- \[ \] T1:' "$r"); (( c >= 1 )) || c=$(grep -cF '`- [ ] T1:' "$r")
  (( c >= 1 )) && ok || { out=$(grep -nF 'T1:' "$r"); bad "$n: spec shows a task line starting '- [ ] T1:' (R20)"; }
  k=$(step_lists "$r" "$WORK/$n-spec-steps"); in_lists=0
  for ((i = 1; i <= k; i++)); do
    lint_ok "$n: spec step list $i (R16)" "$WORK/$n-spec-steps.$i.md"
    in_lists=$((in_lists + $(steps_count "$WORK/$n-spec-steps.$i.md")))
  done
  eq "$n: every step header in the spec skill is in a list that passes steps_lint (R16)" "$(header_lines "$r")" "$in_lists"
done

# ---- The verify skill (R9, R24) ---------------------------------------------------------------------------------------
# The mode table's first cells, with the kit's verify command taken off the front where a row names it.
modes() { cells "$1" | sed -E "s/^$2 //"; }
declare -A VC=([web]=mock-verify [ws]=ws-verify) FM=([web]=fast [ws]=quick) FL=([web]=full [ws]=release)
for n in web ws; do
  r=${R[$n,verify]}
  m=$(modes "$r" "${VC[$n]}")
  for w in "${FM[$n]}" "${FL[$n]}" 'e2e [filter]' 'paths'; do
    if grep -qxF -- "$w" <<<"$m"; then ok; else out=$m; bad "$n: verify's mode table has a \`$w\` row"; fi
  done
  out=$(flat < "$r")
  hasF "$n: verify keeps the --all form of the fast mode" "${FM[$n]} --all"
  hasF "$n: verify keeps audit [--accept]" 'audit [--accept]'
  hasF "$n: verify names the formal mode" 'formal'
  hasF "$n: verify reads the repo's e2e slot at run time (R9)" 'kit-info slots e2e'
  hasF "$n: verify says the slot wins over the kit's default (R9)" "wins over the kit's default"
  hasF "$n: verify keeps core-verify's log path" '.agent/logs/<mode>-NN-<step>.log'
  hasF "$n: verify keeps core-verify's no-unit-tests warning" '<pkg> has no unit tests'
  hasF "$n: verify keeps core-verify's no-test-results message" 'Test commands ran but printed no test results'
  hasF "$n: verify keeps REQUIRE_TESTS" 'REQUIRE_TESTS'
  hasF "$n: verify keeps TEST_EVIDENCE_REGEX" 'TEST_EVIDENCE_REGEX'
  hasF "$n: verify keeps the verifier's phase step" 'kit-status set <slug> phase verified'
  hasE "$n: verify points to CORE-RULES.md for what never to skip or loosen" \
    'loosen.{0,200}CORE-RULES\.md|CORE-RULES\.md.{0,200}loosen'
  out=$(cat "$r")
  if grep -qiw 'eslint' <<<"$out"; then short "$n: verify holds no eslint (the list lives in CORE-RULES.md)"; else ok; fi
  # Neither mock's fast or full mode is the other's.
  for w in "${FM[ws]}" "${FL[ws]}" "${FM[web]}" "${FL[web]}"; do
    [[ "$w" == "${FM[$n]}" || "$w" == "${FL[$n]}" ]] && continue
    if grep -qxF -- "$w" <<<"$m"; then out=$m; bad "$n: verify's mode table has no \`$w\` row (not this kit's mode)"; else ok; fi
  done
done
out=$(flat < "${R[web,verify]}"); hasF "web: verify names the verifier by its rendered AGENT_VERIFIER" 'mw-verifier'
out=$(cat "${R[ws,verify]}")
if grep -qw 'verifier' <<<"$out"; then ok; else short "ws: verify names the verifier by its rendered AGENT_VERIFIER"; fi
hasntF "ws: verify names no other kit's verifier" 'mw-verifier'
# The change report follows RISK_REPORT_CMD (R24).
m=$(modes "${R[web,verify]}" mock-verify)
if grep -qxF 'diff' <<<"$m"; then ok; else out=$m; bad "web: verify's mode table has the diff row (R24)"; fi
out=$(flat < "${R[web,verify]}")
hasF "web: verify's change report goes to RISK_REPORT_FILE (R21, R24)" '.agent/change-report.md'
hasntF "web: verify has a change report, so no 'no change report' line" 'This kit has no change report'
c=$(grep -cE '^## Change report' "${R[web,verify]}"); (( c >= 1 )) && ok || bad "web: verify keeps the ## Change report section"
m=$(modes "${R[ws,verify]}" ws-verify)
if grep -qE '^diff( |$)' <<<"$m"; then out=$m; bad "ws: verify's mode table has no diff row (R24)"; else ok; fi
out=$(flat < "${R[ws,verify]}")
hasF "ws: verify says this kit has no change report (R24)" 'This kit has no change report'
hasntF "ws: verify has no diff command (R24)" 'verify diff'
hasntF "ws: verify reads no change report file (R24)" '.agent/change-report.md'
c=$(grep -cE '^## Change report' "${R[ws,verify]}"); eq "ws: verify drops the ## Change report section (R24)" "$c" 0
src="$CORE/skills/verify/SKILL.md"
c=$(grep -cE '^\{\{\?RISK_REPORT_CMD\}\}' "$src"); (( c >= 1 )) && ok || bad "verify source: a {{?RISK_REPORT_CMD}} line"
c=$(grep -cE '^\{\{!RISK_REPORT_CMD\}\}' "$src"); (( c >= 1 )) && ok || bad "verify source: a {{!RISK_REPORT_CMD}} line"
out=$(grep -nE '\{\{RISK_REPORT_(CMD|FILE)\}\}' "$src" | grep -vE '^[0-9]+:\{\{\?RISK_REPORT_CMD\}\}')
eq "verify source: {{RISK_REPORT_CMD}} and {{RISK_REPORT_FILE}} only on {{?RISK_REPORT_CMD}} lines" "$out" ""

# ---- The formal-model skill ------------------------------------------------------------------------------------------
out=$(flat < "${R[web,formal-model]}"); hasF "web: formal-model runs mock-verify formal <area>" 'mock-verify formal <area>'
out=$(flat < "${R[ws,formal-model]}");  hasF "ws: formal-model runs ws-verify formal <area>" 'ws-verify formal <area>'
for n in web ws; do
  out=$(flat < "${R[$n,formal-model]}")
  hasF "$n: formal-model models part of a system" 'of a system'
  hasntF "$n: formal-model isn't about a web app" 'of a web app'
  hasF "$n: formal-model keeps core-verify's models directory" 'formal/<area>/'
done

# ---- Every render: the verify command by key ---------------------------------------------------------------------------
for s in "${SK[@]}"; do
  for n in web ws; do
    out=$(cat "${R[$n,$s]}"); hasntF "$n: $s names agent-verify only as the kit's VERIFY_CMD" 'agent-verify'
  done
  out=$(flat < "${R[ws,$s]}")
  hasntF "ws: $s has no fast mode (it's quick)" 'ws-verify fast'
  hasntF "ws: $s has no full mode (it's release)" 'ws-verify full'
done

# ---- The keys the sources name (R5's table) --------------------------------------------------------------------------
TABLE=(AGENT_PLANNER AGENT_TEST_WRITER AGENT_IMPLEMENTER AGENT_REVIEWER AGENT_VERIFIER SKILL_SPEC SKILL_SHIP SKILL_VERIFY
  SKILL_ONBOARD SKILL_STATUS KIT_NAME SPECS_DIR PROPOSALS_DIR BRANCH_PREFIX ENABLE_MARKER ENABLE_HINT VERIFY_CMD
  VERIFY_FAST_MODE VERIFY_FULL_MODE RISK_REPORT_CMD RISK_REPORT_FILE REVIEW_UNIT METRICS_FILE WORKSPACE REVIEW_PATH
  EVIDENCE_PATH TEST_STACK_HINTS WORKTREE_DEPS_NOTE REVIEW_CHECKS ONBOARD_STEPS_FILE TOOLS_CHECK_CMD E2E_FRAMEWORK
  CLIENT_EXPOSED_PREFIXES DENY_COMMANDS_FILE ALLOW_COMMANDS_FILE)
ADDED_060=(PROJECT_NOTES_FILE NOTES_IN_AGENTS)  # core-enable-personal (T8's brief): 0.6.0's names, forward check only
ADDED_080=(SECOND_OPINION_NAME SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD)  # core-0-8-0-review (S4 check-in): 0.8.0's names, forward check only
declare -A NEED=(
  [spec]='SKILL_SPEC SPECS_DIR'
  [verify]='SKILL_VERIFY AGENT_VERIFIER VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE RISK_REPORT_CMD RISK_REPORT_FILE'
  [formal-model]='VERIFY_CMD')
for s in "${SK[@]}"; do
  got=$(grep -oE '\{\{[?!]?[A-Z][A-Z0-9_]*\}\}' "$CORE/skills/$s/SKILL.md" | sed -E 's/^\{\{[?!]?//; s/\}\}$//' | LC_ALL=C sort -u)
  extra=$(LC_ALL=C comm -23 <(printf '%s\n' "$got") <(printf '%s\n' "${TABLE[@]}" "${ADDED_060[@]}" "${ADDED_080[@]}" | LC_ALL=C sort -u))
  eq "$s source: every key it names is in design.md's template-key table (R5)" "$extra" ""
  # shellcheck disable=SC2086  # the list is words
  lack=$(LC_ALL=C comm -13 <(printf '%s\n' "$got") <(printf '%s\n' ${NEED[$s]} | LC_ALL=C sort -u))
  eq "$s source: names every key the table lists for it" "$lack" ""
done

# ---- The sources: words, paths, D-18 names, slash commands, framework names (R7, R8, capability-slots T8) -----------
# design.md, "Words a template must not hold": stack- and tool-specific words, whole words, any case.
WORDS=(playwright vitest jest pytest fast-check hypothesis node_modules 'package\.json' pnpm npm yarn tsconfig eslint
  ruff semgrep prisma drizzle supabase firebase nuxt astro svelte vite turbo docker chromium 'test:e2e' NEXT_PUBLIC_
  VITE_ REACT_APP_ EXPO_PUBLIC_ 'enable-repo\.sh' 'check-tools\.sh' 'verify\.env')
D18=(/web-spec /web-ship /web-onboard /web-verify /web-status web-planner web-test-writer web-implementer web-reviewer
  web-verifier)
for s in "${SK[@]}"; do
  src="$CORE/skills/$s/SKILL.md"
  ere=$(IFS='|'; printf '%s' "${WORDS[*]}")
  out=$(grep -niwE -- "($ere)" "$src"); eq "$s source: no stack- or tool-specific word (R8)" "$out" ""
  # -w can't see a prefix that runs into a variable name (NEXT_PUBLIC_URL), so the prefixes get a plain grep too.
  out=$(grep -nE -- '(NEXT_PUBLIC|VITE|REACT_APP|EXPO_PUBLIC)_' "$src"); eq "$s source: no client-exposed prefix (R8)" "$out" ""
  out=$(grep -nE -- '(docs/specs|docs/proposals|\.kit/|\.agent/(review|evidence)/|change-report\.md)' "$src")
  eq "$s source: no path that must come from a key (R8, R21)" "$out" ""
  ere=$(IFS='|'; printf '%s' "${D18[*]}")
  out=$(grep -nE -- "($ere)" "$src"); eq "$s source: no pre-D-18 name (R7)" "$out" ""
  out=$(grep -nE -- '(^|[^A-Za-z0-9_{}.-])/(spec|ship|verify|onboard|status)\b' "$src")
  eq "$s source: no literal slash command for a renamed skill (R7)" "$out" ""
  out=$(grep -niwE -- '(playwright|hurl|bats|maestro)' "$src" | grep -vF '{{E2E_FRAMEWORK}}')
  eq "$s source: no framework name outside a {{E2E_FRAMEWORK}} line (capability-slots T8)" "$out" ""
done

finish

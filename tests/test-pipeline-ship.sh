#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# core-pipeline T6 (R2, R4, R6-R9, R15-R17, R21, R22, R24-R26; core-workflow D-13): the ship and onboard skills,
# skills/{ship,onboard}/SKILL.md. They render under the three adapters every render test uses (the web mock, the
# workspace mock, and a copy of the web mock with E2E_FRAMEWORK set), with the rendered name and heading. Ship takes
# its branch, agents, proposals and evidence paths from keys, hands the user copy-ready steps in CORE-RULES.md's step
# format (push, open the PR or CR, kit-status mark; the worktree cleanup as one action script), keeps the metrics
# step, follows RISK_REPORT_CMD (R24) and works in each repo of a workspace (R25). Onboard keeps the generic half
# (R26: the kit's own steps file where set; the tools check or the install-command line; the enable hint; the policy
# files beside the marker), has the e2e step D-13 settled (R15), reads the e2e slot at run time (R9) and names the
# kit's default only where the kit sets one. The sources pass the word, path, D-18, slash-command and framework-name
# greps (R7, R8, capability-slots T8). Phrases are read from flattened text, as tests/test-steps-docs.sh does.
# Synthetic data only. Needs no git history, and never reads another kit's repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset KIT_ADAPTER WORKSPACE_MODE E2E_FRAMEWORK RISK_REPORT_CMD VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE SKILL_SHIP \
  SKILL_SPEC SKILL_ONBOARD ONBOARD_STEPS_FILE TOOLS_CHECK_CMD ENABLE_HINT ENABLE_MARKER METRICS_FILE PROPOSALS_DIR

LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists (user-steps)"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"

SK=(ship onboard)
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
hasntE() { if grep -qiE -- "$2" <<<"$out"; then short "$1 (must not match /$2/, any case)"; else ok; fi; }
lint_ok() {  # lint_ok <name> <file>: steps_lint (no --generated) passes, silently
  run steps_lint "$2"; code "$1: steps_lint exits 0" 0; eq "$1: steps_lint prints nothing" "$out" ""
}
# fm <file>: the frontmatter, between the first line's --- and the next ---
fm() { awk 'NR == 1 { if ($0 != "---") exit; next } $0 == "---" { exit } { print }' "$1"; }
# title <file>: the first non-blank line after the frontmatter
title() { awk 'NR == 1 && $0 == "---" { infm = 1; next } infm { if ($0 == "---") infm = 0; next } NF { print; exit }' "$1"; }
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
# step_rows <list file>: one row per line of each step, "<step n><TAB><H|P|B><TAB><text>": H the header, P a prose
# line, B a line inside the step's fenced block. Lines outside a step (the --- lines, blanks) aren't printed.
step_rows() {
  LC_ALL=C STEPS_ERE="$STEPS_HEADER_ERE" awk '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
    function ticks(s,   n) { n = 0; while (substr(s, n + 1, 1) == "`") n++; return n }
    BEGIN { ere = ENVIRON["STEPS_ERE"]; cur = 0; inb = 0 }
    {
      t = trim($0)
      if (inb) { if (ticks(t) >= inb && ticks(t) == length(t)) inb = 0; else print cur "\tB\t" $0; next }
      if ($0 ~ ere) { split(substr($0, 8), p, " "); cur = p[1] + 0; print cur "\tH\t" $0; next }
      if (t == "---") { cur = 0; next }
      if (cur && ticks(t) >= 3) { inb = ticks(t); next }
      if (cur && t != "") print cur "\tP\t" t
    }' "$1"
}

missing=()
for s in "${SK[@]}"; do [[ -f "$CORE/skills/$s/SKILL.md" ]] || missing+=("skills/$s/SKILL.md"); done
if (( ${#missing[@]} )); then
  out="missing: ${missing[*]}"; bad "the ship and onboard skill templates exist (R2)"; finish; exit 1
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
pin "$WEB" SKILL_SHIP mw-ship;                 pin "$WS" SKILL_SHIP ws-ship
pin "$WEB" SKILL_SPEC mw-spec;                 pin "$WS" SKILL_SPEC spec
pin "$WEB" SKILL_ONBOARD onboard;              pin "$WS" SKILL_ONBOARD onboard
pin "$WEB" AGENT_PLANNER mw-planner;           pin "$WS" AGENT_PLANNER ws-planner
pin "$WEB" AGENT_TEST_WRITER mw-test-writer;   pin "$WS" AGENT_TEST_WRITER test-writer
pin "$WEB" AGENT_IMPLEMENTER mw-implementer;   pin "$WS" AGENT_IMPLEMENTER ws-implementer
pin "$WEB" AGENT_REVIEWER mw-reviewer;         pin "$WS" AGENT_REVIEWER reviewer
pin "$WEB" AGENT_VERIFIER mw-verifier;         pin "$WS" AGENT_VERIFIER verifier
pin "$WEB" BRANCH_PREFIX ship/;                pin "$WS" BRANCH_PREFIX feature/
pin "$WEB" PROPOSALS_DIR docs/proposals;       pin "$WS" PROPOSALS_DIR docs/proposals
pin "$WEB" ENABLE_MARKER .kit/mock.conf;       pin "$WS" ENABLE_MARKER .wskit/kit.conf
pin "$WEB" ENABLE_HINT 'run mock-enable';      pin "$WS" ENABLE_HINT 'run wsctl enable'
pin "$WEB" VERIFY_CMD mock-verify;             pin "$WS" VERIFY_CMD ws-verify
pin "$WEB" VERIFY_FAST_MODE fast;              pin "$WS" VERIFY_FAST_MODE quick
pin "$WEB" VERIFY_FULL_MODE full;              pin "$WS" VERIFY_FULL_MODE release
pin "$WEB" RISK_REPORT_CMD 'mock-verify diff'; pin "$WS" RISK_REPORT_CMD ''
pin "$WEB" REVIEW_UNIT PR;                     pin "$WS" REVIEW_UNIT CR
pin "$WEB" METRICS_FILE .agent/metrics.csv;    pin "$WS" METRICS_FILE .agent/metrics.csv
pin "$WEB" EVIDENCE_PATHS '.agent/evidence/{branch}.md'; pin "$WS" EVIDENCE_PATHS '.agent/evidence/{branch}.md'
pin "$WEB" TOOLS_CHECK_CMD mock-check-tools;   pin "$WS" TOOLS_CHECK_CMD ''
pin "$WEB" ONBOARD_STEPS_FILE "$CORE/tests/mocks/web/kit/onboard-steps.md"; pin "$WS" ONBOARD_STEPS_FILE ''
pin "$WEB" E2E_FRAMEWORK '';                   pin "$WS" E2E_FRAMEWORK bats
pin "$E2E" E2E_FRAMEWORK playwright
pin "$WEB" WORKSPACE_MODE repo;                pin "$WS" WORKSPACE_MODE multi-repo-workspace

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
# Ship doesn't name the kit's default e2e framework, so it renders the same with E2E_FRAMEWORK set.
out=$(diff "${R[web,ship]}" "${R[webe2e,ship]}" 2>&1); eq "webe2e: the ship render is the web mock's, byte for byte" "$out" ""

# ---- Frontmatter, names and headings (R2, R6) ----------------------------------------------------------------------
declare -A NAME=([web,ship]=mw-ship [web,onboard]=onboard [ws,ship]=ws-ship [ws,onboard]=onboard)
declare -A SRCNAME=([ship]='{{SKILL_SHIP}}' [onboard]='{{SKILL_ONBOARD}}')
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
    out=$(flat < "$r"); hasntF "$n: $s says kit-enabled repo, not a web repo" 'kit-enabled web repo'
  done
done
eq "web: ship's heading (R6)" "$(title "${R[web,ship]}")" '# /mw-ship <spec slug>'
eq "ws: ship's heading (R6)" "$(title "${R[ws,ship]}")" '# /ws-ship <spec slug>'
out=$(flat < "${R[web,ship]}"); hasF "web: ship sends an unapproved spec to the rendered SKILL_SPEC (R6)" '(otherwise /mw-spec)'
out=$(flat < "${R[ws,ship]}");  hasF "ws: ship sends an unapproved spec to the rendered SKILL_SPEC (R6)" '(otherwise /spec)'
for n in web ws; do
  t=$(title "${R[$n,onboard]}")
  [[ "$t" == '# '* ]] && ok || { out="got: $t"; bad "$n: onboard's first line after the frontmatter is a # heading"; }
  case $t in
    '# /'*) [[ "$t" == '# /onboard'* ]] && ok || { out="got: $t"; bad "$n: a slash heading in onboard names the rendered SKILL_ONBOARD"; } ;;
  esac
done

# ---- Ship: paths and agents by key (R21, R22) ------------------------------------------------------------------------
declare -A BR=([web]='ship/<slug>' [ws]='feature/<slug>') OTHERBR=([web]='feature/<slug>' [ws]='ship/<slug>')
declare -A VC=([web]=mock-verify [ws]=ws-verify) FM=([web]=fast [ws]=quick) FL=([web]=full [ws]=release)
declare -A MARK=([web]=.kit/mock.conf [ws]=.wskit/kit.conf) RU=([web]=PR [ws]=CR) ORU=([web]=CR [ws]=PR)
declare -A AG=([web]='mw-planner mw-test-writer mw-implementer mw-reviewer mw-verifier'
  [ws]='ws-planner test-writer ws-implementer reviewer verifier')
for n in web ws; do
  r=${R[$n,ship]}
  out=$(flat < "$r")
  hasF "$n: ship names its integration branch from BRANCH_PREFIX (R21)" "${BR[$n]}"
  hasntF "$n: ship names no other kit's branch prefix (R21)" "${OTHERBR[$n]}"
  hasF "$n: ship names the repo's kit config from ENABLE_MARKER (R21)" "${MARK[$n]}"
  hasF "$n: ship files a task's brief from PROPOSALS_DIR (R21)" 'docs/proposals/'
  for a in ${AG[$n]}; do hasF "$n: ship names the $a agent by its rendered key" "$a"; done
  hasF "$n: ship runs the kit's fast mode" "${VC[$n]} ${FM[$n]}"
  hasF "$n: ship runs the kit's full mode" "${VC[$n]} ${FL[$n]}"
  hasF "$n: ship checks the repo with the kit's paths mode" "${VC[$n]} paths"
  hasntF "$n: ship names agent-verify only as the kit's VERIFY_CMD" 'agent-verify'
  # R22: the evidence file the verifier writes, and no second spelling of it.
  hasF "$n: ship's hand-off names the evidence path the verifier writes (R22)" '.agent/evidence/{branch}.md'
  ev=$(grep -oE '\.agent/evidence/[^ `)"'"'"']*' "$r" | LC_ALL=C sort -u)
  eq "$n: .agent/evidence/{branch}.md is the only evidence path ship names (R22)" "$ev" '.agent/evidence/{branch}.md'
  out=$(flat < "$r")  # eq replaces out when it fails
  hasntF "$n: ship has no ship-<slug> evidence spelling (R22)" 'evidence/ship-'
  # kit-status, as kit-status reads it.
  hasF "$n: ship starts tracking with kit-status init" 'kit-status init <slug>'
  hasF "$n: ship syncs the status file" 'kit-status sync <slug>'
  hasF "$n: ship's hand-off opens with the status line" 'kit-status <slug> --line'
  hasF "$n: ship records a task's start" 'task <id> start --owner'
  hasF "$n: ship records a task's end" 'task <id> done --branch'
  hasF "$n: ship sets the review phase" 'kit-status set <slug> phase review'
  hasF "$n: ship sets the hand-off phase" 'kit-status set <slug> phase handoff'
  hasF "$n: ship checks the status file against reality" 'kit-status --check'
  hasF "$n: ship points the user to /decide" '/decide'
  # The metrics step (METRICS_FILE has a default, so both mocks keep it).
  hasF "$n: ship keeps the kit-metrics log step" 'kit-metrics log <slug>'
  # The unit the user opens is REVIEW_UNIT.
  out=$(cat "$r")
  if grep -qw -- "${ORU[$n]}" <<<"$out"; then
    out=$(grep -nw -- "${ORU[$n]}" "$r"); bad "$n: ship says ${RU[$n]}, never ${ORU[$n]} (REVIEW_UNIT)"
  else ok; fi
done
src="$CORE/skills/ship/SKILL.md"
out=$(grep -E '^\{\{\?METRICS_FILE\}\}' "$src")
hasF "ship source: the kit-metrics log step is a {{?METRICS_FILE}} line" 'kit-metrics log'

# ---- Ship: R24, the change report follows RISK_REPORT_CMD --------------------------------------------------------------
out=$(flat < "${R[web,ship]}")
hasF "web: ship runs the kit's change report (R24)" 'mock-verify diff'
hasntF "web: ship has a change report, so no 'no change report' line (R24)" 'This kit has no change report'
out=$(flat < "${R[ws,ship]}")
hasF "ws: ship says this kit has no change report (R24)" 'This kit has no change report'
hasntF "ws: ship has no diff command (R24)" 'verify diff'
c=$(grep -cE '^\{\{\?RISK_REPORT_CMD\}\}' "$src"); (( c >= 1 )) && ok || bad "ship source: a {{?RISK_REPORT_CMD}} line (R24)"
c=$(grep -cE '^\{\{!RISK_REPORT_CMD\}\}' "$src"); (( c >= 1 )) && ok || bad "ship source: a {{!RISK_REPORT_CMD}} line (R24)"

# ---- Ship: R25, in each repo of a workspace ----------------------------------------------------------------------------
out=$(flat < "${R[ws,ship]}");  hasF "ws: ship works in each repo of the workspace (R25)" 'in each repo'
out=$(flat < "${R[web,ship]}"); hasntF "web: ship has no workspace lines (R25)" 'in each repo'
wsl=$(grep -E '^\{\{\?WORKSPACE\}\}' "$src" | grep -iF 'each repo')
if [[ -z "$wsl" ]]; then out=$(grep -n 'WORKSPACE' "$src"); bad "ship source: {{?WORKSPACE}} lines say 'each repo' (R25)"; fi
# Each of the four things R25 names is on a {{?WORKSPACE}} line that says "each repo". "Clean up" is taken out
# before looking for the clean tree, so the cleanup line can't stand in for it.
nocu=$(sed -E 's/clean(s|ing)?[- ]?up//Ig' <<<"$wsl")
for t in 'clean tree:clean|git status' 'branch:branch' 'merges:merg' 'cleanup:clean(s|ing)?[- ]?up|worktree'; do
  w=${t%%:*} e=${t#*:}
  [[ $w == 'clean tree' ]] && hay=$nocu || hay=$wsl
  if grep -qiE -- "$e" <<<"$hay"; then ok; else out=$wsl; bad "ship source: a {{?WORKSPACE}} 'each repo' line covers the $w (R25)"; fi
done

# ---- Ship: the hand-off's copy-ready steps (R16, R17) ------------------------------------------------------------------
for n in web ws; do
  r=${R[$n,ship]}
  out=$(flat < "$r")
  hasF "$n: ship says CORE-RULES.md's step format (R16)" "CORE-RULES.md's step format"
  hasF "$n: ship hands the cleanup off as an action script (R17)" 'action script'
  hasF "$n: ship keeps the sandbox reason for handing the cleanup off (R17)" 'git worktree remove/prune'
  k=$(step_lists "$r" "$WORK/$n-ship-steps"); in_lists=0
  (( k >= 1 )) && ok || { out="found $k"; bad "$n: ship holds at least one step list (R16)"; }
  : > "$WORK/$n-ship-rows"
  for ((i = 1; i <= k; i++)); do
    lint_ok "$n: ship step list $i (R16)" "$WORK/$n-ship-steps.$i.md"
    in_lists=$((in_lists + $(steps_count "$WORK/$n-ship-steps.$i.md")))
    step_rows "$WORK/$n-ship-steps.$i.md" | sed "s/^/$i./" >> "$WORK/$n-ship-rows"
  done
  eq "$n: every step header in the ship skill is in a list that passes steps_lint (R16)" "$(header_lines "$r")" "$in_lists"
  rows=$(cat "$WORK/$n-ship-rows")
  # The push, the open-the-PR (or CR) and the kit-status mark commands are steps (R16).
  push=$(awk -F'\t' '$2 == "H" && tolower($3) ~ /push/ { print $1 }' <<<"$rows")
  [[ -n "$push" ]] && ok || { out=$(awk -F'\t' '$2 == "H"' <<<"$rows"); bad "$n: the push is a step (R16)"; }
  for p in $push; do
    b=$(awk -F'\t' -v p="$p" '$1 == p && $2 == "B" { print $3 }' <<<"$rows")
    [[ -n "$b" ]] && ok || { out=$(grep -F "$p	" <<<"$rows"); bad "$n: the push step has a block to paste (R16)"; }
  done
  if [[ $n == web ]]; then
    c=$(awk -F'\t' '$2 == "B" && $3 ~ /^git push /' <<<"$rows" | grep -c .)
    (( c >= 1 )) && ok || { out=$rows; bad "web: a step's block is the git push command (R16)"; }
  fi
  c=$(awk -F'\t' -v u="${RU[$n]}" '$2 == "H" && tolower($3) ~ /open/ && (" " $3 " ") ~ ("[^A-Za-z]" u "[^A-Za-z]")' <<<"$rows" | grep -c .)
  (( c >= 1 )) && ok || { out=$(awk -F'\t' '$2 == "H"' <<<"$rows"); bad "$n: opening the ${RU[$n]} is a step (R16)"; }
  c=$(awk -F'\t' '$2 == "B" && $3 ~ /^kit-status mark /' <<<"$rows" | grep -c .)
  (( c >= 1 )) && ok || { out=$rows; bad "$n: a step's block is a kit-status mark command (R16)"; }
  out=$(awk -F'\t' '$2 == "B" && $3 ~ /^kit-status mark / { print $3 }' <<<"$rows")
  hasF "$n: the kit-status mark steps report the open ${RU[$n]}" 'pr-open'
  # R17: the cleanup is one step, and its block is the one command that runs the action script.
  cu=$(awk -F'\t' '$2 == "H" && tolower($3) ~ /clean|worktree/ { print $1 }' <<<"$rows")
  c=$(grep -c . <<<"$cu")
  eq "$n: the worktree cleanup is one step (R17)" "$c" 1
  for p in $cu; do
    b=$(awk -F'\t' -v p="$p" '$1 == p && $2 == "B" { print $3 }' <<<"$rows")
    c=$(grep -c . <<<"$b"); eq "$n: the cleanup step's block is one line (R17)" "$c" 1
    if grep -qE '^bash [^&;|]+$' <<<"$b"; then ok; else out="got: $b"; bad "$n: the cleanup step's block is bash <path>, which runs the action script (R17)"; fi
    if grep -qE 'git (worktree|branch)' <<<"$b"; then out="got: $b"; bad "$n: the cleanup's git commands are in the script, not the block (R17)"; else ok; fi
  done
done

# ---- Onboard: the kit's own steps, tools, enable hint, policy files (R16, R21, R26) ------------------------------------
STEPS_FILE="$CORE/tests/mocks/web/kit/onboard-steps.md"
out=$(flat < "${R[web,onboard]}")
hasF "web: onboard says the kit adds steps (R26)" 'This kit adds steps: read'
hasF "web: onboard names the kit's ONBOARD_STEPS_FILE (R26)" "$STEPS_FILE"
hasF "web: onboard gives the fix line from the kit's TOOLS_CHECK_CMD" 'mock-check-tools'
out=$(flat < "${R[ws,onboard]}")
hasntF "ws: onboard has no kit steps file line (R26)" 'This kit adds steps'
hasntF "ws: onboard names no other kit's tools check" 'mock-check-tools'
hasE "ws: onboard gives the broken tool's install command instead (no TOOLS_CHECK_CMD)" 'install command'
src="$CORE/skills/onboard/SKILL.md"
out=$(grep -E '^\{\{\?ONBOARD_STEPS_FILE\}\}' "$src")
hasF "onboard source: a {{?ONBOARD_STEPS_FILE}} line names {{ONBOARD_STEPS_FILE}} (R26)" '{{ONBOARD_STEPS_FILE}}'
out=$(grep -E '^\{\{\?TOOLS_CHECK_CMD\}\}' "$src")
hasF "onboard source: a {{?TOOLS_CHECK_CMD}} line names {{TOOLS_CHECK_CMD}}" '{{TOOLS_CHECK_CMD}}'
out=$(grep -E '^\{\{!TOOLS_CHECK_CMD\}\}' "$src")
hasE "onboard source: a {{!TOOLS_CHECK_CMD}} line gives the install command" 'install'
declare -A HINT=([web]='run mock-enable' [ws]='run wsctl enable') CFG=([web]=.kit [ws]=.wskit)
for n in web ws; do
  out=$(flat < "${R[$n,onboard]}")
  hasF "$n: onboard runs after the repo is enabled, with the kit's ENABLE_HINT" "${HINT[$n]}"
  hasF "$n: onboard adds deny rules to the derived DENY_COMMANDS_FILE" "${CFG[$n]}/deny-commands"
  hasF "$n: onboard leaves the derived ALLOW_COMMANDS_FILE to the user" "${CFG[$n]}/allow-commands"
  hasF "$n: onboard puts RISK_PATHS in the repo's config (ENABLE_MARKER)" "${MARK[$n]}"
  hasF "$n: onboard keeps RISK_PATHS" 'RISK_PATHS'
  hasF "$n: onboard keeps TEST_EVIDENCE_REGEX" 'TEST_EVIDENCE_REGEX'
  hasF "$n: onboard keeps BASE_BRANCH" 'BASE_BRANCH'
  hasF "$n: onboard keeps ENV_FALLBACK_FROM" 'ENV_FALLBACK_FROM'
  hasF "$n: onboard keeps VENDORED_PATHS" 'VENDORED_PATHS'
  hasF "$n: onboard keeps the audit and its --accept" 'audit --accept'
  hasF "$n: onboard writes AGENTS.md" 'AGENTS.md'
  hasF "$n: onboard writes REVIEW.md" 'REVIEW.md'
  hasF "$n: onboard lists Read(<path>) deny rules for the user" 'Read('
  hasE "$n: onboard never opens a real .env file" 'never[^.]{0,60}\.env'
  hasE "$n: onboard touches no hosted database" 'hosted database'
  hasF "$n: onboard runs the kit's fast mode over everything" "${VC[$n]} ${FM[$n]} --all"
  hasF "$n: onboard runs the kit's full mode over everything" "${VC[$n]} ${FL[$n]} --all"
  hasF "$n: onboard points the user to /decide repo" '/decide repo'
  hasF "$n: onboard files open questions in the repo log as onboard" '--by onboard'
  hasF "$n: onboard says CORE-RULES.md's step format (R16)" "CORE-RULES.md's step format"
  hasntF "$n: onboard names agent-verify only as the kit's VERIFY_CMD" 'agent-verify'
  hasntF "$n: onboard has no migration from an earlier kit" '--migrate'
  hasntF "$n: onboard has no migration from an earlier kit's verify script" 'scripts/verify'
  # R15 (core-workflow D-13: A): the e2e step.
  hasF "$n: onboard's e2e step runs kit-info slots suggest e2e (R15)" 'kit-info slots suggest e2e'
  hasF "$n: onboard's e2e step can write E2E_FRAMEWORK= into the repo's config (R15)" 'E2E_FRAMEWORK='
  hasE "$n: onboard writes it only when the kit's default fills the slot and the suggestion agrees (R15, D-13)" \
    "kit's default.{0,200}agree|agree.{0,200}kit's default"
  hasF "$n: otherwise onboard files the slot's brief (R15)" 'kit-info slots brief e2e'
  hasF "$n: onboard files the brief in the repo log (R15)" 'kit-status decision add repo --file'
  # R9: the slot at run time wins over the kit's default.
  hasF "$n: onboard reads the repo's e2e slot at run time (R9)" 'kit-info slots e2e'
  hasF "$n: onboard says the slot wins over the kit's default (R9)" "wins over the kit's default"
  k=$(step_lists "${R[$n,onboard]}" "$WORK/$n-onboard-steps"); in_lists=0
  for ((i = 1; i <= k; i++)); do
    lint_ok "$n: onboard step list $i (R16)" "$WORK/$n-onboard-steps.$i.md"
    in_lists=$((in_lists + $(steps_count "$WORK/$n-onboard-steps.$i.md")))
  done
  eq "$n: every step header in the onboard skill is in a list that passes steps_lint (R16)" "$(header_lines "${R[$n,onboard]}")" "$in_lists"
done
out=$(flat < "${R[ws,onboard]}"); hasntF "ws: onboard names no other kit's policy directory" '.kit/'
out=$(flat < "${R[ws,onboard]}"); hasntF "ws: onboard has no fast mode (it's quick)" 'ws-verify fast'
hasntF "ws: onboard has no full mode (it's release)" 'ws-verify full'
out=$(flat < "${R[ws,ship]}"); hasntF "ws: ship has no fast mode (it's quick)" 'ws-verify fast'
hasntF "ws: ship has no full mode (it's release)" 'ws-verify full'

# ---- Onboard: the kit's default e2e framework, only where the kit sets one (capability-slots §7) ---------------------
out=$(flat < "${R[webe2e,onboard]}")
hasF "webe2e: onboard names the kit's default e2e framework (capability-slots §7)" "This kit's default e2e framework is playwright"
out=$(flat < "${R[ws,onboard]}")
hasF "ws: onboard names the kit's default e2e framework (capability-slots §7)" "This kit's default e2e framework is bats"
out=$(flat < "${R[web,onboard]}")
hasntF "web: onboard names no default e2e framework (the kit sets none)" "default e2e framework is"
out=$(cat "${R[web,onboard]}")
hasntE "web: the onboard render holds no framework name" '\b(playwright|mockwright|bats|hurl|maestro)\b'
# The webe2e render is the web one (its kit directory aside) plus the kit-default line(s), each naming the framework.
w=$(< "${R[webe2e,onboard]}"); w=${w//"$WORK/webe2e/kit"/"$CORE/tests/mocks/web/kit"}
printf '%s\n' "$w" > "$WORK/webe2e-onboard.norm"
d=$(diff "${R[web,onboard]}" "$WORK/webe2e-onboard.norm")
gone=$(grep -E '^<' <<<"$d"); added=$(grep -E '^>' <<<"$d")
eq "webe2e: the onboard render drops no line of the web one" "$gone" ""
[[ -n "$added" ]] && ok || bad "webe2e: the onboard render adds the kit-default line"
other=$(grep -viw 'playwright' <<<"$added")
eq "webe2e: every line it adds names the kit's default framework" "$other" ""
out=$(grep -E '^\{\{\?E2E_FRAMEWORK\}\}' "$src")
hasF "onboard source: the kit-default line is a {{?E2E_FRAMEWORK}} line naming {{E2E_FRAMEWORK}}" '{{E2E_FRAMEWORK}}'
out=$(grep -nF '{{E2E_FRAMEWORK}}' "$src" | grep -vE '^[0-9]+:\{\{\?E2E_FRAMEWORK\}\}')
eq "onboard source: {{E2E_FRAMEWORK}} only on {{?E2E_FRAMEWORK}} lines" "$out" ""

# ---- The keys the sources name (R5's table) --------------------------------------------------------------------------
TABLE=(AGENT_PLANNER AGENT_TEST_WRITER AGENT_IMPLEMENTER AGENT_REVIEWER AGENT_VERIFIER SKILL_SPEC SKILL_SHIP SKILL_VERIFY
  SKILL_ONBOARD SKILL_STATUS KIT_NAME SPECS_DIR PROPOSALS_DIR BRANCH_PREFIX ENABLE_MARKER ENABLE_HINT VERIFY_CMD
  VERIFY_FAST_MODE VERIFY_FULL_MODE RISK_REPORT_CMD RISK_REPORT_FILE REVIEW_UNIT METRICS_FILE WORKSPACE REVIEW_PATH
  EVIDENCE_PATH TEST_STACK_HINTS WORKTREE_DEPS_NOTE REVIEW_CHECKS ONBOARD_STEPS_FILE TOOLS_CHECK_CMD E2E_FRAMEWORK
  CLIENT_EXPOSED_PREFIXES DENY_COMMANDS_FILE ALLOW_COMMANDS_FILE)
ADDED_050=(AGENT_IN_WORKTREE AGENT_IN_PLACE AGENT_BY_PLACE SPECS_UNTRACKED HANDOFF_TEMPLATE)  # core-pipeline-places D-2 A: 0.5.0's names, forward check only
ADDED_060=(PROJECT_NOTES_FILE NOTES_IN_AGENTS)  # core-enable-personal D-1 A: 0.6.0's names, forward check only
declare -A NEED=(
  [ship]='AGENT_PLANNER AGENT_TEST_WRITER AGENT_IMPLEMENTER AGENT_REVIEWER AGENT_VERIFIER SKILL_SPEC SKILL_SHIP
    SPECS_DIR PROPOSALS_DIR BRANCH_PREFIX ENABLE_MARKER VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE RISK_REPORT_CMD
    REVIEW_UNIT METRICS_FILE WORKSPACE EVIDENCE_PATH'
  [onboard]='SKILL_ONBOARD ENABLE_MARKER ENABLE_HINT VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE ONBOARD_STEPS_FILE
    TOOLS_CHECK_CMD E2E_FRAMEWORK DENY_COMMANDS_FILE ALLOW_COMMANDS_FILE')
for s in "${SK[@]}"; do
  got=$(grep -oE '\{\{[?!]?[A-Z][A-Z0-9_]*\}\}' "$CORE/skills/$s/SKILL.md" | sed -E 's/^\{\{[?!]?//; s/\}\}$//' | LC_ALL=C sort -u)
  extra=$(LC_ALL=C comm -23 <(printf '%s\n' "$got") <(printf '%s\n' "${TABLE[@]}" "${ADDED_050[@]}" "${ADDED_060[@]}" | LC_ALL=C sort -u))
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
  # The kit-default line names the framework through {{E2E_FRAMEWORK}}, which isn't a word here; nothing is exempt.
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

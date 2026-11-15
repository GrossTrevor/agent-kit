#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and awk programs
# user-steps T2 (R1-R11, R22, R23, R25, R26): the Copy-ready steps rule in rules/CORE-RULES.md (its place, its word cap,
# what it says, and its example passing steps_lint); the four skills pointing at it, with the hawthorne and moab
# skills' step lists passing steps_lint; every rule and skill rendering on both mock kits; the ACTIONS_DIR adapter key
# (default, the workspace mock's value, render, ADAPTER.md, the D-5 fixtures); and test-kit-info.sh and test-clean.sh
# still passing (test-contract.sh is left to tests/run.sh, which runs every test). Synthetic data only. Needs no git
# history.
#
# A step list in a skill is read as plan.md's correction 2 says: from the `---` before a `**Step 1 — ` header to the
# `---` after its last step (a `---` whose next non-blank line isn't a step header), never the whole SKILL.md, whose
# front matter isn't a step list. A list written inside a Markdown list item is dedented by its first header's indent
# before it's linted.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists (T1)"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"

D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes
RULES="$CORE/rules/CORE-RULES.md"
SKILLS=(hawthorne moab status decide)
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"

# Phrase checks read flattened text (newlines and runs of blanks as one space), because prose wraps mid-phrase.
flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
short() { local o=$out; out="${o:0:300}..."; bad "$1"; out=$o; }  # bad, showing only the start of a flattened text
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else short "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qiF -- "$2" <<<"$out"; then short "$1 (must not hold '$2', any case)"; else ok; fi; }
lint_ok() {  # lint_ok <name> <file>: steps_lint (no --generated) passes, silently
  run steps_lint "$2"; code "$1: steps_lint exits 0" 0; eq "$1: steps_lint prints nothing" "$out" ""
}
# section <file> <heading line prefix>: from that heading to the next heading of the same level, exclusive
section() {
  awk -v h="$2" '
    found && index($0, lvl " ") == 1 { exit }
    !found && index($0, h) == 1 { found = 1; lvl = substr(h, 1, index(h, " ") - 1) }
    found { print }' "$1"
}
# step_lists <file> <prefix>: writes each step list in <file> to <prefix>.<n>.md and prints how many it found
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
# bash_step <file> <command>: the header of each step whose bash block is exactly <command>
bash_step() {
  LC_ALL=C awk -v want="$2" '
    index($0, "**Step ") == 1 { h = $0; next }
    !inb && /^```/ { inb = 1; lang = substr($0, 4); next }
    inb && /^```[ \t]*$/ { inb = 0; next }
    inb && lang == "bash" && $0 == want { print h }' "$1"
}
header_lines() { LC_ALL=C grep -cE '^[[:space:]]*\*\*Step ' "$1"; }  # every line that starts like a step header

# ---- The rule: its place and size (R1) ----------------------------------------------------------------------------
out=$(grep -n '^## ' "$RULES")
n_copy=$(grep -cx '## Copy-ready steps' "$RULES")
eq "CORE-RULES has one '## Copy-ready steps' section" "$n_copy" 1
l_dec=$(grep -n '^## Decision briefs' "$RULES" | head -n1 | cut -d: -f1)
l_copy=$(grep -nx '## Copy-ready steps' "$RULES" | head -n1 | cut -d: -f1)
l_un=$(grep -n '^## Unattended runs' "$RULES" | head -n1 | cut -d: -f1)
(( ${l_copy:-0} > ${l_dec:-0} && ${l_copy:-0} < ${l_un:-0} )) && ok \
  || bad "the section sits after Decision briefs and before Unattended runs (lines: $l_dec, ${l_copy:-none}, $l_un)"
SEC="$WORK/copy-ready.md"
section "$RULES" '## Copy-ready steps' > "$SEC"
words=$(wc -w < "$SEC"); words=${words// /}
(( words > 0 && words <= 330 )) && ok || { out=$(cat "$SEC"); bad "the section is 1-330 words by wc -w, example included (it's $words)"; }

# ---- The rule's examples pass steps_lint ---------------------------------------------------------------------------
n_ex=$(awk -v pre="$WORK/example" '
  /^````[ \t]*$/ { if (inx) { close(f); inx = 0 } else { n++; f = pre "." n ".md"; printf "" > f; inx = 1 }; next }
  inx { print > f }
  END { print n + 0 }' "$SEC")
(( n_ex >= 1 )) && ok || { out=$(cat "$SEC"); bad "the section holds an example between 4-backtick fences"; }
ex_steps=0
for ((i = 1; i <= n_ex; i++)); do
  lint_ok "the rule's example $i" "$WORK/example.$i.md"
  ex_steps=$((ex_steps + $(steps_count "$WORK/example.$i.md")))
  out=$(cat "$WORK/example.$i.md"); hasF "the rule's example $i has a bash block" '```bash'
done
(( ex_steps >= 1 )) && ok || { out=$(cat "$SEC"); bad "the rule's example holds a complete step block (steps_count >= 1)"; }
lint_ok "all of CORE-RULES.md" "$RULES"

# ---- What the rule says (R2-R10, D-3) ------------------------------------------------------------------------------
out=$(flat < "$SEC")
hasF "R2: never only inline in a sentence" "inline"
hasF "R3: pasteable into bash or zsh" "bash or zsh"
hasF "R3: no \$ prompt" '`$ `'
hasF "R4: the one placeholder form" '`<what goes here>`'
hasF "R5: numbered from 1" "from 1"
hasF "R5: the optional mark" '(optional: '
hasF "R5: the own-terminal mark" '(in your own terminal)'
hasF "Claude Code input goes in a text fence" '`text`'
hasF "a blank line before every ---" 'blank line before every `---`'
hasF "R6: action scripts" "action script"
hasF "R6: written with the file tool" "file tool"
hasF "R6: never a heredoc" "heredoc"
hasF "R6: the path, through the key" '{{ACTIONS_DIR}}/<NN>-<slug>.sh'
hasF "R6: the shebang" '#!/usr/bin/env bash'
hasF "R6: strict mode" 'set -euo pipefail'
hasF "R6: an echo before each command" 'echo'
hasF "R6: what success looks like" 'success'
hasF "R6: no secrets" 'secret'
hasF "R6: the block runs the script by absolute path" '`bash <absolute path>`'
hasF "R7: only the user runs them" 'Only the user runs action scripts'
hasF "R7, D-3: the shell guard refuses an agent's" 'shell guard refuses'
hasF "R8: an agent reporting to a lead lists the commands" 'lead'
hasF "R9: steps can be run here with ! " '`! `'
hasF "R10: generated steps relayed as printed" 'relay them exactly as printed'
out=$(flat < "$RULES")
hasntF "R11: CORE-RULES names the directory through the key, not as a literal" '.agent/actions'

# ---- "the exact command" is gone, and each file points at the rule (R22) -------------------------------------------
for f in "$RULES" "${SKILLS[@]/#/$CORE/skills/}"; do
  [[ "$f" == "$RULES" ]] || f="$f/SKILL.md"
  name=${f#"$CORE"/}
  out=$(flat < "$f")
  hasntF "$name: no 'the exact command'" 'the exact command'
  hasF "$name: points at Copy-ready steps" 'Copy-ready steps'
done
out=$(section "$RULES" '## Status' | flat)
hasF "CORE-RULES Status: kit-status mark lines are given as steps" 'Copy-ready steps'
out=$(flat < "$CORE/skills/decide/SKILL.md")
hasF "decide: the resume command goes in a text fence" '`text` fence'

# ---- Renders on both mock kits, no unknown key (R26) ---------------------------------------------------------------
cd "$WORK" || exit 2
for m in web workspace; do
  [[ $m == web ]] && a=$WEB || a=$WS
  for f in rules/CORE-RULES.md skills/{hawthorne,moab,status,decide}/SKILL.md; do
    r="$WORK/r-$m-$(basename "$(dirname "$f")")-$(basename "$f")"
    out=$(KIT_ADAPTER="$a" kit-info render "$CORE/$f" "$r" 2>&1); rc=$?
    code "$f renders on the $m mock" 0
    hasntF "$f on the $m mock: no unknown key" 'unknown key'
    [[ -s "$r" ]] && ok || bad "$f on the $m mock: the render isn't empty"
  done
done
out=$(flat < "$WORK/r-web-rules-CORE-RULES.md")
hasF "the web mock's CORE-RULES names the default directory" '.agent/actions/<NN>-<slug>.sh'
out=$(flat < "$WORK/r-workspace-rules-CORE-RULES.md")
hasF "the workspace mock's CORE-RULES names its own directory" '.agent/for-you/<NN>-<slug>.sh'
hasntF "and not the default" '.agent/actions'

# ---- The skills' step lists pass steps_lint (R22, plan.md correction 2) --------------------------------------------
for m in web workspace; do
  for s in hawthorne moab; do
    r="$WORK/r-$m-$s-SKILL.md"
    n=$(step_lists "$r" "$WORK/list-$m-$s")
    (( n >= 1 )) && ok || { out=$(grep -n 'Step' "$r"); bad "$s skill on the $m mock: holds a step list"; }
    total=0
    for ((i = 1; i <= n; i++)); do
      lint_ok "$s skill on the $m mock, step list $i" "$WORK/list-$m-$s.$i.md"
      total=$((total + $(steps_count "$WORK/list-$m-$s.$i.md")))
    done
    eq "$s skill on the $m mock: every line that starts **Step is a header in a linted list" "$(header_lines "$r")" "$total"
  done
done

# Which commands are step blocks, in which section, marked (in your own terminal). Read on the web mock's render.
in_section_step() {  # in_section_step <name> <rendered skill> <heading> <command>
  local name=$1 r=$2 h=$3 cmd=$4 sec="$WORK/sec.md" n i hdr=""
  section "$r" "$h" > "$sec"
  n=$(step_lists "$sec" "$WORK/sec-list")
  for ((i = 1; i <= n; i++)); do hdr+=$(bash_step "$WORK/sec-list.$i.md" "$cmd")$'\n'; done
  hdr=$(grep -v '^$' <<<"$hdr")
  out="section: $h"$'\n'"headers found: ${hdr:-none}"
  [[ -n "$hdr" ]] && ok || bad "$name: '$cmd' is a bash step block under '$h'"
  [[ -n "$hdr" ]] && ! grep -qvF '(in your own terminal)' <<<"$hdr" && ok \
    || bad "$name: the step for '$cmd' is marked (in your own terminal)"
}
in_section_step "hawthorne prep" "$WORK/r-web-hawthorne-SKILL.md" '## /hawthorne prep' 'hawthorne start'
in_section_step "moab plan" "$WORK/r-web-moab-SKILL.md" '## /moab plan' 'moab approve <campaign>'
in_section_step "moab checkin, re-plan" "$WORK/r-web-moab-SKILL.md" '## /moab checkin' 'moab approve <campaign>'
in_section_step "moab checkin, tonight" "$WORK/r-web-moab-SKILL.md" '## /moab checkin' 'moab start <campaign>'

# ---- Relaying the morning actions as printed (R23) -----------------------------------------------------------------
out=$(section "$WORK/r-web-hawthorne-SKILL.md" '## /hawthorne report' | flat)
hasF "/hawthorne report relays the step blocks" 'step blocks'
hasF "/hawthorne report: exactly as printed" 'exactly as printed'
out=$(section "$WORK/r-web-moab-SKILL.md" '## /moab checkin' | flat)
hasF "/moab checkin relays the report's step blocks" 'step blocks'
hasF "/moab checkin: as printed" 'as printed'

# ---- The ACTIONS_DIR key (R11) --------------------------------------------------------------------------------------
mkdir -p "$WORK/bare/kit"; printf 'KIT_NAME=bare-kit\n' > "$WORK/bare/kit/adapter.conf"
printf 'dir={{ACTIONS_DIR}}\n' > "$WORK/key.md"
for case in "bare|$WORK/bare/kit/adapter.conf|.agent/actions|default" "web|$WEB|.agent/actions|default" \
            "workspace|$WS|.agent/for-you|adapter"; do
  IFS='|' read -r who a want src <<<"$case"
  out=$(KIT_ADAPTER="$a" kit-info get ACTIONS_DIR 2>&1); rc=$?
  code "kit-info get ACTIONS_DIR on the $who adapter" 0; eq "the $who adapter's ACTIONS_DIR" "$out" "$want"
  out=$(KIT_ADAPTER="$a" kit-info 2>&1); has "the $who adapter's table row says $src" "^ACTIONS_DIR +$src +${want//./\\.}$"
  out=$(KIT_ADAPTER="$a" kit-info --json 2>&1)
  eq "--json on the $who adapter: ACTIONS_DIR is one string" "$(jq -r '.keys.ACTIONS_DIR | type' <<<"$out")" string
  eq "--json on the $who adapter: its value" "$(jq -r '.keys.ACTIONS_DIR' <<<"$out")" "$want"
  out=$(KIT_ADAPTER="$a" kit-info render "$WORK/key.md" 2>&1); rc=$?
  code "render fills {{ACTIONS_DIR}} on the $who adapter" 0; eq "with $want" "$out" "dir=$want"
done
out=$(KIT_ADAPTER="$WORK/bare/kit/adapter.conf" kit-info --json 2>&1)
order=$(jq -r '.keys | keys_unsorted | (index("PROPOSALS_DIR") // -1 | tostring) + " " + (index("ACTIONS_DIR") // -1 | tostring)' <<<"$out")
read -r ip ia <<<"$order"
(( ip >= 0 && ia > ip )) && ok || bad "ACTIONS_DIR comes after PROPOSALS_DIR in KA_KEYS order (indexes: $order)"
eq "the workspace mock sets ACTIONS_DIR once, to .agent/for-you" "$(grep -cx 'ACTIONS_DIR=.agent/for-you' "$WS")" 1

TAB=$'\t'
for fx in kit-info-defaults.tsv kit-info-full.tsv; do
  f="$CORE/tests/fixtures/$fx"
  eq "$fx holds 'ACTIONS_DIR<TAB>.agent/actions' once" "$(grep -cxF "ACTIONS_DIR$TAB.agent/actions" "$f")" 1
  lp=$(grep -n "^PROPOSALS_DIR$TAB" "$f" | cut -d: -f1); la=$(grep -n "^ACTIONS_DIR$TAB" "$f" | head -n1 | cut -d: -f1)
  (( ${la:-0} > ${lp:-0} && ${lp:-0} > 0 )) && ok || bad "$fx: ACTIONS_DIR's line comes after PROPOSALS_DIR's (lines ${lp:-none}, ${la:-none})"
done

AD="$CORE/ADAPTER.md"
la=$(grep -nE '^\| `ACTIONS_DIR` \| `\.agent/actions` \|' "$AD" | head -n1 | cut -d: -f1)
lp=$(grep -nE '^\| `PROPOSALS_DIR` \|' "$AD" | head -n1 | cut -d: -f1)
[[ -n "$la" ]] && ok || { out=$(grep -n 'PROPOSALS_DIR\|ACTIONS_DIR' "$AD"); bad "ADAPTER.md has the row | \`ACTIONS_DIR\` | \`.agent/actions\` | ..."; }
if [[ -n "$la" && -n "$lp" ]]; then
  lo=$(( la < lp ? la : lp )); hi=$(( la < lp ? lp : la ))
  between=$(sed -n "${lo},${hi}p" "$AD" | grep -cv '^|')
  eq "ADAPTER.md: the ACTIONS_DIR row is in PROPOSALS_DIR's table" "$between" 0
fi

# ---- The rest still passes (R24, R25) ------------------------------------------------------------------------------
for t in test-kit-info.sh test-clean.sh; do
  run "$CORE/tests/$t"; code "tests/$t passes" 0
done

finish

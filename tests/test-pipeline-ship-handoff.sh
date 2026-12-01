#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# core-pipeline-places T9 (R18, R25, R26; D-2 A): the ship skill's hand-off with HANDOFF_TEMPLATE.
# - R18, empty: on plain copies of both mocks (the web copy has HANDOFF_TEMPLATE unset), skills/ship/SKILL.md renders
#   as 0.4.0 did: its sum matches tests/fixtures/render-0.4.0.sha256, taken as tests/test-pipeline-isolation.sh says
#   (copy tests/mocks/<m>/kit to $WORK/copy-<m>/kit, render from a scratch directory outside any repo, replace every
#   $WORK by @WORK@ and every $CORE by @CORE@, each also in its `pwd -P` spelling, the longer first, and sha256sum).
# - R18, set, on a web scratch copy: the hand-off says to run `kit-status handoff <slug>`; there is no `git push`
#   block and no "Open the <unit>" step; the report, merge, cleanup and deploy steps remain; every step list in the
#   render passes steps_lint, and no {{ is left.
# - R18, set, on a workspace scratch copy: the same, and the workspace's "repeat the push" sentence, wherever the
#   render still holds it, comes before a line that sends the hand-off to `kit-status handoff <slug>`. The plan asked
#   for no "repeat the push" at all: docs/proposals/T9-test-writer.md says why that can't be met with one-marker
#   lines and the five names D-2 allows, and what this test takes instead.
# - Brief 1's reverse half: HANDOFF_TEMPLATE is named by the ship source, as {{?HANDOFF_TEMPLATE}} and
#   {{!HANDOFF_TEMPLATE}} lines.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE REVIEW_UNIT

LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"

KI="$CORE/bin/kit-info"
FIX="$CORE/tests/fixtures/render-0.4.0.sha256"
SRC="$CORE/skills/ship/SKILL.md"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes
WP=$(cd "$WORK" && pwd -P) || exit 2
CP=$(cd "$CORE" && pwd -P) || exit 2
mkdir -p "$WORK/scratch" "$WORK/out"
cd "$WORK/scratch" || exit 2
if [[ ! -f "$SRC" ]]; then out="no such file: $SRC"; bad "the core has skills/ship/SKILL.md"; finish; exit 1; fi

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }

# norm <file>: $WORK and $CORE replaced by fixed words, each in both spellings, the longer first (as T5's test does).
norm() {
  N_W=$WORK N_WP=$WP N_C=$CORE N_CP=$CP awk '
    function rep(s, f, t,   o, i) { if (f == "") return s; o = ""
      while ((i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } return o s }
    function both(s, a, b, t) { if (length(a) >= length(b)) return rep(rep(s, a, t), b, t); return rep(rep(s, b, t), a, t) }
    { s = $0
      if (length(ENVIRON["N_W"]) >= length(ENVIRON["N_C"])) { s = both(s, ENVIRON["N_WP"], ENVIRON["N_W"], "@WORK@"); s = both(s, ENVIRON["N_CP"], ENVIRON["N_C"], "@CORE@") }
      else { s = both(s, ENVIRON["N_CP"], ENVIRON["N_C"], "@CORE@"); s = both(s, ENVIRON["N_WP"], ENVIRON["N_W"], "@WORK@") }
      print s }' "$1"
}
# step_lists <file> <prefix>: each step list in <file> to <prefix>.<n>.md; prints how many (as T5's test does)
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
header_lines() { LC_ALL=C grep -cE '^[[:space:]]*\*\*Step ' "$1"; }
lists_ok() {  # lists_ok <label> <render>: every step list passes steps_lint, and every step header is in one
  local label=$1 r=$2 k i in_lists=0 pre
  pre="$WORK/steps-${label//[^A-Za-z0-9]/_}"
  k=$(step_lists "$r" "$pre")
  if (( k > 0 )); then ok; else out=$(cat "$r"); bad "$label: the render holds a step list"; fi
  for ((i = 1; i <= k; i++)); do
    run steps_lint "$pre.$i.md"
    code "$label: step list $i passes steps_lint" 0
    eq "$label: steps_lint prints nothing for step list $i" "$out" ""
    in_lists=$((in_lists + $(steps_count "$pre.$i.md")))
  done
  eq "$label: every step header is in a list that passes steps_lint" "$(header_lines "$r")" "$in_lists"
}
scratch_kit() {  # scratch_kit <name> <mock: web|workspace> [lines...]; prints the adapter.conf path
  local d="$WORK/$1" m=$2; shift 2
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
render() {  # render <label> <adapter> <out>: kit-info render of the ship source; exit 0, no {{ left
  local label=$1 a=$2 o=$3
  out=$(cd "$WORK/scratch" && KIT_ADAPTER="$a" "$KI" render "$SRC" "$o" 2>&1); rc=$?
  code "$label: kit-info render skills/ship/SKILL.md exits 0" 0
  [[ -f "$o" ]] || : > "$o"
  if grep -q '{{' "$o"; then out=$(grep -n '{{' "$o" | head -n 5); bad "$label: no {{ is left in the render"; else ok; fi
}
# step_of <file> <ERE>: the first step whose header matches, from its header to the --- that ends it
step_of() {
  RE=$2 LC_ALL=C awk 'f && /^---$/ {exit} !f && /^\*\*Step [0-9]+ / && $0 ~ ENVIRON["RE"] {f = 1} f' "$1"
}

# ---- R18, empty: both mocks render the ship skill as 0.4.0 did ------------------------------------------------------
for m in web workspace; do
  a=$(scratch_kit "copy-$m" "$m")
  run env KIT_ADAPTER="$a" "$KI" get HANDOFF_TEMPLATE
  eq "R18 ($m copy): HANDOFF_TEMPLATE is empty, as the fixture was taken" "$out" ""
  render "R18 ($m, empty)" "$a" "$WORK/out/$m-empty.md"
  sum=$(norm "$WORK/out/$m-empty.md" | sha256sum) || exit 2
  if [[ ! -f "$FIX" ]]; then out="no such file: $FIX"; bad "tests/fixtures/render-0.4.0.sha256 exists"; continue; fi
  want=$(awk -v n="$m/skills/ship/SKILL.md" 'substr($0, index($0, "  ") + 2) == n { print $1 }' "$FIX")
  out="computed: ${sum%% *}"$'\n'"fixture:  ${want:-(none)}"
  if [[ -n "$want" && "$want" == "${sum%% *}" ]]; then ok; else bad "R18 ($m, empty): skills/ship/SKILL.md renders byte for byte as 0.4.0 did"; fi
done

# ---- R18, set: the web scratch copy ---------------------------------------------------------------------------------
WEB_SET=$(scratch_kit web-set web 'HANDOFF_TEMPLATE=@KIT@/kit/handoff.txt')
run env KIT_ADAPTER="$WEB_SET" "$KI" get HANDOFF_TEMPLATE
eq "R18 (web, set): the scratch copy's HANDOFF_TEMPLATE is its handoff.txt" "$out" "$WORK/web-set/kit/handoff.txt"
# set_checks <label> <render>: what R18 asks of a render with the key set
set_checks() {
  local L=$1 f=$2 h
  out=$(cat "$f")
  hasF "$L: the hand-off says to run kit-status handoff <slug>" 'kit-status handoff <slug>'
  hasnt "$L: no git push block" '^[[:space:]]*git push'
  h=$(LC_ALL=C grep -E '^\*\*Step [0-9]+ ' "$f")
  out=$h; hasnt "$L: no \"Open the\" step" "^\*\*Step [0-9]+ $D Open the"
  out=$h; has "$L: the report step remains" "^\*\*Step [0-9]+ $D Report the open (PR|CR)\*\*"
  out=$(step_of "$f" "Report the open"); hasF "$L: and its block" 'kit-status mark <slug> pr-open'
  out=$h; has "$L: the merge step remains" "^\*\*Step [0-9]+ $D Report the merge\*\*"
  out=$(step_of "$f" "Report the merge"); hasF "$L: and its block" 'kit-status mark <slug> merged'
  out=$h; has "$L: the cleanup step remains" "^\*\*Step [0-9]+ $D Clean up merged worktrees\*\*"
  out=$h; has "$L: the deploy step remains" "^\*\*Step [0-9]+ $D Report a deploy\*\*"
  out=$(step_of "$f" "Report a deploy"); hasF "$L: and its block" 'kit-status mark <slug> deployed <stage>'
  lists_ok "$L" "$f"
}
render "R18 (web, set)" "$WEB_SET" "$WORK/out/web-set.md"
set_checks "R18 (web, set)" "$WORK/out/web-set.md"

# ---- R18, set: the workspace scratch copy ----------------------------------------------------------------------------
WS_SET=$(scratch_kit ws-set workspace 'HANDOFF_TEMPLATE=@KIT@/kit/morning-actions.txt')
render "R18 (workspace, set)" "$WS_SET" "$WORK/out/ws-set.md"
set_checks "R18 (workspace, set)" "$WORK/out/ws-set.md"
rp=$(grep -n 'repeat the push' "$WORK/out/ws-set.md" | tail -n 1 | cut -d: -f1)
ho=$(grep -nF 'kit-status handoff <slug>' "$WORK/out/ws-set.md" | tail -n 1 | cut -d: -f1)
out=$(grep -nE 'repeat the push|kit-status handoff' "$WORK/out/ws-set.md")
if [[ -z "$rp" ]]; then ok
elif [[ -n "$ho" ]] && (( ho > rp )); then ok
else bad "R18 (workspace, set): a 'repeat the push' sentence is followed by the line that sends the hand-off to kit-status handoff"; fi

# ---- Brief 1's reverse half ------------------------------------------------------------------------------------------
out=$(cat "$SRC")
has "brief 1: the ship source has a {{?HANDOFF_TEMPLATE}} line" '^\{\{\?HANDOFF_TEMPLATE\}\}'
has "brief 1: the ship source has a {{!HANDOFF_TEMPLATE}} line" '^\{\{!HANDOFF_TEMPLATE\}\}'
hasnt "the ship source stacks no condition on a HANDOFF_TEMPLATE line (one marker counts)" '^(\{\{[?!][A-Z_]+\}\})*\{\{[?!]HANDOFF_TEMPLATE\}\}\{\{[?!]|^(\{\{[?!][A-Z_]+\}\})+\{\{[?!]HANDOFF_TEMPLATE\}\}'

finish

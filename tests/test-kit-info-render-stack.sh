#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# core-0-6-1 T12 (tasks.md T11; R3-R5, D-1 A): template conditions stack, and the ship skill's three per-repo lines.
# - R3: a line with several leading {{?K}}/{{!K}} prefixes is kept only when every condition holds, with every prefix
#   stripped (no {{ left) and the rest still filled; {{?A}}{{!B}} in both orders; an unknown key in any prefix, the
#   second or third included and even after a failing condition, exits 2 naming it. Exhaustively: every sequence of
#   one to three prefixes over three keys, in all eight set/unset states, on both mocks.
# - R5: skills/ship/SKILL.md's three per-repo lines carry {{?WORKSPACE}}{{!AGENT_IN_PLACE}} (WORKSPACE first) and the
#   two in-place variants {{?WORKSPACE}}{{?AGENT_IN_PLACE}}. The workspace in-place render holds none of the three lines
#   and none of the strings tests/test-pipeline-isolation.sh:251-283 refuses, and has the variants; the workspace
#   worktree and caller renders keep the three lines and lack the variants; no web render has any of them.
# - R4 [PROPERTY]: at the defaults every agents/*.md and skills/*/SKILL.md render, on both mocks, matches
#   tests/fixtures/render-0.4.0.sha256, taken exactly as that fixture's header says.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE NOTIFY_CMD SANDBOX_PROBE_CMD EVIDENCE_DOCUMENTED HAWTHORNE_NOTIFY

KI="$CORE/bin/kit-info"
FIX="$CORE/tests/fixtures/render-0.4.0.sha256"
SHIP="$CORE/skills/ship/SKILL.md"
WP=$(cd "$WORK" && pwd -P) || exit 2
CP=$(cd "$CORE" && pwd -P) || exit 2
mkdir -p "$WORK/scratch" "$WORK/out" "$WORK/tpl"
cd "$WORK/scratch" || exit 2

# scratch_kit <name> <mock: web|workspace> [lines...]: a copy of a mock's kit with lines appended to adapter.conf (the
# last line of a key wins); prints the adapter.conf path
scratch_kit() {
  local d="$WORK/$1" m=$2; shift 2
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
# rend <adapter> <template>: out is the render's stdout, err its stderr, rc its exit; run from a scratch directory
rend() {
  out=$(cd "$WORK/scratch" && KIT_ADAPTER="$1" "$KI" render "$2" 2>"$WORK/err"); rc=$?
  err=$(cat "$WORK/err"); rout=$out
  if (( SHOW )); then printf '\n$ KIT_ADAPTER=%s kit-info render %s (exit %s)\n%s\n%s\n' "$1" "$2" "$rc" "$out" "$err"; fi
}
nobrace() {  # nobrace <label>: no {{ in the last render's stdout (rout: an eq in between may have replaced out)
  if grep -qF '{{' <<<"$rout"; then out=$(grep -nF '{{' <<<"$rout" | head -n 5); bad "$1: no {{ is printed"; else ok; fi
}
names() {  # names <label> <key>: err names the key, and rc is 2
  code "$1 exits 2" 2
  if grep -qF -- "$2" <<<"$err"; then ok; else out="stderr: $err"; bad "$1 names $2 on stderr"; fi
}
flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
short() { local o=$out; out="${o:0:400}..."; bad "$1"; out=$o; }
hasntF() { if grep -qiF -- "$2" <<<"$out"; then short "$1 (must not hold '$2', any case)"; else ok; fi; }
hasntE() { if grep -qiE -- "$2" <<<"$out"; then short "$1 (must not match /$2/, any case)"; else ok; fi; }
countX() {  # countX <label> <file> <exact line> <want>: how many lines of <file> are exactly <exact line>
  local n; n=$(grep -cxF -- "$3" "$2"); eq "$1" "$n" "$4"
}
countE() {  # countE <label> <file> <ERE> <want>
  local n; n=$(grep -cE -- "$3" "$2"); eq "$1" "$n" "$4"
}

A=NOTIFY_CMD B=SANDBOX_PROBE_CMD C=EVIDENCE_DOCUMENTED
KEYS=("$A" "$B" "$C")
# state_kit <mock> <bits>: a scratch kit with key k set (to a synthetic value) when bit k of <bits> is 1, else empty
state_kit() {
  local m=$1 s=$2 k lines=()
  for k in 0 1 2; do
    if (( (s >> k) & 1 )); then lines+=("${KEYS[$k]}=synthetic-value-$k"); else lines+=("${KEYS[$k]}="); fi
  done
  scratch_kit "state-$m-$s" "$m" "${lines[@]}"
}

for m in web workspace; do
  declare -A KIT=()
  for s in 0 1 2 3 4 5 6 7; do KIT[$s]=$(state_kit "$m" "$s"); done
  for s in 0 1 2 3 4 5 6 7; do
    run env KIT_ADAPTER="${KIT[$s]}" "$KI" get "$A"
    if (( s & 1 )); then eq "$m: state $s sets $A" "$out" synthetic-value-0; else eq "$m: state $s leaves $A empty" "$out" ""; fi
  done
  planner=$(KIT_ADAPTER="${KIT[0]}" "$KI" get AGENT_PLANNER) || exit 2

  # ---- R3: {{?A}}{{?B}} keeps the line only with both set ---------------------------------------------------------------
  t="$WORK/tpl/both.md"
  printf '%s\n' 'first line' "{{?$A}}{{?$B}}both set: kept for {{AGENT_PLANNER}}" 'last line' > "$t"
  for s in 0 1 2 3; do   # bits 0 and 1 are A and B; C is empty here
    rend "${KIT[$s]}" "$t"
    code "R3: $m {{?A}}{{?B}} (A=$((s & 1)) B=$(((s >> 1) & 1))) renders" 0
    if (( s == 3 )); then
      eq "R3: $m {{?A}}{{?B}} with both set keeps the line, every prefix stripped and the rest filled" "$out" \
        "first line"$'\n'"both set: kept for $planner"$'\n'"last line"
    else
      eq "R3: $m {{?A}}{{?B}} with A=$((s & 1)) B=$(((s >> 1) & 1)) drops the line" "$out" "first line"$'\n'"last line"
    fi
    nobrace "R3: $m {{?A}}{{?B}} (state $s)"
  done

  # ---- R3: {{?A}}{{!B}} in both orders --------------------------------------------------------------------------------
  for order in "{{?$A}}{{!$B}}" "{{!$B}}{{?$A}}"; do
    t="$WORK/tpl/mixed.md"
    printf '%s\n' 'first line' "${order}A set, B not" 'last line' > "$t"
    for s in 0 1 2 3; do
      rend "${KIT[$s]}" "$t"
      code "R3: $m $order (state $s) renders" 0
      if (( s == 1 )); then
        eq "R3: $m $order with A set and B empty keeps the line, both prefixes stripped" "$out" \
          "first line"$'\n'"A set, B not"$'\n'"last line"
      else
        eq "R3: $m $order with A=$((s & 1)) B=$(((s >> 1) & 1)) drops the line" "$out" "first line"$'\n'"last line"
      fi
      nobrace "R3: $m $order (state $s)"
    done
  done

  # ---- R3: an unknown key in any prefix exits 2, naming it ----------------------------------------------------------
  t="$WORK/tpl/typo2.md"; printf '%s\n' 'first line' "{{?$A}}{{?NOTIFY_CDM}}typo in the second prefix" > "$t"
  rend "${KIT[1]}" "$t"; names "R3: $m a typo in the second prefix, after a condition that holds," NOTIFY_CDM
  rend "${KIT[0]}" "$t"; names "R3: $m a typo in the second prefix, after a condition that fails," NOTIFY_CDM
  t="$WORK/tpl/typo2b.md"; printf '%s\n' "{{!$A}}{{!SANDBOX_PROBE_CDM}}typo in a second {{!}} prefix" > "$t"
  rend "${KIT[0]}" "$t"; names "R3: $m a typo in a second {{!}} prefix" SANDBOX_PROBE_CDM
  rend "${KIT[1]}" "$t"; names "R3: $m a typo in a second {{!}} prefix, after a condition that fails," SANDBOX_PROBE_CDM
  t="$WORK/tpl/typo3.md"; printf '%s\n' "{{?$A}}{{!$B}}{{?EVIDENCE_DOCUMENTEDD}}typo in the third prefix" > "$t"
  rend "${KIT[1]}" "$t"; names "R3: $m a typo in the third prefix" EVIDENCE_DOCUMENTEDD
  t="$WORK/tpl/typo1.md"; printf '%s\n' "{{?NOTIFY_CDM}}{{?$A}}typo in the first prefix" > "$t"
  rend "${KIT[1]}" "$t"; names "R3: $m a typo in the first of two prefixes" NOTIFY_CDM

  # ---- R3, exhaustively: every sequence of 1-3 prefixes over A, B and C, in every set/unset state -------------------
  TOK=('?0' '!0' '?1' '!1' '?2' '!2')
  SEQS=()
  for x in "${TOK[@]}"; do
    SEQS+=("$x")
    for y in "${TOK[@]}"; do
      SEQS+=("$x $y")
      for z in "${TOK[@]}"; do SEQS+=("$x $y $z"); done
    done
  done
  t="$WORK/tpl/all.md"; : > "$t"
  for i in "${!SEQS[@]}"; do
    p=""
    for tok in ${SEQS[$i]}; do p+="{{${tok:0:1}${KEYS[${tok:1:1}]}}}"; done
    printf '%sline %d (%s)\n' "$p" "$i" "${SEQS[$i]}" >> "$t"
  done
  for s in 0 1 2 3 4 5 6 7; do
    want=""
    for i in "${!SEQS[@]}"; do
      keep=1
      for tok in ${SEQS[$i]}; do
        set_=$(( (s >> ${tok:1:1}) & 1 ))
        if [[ "${tok:0:1}" == '?' ]]; then (( set_ )) || keep=0; else (( set_ )) && keep=0; fi
      done
      (( keep )) && want+="line $i (${SEQS[$i]})"$'\n'
    done
    want=${want%$'\n'}
    rend "${KIT[$s]}" "$t"
    code "R3 (all ${#SEQS[@]} prefix sequences): $m state $s renders" 0
    if [[ "$out" == "$want" ]]; then ok; else
      out=$(diff <(printf '%s\n' "$want") <(printf '%s\n' "$out") | head -n 12)
      bad "R3 (all ${#SEQS[@]} prefix sequences): $m state $s keeps exactly the lines whose every condition holds (diff: want < > got)"
    fi
    nobrace "R3 (all prefix sequences): $m state $s"
  done
  unset KIT
done

# ---- R5: the ship skill's three per-repo lines ------------------------------------------------------------------------
L10='This repo is a workspace of several git repos. Every git step below (the clean tree, the branch, the worktrees, the merges, the cleanup) happens in each repo the spec changes, never only at the workspace root.'
L87="   Merge in each repo, and run the kit's checks in each repo."
L173='Do this in each repo: one section in the script per repo, each starting with a `cd` into that repo.'
V10="the clean tree, the branch, each task's commits"   # design §2: the in-place variant of :10
V87="^[[:space:]]*Run the kit's checks in each repo\\.\$"  # design §2: the in-place variant of :87
PRE_RE='^(\{\{[?!][A-Z][A-Z0-9_]*\}\})+'

# The source: each line's prefixes, WORKSPACE first.
src_prefix() {  # src_prefix <text after the prefixes, exact>: the prefixes of each source line with that text
  awk -v want="$1" '{ l = $0; p = ""
    while (match(l, /^\{\{[?!][A-Z][A-Z0-9_]*\}\}/)) { p = p substr(l, 1, RLENGTH); l = substr(l, RLENGTH + 1) }
    if (l == want) print p }' "$SHIP"
}
for pair in "10|$L10" "87|$L87" "173|$L173"; do
  n=${pair%%|*} text=${pair#*|}
  out=$(src_prefix "$text")
  eq "R5: the ship skill's :$n line is gated {{?WORKSPACE}}{{!AGENT_IN_PLACE}}, WORKSPACE first" "$out" '{{?WORKSPACE}}{{!AGENT_IN_PLACE}}'
done
out=$(grep -F -- "$V10" "$SHIP" | sed -E "s/($PRE_RE).*/\\1/")
eq "R5: the ship skill's in-place variant of :10 is gated {{?WORKSPACE}}{{?AGENT_IN_PLACE}}" "$out" '{{?WORKSPACE}}{{?AGENT_IN_PLACE}}'
out=$(sed -E "s/$PRE_RE//" "$SHIP" | grep -cE -- "$V87")
eq "R5: the ship skill has one in-place variant of :87" "$out" 1
out=$(grep -E -- "${PRE_RE}[[:space:]]*Run the kit's checks in each repo\\.\$" "$SHIP" | sed -E "s/($PRE_RE).*/\\1/")
eq "R5: the ship skill's in-place variant of :87 is gated {{?WORKSPACE}}{{?AGENT_IN_PLACE}}" "$out" '{{?WORKSPACE}}{{?AGENT_IN_PLACE}}'

# The renders.
for m in web workspace; do
  for v in worktree none caller; do
    a=$(scratch_kit "ship-$m-$v" "$m" "AGENT_ISOLATION=$v")
    r="$WORK/out/ship-$m-$v.md"
    out=$(cd "$WORK/scratch" && KIT_ADAPTER="$a" "$KI" render "$SHIP" "$r" 2>&1); rc=$?
    code "R5: $m $v: the ship skill renders" 0
    [[ -f "$r" ]] || : > "$r"
    if grep -qF '{{' "$r"; then out=$(grep -nF '{{' "$r" | head -n 5); bad "R5: $m $v: no {{ is left in the ship render"; else ok; fi
    if [[ "$m" == workspace && "$v" != none ]]; then w3=1 wv=0; elif [[ "$m" == workspace ]]; then w3=0 wv=1; else w3=0 wv=0; fi
    countX "R5: $m $v: the ship render's :10 line ($w3 wanted)" "$r" "$L10" "$w3"
    countX "R5: $m $v: the ship render's :87 line ($w3 wanted)" "$r" "$L87" "$w3"
    countX "R5: $m $v: the ship render's :173 line ($w3 wanted)" "$r" "$L173" "$w3"
    out=$(grep -cF -- "$V10" "$r"); eq "R5: $m $v: the ship render's in-place variant of :10 ($wv wanted)" "$out" "$wv"
    countE "R5: $m $v: the ship render's in-place variant of :87 ($wv wanted)" "$r" "$V87" "$wv"
  done
done
# The in-place workspace render holds none of what tests/test-pipeline-isolation.sh:251-283 refuses.
out=$(flat < "$WORK/out/ship-workspace-none.md")
hasntF "R5: workspace none: ship isn't described as in an isolated worktree" 'isolated worktree'
hasntF "R5: workspace none: ship names no worktree branch of the agents'" 'your worktree branch'
hasntF "R5: workspace none: ship has no fan-out" 'at most 5 in flight'
hasntF "R5: workspace none: ship has no scratch worktree" 'scratch worktree'
hasntF "R5: workspace none: ship has no worktree cleanup step" 'Clean up merged worktrees'
hasntE "R5: workspace none: ship merges no task branches" 'merge[a-z]* (finished |the )?task(.s)? branch'
hasntF "R5: workspace none: ship hands over no worktree cleanup script" 'git worktree remove'
hasntF "R5: workspace none: ship's workspace line names no worktrees or merges" 'the worktrees, the merges, the cleanup'
hasntF "R5: workspace none: ship has no per-repo merge" 'Merge in each repo'
hasntF "R5: workspace none: ship has no per-repo cleanup script section" 'one section in the script per repo'

# ---- R4 [PROPERTY]: every default render matches the fixture, on both mocks -------------------------------------------
# norm <file>: the file with $WORK and $CORE replaced by @WORK@ and @CORE@, each in both spellings, the longer first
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
SOURCES=()
for f in "$CORE"/agents/*.md "$CORE"/skills/*/SKILL.md; do [[ -f "$f" ]] && SOURCES+=("${f#"$CORE/"}"); done
if (( ${#SOURCES[@]} == 0 )); then out=""; bad "R4: the core has agents/*.md and skills/*/SKILL.md"; fi
if [[ ! -f "$FIX" ]]; then
  out="no such file: $FIX"; bad "R4: tests/fixtures/render-0.4.0.sha256 exists"
else
  want=$(grep -vE '^[[:space:]]*(#|$)' "$FIX")
  n=0
  for m in web workspace; do
    a=$(scratch_kit "copy-$m" "$m")
    for s in "${SOURCES[@]}"; do
      o="$WORK/out/default-$m/$s"; mkdir -p "${o%/*}"
      out=$(cd "$WORK/scratch" && KIT_ADAPTER="$a" "$KI" render "$CORE/$s" "$o" 2>&1); rc=$?
      code "R4: $m default: $s renders" 0
      [[ -f "$o" ]] || : > "$o"
      sum=$(norm "$o" | sha256sum) || exit 2
      sum=${sum%% *}
      w=$(awk -v n="$m/$s" 'substr($0, index($0, "  ") + 2) == n { print $1 }' <<<"$want")
      n=$((n + 1))
      out="computed: $sum  $m/$s"$'\n'"fixture:  ${w:-(none)}"
      if [[ -n "$w" && "$w" == "$sum" ]]; then ok; else bad "R4: $m/$s renders at the defaults byte for byte as the fixture says"; fi
    done
  done
  eq "R4: the fixture has one sum for each source on each mock" "$(grep -c . <<<"$want")" "$n"
fi

finish

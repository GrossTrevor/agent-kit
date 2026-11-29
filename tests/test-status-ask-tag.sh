#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes with * [ and ()
# core-status-people T8 (R12, R13, R14, R18-R20; D-1 A): the [ask: <who>] tag, and the skills naming the decide floor.
# On scratch copies of both mocks (mocks/web, one repo on branch trunk; mocks/workspace, specs at a workspace root
# outside any repo), with KIT_STATUS_NOW and git's dates fixed, as tests/test-status-answer-label.sh runs them:
# - R12: tests/fixtures/status-decisions-0.4.0.txt's fixed log, which carries no tag, still gives every output there
#   byte for byte, on both committed mocks. Its sections are read as they are; this file never regenerates it.
# - R13: an open [ask: Pat] entry (the earliest-blocking) next to an open untagged one. --line and the detail screen
#   count one waiting on you (/decide <slug> (1 open, first D-2)) and say "get D-1 answered by Pat"; with Pat's entry
#   the only one open, nothing sends the user to /decide; the report names it as Pat's, and keeps 0.4.0's line for the
#   other. [ask: user], and [ask: demo-user] under USER_LABEL=demo-user, count as the user's; [ask: demo-user] under
#   the default label is someone else's.
# - R12: the tag stays out of the question text (decision list, its --json, the detail screen), and decision add takes
#   a brief whose header carries it, keeps it in the header, and still refuses the same brief again as already asked.
# - R14: on both mocks' default renders (kit-info render with the committed adapters), section 6 of the decide skill
#   and "Decide or park" of the hawthorne skill say hawthorne decide refuses the four (confidence, the recommendation,
#   the deferral, [ask:]) and name the brief's Confidence: line as required; their step lists still pass steps_lint.
# Reads no docs/specs/ of the core. Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output,
# KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git and kit-status print physical paths
COREP=$(cd "$CORE" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-11-20T09:00:00Z
export GIT_AUTHOR_DATE=2026-11-18T08:00:00Z GIT_COMMITTER_DATE=2026-11-18T08:00:00Z
unset KIT_ADAPTER HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
KS="$CORE/bin/kit-status"
FIX="$CORE/tests/fixtures/status-decisions-0.4.0.txt"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasX() { if grep -qxF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the line '$2')"; fi; }

# ---- Scratch kits and places, as tests/test-status-answer-label.sh makes them --------------------------------------
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
place() {  # place <dir> <mock>: a scratch checkout in that mock's shape; sets PS (its specs dir, relative)
  local d=$1
  if [[ "$2" == web ]]; then
    new_git "$d" trunk; mkdir -p "$d/.kit"; printf 'BASE_BRANCH=trunk\n' > "$d/.kit/mock.conf"
    printf '.agent/\n' >> "$d/.git/info/exclude"; git -C "$d" add .kit; git -C "$d" commit -qm kit
    PS=docs/specs
  else
    mkdir -p "$d/.wskit" "$d/src"; printf 'BASE_BRANCH=trunk\n' > "$d/.wskit/kit.conf"; new_git "$d/src/pkga" trunk
    PS=specs
  fi
}
spec_in() {  # spec_in <adapter> <root> <slug> <log file>: requirements, a three-task plan and the log, then init and sync
  local a=$1 r=$2 slug=$3
  mkdir -p "$r/$PS/$slug"
  printf '# %s\n\nSynthetic.\n' "$slug" > "$r/$PS/$slug/requirements.md"
  printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | name the synthetic module |' '| T2 | M | T1 | - | lay out the synthetic files |' \
    '| T3 | S | - | - | keep the synthetic flag |' > "$r/$PS/$slug/plan.md"
  cp "$4" "$r/$PS/$slug/decisions.md"
  if [[ -d "$r/.git" ]]; then git -C "$r" add "$PS"; git -C "$r" commit -qm "spec $slug"; fi
  (cd "$r" && KIT_ADAPTER="$a" "$KS" init "$slug" >/dev/null 2>&1 && KIT_ADAPTER="$a" "$KS" sync "$slug" >/dev/null 2>&1) \
    || { out="kit-status init/sync $slug in $r"; bad "fixture: the $slug spec is set up"; }
}
ks() {  # ks <adapter> <root> <args...>: kit-status there; stdout and stderr in $out, the exit in $rc
  local a=$1 r=$2; shift 2
  out=$(cd "$r" && KIT_ADAPTER="$a" "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\nexit %s\n' "$*" "$r" "$out" "$rc"; fi
  return 0
}
norm() {  # norm <file> <root>: the file with the scratch root, $WORK and the core's path replaced by fixed words
  N_R=$2 N_W=$WORK N_C=$CORE N_CP=$COREP awk '
    function rep(s, f, t,   o, i) { if (f == "") return s; o = ""
      while ((i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } return o s }
    { print rep(rep(rep(rep($0, ENVIRON["N_R"], "@ROOT@"), ENVIRON["N_W"], "@WORK@"), ENVIRON["N_CP"], "@CORE@"), ENVIRON["N_C"], "@CORE@") }' "$1"
}

# =====================================================================================================================
# R12: with no tag anywhere, every output is 0.4.0's, byte for byte (the fixture's sections, read as they are)
# =====================================================================================================================
SLUG=answer-demo
ANSWER='B, the nested layout, answered in the fixture.'
fsec() { awk -v k="$2" '/^@@ / { on = ($2 == k) } on' "$1"; }  # fsec <file> <key>: that section, marker line included
# scenario <section> <mock> <adapter> <scratch name>: the fixture's scenario, on the fixture's own @@ log, printed as the
# fixture prints it
scenario() {
  local sec=$1 m=$2 a=$3 r="$WORK/$4" k f o
  place "$r" "$m"; awk '/^@@ / { on = ($2 == "log"); next } on' "$FIX" > "$WORK/$4.log.md"
  spec_in "$a" "$r" "$SLUG" "$WORK/$4.log.md"
  printf '%s\n' "$ANSWER" > "$WORK/$4.answer.md"
  f="$WORK/$4.raw"
  one() {  # one <key> <args...>
    k=$1; shift
    (cd "$r" && KIT_ADAPTER="$a" "$KS" "$@") > "$f" 2>&1; o=$?
    printf '@@ %s/%s exit=%s $ kit-status %s\n' "$sec" "$k" "$o" "$*"
    norm "$f" "$r"
  }
  one detail "$SLUG"
  one line "$SLUG" --line
  one json "$SLUG" --json
  one list decision list "$SLUG"
  one list-json decision list "$SLUG" --json
  one show decision show "$SLUG" D-1
  one report --report
  one check --check "$SLUG"
  (cd "$r" && KIT_ADAPTER="$a" "$KS" decision answer "$SLUG" D-1 --status decided --answer-file "$WORK/$4.answer.md" --at 2026-11-19) > "$f" 2>&1; o=$?
  printf '@@ %s/answered-log exit=%s $ kit-status decision answer %s D-1 --status decided --answer-file <f> --at 2026-11-19\n' "$sec" "$o" "$SLUG"
  norm "$r/$PS/$SLUG/decisions.md" "$r"
}
KEYS=(detail line json list list-json show report check answered-log)
if [[ ! -f "$FIX" ]]; then
  out="no such file: $FIX"; bad "tests/fixtures/status-decisions-0.4.0.txt exists"
else
  awk '/^@@ / { on = ($2 == "log"); next } on' "$FIX" > "$WORK/fix-log.md"
  out=$(grep -c '\[ask:' "$WORK/fix-log.md"); eq "fixture: the fixed log carries no [ask:] tag" "$out" 0
  out=$(grep -c '^### D-[0-9]*:' "$WORK/fix-log.md"); eq "fixture: the fixed log has its four entries" "$out" 4
  for v in web:"$WEB" workspace:"$WS"; do
    m=${v%%:*}; a=${v#*:}
    scenario "$m" "$m" "$a" "r12-$m" > "$WORK/live-$m.txt"
    for k in "${KEYS[@]}"; do
      fsec "$FIX" "$m/$k" > "$WORK/want.txt"; fsec "$WORK/live-$m.txt" "$m/$k" > "$WORK/got.txt"
      if [[ ! -s "$WORK/want.txt" ]]; then out="no @@ $m/$k section in $FIX"; bad "R12 ($m): the fixture has $m/$k"; continue; fi
      if cmp -s "$WORK/want.txt" "$WORK/got.txt"; then ok
      else out=$(diff "$WORK/want.txt" "$WORK/got.txt"); bad "R12 ($m): $k is byte for byte the fixture (0.4.0's output)"; fi
    done
  done
fi

# =====================================================================================================================
# R13: [ask: <who>] routes an open entry away from "waiting on you"
# =====================================================================================================================
SLUG=ask-demo
TITLE=$SLUG  # the title kit-status init gives a spec: its slug
Q1='Which cache does T1 use?' Q2='Which layout does T2 use?' Q3='Which flag does T3 keep?'
# ask_log <tag on D-1, or ""> <D-2: open|decided>: D-1 blocks T1 (the earliest-blocking), D-2 blocks T2
ask_log() {
  local tag=${1:+  $1}
  printf '%s\n' "# Decisions $D ask-demo" '' 'Who each open question is for (synthetic).' ''
  printf '### D-1: %s  [blocks: T1]  [reversible: yes]%s\n' "$Q1" "$tag"
  printf '%s\n' '**Status:** open · **Raised:** 2026-11-18 by planner' '**Why it matters now:** T1 reads the cache.' \
    '**Context:** a scratch spec in a test (synthetic).' '**Options:**' "  A. the small cache $D cheap" "  B. the large cache $D faster" \
    '**Recommendation:** A because it is cheap. Confidence: medium.' \
    '  What would change it: a bigger load. If it turns out wrong: swap the cache.' '**Timeline impact:** none.' ''
  printf '### D-2: %s  [blocks: T2]  [reversible: yes]\n' "$Q2"
  if [[ "$2" == open ]]; then printf '%s\n' '**Status:** open · **Raised:** 2026-11-18 by planner'
  else printf '%s\n' '**Status:** decided · **Raised:** 2026-11-16 by planner · **Decided:** 2026-11-17' '**Answer (user):** A, flat.' '**Unblocked:** T2'; fi
  printf '%s\n' '**Why it matters now:** T2 lays out the files.' '**Context:** a scratch spec in a test (synthetic).' '**Options:**' \
    "  A. flat $D small" "  B. nested $D scales" '**Recommendation:** A because it is small. Confidence: high.' \
    '  What would change it: more files. If it turns out wrong: move them.' '**Timeline impact:** none.'
}
n=0
setup() {  # setup <mock> <adapter> <tag> <open|decided>: a fresh scratch place with that log; sets R and AA
  n=$((n + 1)); R="$WORK/ask-$n-$1"; AA=$2
  place "$R" "$1"; ask_log "$3" "$4" > "$WORK/ask-$n.md"; spec_in "$AA" "$R" "$SLUG" "$WORK/ask-$n.md"
}
section_lines() {  # section_lines <report> <heading>: the lines under **<heading>**, up to the blank line
  awk -v h="**$2**" '$0 == h { on = 1; next } on && $0 == "" { exit } on' <<<"$1"
}

for v in web:"$WEB" workspace:"$WS"; do
  m=${v%%:*}; a=${v#*:}
  AD=$(mkkit "demo-$m" "$m" USER_LABEL=demo-user)

  # ---- [ask: Pat] (the earliest-blocking) next to an untagged open entry
  setup "$m" "$a" '[ask: Pat]' open
  L="R13 ($m, [ask: Pat] and an untagged entry)"
  ks "$AA" "$R" "$SLUG" --line
  has "$L: --line counts one waiting on you" ' · 1 decision waiting on you( · |$)'
  hasnt "$L: --line doesn't count Pat's" '2 decisions waiting on you'
  hasF "$L: --line says get D-1 answered by Pat" 'get D-1 answered by Pat'
  hasF "$L: --line's next sends you to /decide for the untagged one only" "next: you $D /decide $SLUG (1 open, first D-2)"
  ks "$AA" "$R" "$SLUG"
  hasX "$L: the detail screen's Next counts one, the untagged one" "Next: you $D /decide $SLUG (1 open, first D-2)"
  hasF "$L: the detail screen says get D-1 answered by Pat" 'get D-1 answered by Pat'
  hasnt "$L: the detail screen keeps the tag out of the question" '\[ask:'
  ks "$AA" "$R" "$SLUG" --json
  eq "$L: --json's next is the untagged one" "$(jq -r '.next.action' <<<"$out" 2>&1)" "/decide $SLUG (1 open, first D-2)"
  ks "$AA" "$R" --report --no-record; rep=$out
  l=$(grep -F -- "$Q1" <<<"$rep")
  out=$rep; if [[ "$l" == *Pat* ]]; then ok; else bad "$L: the report names D-1's question as Pat's"; fi
  out=$(section_lines "$rep" 'Decisions or help needed')
  hasX "$L: the report keeps 0.4.0's line for the untagged one" "- $TITLE: $Q2"
  out=$rep; hasnt "$L: the report keeps the tag out" '\[ask:'

  # ---- R12: the question text, decision list and decision add
  ks "$AA" "$R" decision list "$SLUG"
  hasX "$L: decision list shows D-1's question without the tag" "$SLUG D-1  open  [blocks: T1]  [reversible: yes]  $Q1"
  hasnt "$L: decision list never shows the tag" '\[ask:'
  ks "$AA" "$R" decision list "$SLUG" --json; js=$out
  eq "$L: decision list --json: D-1's question has no tag" "$(jq -r '.[] | select(.id == "D-1") | .question' <<<"$js" 2>&1)" "$Q1"
  eq "$L: decision list --json: D-1 still blocks T1" "$(jq -c '.[] | select(.id == "D-1") | .blocks' <<<"$js" 2>&1)" '["T1"]'
  eq "$L: decision list --json: D-1 is still reversible: yes" "$(jq -r '.[] | select(.id == "D-1") | .reversible' <<<"$js" 2>&1)" 'yes'
  printf '%s\n' "### D-?: $Q3  [blocks: T3]  [reversible: yes]  [ask: Pat]" '**Why it matters now:** T3 touches the flag.' \
    '**Context:** a scratch spec in a test (synthetic).' '**Options:**' "  A. keep it $D nothing to do" "  B. drop it $D a migration" \
    '**Recommendation:** A because it costs nothing. Confidence: high.' \
    '  What would change it: nothing. If it turns out wrong: drop it later.' '**Timeline impact:** none.' > "$WORK/tagged.md"
  ks "$AA" "$R" decision add "$SLUG" --file "$WORK/tagged.md" --by planner
  code "$L: decision add takes a header carrying [ask: Pat]" 0
  has "$L: and adds it as D-3" '^D-3 added'
  out=$(grep -E '^### D-3:' "$R/$PS/$SLUG/decisions.md")
  hasX "$L: the log keeps the tag in D-3's header" "### D-3: $Q3  [blocks: T3]  [reversible: yes]  [ask: Pat]"
  ks "$AA" "$R" decision list "$SLUG" --json
  eq "$L: D-3's question has no tag" "$(jq -r '.[] | select(.id == "D-3") | .question' <<<"$out" 2>&1)" "$Q3"
  ks "$AA" "$R" decision add "$SLUG" --file "$WORK/tagged.md" --by planner
  code "$L: adding the same tagged brief again is refused" 2
  has "$L: as already asked (D-3)" 'already asked: D-3 \(open\)'
  ks "$AA" "$R" "$SLUG" --line
  hasF "$L: with D-3 Pat's too, --line still counts one waiting on you" ' · 1 decision waiting on you'

  # ---- [ask: Pat] the only open entry: nothing sends the user to /decide
  setup "$m" "$a" '[ask: Pat]' decided
  L="R13 ($m, [ask: Pat] the only open entry)"
  ks "$AA" "$R" "$SLUG" --line
  hasnt "$L: --line has nothing waiting on you" 'waiting on you'
  hasF "$L: --line says get D-1 answered by Pat" 'get D-1 answered by Pat'
  hasnt "$L: --line doesn't send you to /decide" '/decide'
  ks "$AA" "$R" "$SLUG"
  hasnt "$L: the detail screen doesn't send you to /decide" '^Next: .*/decide'
  hasF "$L: the detail screen says get D-1 answered by Pat" 'get D-1 answered by Pat'
  ks "$AA" "$R" "$SLUG" --json
  out=$(jq -r '.next.action' <<<"$out" 2>&1); hasnt "$L: --json's next isn't /decide" '/decide'
  ks "$AA" "$R" --report --no-record; rep=$out
  l=$(grep -F -- "$Q1" <<<"$rep")
  out=$rep; if [[ "$l" == *Pat* ]]; then ok; else bad "$L: the report names D-1's question as Pat's"; fi

  # ---- The user's own tag: [ask: user], and [ask: demo-user] under USER_LABEL=demo-user
  for c in "user:$a:[ask: user]" "demo-user:$AD:[ask: demo-user]"; do
    lab=${c%%:*}; rest=${c#*:}; aa=${rest%%:*}; tag=${rest#*:}
    setup "$m" "$aa" "$tag" open
    L="R13 ($m, USER_LABEL=$lab, $tag)"
    ks "$AA" "$R" "$SLUG" --line
    has "$L: --line counts both as waiting on you" ' · 2 decisions waiting on you( · |$)'
    hasF "$L: next is /decide for both" "next: you $D /decide $SLUG (2 open, first D-1)"
    hasnt "$L: no one else is named" 'answered by'
    ks "$AA" "$R" "$SLUG"
    hasX "$L: the detail screen's Next counts both" "Next: you $D /decide $SLUG (2 open, first D-1)"
    hasnt "$L: the detail screen names no one else" 'answered by'
  done

  # ---- [ask: demo-user] when the label in force is user: someone else's
  setup "$m" "$a" '[ask: demo-user]' open
  L="R13 ($m, USER_LABEL=user, [ask: demo-user])"
  ks "$AA" "$R" "$SLUG" --line
  has "$L: --line counts one waiting on you" ' · 1 decision waiting on you( · |$)'
  hasF "$L: --line says get D-1 answered by demo-user" 'get D-1 answered by demo-user'
  hasF "$L: next is the untagged one" "next: you $D /decide $SLUG (1 open, first D-2)"
done

# =====================================================================================================================
# R14: the skills say the script owns the floor (both mocks' default renders)
# =====================================================================================================================
LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"
flat() { tr '\n' ' ' | tr -s ' \t' ' '; }  # prose wraps mid-phrase
# heading_section <file> <heading line>: from that heading to the next heading of the same or a higher level, exclusive
heading_section() {
  awk -v h="$2" '
    function level(s) { return match(s, /^#+ /) ? RLENGTH - 1 : 0 }
    found && level($0) > 0 && level($0) <= lvl { exit }
    !found && $0 == h { found = 1; lvl = level($0) }
    found { print }' "$1"
}
# step_lists <file> <prefix>: each step list in <file> to <prefix>.<n>.md; prints how many (as test-steps-docs.sh)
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
mkdir -p "$WORK/render"
for v in web:"$WEB" workspace:"$WS"; do
  m=${v%%:*}; a=${v#*:}
  for s in decide hawthorne; do
    r="$WORK/render/$m-$s.md"
    out=$(cd "$WORK/render" && KIT_ADAPTER="$a" "$CORE/bin/kit-info" render "$CORE/skills/$s/SKILL.md" "$r" 2>&1); rc=$?
    code "R14 ($m): the $s skill renders" 0
    if [[ "$s" == decide ]]; then h='## 6. What an overnight run decided'; else h='### Decide or park'; fi
    sec=$(heading_section "$r" "$h" | flat)
    out=$sec; L="R14 ($m, $s skill, \"$h\")"
    if [[ -n "$sec" ]]; then ok; else out=$(grep -n '^#' "$r"); bad "$L: the section is there"; fi
    low=$(tr '[:upper:]' '[:lower:]' <<<"$sec")
    out=$low
    has "$L: names hawthorne decide" 'hawthorne decide'
    has "$L: says it refuses" 'refus'
    has "$L: refuses on confidence (only high or medium)" 'confidence'
    has "$L: names high and medium" 'high.{0,40}medium|medium.{0,40}high'
    has "$L: refuses an option other than the brief's recommendation" 'recommendation'
    has "$L: refuses the deferral" 'defer'
    has "$L: refuses an [ask:] naming someone else" '\[ask:'
    out=$sec
    hasF "$L: names the Confidence: line" 'Confidence:'
    out=$low
    has "$L: as required" 'required|mandatory|must|needs'
    k=$(step_lists "$r" "$WORK/render/$m-$s-steps")
    if [[ "$s" == hawthorne ]]; then
      if (( k >= 1 )); then ok; else out=$(grep -n 'Step' "$r"); bad "R14 ($m): the hawthorne skill still holds a step list"; fi
    fi
    for (( i = 1; i <= k; i++ )); do
      run steps_lint "$WORK/render/$m-$s-steps.$i.md"
      code "R14 ($m): the $s skill's step list $i passes steps_lint" 0
      eq "R14 ($m): steps_lint prints nothing for the $s skill's step list $i" "$out" ""
    done
  done
done

finish

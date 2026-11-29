#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes with * and ()
# core-status-people T4 (R2-R5, R19, R20): who answered a decision. The label decision answer writes, and the
# labels, legacy forms and bare status lines the reader takes. On scratch copies of both mocks (mocks/web, one repo;
# mocks/workspace, specs at a workspace root outside any repo), with KIT_STATUS_NOW and git's dates fixed:
# - R2: with USER_LABEL unset (the workspace mock; the web mock with its USER_LABEL line dropped) and at its written-out
#   default (the web mock as committed), every output of tests/fixtures/status-decisions-0.4.0.txt and the log after
#   one decision answer are byte for byte the fixture. With USER_LABEL=demo-user the answer carries
#   **Answer (demo-user):** and nothing else in the log differs; a bad label (a b) writes **Answer (user):**.
# - R3: **Answer (Pat):**, **Answer (Pat, 2026-11-20):**, **Answer (Pat Q, via chat):** and a bare
#   "**Status:** decided 2026-11-21 (B)" entry are decided: no --check MISMATCH, decided with their dates in
#   decision list --json, and in the report's Done lines. **Answer ():**, **Answer (9x):** and an unclosed
#   **Answer (Pat, 2026-11-20:** are still "decided, but has no recorded answer".
# - R4: user and the USER_LABEL in force read as the user, hawthorne in any case as a run: their report lines are
#   0.4.0's and their decision list --json entries carry 0.4.0's keys only. Anyone else (Pat; demo-user when it isn't
#   the label in force) is named in the report.
# - R5 (F-17): with USER_LABEL=demo-user, the run guard (hooks/hawthorne-guard.sh, fed a Bash call as
#   tests/stub-claude.sh's guard does, in a scratch run's checkout) refuses kit-status decision answer and allows
#   decision list; lib/hawthorne/policy.sh names neither "Answer (user)" nor USER_LABEL.
# The fixture is made by this file: `bash tests/test-status-answer-label.sh --render` prints it, from the code as it
# was when T4 started (0.4.0 with core-pipeline-places T11 and core-status-people T2). It reads no docs/specs/ of
# the core. Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git and kit-status print physical paths
COREP=$(cd "$CORE" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-11-20T09:00:00Z
export GIT_AUTHOR_DATE=2026-11-18T08:00:00Z GIT_COMMITTER_DATE=2026-11-18T08:00:00Z
unset KIT_ADAPTER HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
KS="$CORE/bin/kit-status"
GUARD="$CORE/hooks/hawthorne-guard.sh"
FIX="$CORE/tests/fixtures/status-decisions-0.4.0.txt"
SLUG=answer-demo
ANSWER='B, the nested layout, answered in the fixture.'
RENDER=0; [[ "${1:-}" == --render ]] && RENDER=1

# ---- Scratch kits and places ----------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock> <drop USER_LABEL: 0|1> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2 drop=$3 a; shift 3
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  a="$d/kit/adapter.conf"
  if (( drop )); then grep -v '^USER_LABEL=' "$a" > "$a.new"; mv "$a.new" "$a"; fi
  (( $# == 0 )) || printf '%s\n' "$@" >> "$a"
  printf '%s\n' "$a"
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
# norm <file> <root>: the file with the scratch root, $WORK and the core's path replaced by fixed words. Literal.
norm() {
  N_R=$2 N_W=$WORK N_C=$CORE N_CP=$COREP awk '
    function rep(s, f, t,   o, i) { if (f == "") return s; o = ""
      while ((i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } return o s }
    { print rep(rep(rep(rep($0, ENVIRON["N_R"], "@ROOT@"), ENVIRON["N_W"], "@WORK@"), ENVIRON["N_CP"], "@CORE@"), ENVIRON["N_C"], "@CORE@") }' "$1"
}
entry() {  # entry <decisions.md> <D-id>: that entry's lines
  awk -v h="### $2:" 'index($0, h) == 1 { on = 1; print; next } /^### D-[0-9]+:/ { on = 0 } on' "$1"
}
done_lines() {  # done_lines <report text>: the lines under **Done**, up to the blank line
  awk '$0 == "**Done**" { on = 1; next } on && $0 == "" { exit } on' <<<"$1"
}

# ---- The fixed log (the fixture's "@@ log" section): 0.4.0's own labels only, no legacy form, no [ask:] tag ------------
fixed_log() {
  cat <<'EOF'
# Decisions — answer-demo

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide answer-demo`.

### D-1: Which layout does T2 use?  [blocks: T2]  [reversible: yes]
**Status:** open · **Raised:** 2026-11-18 by planner
**Why it matters now:** T2 lays out the files, and moving them later means rework.
**Context:** a scratch spec in a test (synthetic).
**Options:**
  A. the flat layout — small, nothing ruled out
  B. the nested layout — larger, scales further
**Recommendation:** B because it scales. Confidence: medium.
  What would change it: a smaller scope. If it turns out wrong: move the files back.
**Timeline impact:** none.

### D-2: Which name does T1 use?  [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-16 by planner · **Decided:** 2026-11-17
**Answer (user):** A, the short name.
**Unblocked:** T1
**Why it matters now:** T1 names the module.
**Context:** a scratch spec in a test (synthetic).
**Options:**
  A. the short name — cheap
  B. the long name — clearer
**Recommendation:** A because it is cheaper. Confidence: high.
  What would change it: a clash. If it turns out wrong: rename it.
**Timeline impact:** none.

### D-3: Does T3 keep the old flag?  [blocks: T3]  [reversible: yes]
**Status:** decided-by-hawthorne · **Raised:** 2026-11-16 by planner · **Decided:** 2026-11-18
**Answer (Hawthorne, review in the morning):** A, keep it, inside the rules.
  Removing it would break the synthetic callers.
**Unblocked:** T3
**Why it matters now:** T3 touches the flag.
**Context:** a scratch spec in a test (synthetic).
**Options:**
  A. keep it — nothing to do
  B. drop it — a migration
**Recommendation:** A because it costs nothing. Confidence: high.
  What would change it: nothing. If it turns out wrong: drop it later.
**Timeline impact:** none.

### D-4: Is a migration guide needed?  [blocks: review]  [reversible: yes]
**Status:** deferred-with-default · **Raised:** 2026-11-16 by planner · **Deferred:** 2026-11-18
**Deferred (user):** the default: no guide.
**Unblocked:** nothing else
**Why it matters now:** review reads the guide.
**Context:** a scratch spec in a test (synthetic).
**Options:**
  A. no guide — nothing to write
  B. a guide — an hour
**Recommendation:** A because nothing migrates. Confidence: high.
  What would change it: a breaking change. If it turns out wrong: write one.
**Timeline impact:** none.
EOF
}

# ---- The fixture's scenario ---------------------------------------------------------------------------------------
# scenario <section> <mock> <adapter> <scratch name>: the outputs, each as "@@ <section>/<key> exit=<n> $ <command>"
# then its stdout and stderr, paths fixed. Prints them; the scratch checkout is kept at $WORK/<scratch name>.
scenario() {
  local sec=$1 m=$2 a=$3 r="$WORK/$4" k f o
  place "$r" "$m"; fixed_log > "$WORK/$4.log.md"; spec_in "$a" "$r" "$SLUG" "$WORK/$4.log.md"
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
header() {
  cat <<'EOF'
kit-status's decision outputs as 0.4.0 renders them (core-status-people R2, R12), read by
tests/test-status-answer-label.sh (T4) and later core-status-people tests (T8). Lines before the first "@@ " line are
commentary. "@@ log" holds the fixed log. Each "@@ <mock>/<output> exit=<n> $ <command>" line starts one output, which
runs, stdout then stderr, to the next "@@ " line, byte for byte. How it is made: on a scratch checkout of each mock
(the web mock: one repo on branch trunk; the workspace mock: specs/ at a workspace root with src/pkga), the spec
answer-demo (requirements.md, a three-task plan, and the fixed log as its decisions.md: one open entry, one answered by
the user, one by Hawthorne, one deferred) is init'ed and synced with KIT_STATUS_NOW=2026-11-20T09:00:00Z and git's
dates fixed, then each command runs from the root. The last output is the log after answering D-1. The scratch root
is written @ROOT@, the test's temporary directory @WORK@ and the core's directory @CORE@.
Regenerate, from the repo root: bash tests/test-status-answer-label.sh --render > tests/fixtures/status-decisions-0.4.0.txt
Taken from the code as it was when core-status-people T4 started. A later spec that changes one of these outputs on
purpose updates this file in the same commit. Synthetic data only.
EOF
}
if (( RENDER )); then
  header; printf '@@ log\n'; fixed_log
  scenario web web "$CORE/tests/mocks/web/kit/adapter.conf" render-web
  scenario workspace workspace "$CORE/tests/mocks/workspace/kit/adapter.conf" render-workspace
  if [[ -n "${KEEP:-}" ]]; then echo "kept $WORK" >&2; else rm -rf "$WORK"; fi
  exit 0
fi

# ================================================================================================================
# R2: the default is 0.4.0, byte for byte
# ================================================================================================================
fsec() {  # fsec <file> <key>: that section of a rendered file, marker line included, exactly
  awk -v k="$2" '/^@@ / { on = ($2 == k) } on' "$1"
}
KEYS=(detail line json list list-json show report check answered-log)
# compare <label> <section> <live file> [<expected file>]: each output of the live render against the fixture's
compare() {
  local L=$1 s=$2 live=$3 exp=${4:-$FIX} k
  for k in "${KEYS[@]}"; do
    fsec "$exp" "$s/$k" > "$WORK/want.txt"; fsec "$live" "$s/$k" > "$WORK/got.txt"
    if [[ ! -s "$WORK/want.txt" ]]; then out="no @@ $s/$k section in $exp"; bad "$L: the fixture has $s/$k"; continue; fi
    if cmp -s "$WORK/want.txt" "$WORK/got.txt"; then ok
    else out=$(diff "$WORK/want.txt" "$WORK/got.txt"); bad "$L: $k is byte for byte the fixture (0.4.0's output)"; fi
  done
}
if [[ ! -f "$FIX" ]]; then
  out="no such file: $FIX"; bad "tests/fixtures/status-decisions-0.4.0.txt exists"
else
  awk '/^@@ / { on = ($2 == "log"); next } on' "$FIX" > "$WORK/fix-log.md"
  fixed_log > "$WORK/log.md"
  if cmp -s "$WORK/fix-log.md" "$WORK/log.md"; then ok; else out=$(diff "$WORK/fix-log.md" "$WORK/log.md"); bad "the fixture's @@ log is this file's fixed log"; fi
fi
WEB_COMMITTED="$CORE/tests/mocks/web/kit/adapter.conf"
WS_COMMITTED="$CORE/tests/mocks/workspace/kit/adapter.conf"
WEB_UNSET=$(mkkit web-unset web 1)
WEB_DEMO=$(mkkit web-demo web 0 USER_LABEL=demo-user)
WS_DEMO=$(mkkit ws-demo workspace 0 USER_LABEL=demo-user)
WEB_BAD=$(mkkit web-bad web 0 'USER_LABEL=a b')
WS_BAD=$(mkkit ws-bad workspace 0 'USER_LABEL=a b')
out=$(grep -c '^USER_LABEL=' "$WEB_UNSET"); eq "fixture: the unset web copy has no USER_LABEL line" "$out" 0

if [[ -f "$FIX" ]]; then
  scenario web web "$WEB_COMMITTED" s-web > "$WORK/live-web.txt"
  compare "R2 (web, USER_LABEL=user as committed)" web "$WORK/live-web.txt"
  scenario web web "$WEB_UNSET" s-web-unset > "$WORK/live-web-unset.txt"
  compare "R2 (web, USER_LABEL unset)" web "$WORK/live-web-unset.txt"
  scenario workspace workspace "$WS_COMMITTED" s-ws > "$WORK/live-ws.txt"
  compare "R2 (workspace, USER_LABEL unset)" workspace "$WORK/live-ws.txt"
  out=$(grep -c '^USER_LABEL=' "$WS_COMMITTED"); eq "fixture: the workspace mock sets no USER_LABEL" "$out" 0

  # ---- R2: USER_LABEL=demo-user. The answer carries it, and nothing else in the log differs from the default's.
  # R4: before the answer every output is the fixture's too, because the log's own (user) still reads as the user.
  for v in web:web:"$WEB_DEMO" workspace:workspace:"$WS_DEMO"; do
    s=${v%%:*}; rest=${v#*:}; m=${rest%%:*}; a=${rest#*:}
    scenario "$s" "$m" "$a" "s-$s-demo" > "$WORK/live-$s-demo.txt"
    fsec "$FIX" "$s/answered-log" > "$WORK/want-$s.txt"
    FROM="**Answer (user):** $ANSWER" TO="**Answer (demo-user):** $ANSWER" awk '$0 == ENVIRON["FROM"] && !n { print ENVIRON["TO"]; n = 1; next } { print }' "$WORK/want-$s.txt" > "$WORK/want-$s-demo.txt"
    if cmp -s "$WORK/want-$s.txt" "$WORK/want-$s-demo.txt"; then out=""; bad "fixture: the $s answered log holds the default's answer line"; fi
    fsec "$WORK/live-$s-demo.txt" "$s/answered-log" > "$WORK/got-$s-demo.txt"
    if cmp -s "$WORK/want-$s-demo.txt" "$WORK/got-$s-demo.txt"; then ok
    else out=$(diff "$WORK/want-$s-demo.txt" "$WORK/got-$s-demo.txt"); bad "R2 ($s, USER_LABEL=demo-user): the log is the default's with **Answer (demo-user):** on D-1's answer, and nothing else"; fi
    e=$(entry "$WORK/s-$s-demo/$PS/$SLUG/decisions.md" D-1)  # PS: the specs dir scenario's place set
    out=$e; has "R2 ($s, USER_LABEL=demo-user): D-1 carries **Answer (demo-user):**" '^\*\*Answer \(demo-user\):\*\* B, the nested layout, answered in the fixture\.$'
    hasnt "R2 ($s, USER_LABEL=demo-user): and not (user)" '^\*\*Answer \(user\):\*\*'
    KEYS=(detail line json list list-json show report check)
    compare "R4 ($s, USER_LABEL=demo-user): (user) entries still read as the user, so" "$s" "$WORK/live-$s-demo.txt"
    KEYS=(detail line json list list-json show report check answered-log)
  done

  # ---- A bad label (a b): the writer falls back to user, so the whole render is the fixture's.
  scenario web web "$WEB_BAD" s-web-bad > "$WORK/live-web-bad.txt"
  compare "bad USER_LABEL (web, 'a b')" web "$WORK/live-web-bad.txt"
  scenario workspace workspace "$WS_BAD" s-ws-bad > "$WORK/live-ws-bad.txt"
  compare "bad USER_LABEL (workspace, 'a b')" workspace "$WORK/live-ws-bad.txt"
  e=$(entry "$WORK/s-web-bad/docs/specs/$SLUG/decisions.md" D-1)
  out=$e; has "bad USER_LABEL: D-1 carries **Answer (user):**" '^\*\*Answer \(user\):\*\* B, the nested layout'
  hasnt "bad USER_LABEL: never the bad label" 'Answer \(a b\)'
fi

# ================================================================================================================
# R3: legacy forms read as decided; R3's other side; R4: who answered
# ================================================================================================================
legacy_log() {
  cat <<'EOF'
# Decisions — legacy-demo

Kept from an older kit, as it was written there.

### D-1: Which store does T1 read?  [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-12
**Answer (Pat):** A, the local store.
**Unblocked:** T1
**Why it matters now:** synthetic.

### D-2: Which format does T2 write?  [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-20
**Answer (Pat, 2026-11-20):** B, the plain format.
**Unblocked:** T2
**Why it matters now:** synthetic.

### D-3: Does T3 log its retries?  [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-14
**Answer (Pat Q, via chat):** A, log them.
**Unblocked:** T3
**Why it matters now:** synthetic.

### D-4: Is the old report kept for review?  [blocks: review]  [reversible: yes]
**Status:** decided 2026-11-21 (B)
**Why it matters now:** synthetic.
**Options:**
  A. drop it — less to read
  B. keep it — a second opinion
EOF
}
unclear_log() {
  cat <<'EOF'
# Decisions — unclear-demo

Answers no reader can attribute.

### D-1: Which cache does T1 use?  [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-12
**Answer ():** A, the small cache.
**Unblocked:** T1

### D-2: Which port does T2 take?  [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-12
**Answer (9x):** B, the higher port.
**Unblocked:** T2

### D-3: Does T3 retry once?  [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-12
**Answer (Pat, 2026-11-20:** A, once.
**Unblocked:** T3
EOF
}
who_log() {
  cat <<'EOF'
# Decisions — who-demo

Who answered each, as a reader sees it.

### D-1: Is the first synthetic question settled?  [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-11
**Answer (user):** A.
**Unblocked:** T1

### D-2: Is the second synthetic question settled?  [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-12
**Answer (demo-user):** A.
**Unblocked:** T1

### D-3: Is the third synthetic question settled?  [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-13
**Answer (hawthorne):** A.
**Unblocked:** T2

### D-4: Is the fourth synthetic question settled?  [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-14
**Answer (Hawthorne):** A.
**Unblocked:** T2

### D-5: Is the fifth synthetic question settled?  [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-15
**Answer (HAWTHORNE):** A.
**Unblocked:** T3

### D-6: Is the sixth synthetic question settled?  [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-10 by planner · **Decided:** 2026-11-16
**Answer (Pat):** A.
**Unblocked:** T3
EOF
}
legacy_log > "$WORK/legacy.md"; unclear_log > "$WORK/unclear.md"; who_log > "$WORK/who.md"
KEYS0='["blocks","blocks_text","decided","id","num","question","raised","rank","reversible","spec","status"]'
plain() { printf '%s: decision made on "%s"' "$1" "$2"; }  # 0.4.0's report line, which names nobody

for v in web:"$WEB_COMMITTED" workspace:"$WS_COMMITTED"; do
  m=${v%%:*}; a=${v#*:}
  # ---- R3: the legacy forms
  R="$WORK/legacy-$m"; place "$R" "$m"; spec_in "$a" "$R" legacy-demo "$WORK/legacy.md"
  ks "$a" "$R" --check legacy-demo
  hasnt "R3 ($m): --check has no MISMATCH for the legacy entries" '^MISMATCH'
  code "R3 ($m): --check exits 0" 0
  ks "$a" "$R" decision list legacy-demo --json; js=$out
  eq "R3 ($m): (Pat) is decided, with its date" "$(jq -r '.[] | select(.id == "D-1") | "\(.status) \(.decided)"' <<<"$js" 2>&1)" 'decided 2026-11-12'
  eq "R3 ($m): (Pat, 2026-11-20) is decided, with its date" "$(jq -r '.[] | select(.id == "D-2") | "\(.status) \(.decided)"' <<<"$js" 2>&1)" 'decided 2026-11-20'
  eq "R3 ($m): (Pat Q, via chat) is decided, with its date" "$(jq -r '.[] | select(.id == "D-3") | "\(.status) \(.decided)"' <<<"$js" 2>&1)" 'decided 2026-11-14'
  eq "R3 ($m): the bare 'decided 2026-11-21 (B)' status is decided on 2026-11-21" "$(jq -r '.[] | select(.id == "D-4") | "\(.status) \(.decided)"' <<<"$js" 2>&1)" 'decided 2026-11-21'
  ks "$a" "$R" --report --no-record; rep=$(done_lines "$out")
  for q in 'Which store does T1 read?' 'Which format does T2 write?' 'Does T3 log its retries?' 'Is the old report kept for review?'; do
    l=$(grep -F -- "\"$q\"" <<<"$rep")
    if [[ "$l" == *"decision made"* ]]; then ok
    else out=$rep; bad "R3 ($m): the report's Done lines have the decision \"$q\""; fi
  done

  # ---- R3, the other side: still no recorded answer
  R="$WORK/unclear-$m"; place "$R" "$m"; spec_in "$a" "$R" unclear-demo "$WORK/unclear.md"
  ks "$a" "$R" --check unclear-demo
  code "R3 other side ($m): --check exits 1" 1
  has "R3 other side ($m): (): no recorded answer" '^MISMATCH  unclear-demo: D-1 is decided, but has no recorded answer$'
  has "R3 other side ($m): (9x): no recorded answer" '^MISMATCH  unclear-demo: D-2 is decided, but has no recorded answer$'
  has "R3 other side ($m): an unclosed (Pat, 2026-11-20: no recorded answer" '^MISMATCH  unclear-demo: D-3 is decided, but has no recorded answer$'
  has "R3 other side ($m): three mismatches, no more" '^CHECK: 3 mismatches, '

  # ---- R4: who answered, with the default label and with USER_LABEL=demo-user
  for lab in user demo-user; do
    if [[ "$lab" == user ]]; then aa=$a; else aa=$([[ $m == web ]] && echo "$WEB_DEMO" || echo "$WS_DEMO"); fi
    R="$WORK/who-$m-$lab"; place "$R" "$m"; spec_in "$aa" "$R" who-demo "$WORK/who.md"
    L="R4 ($m, USER_LABEL=$lab)"
    ks "$aa" "$R" --check who-demo
    hasnt "$L: --check has no MISMATCH for any label R1 allows" '^MISMATCH'
    ks "$aa" "$R" --report --no-record; rep=$(done_lines "$out")
    for n in first third fourth fifth; do  # (user), (hawthorne), (Hawthorne), (HAWTHORNE): the user and a run
      want=$(plain who-demo "Is the $n synthetic question settled?")
      if grep -qxF -- "- $want" <<<"$rep"; then ok; else out=$rep; bad "$L: the $n entry's report line is 0.4.0's, naming nobody"; fi
    done
    l=$(grep -F 'sixth synthetic question' <<<"$rep")
    out=$rep; if [[ "$l" == *Pat* ]]; then ok; else bad "$L: Pat is named on the sixth entry's report line"; fi
    l=$(grep -F 'second synthetic question' <<<"$rep")
    if [[ "$lab" == demo-user ]]; then
      want=$(plain who-demo "Is the second synthetic question settled?")
      if [[ "$l" == "- $want" ]]; then ok; else out=$rep; bad "$L: (demo-user), the label in force, reads as the user: 0.4.0's line"; fi
    else
      if [[ "$l" == *demo-user* ]]; then ok; else out=$rep; bad "$L: (demo-user) isn't the label in force, so it is someone else, named"; fi
    fi
    ks "$aa" "$R" decision list who-demo --json; js=$out
    for d in D-1 D-3 D-4 D-5; do
      eq "$L: $d (the user or a run) has 0.4.0's keys only in decision list --json" "$(jq -c --arg d "$d" '.[] | select(.id == $d) | keys' <<<"$js" 2>&1)" "$KEYS0"
    done
    ks "$aa" "$R" decision show who-demo D-6
    has "$L: /decide's decision show names Pat" '^\*\*Answer \(Pat\):\*\* A\.$'
  done
done

# ================================================================================================================
# R5 (F-17): the run guard still refuses the lead's decision answer, whatever USER_LABEL is
# ================================================================================================================
# guard <adapter> <cwd> <command>: the run guard's answer to a Bash call there, as tests/stub-claude.sh asks it
guard() {
  jq -cn --arg c "$3" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' > "$WORK/guard.json"
  out=$(cd "$2" && KIT_ADAPTER="$1" HAWTHORNE_RUN=scratch "$GUARD" < "$WORK/guard.json" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ guard %s  (in %s)\n%s\nexit %s\n' "$3" "$2" "$out" "$rc"; fi
  return 0
}
printf 'A, inside the rules.\n' > "$WORK/guard-answer.md"
LONG=Abcdefghijklmnopqrstuvwxyzabcdef  # 32 characters, the most R1 allows
for v in web:web "workspace:workspace"; do
  m=${v%%:*}
  for lab in demo-user Pat.Q_1 hawthorne "$LONG"; do
    a=$(mkkit "guard-$m-$lab" "$m" 0 "USER_LABEL=$lab")
    R="$WORK/run-$m-$lab"; place "$R" "$m"; fixed_log > "$WORK/run.md"; spec_in "$a" "$R" "$SLUG" "$WORK/run.md"
    mkdir -p "$R/.agent/hawthorne"; printf 'scratch\n' > "$R/.agent/hawthorne/current"
    L="R5 ($m, USER_LABEL=$lab)"
    guard "$a" "$R" "kit-status decision answer $SLUG D-1 --status decided --answer-file $WORK/guard-answer.md"
    code "$L: the guard refuses kit-status decision answer" 2
    has "$L: as answering a decision as the user" 'answering a decision as the user'
    guard "$a" "$R" "cd $R && kit-status decision answer $SLUG D-1 --status decided --answer-file $WORK/guard-answer.md"
    code "$L: and after a cd" 2
    guard "$a" "$R" "kit-status decision answer $SLUG D-1 --status decided --answer 'A, inside the rules.'"
    code "$L: and with --answer" 2
    guard "$a" "$R" "kit-status decision list $SLUG"
    code "$L: kit-status decision list is allowed" 0
    ks "$a" "$R" decision show "$SLUG" D-1
    has "$L: and nothing was answered" '^\*\*Status:\*\* open '
  done
done
if [[ -f "$CORE/lib/hawthorne/policy.sh" ]]; then ok; else out=""; bad "R5: lib/hawthorne/policy.sh exists"; fi
hits=$(grep -nF -e 'Answer (user)' -e 'USER_LABEL' "$CORE/lib/hawthorne/policy.sh"); grc=$?
eq "R5: lib/hawthorne/policy.sh names neither 'Answer (user)' nor USER_LABEL (grep exit 1, nothing found)" "$grc:$hits" "1:"

finish

#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes with backticks and *
# The decision log's Unblocked text and the confirmation of a Hawthorne answer (core-0.3.1 K-1 and K-2; R22-R24,
# design §8). On a scratch spec in each mock (mocks/web, one repo; mocks/workspace, specs at a workspace root), with
# every brief and answer written as a file:
#   1. K-1: `[blocks: core 0.3.1]` answers "Unblocked: core 0.3.1", in the command's output and on the entry's
#      **Unblocked:** line, never "core, 0.3.1". The same on the cross-cutting "repo" log, which has no tasks.
#   2. K-1: `[blocks: T3, T4 follow-up; M2]` is three items: T3, T4 follow-up and M2.
#   3. K-1: an item one of whose tokens another open decision holds is under "Still waiting", not "Unblocked".
#   4. K-2: confirming a decided-by-hawthorne entry leaves one **Decided:** (the user's date, on the status line) and
#      one **Unblocked:**, with the user's answer above Hawthorne's, and Hawthorne's answer kept whole as history.
#   5. Unchanged from 0.3.0 (passes before and after T15): which tasks are blocked and by what, the decisions' token
#      lists and ranks, "Marked blocked by hand" (matched on tokens), --check's "isn't a task" note, and the dates
#      of plain answers.
#   6. R24: an existing decisions.md isn't rewritten. Every byte outside the answered entry stays as it was, old
#      entries that already carry K-1's or K-2's damage included, and reading commands change nothing.
# Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_STATUS_NOW=2026-11-18T09:00:00Z
KS="$CORE/bin/kit-status"

brief() {  # brief <file> <question> <blocks>: a complete brief, as an agent writes one
  cat > "$1" <<EOF
### D-0: $2  [blocks: $3]  [reversible: yes]
**Why it matters now:** a synthetic fixture needs an answer before its tasks start.
**Context:** a scratch spec in a test (synthetic).
**Options:**
  A. the first option — cheap, nothing ruled out
  B. the second option — dearer, nothing ruled out
**Recommendation:** A because it is cheaper. Confidence: high.
  What would change it: a cost we didn't know. If it turns out wrong: answer again with a new entry.
**Timeline impact:** none.
EOF
}
entry() {  # entry <decisions.md> <D-id>: that entry's lines
  awk -v h="### $2:" 'index($0, h) == 1 { on = 1; print; next } /^### D-[0-9]+:/ { on = 0 } on' "$1"
}
outside() {  # outside <decisions.md> <D-id>: the file with that entry's lines replaced by one marker
  awk -v h="### $2:" 'index($0, h) == 1 { skip = 1; print "<<entry>>"; next } /^### D-[0-9]+:/ { skip = 0 } !skip' "$1"
}
line_of() {  # line_of <text> <fixed string>: the first line number holding it, or 0
  local n; n=$(grep -nF -- "$2" <<<"$1" | head -n1 | cut -d: -f1); echo "${n:-0}"
}
count_of() {  # count_of <text> <fixed string>: how many times it occurs
  local n; n=$(grep -oF -- "$2" <<<"$1" | wc -l); echo "$((n))"
}
kept_old() {  # kept_old <label>: $log still starts with the old log, byte for byte (uses $L and $log)
  if cmp -s <(head -c "$(wc -c < "$WORK/$L-old.md")" "$log") "$WORK/$L-old.md"; then ok; else out=$(cat "$log"); bad "$1"; fi
}
plan() {  # plan <specs dir> <slug>: requirements and a five-task plan
  mkdir -p "$1/$2"
  printf '# %s\n\nSynthetic.\n' "$2" > "$1/$2/requirements.md"
  { printf '# Plan\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    local t; for t in T1 T2 T3 T4 T5; do printf '| %s | S | - | - | synthetic goal %s |\n' "$t" "$t"; done
  } > "$1/$2/plan.md"
}
# An existing log, written before 0.3.1: two old entries that already carry K-1's and K-2's damage, and a line
# with trailing blanks. None of it may change (R24).
old_log() {  # old_log <path>
  cat > "$1" <<'EOF'
# Decisions — demo

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide demo`.

### D-1: Which release line goes first?  [blocks: core 0.3.1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-01 by web-planner · **Decided:** 2026-11-02
**Answer (user):** A, the patch line.
**Unblocked:** core, 0.3.1
**Why it matters now:** synthetic.
**Context:** synthetic fixture, kept as it was.
**Options:**
  A. the patch line — small
  B. the minor line — larger
**Recommendation:** A because it is smaller. Confidence: high.
  What would change it: nothing. If it turns out wrong: a new entry.
**Timeline impact:** none.

### D-2: Keep the old layout?  [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-01 by web-planner · **Decided:** 2026-11-03 · **Decided:** 2026-11-04
**Answer (user):** A.
**Unblocked:** T2
**Answer (Hawthorne, review in the morning):** A, inside the rules.
**Unblocked:** T2
**Why it matters now:** synthetic.
**Context:** synthetic fixture.
**Options:**
  A. keep it — nothing to do
  B. change it — a migration
**Recommendation:** A because it costs nothing. Confidence: high.
  What would change it: nothing. If it turns out wrong: a new entry.
**Timeline impact:** none.
EOF
}

suite() {  # suite <label> <adapter> <root> <specs dir, relative>: every case on one mock
  local L=$1 R=$3 S=$4 log before after e st js
  export KIT_ADAPTER=$2
  cd "$R" || exit 2
  plan "$S" demo; plan "$S" items
  old_log "$S/demo/decisions.md"; cp "$S/demo/decisions.md" "$WORK/$L-old.md"
  if [[ -e "$R/.git" ]]; then git add "$S"; git commit -qm "specs"; fi
  run "$KS" init demo; code "$L: init demo" 0; run "$KS" sync demo; code "$L: sync demo" 0
  run "$KS" init items; code "$L: init items" 0; run "$KS" sync items; code "$L: sync items" 0
  log="$R/$S/demo/decisions.md"

  brief "$WORK/b3.md" "Which core release ships first?" "core 0.3.1"
  brief "$WORK/b4.md" "Which items go together?" "T3, T4 follow-up; M2"
  brief "$WORK/b5.md" "Does T4 wait for the vendor?" "T4"
  brief "$WORK/b6.md" "Which name does T5 use?" "T5"
  brief "$WORK/b7.md" "Is T9 still planned?" "T9 later"
  for e in 3 4 5 6 7; do run "$KS" decision add demo --file "$WORK/b$e.md" --by t14; code "$L: D-$e added" 0; has "$L: as D-$e" "^D-$e added"; done
  kept_old "$L: adding entries keeps the old log's bytes"

  # ---- 5. unchanged from 0.3.0: the task view while D-3 … D-7 are open
  run "$KS" demo --json; js=$out
  eq "$L: tasks blocked by open decisions (0.3.0)" "$(jq -c '.tasks | map({id, eff, waiting})' <<<"$js")" \
    '[{"id":"T1","eff":"pending","waiting":[]},{"id":"T2","eff":"pending","waiting":[]},{"id":"T3","eff":"blocked","waiting":["D-4"]},{"id":"T4","eff":"blocked","waiting":["D-4","D-5"]},{"id":"T5","eff":"blocked","waiting":["D-6"]}]'
  eq "$L: the decisions' tokens and ranks (0.3.0)" "$(jq -c '.decisions | map({id, blocks, rank})' <<<"$js")" \
    '[{"id":"D-2","blocks":["T2"],"rank":2.001},{"id":"D-4","blocks":["T3","T4","follow-up;","M2"],"rank":2.002},{"id":"D-5","blocks":["T4"],"rank":2.003},{"id":"D-6","blocks":["T5"],"rank":2.004},{"id":"D-1","blocks":["core","0.3.1"],"rank":9},{"id":"D-3","blocks":["core","0.3.1"],"rank":9},{"id":"D-7","blocks":["T9","later"],"rank":9}]'
  eq "$L: ready tasks (0.3.0)" "$(jq -c '.ready' <<<"$js")" '["T1","T2"]'
  eq "$L: blocked count (0.3.0)" "$(jq -c '.counts.blocked' <<<"$js")" 3
  run "$KS" demo
  has "$L: the text view shows T3 blocked" '^  blocked  T3  S  synthetic goal T3$'
  has "$L: and T4" '^  blocked  T4  S  synthetic goal T4$'; has "$L: and T5" '^  blocked  T5  S  synthetic goal T5$'
  has "$L: T1 pending" '^  pending  T1  S  synthetic goal T1$'
  run "$KS" --check demo
  has "$L: --check names a token that isn't a task (0.3.0)" 'D-7 blocks T9, which isn.t a task in this plan'
  hasnt "$L: and not the item's other word" 'blocks later'

  # ---- 1. K-1 on a spec: [blocks: core 0.3.1]
  printf 'A, the patch line first.\n' > "$WORK/a3.md"
  before=$(outside "$log" D-3)
  run "$KS" decision answer demo D-3 --status decided --answer-file "$WORK/a3.md" --at 2026-11-19
  code "$L: D-3 answered" 0
  has "$L: K-1 output: Unblocked: core 0.3.1" '^Unblocked: core 0\.3\.1$'
  hasnt "$L: K-1 output: never split on the blank" 'core, 0\.3\.1'
  e=$(entry "$log" D-3)
  out=$e; has "$L: K-1 log: **Unblocked:** core 0.3.1" '^\*\*Unblocked:\*\* core 0\.3\.1$'
  hasnt "$L: K-1 log: never core, 0.3.1" 'core, 0\.3\.1'
  eq "$L: D-3's status line (0.3.0)" "$(grep '^\*\*Status:\*\*' <<<"$e")" '**Status:** decided · **Raised:** 2026-11-18 by t14 · **Decided:** 2026-11-19'
  after=$(outside "$log" D-3); eq "$L: R24: answering D-3 changes nothing outside it" "$after" "$before"

  # ---- 3. K-1: an item another open decision holds (D-5 holds T4) is still waiting
  printf 'A, together.\n' > "$WORK/a4.md"
  before=$(outside "$log" D-4)
  run "$KS" decision answer demo D-4 --status decided --answer-file "$WORK/a4.md" --at 2026-11-19
  code "$L: D-4 answered" 0
  has "$L: K-1 output: the free items" '^Unblocked: T3, M2$'
  has "$L: K-1 output: the held item is still waiting, as written" '^Still waiting: T4 follow-up \(still waiting on D-5\)$'
  hasnt "$L: K-1 output: no stray token" 'follow-up;'
  e=$(entry "$log" D-4)
  out=$e; has "$L: K-1 log: the free items" '^\*\*Unblocked:\*\* T3, M2$'
  after=$(outside "$log" D-4); eq "$L: R24: answering D-4 changes nothing outside it" "$after" "$before"
  run "$KS" demo --json; js=$out
  eq "$L: after D-4, T4 still waits on D-5 (0.3.0)" "$(jq -c '.tasks | map({id, eff, waiting})' <<<"$js")" \
    '[{"id":"T1","eff":"pending","waiting":[]},{"id":"T2","eff":"pending","waiting":[]},{"id":"T3","eff":"pending","waiting":[]},{"id":"T4","eff":"blocked","waiting":["D-5"]},{"id":"T5","eff":"blocked","waiting":["D-6"]}]'

  # ---- 4. K-2: Hawthorne answers D-6 overnight, then the user confirms it
  printf 'A, the short name, inside the rules.\nThe longer name clashes with T2.\n' > "$WORK/h6.md"
  printf 'A, confirmed: the short name.\n' > "$WORK/a6.md"
  before=$(outside "$log" D-6)
  run "$KS" decision answer demo D-6 --status decided-by-hawthorne --answer-file "$WORK/h6.md" --at 2026-11-19
  code "$L: Hawthorne answers D-6" 0
  e=$(entry "$log" D-6)
  eq "$L: Hawthorne's status line (0.3.0)" "$(grep '^\*\*Status:\*\*' <<<"$e")" '**Status:** decided-by-hawthorne · **Raised:** 2026-11-18 by t14 · **Decided:** 2026-11-19'
  run "$KS" demo --json; js=$out
  eq "$L: a Hawthorne answer frees T5 (0.3.0)" "$(jq -c '.tasks | map(select(.id == "T5")) | .[0] | {eff, waiting}' <<<"$js")" '{"eff":"pending","waiting":[]}'
  run "$KS" decision answer demo D-6 --status decided --answer-file "$WORK/a6.md" --at 2026-11-20
  code "$L: the user confirms D-6" 0; has "$L: and the output says so" '^D-6 decided '
  e=$(entry "$log" D-6)
  st=$(grep '^\*\*Status:\*\*' <<<"$e")
  eq "$L: K-2: one Decided on the status line, the user's date" "$st" '**Status:** decided · **Raised:** 2026-11-18 by t14 · **Decided:** 2026-11-20'
  eq "$L: K-2: one **Decided:** in the entry" "$(count_of "$e" '**Decided:**')" 1
  eq "$L: K-2: one **Unblocked:** in the entry" "$(count_of "$e" '**Unblocked:**')" 1
  out=$e; has "$L: K-2: the one Unblocked line names T5" '^\*\*Unblocked:\*\* T5$'
  has "$L: K-2: the user's answer is there" '^\*\*Answer \(user\):\*\* A, confirmed: the short name\.$'
  has "$L: K-2: Hawthorne's answer stays as history" '^\*\*Answer \(Hawthorne, review in the morning\):\*\* A, the short name, inside the rules\.$'
  has "$L: K-2: with its continuation line" '^  The longer name clashes with T2\.$'
  local u h; u=$(line_of "$e" '**Answer (user):**'); h=$(line_of "$e" '**Answer (Hawthorne')
  if (( u > 0 && h > 0 && u < h )); then ok; else out=$e; bad "$L: K-2: the user's answer is above Hawthorne's (user line $u, Hawthorne line $h)"; fi
  has "$L: K-2: the brief itself is kept" '^\*\*Timeline impact:\*\* none\.$'
  run "$KS" decision list demo --json; js=$out
  eq "$L: K-2: the log reads the user's date" "$(jq -r '.[] | select(.id == "D-6") | "\(.status) \(.decided)"' <<<"$js")" 'decided 2026-11-20'
  eq "$L: a plain answer's date (0.3.0)" "$(jq -r '.[] | select(.id == "D-3") | "\(.status) \(.decided)"' <<<"$js")" 'decided 2026-11-19'
  after=$(outside "$log" D-6); eq "$L: R24: Hawthorne's answer and the confirmation change nothing outside D-6" "$after" "$before"
  run "$KS" --check demo; hasnt "$L: --check finds no mismatch about D-6" 'D-6'

  # ---- 6. R24: the log written before 0.3.1 is still there, byte for byte; reading changes nothing
  kept_old "$L: R24: the old entries, damage and trailing blanks included, are unchanged"
  before=$(cksum < "$log")
  "$KS" demo >/dev/null 2>&1; "$KS" demo --json >/dev/null 2>&1; "$KS" decision list demo >/dev/null 2>&1
  "$KS" decision show demo D-1 >/dev/null 2>&1; "$KS" --check demo >/dev/null 2>&1; "$KS" sync demo >/dev/null 2>&1
  eq "$L: R24: reading and syncing don't rewrite decisions.md" "$(cksum < "$log")" "$before"

  # ---- 2. K-1: three items; and "Marked blocked by hand" still matches tokens (0.3.0)
  brief "$WORK/i1.md" "Which items ship together?" "T3, T4 follow-up; M2"
  run "$KS" decision add items --file "$WORK/i1.md" --by t14; code "$L: items D-1 added" 0
  printf 'a synthetic vendor reply\n' > "$WORK/reason.md"
  run "$KS" set items task T4 block --reason-file "$WORK/reason.md"; code "$L: T4 marked blocked by hand" 0
  printf 'A, ship them together.\n' > "$WORK/ia.md"
  run "$KS" decision answer items D-1 --status decided --answer-file "$WORK/ia.md" --at 2026-11-19
  code "$L: items D-1 answered" 0
  has "$L: K-1 output: three items, as written" '^Unblocked: T3, T4 follow-up, M2$'
  hasnt "$L: K-1 output: nothing still waiting" '^Still waiting'
  has "$L: by-hand blocks still match the token T4 (0.3.0)" '^Marked blocked by hand, so still blocked until the lead clears them: T4 \(a synthetic vendor reply\)$'
  e=$(entry "$R/$S/items/decisions.md" D-1)
  out=$e; has "$L: K-1 log: three items" '^\*\*Unblocked:\*\* T3, T4 follow-up, M2$'
  run "$KS" items --json; js=$out
  eq "$L: items: T4 stays blocked by hand, T3 is free (0.3.0)" "$(jq -c '.tasks | map({id, eff})' <<<"$js")" \
    '[{"id":"T1","eff":"pending"},{"id":"T2","eff":"pending"},{"id":"T3","eff":"pending"},{"id":"T4","eff":"blocked"},{"id":"T5","eff":"pending"}]'

  # ---- 1 again, on the cross-cutting log: no status file, no tasks
  brief "$WORK/r1.md" "Which core release do the kits take?" "core 0.3.1"
  run "$KS" decision add repo --file "$WORK/r1.md" --by t14; code "$L: repo D-1 added" 0
  printf 'A, the patch release.\n' > "$WORK/ra.md"
  run "$KS" decision answer repo D-1 --status decided --answer-file "$WORK/ra.md" --at 2026-11-19
  code "$L: repo D-1 answered" 0
  has "$L: K-1 repo output: Unblocked: core 0.3.1" '^Unblocked: core 0\.3\.1$'
  has "$L: the repo log's count line (0.3.0)" '^Open decisions left: 0$'
  e=$(entry "$R/$S/decisions.md" D-1)
  out=$e; has "$L: K-1 repo log: **Unblocked:** core 0.3.1" '^\*\*Unblocked:\*\* core 0\.3\.1$'
}

# ---- mocks/web: one repo
W="$WORK/web"; new_git "$W"; mkdir -p "$W/.kit"; printf 'BASE_BRANCH=main\n' > "$W/.kit/mock.conf"
printf '.agent/\n' > "$W/.git/info/exclude"; git -C "$W" add .kit; git -C "$W" commit -qm kit
suite web "$CORE/tests/mocks/web/kit/adapter.conf" "$W" docs/specs

# ---- mocks/workspace: specs at the workspace root, outside any repo
X="$WORK/ws"; mkdir -p "$X/.wskit" "$X/src"; printf 'BASE_BRANCH=main\n' > "$X/.wskit/kit.conf"; new_git "$X/src/pkga"
suite workspace "$CORE/tests/mocks/workspace/kit/adapter.conf" "$X" specs

finish

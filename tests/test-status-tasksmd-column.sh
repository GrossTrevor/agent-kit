#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown, jq and regexes with backticks
# The tasks.md column in plan.md's ## Task index (core-0-7-0-status T6, C-26: R5 to R8, R31; design §3). On a scratch
# repo for each mock (mocks/web, one repo; mocks/workspace, specs at a workspace root):
#   1. R5, R6: a task with a sixth `tasks.md` column is ticked only when it lists at least one item and every item it
#      lists is ticked; `2.1` and `T2.1` name the same box; the column isn't read into the goal (a goal holding `|`
#      included); a row shorter than the header keeps its goal and maps nothing; a box named like a mapped task's id
#      doesn't tick it.
#   2. R6: the "ticked box matches no plan task" note (detail and --check) counts by mapping.
#   3. R7: an item that isn't a box in tasks.md is a --check MISMATCH naming the task and the item; an edited mapping
#      asks for `kit-status sync`, and a sync settles it.
#   4. R5: an item that isn't a box id's shape is refused naming the task, a `tasks.md` column before `goal` is
#      refused naming the header, and neither writes anything.
#   5. R8: agents/planner.md shows the sixth column and says when to write it (numbering that isn't the plan's ids).
#   6. R31 [PROPERTY]: 0.6.2's Task index parse, kept below as a function (lib/status/write.sh's md_table and
#      sync_slug parse as 0.6.2 shipped them, so the test needs no git history), and the real `kit-status sync`
#      import the same tasks from at least 2000 generated tables without the column (ids, sizes, deps, milestones,
#      goals holding `|`, backticks and odd spacing, under varied headers). A sync takes about a fifth of a second,
#      so the generated tables are synced 50 to a plan.md (one header per batch, rows from 50 tables, ids unique by
#      table); each batch is parsed by both. Fixed seed, printed; SEED=<n> replays another.
# Cases 1-5 fail until T6 lands; case 6 passes before and after. Synthetic data only. SHOW=1 prints each command's
# output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_STATUS_NOW=2026-12-07T09:00:00Z
KS="$CORE/bin/kit-status"
M=""

setup() {  # setup <mock>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<mock>, and cd there
  M=$1
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  ROOT="$WORK/$1"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  cd "$ROOT" || exit 2
}
spec() {  # spec <slug> <plan.md text> [<tasks.md text>]: requirements (M1-M3), plan and tasks, tracked by kit-status
  local d="$SPECS/$1"; mkdir -p "$d"
  printf '# %s\n\nSynthetic.\n\n## Milestones\n| id | milestone | target |\n|---|---|---|\n| M1 | one | none |\n| M2 | two | none |\n| M3 | three | none |\n' \
    "$1" > "$d/requirements.md"
  printf '%s\n' "$2" > "$d/plan.md"
  [[ -z "${3:-}" ]] || printf '%s\n' "$3" > "$d/tasks.md"
  run "$KS" init "$1"; code "$M: init $1" 0
}
status_of() {  # status_of <slug>: the status file (the main checkout's .agent/status)
  cat "$ROOT/.agent/status/$1.json" 2>/dev/null || echo '{}'
}
task_field() {  # task_field <json> <id> <jq expr>: that task's value, compact
  jq -c --arg id "$2" ".tasks | map(select(.id == \$id))[0] | $3" <<<"$1" 2>/dev/null || echo "(no json)"
}

# ---- 1-4: the column, on one mock ------------------------------------------------------------------------------
HDR6='| id | size | deps | milestones | goal | tasks.md |'
RULE6='|---|---|---|---|---|---|'
column_cases() {  # column_cases <mock>
  local v st plan t want mm
  setup "$1"

  # 1 and 2: the mapping. Ticked boxes T2.1, T2.2, T3.1, C-26, T9.9, T12 and T7; unticked T2.3 and T4.1.
  spec mapped "$(printf '%s\n' '# Plan' '' '## Task index' "$HDR6" "$RULE6" \
    '| T1 | S | - | M1 | all ticked, two items | 2.1, 2.2 |' \
    '| T2 | S | - | - | one of two unticked | T2.1 2.3 |' \
    '| T3 | M | T1 | - | goal holding a | pipe | 3.1 |' \
    '| T4 | S | - | M2 | a lettered item | `C-26` |' \
    '| T5 | S | - | - | mapped to nothing | none |' \
    '| T6 | S | - | - | short row |' \
    '| T7 | L | - | - | its own id is ticked, its item is not | 4.1 |')" \
    "$(printf '%s\n' '# Tasks' '' \
    '- [x] 2.1 first item' '- [x] T2.2 second item' '- [ ] 2.3 third item' '- [x] 3.1 lone item' \
    '- [x] **C-26** a lettered item' '- [ ] 4.1 an unticked item' '- [x] 9.9 named by no task' \
    '- [x] 12 named by no task either' '- [x] T7 a box named like a mapped task')"
  run "$KS" sync mapped; code "$M: sync reads a plan with a tasks.md column" 0
  st=$(status_of mapped)
  eq "$M: the column isn't read into the goal" "$(task_field "$st" T1 .goal)" '"all ticked, two items"'
  eq "$M: a goal holding | keeps it, without the column" "$(task_field "$st" T3 .goal)" '"goal holding a|pipe"'
  eq "$M: a row shorter than the header keeps its goal" "$(task_field "$st" T6 .goal)" '"short row"'
  eq "$M: 2.1 and 2.2 are imported as the boxes' keys" "$(task_field "$st" T1 .tasks_md)" '["T2.1","T2.2"]'
  eq "$M: T2.1 and 2.3 are imported as the boxes' keys" "$(task_field "$st" T2 .tasks_md)" '["T2.1","T2.3"]'
  eq "$M: a backticked letter item keeps its key" "$(task_field "$st" T4 .tasks_md)" '["C-26"]'
  eq "$M: none maps nothing" "$(task_field "$st" T5 .tasks_md)" '[]'
  eq "$M: a short row maps nothing" "$(task_field "$st" T6 .tasks_md)" '[]'
  run "$KS" mapped --json; code "$M: the detail view prints as JSON" 0; v=$out
  for want in T1=true T2=false T3=true T4=true T5=false T6=false T7=false; do
    t=${want%%=*}
    eq "$M: $t ticked is ${want#*=} (by its tasks.md items)" "$t=$(task_field "$v" "$t" .ticked)" "$want"
  done
  eq "$M: the unmatched-ticked count is by mapping (T9.9, T12, T7)" "$(jq -c .counts.unmatched_ticked <<<"$v" 2>/dev/null)" 3
  run "$KS" mapped; code "$M: the detail prints" 0
  has "$M: the detail's note counts 3 ticked boxes matching no task" '(^|[^0-9])3 ticked box[a-z]* in tasks\.md match no plan task'
  run "$KS" --check mapped
  has "$M: --check's note counts 3 ticked boxes matching no task" '^note +mapped: 3 ticked box\(es\) in tasks\.md match no plan task'
  hasnt "$M: --check finds no mismatch when every item is a box (2.1 and T2.1 the same box)" '^MISMATCH'
  code "$M: --check exits 0 on a good mapping" 0

  # 3: an unknown item, and an edited mapping.
  spec unknown "$(printf '%s\n' '# Plan' '' '## Task index' '| ID | Size | Deps | Milestones | Goal | Tasks.MD |' "$RULE6" \
    '| T1 | S | - | - | one known, one unknown | 1.1, 1.7 |' \
    '| T2 | S | T1 | - | nothing mapped | - |')" \
    "$(printf '%s\n' '# Tasks' '' '- [ ] 1.1 known' '- [ ] 1.2 also known')"
  run "$KS" sync unknown; code "$M: sync reads a column named Tasks.MD (any case)" 0
  run "$KS" --check unknown; code "$M: an unknown tasks.md item fails --check" 1
  mm=$(grep -E '^MISMATCH' <<<"$out" | grep -E '(^|[^A-Za-z0-9.])T1([^0-9.]|$)' | grep -E '(^|[^0-9.])T?1\.7([^0-9]|$)' || true)
  if [[ -n "$mm" ]]; then ok; else bad "$M: --check names the task (T1) and the unknown item (1.7) in a MISMATCH"; fi
  mm=$(grep -E '^MISMATCH' <<<"$out" | grep -E '(^|[^0-9.])T?1\.1([^0-9]|$)' || true)
  eq "$M: a known item is no mismatch" "$mm" ""

  plan=$(printf '%s\n' '# Plan' '' '## Task index' "$HDR6" "$RULE6" '| T1 | M | - | - | the mapping is edited | 1.1 |')
  spec edit "$plan" "$(printf '%s\n' '# Tasks' '' '- [ ] 1.1 first' '- [ ] 1.2 second')"
  run "$KS" sync edit; code "$M: sync imports the mapping" 0
  run "$KS" --check edit
  hasnt "$M: a freshly synced mapping matches plan.md" 'differs from the status file'
  printf '%s\n' "${plan/'| 1.1 |'/'| 1.1, 1.2 |'}" > "$SPECS/edit/plan.md"
  run "$KS" --check edit; code "$M: an edited mapping fails --check" 1
  has "$M: an edited mapping asks for kit-status sync" '^MISMATCH +edit: .*Run: kit-status sync edit'
  run "$KS" sync edit; code "$M: sync takes the edited mapping" 0
  eq "$M: the edited mapping is imported" "$(task_field "$(status_of edit)" T1 .tasks_md)" '["T1.1","T1.2"]'
  run "$KS" --check edit
  hasnt "$M: after the sync, plan.md and the status file agree" 'differs from the status file'

  # 4: refusals, which write nothing.
  spec badkey "$(printf '%s\n' '# Plan' '' '## Task index' "$HDR6" "$RULE6" \
    '| T1 | S | - | - | a good item | 1.1 |' '| T2 | S | - | - | a bad item | 1.1, 2.x |')" \
    "$(printf '%s\n' '# Tasks' '' '- [ ] 1.1 first')"
  run "$KS" sync badkey; code "$M: an item that isn't a box id's shape is refused" 2
  has "$M: the refusal names the task (T2)" '(^|[^A-Za-z0-9.])T2([^0-9.]|$)'
  eq "$M: a refused sync writes no tasks" "$(jq -c '.tasks | length' <<<"$(status_of badkey)" 2>/dev/null)" 0
  spec badword "$(printf '%s\n' '# Plan' '' '## Task index' "$HDR6" "$RULE6" '| T1 | S | - | - | a word for an item | nope |')"
  run "$KS" sync badword; code "$M: a word for an item is refused" 2
  has "$M: that refusal names the task (T1)" '(^|[^A-Za-z0-9.])T1([^0-9.]|$)'
  spec colfirst "$(printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | tasks.md | goal |' "$RULE6" \
    '| T1 | S | - | - | 1.1 | the column is before the goal |')" \
    "$(printf '%s\n' '# Tasks' '' '- [ ] 1.1 first')"
  run "$KS" sync colfirst; code "$M: a tasks.md column before goal is refused" 2
  has "$M: the refusal names the tasks.md column" 'tasks\.md'
  has "$M: the refusal says it goes after goal" 'goal'
  eq "$M: that refused sync writes no tasks" "$(jq -c '.tasks | length' <<<"$(status_of colfirst)" 2>/dev/null)" 0
}
column_cases web
column_cases workspace

# ---- 5: the planner's instructions (R8) ------------------------------------------------------------------------
out=$(cat "$CORE/agents/planner.md")
has "planner.md shows a Task index header with tasks.md as a sixth column, after goal" \
  '\|[[:space:]]*goal[[:space:]]*\|[[:space:]]*tasks\.md[[:space:]]*\|[[:space:]]*$'
has "planner.md shows an example row with six cells" \
  '^[[:space:]]*\|[[:space:]]*[A-Za-z][A-Za-z0-9._-]*[[:space:]]*\|[[:space:]]*[SML][[:space:]]*\|[^|]+\|[^|]+\|[^|]+\|[^|]+\|[[:space:]]*$'
has "planner.md says when to write the column: tasks.md numbered other than the plan's ids" \
  '(tasks\.md.*number|number.*tasks\.md)'

# ---- 6: R31, 0.6.2's parse against the real sync, on generated tables without the column ------------------------
# 0.6.2's Task index import, kept as it shipped (lib/status/write.sh: md_table, and sync_slug's parse of its rows).
old_md_table() {  # stdin: markdown; $1: section → rows (header and rule dropped) as JSON arrays of trimmed cells
  awk -v h="## $1" 'BEGIN { h = tolower(h) }
    /^## / { on = (index(tolower($0), h) == 1); next }
    on && /^[ \t]*\|/ { print }' \
  | jq -Rn '[inputs | sub("^\\s*\\|"; "") | sub("\\|\\s*$"; "") | split("|") | map(gsub("^\\s+|\\s+$"; "") | gsub("[[:cntrl:]]"; " "))]
      | map(select(.[0] | test("^:?-+:?$") | not)) | .[1:]'
}
old_parse() {  # stdin: plan.md → the tasks 0.6.2's sync imports, as JSON
  old_md_table "Task index" | jq -c 'def list: gsub(","; " ") | [splits("\\s+")] | map(select(. != "" and . != "-" and . != "none"));
      map({id: .[0], size: (.[1] // "" | ascii_upcase), deps: (.[2] // "" | list), milestones: (.[3] // "" | list), goal: (.[4:] | join("|"))})'
}

SEED=${SEED:-31031}; RANDOM=$SEED
TABLES=1000 PER=50  # tables per mock (2000 in all), and tables per synced plan.md
WORDS=(build order api schema checkout 'a `b` c' '`code`' '``' '**bold**' 'x*y' '2.1, 2.2' tasks.md - none 'T1' 'M1'
       'é' '\|' 'C-26' '(paren)' "it's" '"quoted"' '$HOME' 'a,b' '#3')
SPACES=(' ' '  ' $'\t' '   ' $' \t ')
PIPES=('|' ' | ' '  |   ' ' |' '| ' $'\t|\t')
PADS=('' ' ' '  ' $'\t' $' \t')
JOINS=(',' ', ' ' ' ' , ' ',  ' $',\t')
EMPTY=('-' 'none' '' ' - ')
SIZES=(S M L s m l)
HEADERS=('| id | size | deps | milestones | goal |' '|ID|Size|Deps|Milestones|Goal|'
         '| id | size | deps | milestones | goal | notes |' '  | Id  |  size | deps | milestones |   goal   |'
         '| id | size | deps | milestones | goal | tasks |' '| id | size | deps | milestones | goal | tasks.md notes |'
         '| Id | Size | Deps | Milestones | Goal')
RULES=('|---|---|---|---|---|' '|:--|:-:|--:|---|---|' ' | --- | --- | --- | --- | --- |' '')
R=0 ROWS="" NROWS=0
rnd() { R=$(( RANDOM % $1 )); }
pad() { rnd ${#PADS[@]}; PAD=${PADS[R]}; }
listcell() {  # listcell <items...>: a random subset, joined in a random way, or a way of writing none
  local x picked=() j
  for x in "$@"; do rnd 3; (( R == 0 )) && picked+=("$x"); done
  if (( ${#picked[@]} == 0 )); then rnd ${#EMPTY[@]}; CELL=${EMPTY[R]}; return; fi
  CELL=${picked[0]}
  for x in "${picked[@]:1}"; do rnd ${#JOINS[@]}; j=${JOINS[R]}; CELL+=$j$x; done
}
goal() {  # a goal: a plain word, then words joined by spacing or by a pipe, sometimes an empty last cell
  local k n
  rnd 5; GOAL=${WORDS[R]}
  rnd 5; n=$R
  for (( k = 0; k < n; k++ )); do
    rnd 4; if (( R == 0 )); then rnd ${#PIPES[@]}; GOAL+=${PIPES[R]}; else rnd ${#SPACES[@]}; GOAL+=${SPACES[R]}; fi
    rnd ${#WORDS[@]}; GOAL+=${WORDS[R]}
  done
  rnd 8; (( R == 0 )) && GOAL+=' |'
  return 0
}
gen_table() {  # gen_table <n>: table n's rows, appended to ROWS; ids unique by table
  local t=$1 i nrows ids=() id row c
  rnd 6; nrows=$(( R + 1 ))
  for (( i = 1; i <= nrows; i++ )); do
    rnd 5
    case $R in
      0) id="T$t.$i" ;; 1) id="t$t.$i" ;; 2) id="C-$t-$i" ;; 3) id="Job${t}_$i" ;; *) id="T${t}x$i" ;;
    esac
    rnd 3; row=''; (( R == 0 )) && row='  '
    pad; row+="|$PAD$id"; pad; row+="$PAD|"
    rnd ${#SIZES[@]}; c=${SIZES[R]}; pad; row+="$PAD$c"; pad; row+="$PAD|"
    listcell "${ids[@]}"; pad; row+="$PAD$CELL"; pad; row+="$PAD|"
    listcell M1 M2 M3; pad; row+="$PAD$CELL"; pad; row+="$PAD|"
    goal; pad; row+="$PAD$GOAL"; pad; row+="$PAD"
    rnd 10; (( R == 0 )) || row+='|'
    ROWS+=$row$'\n'; NROWS=$((NROWS + 1)); ids+=("$id")
  done
}

r31() {  # r31 <mock>
  local b nb t0 t1 plan st real old want first="" diffs=0 batches=0 tables=0 rows=0 d
  setup "$1"
  nb=$(( TABLES / PER ))
  for (( b = 0; b < nb; b++ )); do
    ROWS="" NROWS=0
    t0=$(( b * PER + 1 )) t1=$(( (b + 1) * PER ))
    for (( t = t0; t <= t1; t++ )); do gen_table "$t"; done
    rnd ${#HEADERS[@]}; plan="# Plan $b"$'\n\n'"Synthetic.  "$'\n\n'"## Task index"$'\n\n'"${HEADERS[R]}"$'\n'
    rnd ${#RULES[@]}; [[ -z "${RULES[R]}" ]] || plan+="${RULES[R]}"$'\n'
    plan+=$ROWS
    rnd 2; (( R == 0 )) && plan+=$'\n'"Points: synthetic | not a row"$'\n'
    plan+=$'\n## DAG\n\n| not | a | task |\n'
    spec "r31-$b" "$plan"
    run "$KS" sync "r31-$b"
    if (( rc != 0 )); then diffs=$((diffs + 1)); [[ -n "$first" ]] || first="batch $b: sync exited $rc: $out"; continue; fi
    old=$(old_parse <<<"$plan") || old="(the kept parse failed)"
    want=$(jq -c length <<<"$old" 2>/dev/null)
    st=$(status_of "r31-$b")
    real=$(jq -c '.tasks | map({id, size, deps, milestones, goal})' <<<"$st" 2>/dev/null)
    if [[ "$want" != "$NROWS" ]]; then
      diffs=$((diffs + 1)); [[ -n "$first" ]] || first="batch $b: the kept parse read $want rows of $NROWS generated"
    elif [[ "$real" != "$old" ]]; then
      diffs=$((diffs + 1))
      d=$(jq -nc --argjson a "$old" --argjson b "${real:-null}" \
        'first(range(0; [($a | length), ($b // [] | length)] | max) | select($a[.] != ($b // [])[.]) | {old: $a[.], sync: ($b // [])[.]})' 2>/dev/null)
      [[ -n "$first" ]] || first="batch $b: first difference: ${d:-sync imported nothing}"
    elif [[ "$(jq -c '[.tasks[] | select(has("tasks_md"))] | length' <<<"$st")" != 0 ]]; then
      diffs=$((diffs + 1)); [[ -n "$first" ]] || first="batch $b: a task without the column got a tasks_md field"
    fi
    if (( b == 0 )); then
      run "$KS" --check "r31-$b"
      hasnt "$M: R31 (seed $SEED): --check finds plan.md and the status file the same after the sync" 'differs from the status file'
    fi
    batches=$((batches + 1)) tables=$((tables + PER)) rows=$((rows + NROWS))
  done
  printf '# R31 on %s: seed %s, %s tables (%s rows) in %s syncs, %s differing\n' "$M" "$SEED" "$tables" "$rows" "$batches" "$diffs"
  out=$first
  eq "$M: R31 (seed $SEED): sync imports every generated table as 0.6.2's parse does" "$diffs" 0
  if (( tables >= TABLES )); then ok; else out="$tables tables"; bad "$M: R31 generated $TABLES tables"; fi
}
r31 web
r31 workspace

finish

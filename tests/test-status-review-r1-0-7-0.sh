#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown, jq and regexes with backticks
# Review round 1 for core-0-7-0-status (T14, findings R3 to R7; requirements R5-R7, R22, R24, R33). On a scratch repo
# for each mock (mocks/web, one repo; mocks/workspace, specs at a workspace root):
#   R3: a task mapped to `2.1, 2.2` where 2.2 isn't a box in tasks.md isn't ticked: it stays pending, and what depends
#       on it isn't ready (R6: every item it lists must be a ticked box).
#   R4: removing the tasks.md column from plan.md and syncing drops the stored mapping, the view goes back to matching
#       by the task's id, and --check no longer asks for a sync.
#   R5: a fourth ## Milestones column is read as `done when` only when its header is `done when` (any case); a fourth
#       column of another name (owner) syncs as on 0.6.2, stores no done_when, and --check finds no mismatch.
#   R6: a `deployed:<stage>` milestone is dated by the first deploy to that stage; a redeploy doesn't move it.
#   R7: with no new input, `--json` has no done_by on a hand-marked milestone (0.6.2 had none), and --check prints
#       "ticked box(es) match no plan task" after check_tasks' other notes, and not at all where check_tasks doesn't
#       run (a workspace without CHECK_WORKSPACE_REPOS).
# Fails before the T14 review fix and passes after. Synthetic data only. SHOW=1 prints each command's output,
# KEEP=1 keeps the scratch trees.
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
spec() {  # spec <slug> <milestones table lines> <plan.md text> [<tasks.md text>]: the three files, tracked by kit-status
  local d="$SPECS/$1"; mkdir -p "$d"
  printf '# %s\n\nSynthetic.\n\n## Milestones\n%s\n' "$1" "$2" > "$d/requirements.md"
  printf '%s\n' "$3" > "$d/plan.md"
  [[ -z "${4:-}" ]] || printf '%s\n' "$4" > "$d/tasks.md"
  run "$KS" init "$1"; code "$M: init $1" 0
}
status_of() { cat "$ROOT/.agent/status/$1.json" 2>/dev/null || echo '{}'; }
M3='| id | milestone | target |
|---|---|---|
| M1 | one | none |'
P5='| id | size | deps | milestones | goal |
|---|---|---|---|---|'
P6='| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|'

cases() {  # cases <mock>
  local v ln1 ln2
  setup "$1"

  # R3: a mapped item that isn't a box.
  spec miss "$M3" "$(printf '%s\n' '# Plan' '' '## Task index' "$P6" \
    '| T1 | S | - | M1 | two items, one missing | 2.1, 2.2 |' '| T2 | S | T1 | M1 | after T1 | 3.1 |')" \
    "$(printf '%s\n' '# Tasks' '' '- [x] 2.1 first item' '- [ ] 3.1 later')"
  run "$KS" sync miss; code "$M: R3 sync" 0
  run "$KS" miss --json; v=$out
  eq "$M: R3 a task listing a missing box isn't ticked" "$(jq -c '.tasks[] | select(.id == "T1") | [.ticked, .eff]' <<<"$v" 2>/dev/null)" '[false,"pending"]'
  eq "$M: R3 what depends on it isn't ready" "$(jq -c '.ready' <<<"$v" 2>/dev/null)" '["T1"]'
  printf '%s\n' '# Tasks' '' '- [x] 2.1 first item' '- [x] 2.2 second item' '- [ ] 3.1 later' > "$SPECS/miss/tasks.md"
  run "$KS" miss --json; v=$out
  eq "$M: R3 control: with 2.2 a ticked box it is ticked" "$(jq -c '.tasks[] | select(.id == "T1") | [.ticked, .eff]' <<<"$v" 2>/dev/null)" '[true,"done"]'

  # R4: the column removed.
  spec col "$M3" "$(printf '%s\n' '# Plan' '' '## Task index' "$P6" '| T1 | S | - | M1 | one | 2.1 |')" \
    "$(printf '%s\n' '# Tasks' '' '- [x] 2.1 an item' '- [ ] T1 the task')"
  run "$KS" sync col; code "$M: R4 sync with the column" 0
  printf '%s\n' '# Plan' '' '## Task index' "$P5" '| T1 | S | - | M1 | one |' > "$SPECS/col/plan.md"
  run "$KS" sync col; code "$M: R4 sync without the column" 0
  eq "$M: R4 the stored mapping is dropped" "$(jq -c '.tasks[0] | has("tasks_md")' <<<"$(status_of col)" 2>/dev/null)" false
  run "$KS" col --json; v=$out
  eq "$M: R4 T1 matches by its id again (unticked)" "$(jq -c '.tasks[0] | [.ticked, .eff]' <<<"$v" 2>/dev/null)" '[false,"pending"]'
  run "$KS" --check col
  hasnt "$M: R4 --check asks for no sync" 'differs from the status file'

  # R5: a fourth Milestones column that isn't `done when`.
  spec own '| id | milestone | target | owner |
|---|---|---|---|
| M1 | beta | 2026-12-20 | Pat |' "$(printf '%s\n' '# Plan' '' '## Task index' "$P5" '| T1 | S | - | M1 | one |')"
  run "$KS" sync own; code "$M: R5 a fourth column named owner syncs" 0
  eq "$M: R5 no done_when is stored for it" "$(jq -c '.milestones[0] | has("done_when")' <<<"$(status_of own)" 2>/dev/null)" false
  run "$KS" --check own
  hasnt "$M: R5 --check finds no Milestones mismatch" 'Milestones differs'
  spec dw '| id | milestone | target | Done When |
|---|---|---|---|
| M1 | beta | 2026-12-20 | planned |' "$(printf '%s\n' '# Plan' '' '## Task index' "$P5" '| T1 | S | - | M1 | one |')"
  run "$KS" sync dw; code "$M: R5 control: a Done When column syncs" 0
  eq "$M: R5 control: its value is stored" "$(jq -c '.milestones[0].done_when' <<<"$(status_of dw)" 2>/dev/null)" '"planned"'
  run "$KS" --check dw
  hasnt "$M: R5 control: --check finds no Milestones mismatch" 'Milestones differs'

  # R6: a redeploy doesn't move a deployed:<stage> milestone's date.
  spec dep '| id | milestone | target | done when |
|---|---|---|---|
| M1 | live | 2026-12-20 | deployed:prod |' "$(printf '%s\n' '# Plan' '' '## Task index' "$P5" '| T1 | S | - | M1 | one |')"
  run "$KS" sync dep; code "$M: R6 sync" 0
  run "$KS" mark dep deployed prod --at 2026-12-01; code "$M: R6 first deploy" 0
  run "$KS" mark dep deployed prod --at 2026-12-05; code "$M: R6 redeploy" 0
  run "$KS" dep --json; v=$out
  eq "$M: R6 the done date is the first deploy's" "$(jq -r '.milestones[0].done_at[:10]' <<<"$v" 2>/dev/null)" 2026-12-01
  eq "$M: R6 it is done by the stage" "$(jq -r '.milestones[0].done_by' <<<"$v" 2>/dev/null)" stage

  # R7a: done_by is only for the new done-when milestones.
  spec hand "$M3" "$(printf '%s\n' '# Plan' '' '## Task index' "$P5" '| T1 | S | - | M1 | one |')"
  run "$KS" sync hand; code "$M: R7 sync" 0
  run "$KS" mark hand milestone M1 --at 2026-12-03; code "$M: R7 mark a milestone" 0
  run "$KS" hand --json; v=$out
  eq "$M: R7 a hand-marked milestone is done" "$(jq -r '.milestones[0].done_at[:10]' <<<"$v" 2>/dev/null)" 2026-12-03
  eq "$M: R7 and carries no done_by (0.6.2's --json)" "$(jq -c '.milestones[0] | has("done_by")' <<<"$v" 2>/dev/null)" false
  run "$KS" hand
  has "$M: R7 the detail still says done" 'done 2026-12-03'

  # R7b: the unmatched-ticked note, after check_tasks' other notes (web), and absent where check_tasks doesn't run.
  spec note "$M3" "$(printf '%s\n' '# Plan' '' '## Task index' "$P5" '| T1 | S | - | M1 | one |')" \
    "$(printf '%s\n' '# Tasks' '' '- [ ] T1 the task' '- [x] 9.9 named by no task')"
  run "$KS" sync note; code "$M: R7 sync note" 0
  run "$KS" set note task T1 "done"; code "$M: R7 T1 done by hand" 0
  run "$KS" --check note
  if [[ "$1" == web ]]; then
    ln1=$(grep -n 'done but unticked in tasks.md' <<<"$out" | head -n1 | cut -d: -f1)
    ln2=$(grep -n 'match no plan task' <<<"$out" | head -n1 | cut -d: -f1)
    if [[ -n "$ln1" && -n "$ln2" ]] && (( ln1 < ln2 )); then ok; else out="unticked note at line '${ln1:-none}', unmatched note at line '${ln2:-none}'"$'\n'"$out"; bad "$M: R7 the unmatched note comes after check_tasks' other notes"; fi
  else
    hasnt "$M: R7 check_tasks doesn't run here, so no unmatched note (0.6.2)" 'match no plan task'
  fi
}

cases web
cases workspace
finish

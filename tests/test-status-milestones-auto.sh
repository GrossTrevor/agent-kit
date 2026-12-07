#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown, jq and regexes
# Milestones done by phase or stage, and at risk on hand-blocked work (core-0-7-0-status T14, tasks.md T13, C-46:
# R22, R23, R24; design §9), plus the report's pace sentence under FORECAST_WORKDAYS (R20's wording, after T12).
# On scratch repos for each mock (mocks/web, one repo; mocks/workspace, specs at a workspace root). Now is
# Fri 2026-12-11 09:00 UTC; every history entry is dated with --at or KIT_STATUS_NOW.
#   1. R22 `done when`, the fourth `## Milestones` column. Spec `auto`: M0 review, M1 pr-open, M2 merged, M3 closed,
#      M4 deployed:prod, M5 deployed:staging, M6 merged and marked by hand on 11-30, M7 `-`, M8 empty. It goes
#      review 12-01, pr-open 12-02, merged 12-03 and again 12-04, deployed prod 12-05, closed 12-06. Each milestone
#      is done once reached, dated by the first history entry that reached it (M1 12-02, M2 12-03 not 12-04, M3 12-06,
#      M4 12-05), and stays done after closing; the detail says `done <date> (by phase <p>)` or `(by stage <s>)`, the
#      view's done_by is phase, stage or mark, and the report's Dates row reads the date. The marked date wins (M6:
#      11-30, no "by phase"). M5, M7 and M8 are never done. Spec `back`: merged 12-03, then `mark phase review`: no
#      longer done. Spec `never`: in-progress 12-02, closed 12-03 without merging: `merged` and `pr-open` aren't
#      done; `closed` is (12-03) and `in-progress` is (12-02, passed before closing).
#   2. R22: sync refuses a bad `done when` (shipped, `deployed:`, `deployed:pr/od`, `merged closed`), exit 2, naming the
#      milestone and listing the phases, and leaves the status file byte-for-byte as it was.
#   3. R24: --check finds nothing after a sync, says to sync once the column is edited (exit 1), and nothing after.
#   4. R23 (a 3-column Milestones table: no new input, D-3): spec `risk`, M1 (target 2027-01-15) holds B1 and B3
#      blocked by hand, B2 only waiting on open D-1, B7 pending: at-risk, named `at risk: blocked by hand (B1, B3)` in
#      the detail, the screen's next-milestone line and `--line`; the report's risk line names the milestone and both
#      goals, not the waiting task's. M2 (target) holds only B4, waiting on D-1: not at-risk, no risk line. M4 (no
#      target) holds B6 blocked by hand: not at-risk. Spec `late`: a passed target with a hand-blocked task is missed.
#   5. R23 over a forecast (a repo with five finished tasks): `steady`, on track by the estimate, is at-risk once a task
#      is blocked by hand, and its report line doesn't call it negative days late.
#   6. R20 wording: the report's "Estimates assume the recent pace continues (5 tasks finished over the last 5 working
#      days)" with FORECAST_WORKDAYS=mon-fri; unset or invalid, exactly 0.6.2's "(… over the last 7 days)".
# Before T14: the R22, R24-after-edit and R23 at-risk cases fail, and the mon-fri sentence (6) fails; the controls
# (marked dates, never-done milestones, not-at-risk milestones, missed, --check before the edit, the unset sentence)
# pass before and after. Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_STATUS_NOW=2026-12-11T09:00:00Z
KS="$CORE/bin/kit-status"
M="" ROOT="" SPECS="" V="" D="" CP=""
KEY=FORECAST_WORKDAYS

scratch_kit() {  # scratch_kit <mock> <name> [lines...]: a copy of the mock's kit with no FORECAST_WORKDAYS line, plus the lines
  local mock=$1 name=$2 d lines; shift 2
  d="$WORK/kits/$mock-$name"
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$mock/kit" "$d/" || { echo "Bail out! can't copy the $mock mock" >&2; exit 2; }
  lines=$(grep -v "^$KEY=" "$d/kit/adapter.conf") || (( $? == 1 )) || { echo "Bail out! can't read $d/kit/adapter.conf" >&2; exit 2; }
  printf '%s\n' "$lines" > "$d/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
setup() {  # setup <mock> <dir>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<dir>, and cd there
  M=$1
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  ROOT="$WORK/$2"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  cd "$ROOT" || exit 2
}
put() {  # put <slug> <file> <lines...>: write a spec file
  mkdir -p "$SPECS/$1"
  printf '%s\n' "${@:3}" > "$SPECS/$1/$2"
}
track() {  # track <slug>: init and sync it
  run "$KS" init "$1"; code "$M: init $1" 0
  run "$KS" sync "$1"; code "$M: sync $1" 0
}
at() {  # at <timestamp> <kit-status args...>: one write, dated
  run env KIT_STATUS_NOW="$1" "$KS" "${@:2}"; code "$M: kit-status ${*:2} at $1" 0
}
look() {  # look <slug> <checkpoint>: its view into V and its detail into D; the checkpoint labels the asserts
  CP=${2:-now}
  V=$("$KS" "$1" --json 2>&1) || true
  run "$KS" "$1"; code "$M: the detail of $1 prints" 0; D=$out
}
st() { jq -r --arg m "$1" '.milestones[] | select(.id == $m) | .state' <<<"$V" 2>/dev/null || echo "(no json)"; }
by() { jq -r --arg m "$1" '.milestones[] | select(.id == $m) | .done_by // "none"' <<<"$V" 2>/dev/null || echo "(no json)"; }
msl() {  # msl <id>: the detail's line for milestone <id>, into out
  out=$(grep -E "^  $1 " <<<"$D") || out="(no line for $1 in the detail)"$'\n'"$D"
}
is_done() {  # is_done <slug> <id> <date> <by: phase|stage> <what>: done, dated, and said so
  eq "$M: $1 at $CP: $2 is done" "$(st "$2")" 'done'
  eq "$M: $1 at $CP: $2's done_by is $4" "$(by "$2")" "$4"
  msl "$2"; has "$M: $1 at $CP: the detail says $2 is done $3 ($4 $5)" " · done $3 \\($4 ${5//./\\.}\\)"
}
not_done() {  # not_done <slug> <id> <why>
  local s; s=$(st "$2")
  if [[ "$s" != 'done' && "$s" != "(no json)" && -n "$s" ]]; then ok; else out="state: $s"; bad "$M: $1 at $CP: $2 isn't done ($3)"; fi
  msl "$2"; hasnt "$M: $1 at $CP: the detail doesn't call $2 done ($3)" ' · done '
}
MS4='| id | milestone | target | done when |'$'\n''|---|---|---|---|'

# ---- 1-3: done when ------------------------------------------------------------------------------------------------
milestones() {
  local mock=$1 r f val before after
  setup "$mock" "$mock-auto"

  # 1. auto: every value, dated by the first entry, kept after closing.
  put auto requirements.md '# auto' '' 'Synthetic.' '' '## Milestones' "$MS4" \
    '| M0 | zero | none | review |' '| M1 | one | none | pr-open |' '| M2 | two | none | merged |' \
    '| M3 | three | none | closed |' '| M4 | four | none | deployed:prod |' '| M5 | five | none | deployed:staging |' \
    '| M6 | six | none | merged |' '| M7 | seven | none | - |' '| M8 | eight | none | |'
  track auto
  at 2026-11-30T10:00:00Z mark auto milestone M6 --at 2026-11-30T10:00:00Z
  at 2026-12-01T10:00:00Z set auto phase review
  look auto review
  is_done auto M0 2026-12-01 phase review
  for r in M1 M2 M3 M4 M5 M7 M8; do not_done auto "$r" "phase review"; done
  eq "$M: auto M6, marked by hand, is done" "$(st M6)" 'done'
  at 2026-12-02T10:00:00Z mark auto pr-open --at 2026-12-02T10:00:00Z
  at 2026-12-03T10:00:00Z mark auto merged --at 2026-12-03T10:00:00Z
  at 2026-12-04T10:00:00Z mark auto merged --at 2026-12-04T10:00:00Z
  look auto merged
  is_done auto M1 2026-12-02 phase pr-open
  is_done auto M2 2026-12-03 phase merged
  for r in M3 M4 M5 M7 M8; do not_done auto "$r" "merged"; done
  eq "$M: auto M6 (marked 11-30, done when merged) is done" "$(st M6)" 'done'
  eq "$M: auto M6's done_by is mark" "$(by M6)" mark
  msl M6; has "$M: the marked date wins for M6" ' · done 2026-11-30'; hasnt "$M: M6 isn't done by phase" 'by phase'
  run "$KS" --report --no-record; code "$M: the report prints" 0
  has "$M: the report's Dates row for M2 reads the auto date" '^\| auto \| two \| none \| done 2026-12-03 \| done \|$'
  has "$M: the report's Dates row for M6 keeps the marked date" '^\| auto \| six \| none \| done 2026-11-30 \| done \|$'
  at 2026-12-05T10:00:00Z mark auto deployed prod --at 2026-12-05T10:00:00Z
  look auto deployed
  is_done auto M4 2026-12-05 stage prod
  for r in M3 M5 M7 M8; do not_done auto "$r" "deployed to prod"; done
  is_done auto M2 2026-12-03 phase merged
  at 2026-12-06T10:00:00Z mark auto closed --at 2026-12-06T10:00:00Z
  look auto closed
  is_done auto M3 2026-12-06 phase closed
  is_done auto M0 2026-12-01 phase review
  is_done auto M1 2026-12-02 phase pr-open
  is_done auto M2 2026-12-03 phase merged
  is_done auto M4 2026-12-05 stage prod
  for r in M5 M7 M8; do not_done auto "$r" "closed"; done
  msl M6; has "$M: after closing, the marked date still wins for M6" ' · done 2026-11-30'

  # 1. back: a phase corrected back undoes it.
  put back requirements.md '# back' '' 'Synthetic.' '' '## Milestones' "$MS4" '| M1 | one | none | merged |'
  track back
  at 2026-12-03T10:00:00Z mark back merged --at 2026-12-03T10:00:00Z
  look back merged
  is_done back M1 2026-12-03 phase merged
  at 2026-12-04T10:00:00Z mark back phase review --at 2026-12-04T10:00:00Z
  look back corrected
  not_done back M1 "corrected back to review"

  # 1. never: closed without merging.
  put never requirements.md '# never' '' 'Synthetic.' '' '## Milestones' "$MS4" \
    '| M1 | one | none | merged |' '| M2 | two | none | closed |' '| M3 | three | none | pr-open |' '| M4 | four | none | in-progress |'
  track never
  at 2026-12-02T10:00:00Z set never phase in-progress
  at 2026-12-03T10:00:00Z mark never closed --at 2026-12-03T10:00:00Z
  look never closed
  not_done never M1 "closed, never merged"
  not_done never M3 "closed, never opened a PR"
  is_done never M2 2026-12-03 phase closed
  is_done never M4 2026-12-02 phase in-progress

  # 2. Bad values: refused, naming the milestone, and nothing written.
  put bad requirements.md '# bad' '' 'Synthetic.' '' '## Milestones' "$MS4" '| M1 | one | none | merged |' '| M2 | two | none | - |'
  track bad
  f="$ROOT/.agent/status/bad.json"
  before=$(cksum < "$f")
  for val in shipped 'deployed:' 'deployed:pr/od' 'merged closed'; do
    put bad requirements.md '# bad' '' 'Synthetic.' '' '## Milestones' "$MS4" '| M1 | one | none | merged |' "| M2 | two | none | $val |"
    run "$KS" sync bad; code "$M: sync refuses done when '$val'" 2
    has "$M: the refusal of '$val' names the milestone" 'M2'
    has "$M: the refusal of '$val' lists the phases" 'drafting'
    has "$M: the refusal of '$val' lists pr-open" 'pr-open'
    after=$(cksum < "$f")
    eq "$M: a refused sync ('$val') leaves the status file as it was" "$after" "$before"
  done
  put bad requirements.md '# bad' '' 'Synthetic.' '' '## Milestones' "$MS4" '| M1 | one | none | merged |' '| M2 | two | none | shipped |'
  run "$KS" sync bad
  has "$M: the refusal of 'shipped' lists deployed:<stage>" 'deployed:'

  # 3. R24: --check compares the column.
  put chk requirements.md '# chk' '' 'Synthetic.' '' '## Milestones' "$MS4" '| M1 | one | none | merged |'
  track chk
  run "$KS" --check chk
  hasnt "$M: --check finds requirements.md and the status file the same after a sync" 'Milestones differs from the status file'
  put chk requirements.md '# chk' '' 'Synthetic.' '' '## Milestones' "$MS4" '| M1 | one | none | closed |'
  run "$KS" --check chk; code "$M: --check fails on an edited done-when column" 1
  has "$M: --check says to sync on an edited done-when column" "^MISMATCH +chk: requirements\\.md's ## Milestones differs from the status file.*Run: kit-status sync chk"
  run "$KS" sync chk; code "$M: sync chk after the edit" 0
  run "$KS" --check chk
  hasnt "$M: --check is quiet again after the sync" 'Milestones differs from the status file'
}

# ---- 4: R23 at risk on hand-blocked work ----------------------------------------------------------------------------
risks_of() {  # the report's "Risks to dates" bullets, from out
  awk '/^\*\*Risks to dates\*\*/ { on = 1; next } on && /^$/ { exit } on { print }' <<<"$out"
}
at_risk() {
  local mock=$1 rk line
  setup "$mock" "$mock-risk"
  put risk requirements.md '# risk' '' 'Synthetic.' '' '## Milestones' '| id | milestone | target |' '|---|---|---|' \
    '| M1 | beta launch | 2027-01-15 |' '| M2 | vendor switch | 2027-02-01 |' '| M4 | someday | none |'
  put risk plan.md '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| B1 | S | - | M1 | wire the importer |' '| B2 | S | - | M1 | pick a vendor |' '| B3 | M | - | M1 | draft the export |' \
    '| B4 | S | - | M2 | sign the vendor |' '| B6 | S | - | M4 | tidy the docs |' '| B7 | S | - | M1 | write the notes |'
  put risk decisions.md '# Decisions' '' '### D-1: Which vendor do we pick?   [blocks: B2, B4]  [reversible: yes]' \
    '**Status:** open · **Raised:** 2026-12-01 by test'
  track risk
  run "$KS" set risk task B1 block --reason 'waiting for a test account'; code "$M: block B1 by hand" 0
  run "$KS" set risk task B3 block --reason 'the export format is unsettled'; code "$M: block B3 by hand" 0
  run "$KS" set risk task B6 block --reason 'the docs owner is away'; code "$M: block B6 by hand" 0
  put late requirements.md '# late' '' 'Synthetic.' '' '## Milestones' '| id | milestone | target |' '|---|---|---|' \
    '| M3 | old cutover | 2026-12-01 |'
  put late plan.md '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| B5 | S | - | M3 | move the old data |'
  track late
  run "$KS" set late task B5 block --reason 'the old host is frozen'; code "$M: block B5 by hand" 0

  look risk
  eq "$M: risk M1, with tasks blocked by hand and a target, is at-risk" "$(st M1)" at-risk
  msl M1; has "$M: the detail names the hand-blocked tasks, not the one waiting on a decision" '^  M1 beta launch · target 2027-01-15 · .*at risk: blocked by hand \(B1, B3\)'
  rk=$(st M2)
  if [[ "$rk" != at-risk && "$rk" != "(no json)" && -n "$rk" ]]; then ok; else out="state: $rk"; bad "$M: risk M2, only waiting on a decision, isn't at-risk"; fi
  msl M2; hasnt "$M: the detail doesn't call M2 blocked by hand" 'blocked by hand|at risk'
  rk=$(st M4)
  if [[ "$rk" != at-risk && "$rk" != "(no json)" && -n "$rk" ]]; then ok; else out="state: $rk"; bad "$M: risk M4, hand-blocked with no target, isn't at-risk"; fi
  msl M4; hasnt "$M: the detail doesn't call M4 at risk (no target)" 'at risk'
  look late
  eq "$M: late M3, past its target with a task blocked by hand, is missed, not at-risk" "$(st M3)" missed
  msl M3; hasnt "$M: the detail doesn't call M3 at risk" 'at risk'

  run "$KS"; code "$M: the screen prints" 0
  has "$M: the screen's next milestone names the hand-blocked tasks" '^  next milestone: M1 beta launch · target 2027-01-15 · .*at risk: blocked by hand \(B1, B3\)'
  run "$KS" risk --line; code "$M: risk --line prints" 0
  has "$M: --line says M1 is at risk" ' · M1 2027-01-15 at risk · '

  run "$KS" --report --no-record; code "$M: the report prints with a hand-blocked at-risk milestone" 0
  has "$M: the report's Dates row says beta launch is at risk" '^\| risk \| beta launch \| 2027-01-15 \| [^|]+ \| at risk \|$'
  out=$(risks_of)
  line=$(grep -F 'beta launch' <<<"$out") || line=""
  if [[ -n "$line" ]] && grep -qF 'wire the importer' <<<"$line" && grep -qF 'draft the export' <<<"$line"; then ok
  else bad "$M: the report has a risk line for beta launch naming both hand-blocked goals"; fi
  out=$line; hasnt "$M: that risk line doesn't name the task only waiting on a decision" 'pick a vendor'
  out=$line; hasnt "$M: that risk line names goals, not task ids" '\bB[0-9]\b'
  out=$(risks_of); hasnt "$M: no risk line for vendor switch (only waiting on a decision)" 'vendor switch'
  out=$(risks_of); hasnt "$M: no risk line for someday (no target)" 'someday'
}

# ---- 5, 6: with a pace -----------------------------------------------------------------------------------------------
sentence() {  # the report's pace sentence, from out
  grep -E '^Estimates assume the recent pace continues' <<<"$out" || echo "(no pace sentence)"
}
SENT_CAL='Estimates assume the recent pace continues (5 tasks finished over the last 7 days). They cover build work, not review or deployment.'
SENT_WD='Estimates assume the recent pace continues (5 tasks finished over the last 5 working days). They cover build work, not review or deployment.'
paced() {
  local mock=$1 k a line
  setup "$mock" "$mock-pace"
  # The workdays fixture: five tasks (10 points) from Fri 12-04 09:00 to Thu 12-10; 7 calendar days, 5 working days.
  put past requirements.md '# past' '' 'Synthetic.' '' '## Milestones' '| id | milestone | target |' '|---|---|---|' '| M1 | one | none |'
  put past plan.md '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| H1 | S | - | - | first |' '| H2 | M | - | - | second |' '| H3 | S | - | - | third |' '| H4 | L | - | - | fourth |' '| H5 | M | - | - | fifth |'
  track past
  run "$KS" set past task H1 start --at 2026-12-04T09:00:00Z; code "$M: past H1 started" 0
  for a in H1:2026-12-07T09 H2:2026-12-08T09 H3:2026-12-09T09 H4:2026-12-10T09 H5:2026-12-10T15; do
    k=${a%%:*}
    run "$KS" set past task "$k" 'done' --at "${a#*:}:00:00Z"; code "$M: past $k done at ${a#*:}:00" 0
  done
  put steady requirements.md '# steady' '' 'Synthetic.' '' '## Milestones' '| id | milestone | target |' '|---|---|---|' '| M1 | steady state | 2027-06-01 |'
  put steady plan.md '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| O1 | S | - | M1 | connect the feed |' '| O2 | S | - | M1 | tune the alerts |'
  track steady
  look steady
  eq "$M: steady M1 is on track by the estimate before any block" "$(st M1)" on-track
  run "$KS" set steady task O1 block --reason 'the feed vendor is late'; code "$M: block O1 by hand" 0
  look steady
  eq "$M: steady M1, on track by the estimate, is at-risk once O1 is blocked by hand" "$(st M1)" at-risk
  msl M1; has "$M: the detail names O1" 'at risk: blocked by hand \(O1\)'
  run "$KS" --report --no-record; code "$M: the report prints" 0
  out=$(risks_of)
  line=$(grep -F 'steady state' <<<"$out") || line=""
  out=$line; has "$M: the report's risk line for steady state names the blocked goal" 'connect the feed'
  out=$line; hasnt "$M: the report doesn't call steady state negative days late" '-[0-9]+ days? late'

  # 6. The pace sentence.
  if [[ $mock == web ]]; then
    run env KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" "$KS" --report --no-record
    eq "$M (the mock, mon-fri): the pace sentence counts working days" "$(sentence)" "$SENT_WD"
    run env KIT_ADAPTER="$(scratch_kit web unset)" "$KS" --report --no-record
    eq "$M (a copy without the line): the pace sentence is 0.6.2's" "$(sentence)" "$SENT_CAL"
  else
    run env KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" "$KS" --report --no-record
    eq "$M (the mock, unset): the pace sentence is 0.6.2's" "$(sentence)" "$SENT_CAL"
    run env KIT_ADAPTER="$(scratch_kit workspace monfri "$KEY=mon-fri")" "$KS" --report --no-record
    eq "$M (a copy with mon-fri): the pace sentence counts working days" "$(sentence)" "$SENT_WD"
  fi
  run env KIT_ADAPTER="$(scratch_kit "$mock" invalid "$KEY=mon-funday")" "$KS" --report --no-record
  eq "$M (an invalid value): the pace sentence is 0.6.2's" "$(sentence)" "$SENT_CAL"
}

for mock in web workspace; do
  milestones "$mock"
  at_risk "$mock"
  paced "$mock"
done
finish

#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold code for a child bash
# The state locks hold one writer at a time (web-agent-kit's core-0.3-adoption D-5). kit-status, Hawthorne and Moab
# each took a lock with `mkdir`, which some builds don't make atomic: uutils coreutils 0.10, Ubuntu 26.04's default,
# tells more than one racing caller it made the directory, so parallel `kit-status set … task … start` calls lost
# updates. The locks now share kc_lock_try (lib/common.sh), an O_EXCL file. This checks kc_lock_try itself (one winner
# among 16 racers, every round; held, released, a 0.3.1 lock directory counts as held, the removal hint), then each
# tool's lock under a `mkdir` that always says it made the directory, first on PATH, so the test fails on a mkdir lock
# whatever the host's mkdir does: 8 parallel kit-status task starts all land and leave no lock, and 8 racers through
# hw_lock and through mb_lock each run a read-sleep-write increment that only adds up if they take turns.
# Synthetic data only; nothing is written outside $WORK. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" KIT_STATUS_NOW=2026-11-26T08:00:00Z CORE

# A child bash with the lock helpers loaded: lk '<code>' [args...]
lk() { bash -c '. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; c=$1; shift; eval "$c"' _ "$@"; }

# ---- 1. kc_lock_try ---------------------------------------------------------------------------------------------
L="$WORK/race"; mkdir -p "$L"
bad_rounds=0
for (( r = 0; r < 40; r++ )); do
  rm -f "$L/lock" "$L/won"
  for (( i = 0; i < 16; i++ )); do lk 'kc_lock_try "$1" && echo win >> "$2"' "$L/lock" "$L/won" & done; wait
  n=$(wc -l < "$L/won" 2>/dev/null || echo 0)
  (( n == 1 )) || bad_rounds=$((bad_rounds + 1))
done
eq "one winner among 16 racers, in each of 40 rounds" "$bad_rounds" 0
rm -f "$L/lock"
run lk 'kc_lock_try "$1" && echo first; kc_lock_try "$1" || echo held' "$L/lock"
has "a free lock is taken" '^first$'; has "a held one isn't taken again" '^held$'
if grep -qE '^[0-9]+$' "$L/lock"; then ok; else bad "the lock file holds the taker's pid"; fi
run lk 'kc_lock_release "$1"; [[ ! -e "$1" ]] && echo gone; kc_lock_try "$1" && echo again' "$L/lock"
has "release removes it" '^gone$'; has "and it can be taken again" '^again$'
run lk 'kc_lock_remove_cmd "$1"' "$L/lock"; has "the hint for a lock file" "^rm -f '$L/lock'\$"
rm -f "$L/lock"; mkdir "$L/lock"
run lk 'kc_lock_try "$1" || echo held; kc_lock_remove_cmd "$1"' "$L/lock"
has "a 0.3.1 lock directory counts as held" '^held'; has "and its hint is rmdir" "rmdir '$L/lock'"
rmdir "$L/lock"

# ---- A mkdir that always says it made the directory: what a non-atomic mkdir does, at worst ---------------------
REAL_MKDIR=$(command -v mkdir)
mkdir -p "$WORK/liar"
printf '#!/usr/bin/env bash\n# says yes even when the directory exists\nargs=(); for a in "$@"; do [[ "$a" == -p ]] || args+=("$a"); done\nexec %q -p -- "${args[@]}"\n' "$REAL_MKDIR" > "$WORK/liar/mkdir"
chmod +x "$WORK/liar/mkdir"
LIAR_PATH="$WORK/liar:$PATH"
run env PATH="$LIAR_PATH" bash -c 'mkdir "$1" && mkdir "$1" && echo twice' _ "$WORK/liar/d"
has "the stand-in mkdir says yes twice" '^twice$'

# ---- 2. kit-status: parallel task starts all land ---------------------------------------------------------------
R="$WORK/repo"; new_git "$R"; mkdir -p "$R/.kit" "$R/docs/specs/robust"; printf 'BASE_BRANCH=main\n' > "$R/.kit/mock.conf"
cd "$R" || exit 2
run kit-status init robust; code "init" 0
lost=0
for (( r = 0; r < 5; r++ )); do
  { printf '# Plan\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for (( i = 1; i <= 8; i++ )); do printf '| R%dT%d | S | - | - | task %d |\n' "$r" "$i" "$i"; done; } > docs/specs/robust/plan.md
  run kit-status sync robust
  for (( i = 1; i <= 8; i++ )); do PATH="$LIAR_PATH" kit-status set robust task "R${r}T$i" start >/dev/null 2>&1 & done; wait
  n=$(jq --arg p "R${r}T" '[.tasks[] | select((.id | startswith($p)) and .status == "in_progress")] | length' .agent/status/robust.json)
  [[ "$n" == 8 ]] || { lost=$((lost + 1)); out="round $r: $n of 8 landed"; }
done
eq "8 parallel task starts all land, in each of 5 rounds" "$lost" 0
if [[ ! -e .agent/status/.lock ]]; then ok; else bad "kit-status leaves no lock behind"; fi

# ---- 3. Hawthorne's and Moab's locks ----------------------------------------------------------------------------
race() {  # race <lib> <dir var> <lock fn> <unlock fn>: 8 racers, each a read-sleep-write increment under the lock
  local D="$WORK/$3" i
  mkdir -p "$D"; echo 0 > "$D/count"
  for (( i = 0; i < 8; i++ )); do
    PATH="$LIAR_PATH" bash -c '. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/$1"
      printf -v "$2" "%s" "$5"; "$3"; n=$(cat "$5/count"); sleep 0.05; echo $((n + 1)) > "$5/count"; "$4"' \
      _ "$1" "$2" "$3" "$4" "$D" 2>/dev/null &
  done
  wait
  eq "$3: 8 racers took turns" "$(cat "$D/count")" 8
  if [[ ! -e "$D/.lock" ]]; then ok; else bad "$3 leaves no lock behind"; fi
}
race hawthorne/run.sh HW_DIR hw_lock hw_unlock
race moab/campaign.sh CD mb_lock mb_unlock

finish

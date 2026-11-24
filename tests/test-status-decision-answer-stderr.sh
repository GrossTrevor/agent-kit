#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# `kit-status decision answer` writes nothing on stderr (core-0.3.1 review, K-1). On a scratch spec in each mock, four
# open decisions are answered as decided, deferred-with-default, superseded and decided-by-hawthorne, and each call
# must exit 0 with an empty stderr (a stray line in the script shows up there as "command not found").
# Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_STATUS_NOW=2026-11-18T09:00:00Z
KS="$CORE/bin/kit-status"

brief() {  # brief <file> <question> <blocks>
  cat > "$1" <<BRIEF
### D-0: $2  [blocks: $3]  [reversible: yes]
**Why it matters now:** a synthetic fixture needs an answer before its tasks start.
**Context:** a scratch spec in a test (synthetic).
**Options:**
  A. the first option — cheap, nothing ruled out
  B. the second option — dearer, nothing ruled out
**Recommendation:** A because it is cheaper. Confidence: high.
  What would change it: a cost we didn't know. If it turns out wrong: answer again with a new entry.
**Timeline impact:** none.
BRIEF
}

answer() {  # answer <label> <spec> <D-id> <status>: stdout and stderr kept apart
  local err="$WORK/err.txt"
  "$KS" decision answer "$2" "$3" --status "$4" --answer-file "$WORK/a.md" --at 2026-11-19 > "$WORK/stdout.txt" 2> "$err"; rc=$?
  out=$(cat "$WORK/stdout.txt"); code "$1: $4 exits 0" 0
  out=$(cat "$err"); eq "$1: $4 writes nothing on stderr" "$out" ""
}

suite() {  # suite <label> <adapter> <root> <specs dir, relative>
  local L=$1 R=$3 S=$4 t n
  export KIT_ADAPTER=$2
  cd "$R" || exit 2
  mkdir -p "$S/items"
  printf '# items\n\nSynthetic.\n' > "$S/items/requirements.md"
  { printf '# Plan\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for t in T1 T2 T3 T4; do printf '| %s | S | - | - | synthetic goal %s |\n' "$t" "$t"; done
  } > "$S/items/plan.md"
  if [[ -e "$R/.git" ]]; then git add "$S"; git commit -qm "specs"; fi
  run "$KS" init items; code "$L: init" 0; run "$KS" sync items; code "$L: sync" 0
  for n in 1 2 3 4; do
    brief "$WORK/b$n.md" "Synthetic question $n?" "T$n"
    run "$KS" decision add items --file "$WORK/b$n.md" --by t; code "$L: D-$n added" 0
  done
  printf 'A.\n' > "$WORK/a.md"
  answer "$L" items D-1 decided
  answer "$L" items D-2 deferred-with-default
  answer "$L" items D-3 superseded
  answer "$L" items D-4 decided-by-hawthorne
}

W="$WORK/web"; new_git "$W"; mkdir -p "$W/.kit"; printf 'BASE_BRANCH=main\n' > "$W/.kit/mock.conf"
printf '.agent/\n' > "$W/.git/info/exclude"; git -C "$W" add .kit; git -C "$W" commit -qm kit
suite web "$CORE/tests/mocks/web/kit/adapter.conf" "$W" docs/specs

X="$WORK/ws"; mkdir -p "$X/.wskit" "$X/src"; printf 'BASE_BRANCH=main\n' > "$X/.wskit/kit.conf"; new_git "$X/src/pkga"
suite workspace "$CORE/tests/mocks/workspace/kit/adapter.conf" "$X" specs

finish

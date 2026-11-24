#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold regexes
# "Marked blocked by hand" after an answer (core-0.3.1 review, K-1; R22): tasks are matched on 0.3.0's free tokens,
# each token of the answered decision's blocks that no other open decision holds, while the Unblocked and Still
# waiting text stays item-based. On a scratch spec in each mock, with D-1 [blocks: T3 T4], D-2 open on T4 and T3
# marked blocked by hand: answering D-1 lists T3 under "Marked blocked by hand", and T4 (held by D-2) is not listed.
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

suite() {  # suite <label> <adapter> <root> <specs dir, relative>
  local L=$1 R=$3 S=$4 t
  export KIT_ADAPTER=$2
  cd "$R" || exit 2
  mkdir -p "$S/items"
  printf '# items\n\nSynthetic.\n' > "$S/items/requirements.md"
  { printf '# Plan\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    for t in T1 T2 T3 T4; do printf '| %s | S | - | - | synthetic goal %s |\n' "$t" "$t"; done
  } > "$S/items/plan.md"
  if [[ -e "$R/.git" ]]; then git add "$S"; git commit -qm "specs"; fi
  run "$KS" init items; code "$L: init" 0; run "$KS" sync items; code "$L: sync" 0
  brief "$WORK/b1.md" "Do T3 and T4 go together?" "T3 T4"
  brief "$WORK/b2.md" "Does T4 wait for the vendor?" "T4"
  run "$KS" decision add items --file "$WORK/b1.md" --by t; code "$L: D-1 added" 0
  run "$KS" decision add items --file "$WORK/b2.md" --by t; code "$L: D-2 added" 0
  printf 'a synthetic vendor reply\n' > "$WORK/reason.md"
  run "$KS" set items task T3 block --reason-file "$WORK/reason.md"; code "$L: T3 blocked by hand" 0
  printf 'A.\n' > "$WORK/a.md"
  run "$KS" decision answer items D-1 --status decided --answer-file "$WORK/a.md" --at 2026-11-19
  code "$L: D-1 answered" 0
  has "$L: T3 is listed as blocked by hand (free token, 0.3.0)" '^Marked blocked by hand, so still blocked until the lead clears them: T3 \(a synthetic vendor reply\)$'
  hasnt "$L: T4 is not listed (D-2 holds it)" '^Marked blocked by hand.*T4'
  has "$L: the item is still waiting, as an item" '^Still waiting: T3 T4 \(still waiting on D-2\)$'
  has "$L: nothing unblocked yet" '^Unblocked: nothing yet$'
}

W="$WORK/web"; new_git "$W"; mkdir -p "$W/.kit"; printf 'BASE_BRANCH=main\n' > "$W/.kit/mock.conf"
printf '.agent/\n' > "$W/.git/info/exclude"; git -C "$W" add .kit; git -C "$W" commit -qm kit
suite web "$CORE/tests/mocks/web/kit/adapter.conf" "$W" docs/specs

X="$WORK/ws"; mkdir -p "$X/.wskit" "$X/src"; printf 'BASE_BRANCH=main\n' > "$X/.wskit/kit.conf"; new_git "$X/src/pkga"
suite workspace "$CORE/tests/mocks/workspace/kit/adapter.conf" "$X" specs

finish

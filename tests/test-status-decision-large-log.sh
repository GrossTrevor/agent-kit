#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# `kit-status decision answer` on a large log (core-0.3.1 review, K-1). The answer's jq used to take the whole log on its
# command line (--argjson), and one argument is capped at 128 KiB, so a log of a few hundred decisions made that jq fail
# with "Argument list too long": the answer was written with "**Unblocked:** nothing else" and the command exited 0.
#   1. A repo log of 500 decided entries plus three open ones: answering D-501 (blocks T9001, T9002) reports T9001 as
#      unblocked and T9002 as still waiting on D-502, and writes the same under **Unblocked:**.
#   2. A jq that fails on the unblocked computation makes the command exit non-zero, say so, and leave the decision (D-503) open.
# Both mock kits. Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_STATUS_NOW=2026-11-18T09:00:00Z
KS="$CORE/bin/kit-status"
N=500
JQ_REAL=$(command -v jq) || { echo "jq missing" >&2; exit 2; }
export JQ_REAL
cat > "$WORK/jqwrap" <<'EOS'
#!/usr/bin/env bash
for a in "$@"; do [[ "$a" == *blocks_text* ]] && exit 5; done
exec "$JQ_REAL" "$@"
EOS

mklog() {  # mklog <file>: N decided entries, then three open ones
  local i q
  q=$(printf 'a synthetic question that is about as long as a real decision heading tends to be, %.0s' 1 2)
  {
    printf '# Decisions\n\n'
    for (( i = 1; i <= N; i++ )); do
      printf '### D-%d: %s %d?  [blocks: T%d]  [reversible: yes]\n**Status:** decided · **Raised:** 2026-11-01 · **Decided:** 2026-11-02\n\nbody\n\n' "$i" "$q" "$i" "$i"
    done
    printf '### D-%d: the first open one?  [blocks: T9001, T9002]  [reversible: yes]\n**Status:** open · **Raised:** 2026-11-01\n\nbody\n\n' $(( N + 1 ))
    printf '### D-%d: the second open one?  [blocks: T9002]  [reversible: yes]\n**Status:** open · **Raised:** 2026-11-01\n\nbody\n\n' $(( N + 2 ))
    printf '### D-%d: the third open one?  [blocks: T9003]  [reversible: yes]\n**Status:** open · **Raised:** 2026-11-01\n\nbody\n\n' $(( N + 3 ))
  } > "$1"
}

suite() {  # suite <label> <adapter> <root> <specs dir, relative>
  local L=$1 R=$3 S=$4 id=D-$((N + 1)) id3=D-$((N + 3)) after
  export KIT_ADAPTER=$2
  cd "$R" || exit 2
  mkdir -p "$S"; mklog "$S/decisions.md"
  if [[ -e "$R/.git" ]]; then git add "$S"; git commit -qm "log"; fi
  printf 'A.\n' > "$WORK/a.md"

  # ---- 1. the large log
  run "$KS" decision answer repo "$id" --status decided --answer-file "$WORK/a.md" --at 2026-11-19
  code "$L: answering on a $N-entry log" 0
  has "$L: T9001 is unblocked" '^Unblocked: T9001$'
  has "$L: T9002 is still waiting on the second open decision" '^Still waiting: T9002 \(still waiting on D-'$((N + 2))'\)'
  has "$L: the other open decisions are counted" '^Open decisions left: 2$'
  eq "$L: the log says what it unblocked" "$(grep -A8 "^### $id:" "$S/decisions.md" | grep -c '^\*\*Unblocked:\*\* T9001$')" 1

  # ---- 2. a failing jq stops the answer and writes nothing
  mkdir -p "$WORK/failjq"
  cp "$WORK/jqwrap" "$WORK/failjq/jq"
  chmod +x "$WORK/failjq/jq"
  run env PATH="$WORK/failjq:$PATH" "$KS" decision answer repo "$id3" --status decided --answer-file "$WORK/a.md" --at 2026-11-19
  if [[ "$rc" != 0 ]]; then ok; else bad "$L: a failing jq makes the answer exit non-zero (exit $rc)"; fi
  hasnt "$L: and it doesn't report success" "^$id3 decided"
  after=$(grep -A8 "^### $id3:" "$S/decisions.md" | grep -c '^\*\*Answer')
  eq "$L: and no answer was written for it" "$after" 0
}

W="$WORK/web"; new_git "$W"; mkdir -p "$W/.kit"; printf 'BASE_BRANCH=main\n' > "$W/.kit/mock.conf"
printf '.agent/\n' > "$W/.git/info/exclude"; git -C "$W" add .kit; git -C "$W" commit -qm kit
suite web "$CORE/tests/mocks/web/kit/adapter.conf" "$W" docs/specs

X="$WORK/ws"; mkdir -p "$X/.wskit" "$X/src"; printf 'BASE_BRANCH=main\n' > "$X/.wskit/kit.conf"; new_git "$X/src/pkga"
suite workspace "$CORE/tests/mocks/workspace/kit/adapter.conf" "$X" specs

finish

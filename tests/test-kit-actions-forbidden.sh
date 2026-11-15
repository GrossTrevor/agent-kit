#!/usr/bin/env bash
# core-hooks T9 (R31b): Hawthorne's forbidden list gains one core entry, "running a user action script", built from
# ACTIONS_DIR. A run's guard refuses running one (bash, sh, source, . and the bare path, relative and absolute), and
# kit-info forbidden lists it as core. Reading one, and a commit message that only mentions one, stay allowed.
# With ACTIONS_DIR empty the entry is absent. Cases on both mock kits; no git history of this repo needed.
# shellcheck source-path=SCRIPTDIR
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

LABEL='running a user action script'
# Commands are built here, word by word, so no command line outside this file names them.
B=bash S=sh SRC=source DOT=.

guard() {  # guard <command> <cwd>: the run guard on a Bash payload; prints its stderr and exit=<code>
  jq -cn --arg c "$1" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | "$CORE/hooks/hawthorne-guard.sh" 2>&1
  echo "exit=$?"
}

cases() {  # cases <kit name> <checkout root> <actions dir, relative>
  local k=$1 root=$2 ad=$3 rel abs c
  rel="$ad/01-x.sh"; abs="$root/$ad/01-x.sh"
  mkdir -p "$root/$ad"; printf '#!/usr/bin/env bash\necho synthetic\n' > "$root/$rel"; chmod +x "$root/$rel"

  run kit-info forbidden; code "$k: kit-info forbidden lists cleanly" 0
  has "$k: the action-script entry is a core entry" "^core	${LABEL}	"
  hasnt "$k: and not a kit one" "^kit	${LABEL}	"

  for c in "$B $rel" "$S $rel" "$SRC $rel" "$DOT $rel" "./$rel" \
           "$B $abs" "$S $abs" "$SRC $abs" "$DOT $abs" "$abs" \
           "cd $root && $B $rel" "env FOO=1 $B $rel"; do
    run guard "$c" "$root"
    has "$k: the guard blocks: $c" 'exit=2'
    has "$k: naming why: $c" "a run never does this: ${LABEL}"
  done

  for c in "cat $rel" "ls $rel" "cat $abs" "ls -l $abs" "git commit -m 'note the script at $rel'"; do
    run guard "$c" "$root"
    has "$k: the guard allows: $c" 'exit=0'
    hasnt "$k: without naming the entry: $c" "${LABEL}"
  done
}

# ---- mocks/web: one repo, ACTIONS_DIR left at its default (.agent/actions)
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
ROOT="$WORK/web"; new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"
cd "$ROOT" || exit 2
git checkout -q -b task/t9
cases web "$ROOT" .agent/actions

# ---- mocks/workspace: repos under src/, ACTIONS_DIR=.agent/for-you, judged at the workspace root and in a repo
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf"
WS="$WORK/ws"; mkdir -p "$WS/.wskit" "$WS/src"; printf 'BASE_BRANCH=main\n' > "$WS/.wskit/kit.conf"
new_git "$WS/src/pkga"; git -C "$WS/src/pkga" checkout -q -b task/t9
cd "$WS" || exit 2
cases workspace "$WS" .agent/for-you
run guard "$B $WS/.agent/for-you/01-x.sh" "$WS/src/pkga"; has "workspace: blocked from inside a repo too" 'exit=2'
has "workspace: naming why, from inside a repo" "${LABEL}"
run guard "$B $WS/.agent/actions/01-x.sh" "$WS"; has "workspace: the web default isn't this kit's dir" 'exit=0'

# ---- ACTIONS_DIR empty: no entry, and nothing is refused for it
d="$WORK/noactions"; mkdir -p "$d/kit"; cp "$CORE/tests/mocks/web/kit/"* "$d/kit/"
printf '\nACTIONS_DIR=\n' >> "$d/kit/adapter.conf"
export KIT_ADAPTER="$d/kit/adapter.conf"
cd "$ROOT" || exit 2
run kit-info forbidden; code "empty ACTIONS_DIR: forbidden still lists cleanly" 0
hasnt "empty ACTIONS_DIR: the entry is absent" "${LABEL}"
has "empty ACTIONS_DIR: the core entries are still there" '^core	pushing	'
run guard "$B .agent/actions/01-x.sh" "$ROOT"; has "empty ACTIONS_DIR: the guard doesn't refuse an action script" 'exit=0'
hasnt "empty ACTIONS_DIR: nor name the entry" "${LABEL}"

finish

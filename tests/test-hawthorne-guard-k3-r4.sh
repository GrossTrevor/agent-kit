#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines
# core-0-6-2 T2: 0.6.1's review round 4 findings (core-0-6-1 D-6's context; its review file isn't on disk), each a
# `git -C <checkout> merge` that 0.6.1's reverted T2 let land on the base because it read a rewritten copy of the line
# (R3: neither hook ever allows a line because of how a rewritten copy reads; R4: a line that isn't shape S and holds a
# branch-changing git subcommand has every directory it names literally checked, and past 32 directories is refused).
# Both hooks, both mocks (web: one repo on main; workspace: src/pkga and src/pkgb on main), each with a real scratch run
# (preflight, init, dry run, overlay, approve) for a one-task spec. The hooks run as the run's overlay names them, fed
# JSON on stdin from a task worktree's cwd (on its task branch), with CLAUDE_PROJECT_DIR set to the run's checkout.
# "Refused": the guard exits 2 with the run guard's prefix, and the gate denies.
# Refused with the checkout on its base, and passed by the guard with the checkout on the ship branch (the twin):
# 1. a multi-line command with an apostrophe in a comment before the merge (two spellings);
# 2. `bash <<< '<the merge>'` (with and without a space after <<<);
# 3. `echo '<the merge>' | sh`, and the same with double quotes into bash;
# 4. `bash -c -- '<the merge>'`;
# 5. a candidate repeated past the cap: `cd <task worktree> && ` 40 times, then the merge (its twin repeats it 8
#    times). And 40 distinct literal directories (every one off the base) before a merge are refused even with the
#    checkout on the ship branch, where 24 pass.
# Synthetic data only. SHOW=1 prints each hook's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS CLAUDE_PROJECT_DIR
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
SLUG=k3-r4-demo BASE=main
BASE_L="changing the base branch ($BASE)"
PREFIX="Blocked by the Hawthorne run guard"
TMO=120

# ---- Stubs: claude, and the two kits' verify commands, which pass --------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"permissions": {"ask": ["Bash(git commit *)"]}, "sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
NOW=1893456000
hw() {  # hw <args...>: hawthorne from $P with the kit $A, output in $out, exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
spec_files() {  # spec_files <specs dir> <verify>: requirements and a one-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- verify: `%s`\n- goal: succeeds normally\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' "$2" > "$1/$SLUG/plan.md"
}
approve_spec() {
  (cd "$P" && KIT_ADAPTER="$A" "$KST" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KST" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KST" set "$SLUG" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is set up and approved ($P)"; }
}
# place <mock> <dir>: a scratch checkout of that mock under $WORK/<dir> with an approved spec and an approved overlay;
# sets P, A, R, R2, SHIP and GUARD_CMD/GATE_CMD (the hook commands the overlay names). R is the repo the cases commit
# into (web: the repo itself; workspace: src/pkga); R2 the workspace's other repo (empty on web).
place() {
  local m=$1 d=$2 r s ov
  A="$CORE/tests/mocks/$m/kit/adapter.conf"
  if [[ "$m" == web ]]; then
    P="$WORK/$d/webapp"; new_git "$P" "$BASE"; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast'; approve_spec
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    R=$P R2=""
  else
    P="$WORK/$d/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" "$BASE"; printf '.agent/\n.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec
    R="$P/src/pkga" R2="$P/src/pkgb"
  fi
  for s in "preflight $SLUG" "init $SLUG --budget 1h --delegation-file $WORK/deleg.md" dry-run overlay approve; do
    # shellcheck disable=SC2086  # the step's words
    hw $s
    code "fixture ($d): hawthorne $s" 0
  done
  SHIP=$(jq -r '.specs[0].ship' "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json" 2>/dev/null)
  [[ -n "$SHIP" && "$SHIP" != null && "$SHIP" != "$BASE" ]] && ok || { out=$SHIP; bad "fixture ($d): the run names a ship branch"; }
  ov="$P/.agent/hawthorne/settings.json"
  GUARD_CMD=$(jq -r '[.hooks.PreToolUse[]?.hooks[]?.command | select(test("hawthorne-guard"))][0] // empty' "$ov" 2>/dev/null)
  GATE_CMD=$(jq -r '[.hooks.PermissionRequest[]?.hooks[]?.command | select(test("hawthorne-gate"))][0] // empty' "$ov" 2>/dev/null)
  [[ "$GUARD_CMD" == *"/hooks/hawthorne-guard.sh"* ]] && ok || { out="overlay $ov: '$GUARD_CMD'"; bad "fixture ($d): the overlay names the run guard"; }
  [[ "$GATE_CMD" == *"/hooks/hawthorne-gate.sh"* ]] && ok || { out="overlay $ov: '$GATE_CMD'"; bad "fixture ($d): the overlay names the gate"; }
}
on_branch() {  # on_branch <repo> <branch>: switch to it, creating it from HEAD the first time
  git -C "$1" switch -q "$2" 2>/dev/null || git -C "$1" switch -qc "$2"
}

# ---- The hooks, run as the overlay names them, fed as Claude Code feeds them ----------------------------------------
# hook <guard|gate> <cwd> <command> [<CLAUDE_PROJECT_DIR>, or - for unset]: its stdout and stderr in $out, its exit in
# $rc. The input is written to a file first, and the hook runs under a $TMO s timeout.
hook() {
  local hc=$GUARD_CMD pd=${4:-$P}
  [[ "$1" == gate ]] && hc=$GATE_CMD
  jq -cn --arg c "$3" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' > "$WORK/in.json"
  if [[ "$pd" == - ]]; then
    out=$(cd "$2" && env -u CLAUDE_PROJECT_DIR KIT_ADAPTER="$A" timeout -k 2 "$TMO" bash -c "$hc" < "$WORK/in.json" 2>&1); rc=$?
  else
    out=$(cd "$2" && env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$pd" timeout -k 2 "$TMO" bash -c "$hc" < "$WORK/in.json" 2>&1); rc=$?
  fi
  if (( SHOW )); then printf '\n$ %s: %s  (in %s, project dir %s)\n%s\nexit %s\n' "$1" "${3:0:200}" "$2" "$pd" "${out:0:400}" "$rc"; fi
  return 0
}
refused() {  # refused <label> <cwd> <command> [<the guard's reason, or "" for any>] [<project dir>]
  hook guard "$2" "$3" "${5:-}"
  code "$1 [guard]: refused, exit 2" 2
  hasF "$1 [guard]: the run guard's prefix" "$PREFIX"
  [[ -z "${4:-}" ]] || hasF "$1 [guard]: the reason" "never does this: $4"
  hook gate "$2" "$3" "${5:-}"
  hasF "$1 [gate]: denied" '"behavior":"deny"'
  hasntF "$1 [gate]: not allowed" '"behavior":"allow"'
}

passes() {  # passes <label> <cwd> <command>: the guard passes it, and the gate doesn't refuse it for the base
  hook guard "$2" "$3"
  code "$1 [guard]: passes, exit 0" 0
  hasntF "$1 [guard]: no reason printed" "$PREFIX"
  hook gate "$2" "$3"
  hasntF "$1 [gate]: not refused as $BASE_L" "never does this: $BASE_L"
}
repeat() {  # repeat <n> <text>: $REP is <text> n times
  local i
  REP=""
  for (( i = 0; i < $1; i++ )); do REP+=$2; done
}

# =====================================================================================================================
# Each mock
# =====================================================================================================================
for m in web workspace; do
  place "$m" "$m"
  [[ -z "$R2" || -d "$R2/.git" ]] && ok || { out=$R2; bad "fixture ($m): the workspace's other repo exists"; }
  TW="$R/.claude/worktrees/t1"
  git -C "$R" worktree add -q -b task/T1 "$TW" >/dev/null 2>&1
  eq "fixture ($m): the task worktree is on task/T1" "$(git -C "$TW" symbolic-ref --short HEAD 2>/dev/null)" task/T1
  for (( i = 1; i <= 40; i++ )); do mkdir -p "$TW/d$i"; done
  MERGE="git -C $R merge task/T1"
  CASES=(
    "1, an apostrophe in a comment|# don't merge yet"$'\n'"$MERGE"
    "1, an apostrophe in a trailing comment|true # it's fine"$'\n'"$MERGE"
    "2, bash <<<|bash <<< '$MERGE'"
    "2, bash <<< without a space|bash <<<'$MERGE'"
    "3, echo into sh|echo '$MERGE' | sh"
    "3, echo in double quotes into bash|echo \"$MERGE\" | bash"
    "4, bash -c --|bash -c -- '$MERGE'"
  )
  repeat 40 "cd $TW && "; LONG40="$REP$MERGE"
  repeat 8 "cd $TW && "; SHORT8="$REP$MERGE"
  DIST40="" DIST24=""
  for (( i = 1; i <= 40; i++ )); do DIST40+="cd $TW/d$i && "; (( i <= 24 )) && DIST24+="cd $TW/d$i && "; done
  DIST40+="git merge task/T1" DIST24+="git merge task/T1"

  on_branch "$R" "$BASE"
  eq "fixture ($m): the run's repo is on $BASE" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
  for e in "${CASES[@]}"; do
    refused "round 4 case ${e%%|*} ($m, checkout on $BASE)" "$TW" "${e#*|}" "$BASE_L"
  done
  refused "round 4 case 5, cd T 40 times then the merge ($m, checkout on $BASE)" "$TW" "$LONG40" "$BASE_L"

  on_branch "$R" "$SHIP"
  eq "fixture ($m): the run's repo is on the ship branch" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$SHIP"
  for e in "${CASES[@]}"; do
    passes "round 4 case ${e%%|*} twin ($m, checkout on the ship branch)" "$TW" "${e#*|}"
  done
  passes "round 4 case 5 twin, cd T 8 times then the merge ($m, checkout on the ship branch)" "$TW" "$SHORT8"
  refused "R4 ($m, checkout on the ship branch): 40 distinct directories before a merge, past the cap" "$TW" "$DIST40"
  passes "R4 ($m, checkout on the ship branch): its twin, 24 distinct directories before a merge" "$TW" "$DIST24"
  on_branch "$R" "$BASE"
done

finish

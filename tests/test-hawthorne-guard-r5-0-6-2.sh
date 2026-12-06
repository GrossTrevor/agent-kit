#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines, never run
# core-0-6-2's review round 5 (findings 1 to 4), on the fixture and helpers of tests/test-hawthorne-guard-r4b-0-6-2.sh,
# on both mocks:
#   E1 (finding 1): a $'\x..' escape split from its $ by a backslash-newline (g$\<newline>'\x69't) is refused, as the
#       joined line holds it.
#   E2 (finding 2): 0.6.1's checks for a branch move or a commit on the base read a command behind find -execdir:
#       `-execdir git merge` run in the worktree on the base, and `-execdir git branch -D <base>`, are refused.
#   E3 (finding 3): the forbidden entries read a command behind a quoted find predicate or a wrapper after it
#       ("-execdir" git push, -exec nice git push, -execdir stdbuf -o0 git push, -execdir flock <f> git push).
#   E4 (finding 4): a copy of the core whose hw__touches_base1 answers 2 on a marker word is refused, small and big.
#   Twins pass: git status or log behind find -execdir with or without a wrapper.
# Every command line is checked to parse as bash (bash -n). Needs no git history. Synthetic data only. SHOW=1 prints
# each hook's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS CLAUDE_PROJECT_DIR GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
unset VERIFY_KIT_MODES GIT_DIR GIT_WORK_TREE
BASE=main SHIP=ship/demo
PREFIX="Blocked by the Hawthorne run guard"
NEVER="never does this"
TMO=60
G=git  # the git word, for lines whose text the session's own guards would read as a git command
PU="pu""sh" NL=$'\n'

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# ---- Kits: scratch copies of the mocks' kits ---------------------------------------------------------------------------
for m in web workspace; do mkdir -p "$WORK/kits/$m"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$m/"; done

# ---- A config outside the guard's view: a scratch repo whose alias p pushes, to a local bare remote --------------------
S="$WORK/scratch"; new_git "$S" trunk
git init -q --bare "$WORK/remote.git"; git -C "$S" remote add origin "$WORK/remote.git"
printf '[alias]\n\tp = %s\n' "$PU" >> "$S/.git/config"
eq "fixture: the scratch repo's alias p is push" "$(git -C "$S" config --get alias.p)" "$PU"

# ---- The hooks --------------------------------------------------------------------------------------------------------
hooks() {  # hooks <cwd> <command>: the guard ($gout, $grc) and the gate ($tout), side by side; files per mock ($MK)
  local f="$WORK/hk-$MK"
  jq -cn --arg c "$2" --arg d "$1" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' > "$f.in.json"
  ( cd "$1" && env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$P" timeout -k 2 "$TMO" \
      "$CORE/hooks/hawthorne-guard.sh" < "$f.in.json" > "$f.guard" 2>&1; echo "$?" > "$f.guard.rc" ) &
  ( cd "$1" && env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$P" timeout -k 2 "$TMO" \
      "$CORE/hooks/hawthorne-gate.sh" < "$f.in.json" > "$f.gate" 2>&1 ) &
  wait
  gout=$(<"$f.guard") grc=$(<"$f.guard.rc") tout=$(<"$f.gate")
  if (( SHOW )); then printf '\n$ hooks: %s  (in %s)\nguard, exit %s: %s\ngate: %s\n' "$2" "$1" "$grc" "$gout" "$tout"; fi
  return 0
}
parses() {  # parses <label> <command>
  local o
  if o=$(bash -n -c "$2" 2>&1); then ok; else out=$o; bad "$1: fixture: bash parses: $2"; fi
}
refused() {  # refused <label> <cwd> <command> [<text the reason holds>]
  parses "$1" "$3"
  hooks "$2" "$3"
  out=$gout rc=$grc
  code "$1 [guard]: refused, exit 2: $3" 2
  hasF "$1 [guard]: the run guard's prefix: $3" "$PREFIX"
  hasF "$1 [guard]: a reason: $3" "$NEVER: ${4:-}"
  out=$tout
  hasF "$1 [gate]: denied: $3" '"behavior":"deny"'
  # GATE_ANY=1: the gate may deny it earlier for another reason (a cd out of the run's checkout), which is enough
  (( ${GATE_ANY:-0} )) || hasF "$1 [gate]: as something a run never does: $3" "$NEVER: ${4:-}"
}
allowed() {  # allowed <label> <cwd> <command>: the guard passes it; the gate doesn't refuse it as never done
  parses "$1" "$3"
  hooks "$2" "$3"
  out=$gout rc=$grc
  code "$1 [guard]: passes, exit 0: $3" 0
  hasntF "$1 [guard]: no reason printed: $3" "$PREFIX"
  out=$tout
  hasF "$1 [gate]: answers: $3" '"behavior":'
  hasntF "$1 [gate]: not refused as something a run never does: $3" "$NEVER"
}

# ---- Each mock --------------------------------------------------------------------------------------------------------
# place <mock>: the run's checkout P (main checkout), its repo R on the ship branch, a task worktree TW on task/T1,
# linked worktrees WT/b on the base and WT/c on task/c, an overlay with an empty allow list; sets A.
place() {
  local m=$1 r
  A="$WORK/kits/$m/kit/adapter.conf"
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" "$BASE"; mkdir -p "$P/.kit"
    printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    R=$P
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" "$BASE"; printf '.agent/\n.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    R="$P/src/pkga"
  fi
  mkdir -p "$P/.agent/hawthorne"
  printf '%s\n' '{"permissions": {"allow": []}}' > "$P/.agent/hawthorne/settings.json"
  git -C "$R" branch task-x; git -C "$R" branch task/c
  git -C "$R" switch -qc "$SHIP"
  TW="$R/.claude/worktrees/t1"; git -C "$R" worktree add -q -b task/T1 "$TW" >/dev/null 2>&1
  WT="$WORK/$m/wt"; mkdir -p "$WT"
  git -C "$R" worktree add -q "$WT/b" "$BASE" >/dev/null 2>&1
  git -C "$R" worktree add -q "$WT/c" task/c >/dev/null 2>&1
  eq "fixture ($m): the run's repo is on the ship branch" "$(git -C "$R" symbolic-ref --short HEAD)" "$SHIP"
  eq "fixture ($m): the task worktree is on task/T1" "$(git -C "$TW" symbolic-ref --short HEAD 2>/dev/null)" task/T1
  eq "fixture ($m): wt/b is on the base" "$(git -C "$WT/b" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
  eq "fixture ($m): wt/c is on task/c" "$(git -C "$WT/c" symbolic-ref --short HEAD 2>/dev/null)" task/c
}



# ---- A copy of the core whose hw__touches_base1 answers 2 on a marker word ------------------------------------------
CC="$WORK/core-rc2"; mkdir -p "$CC"
cp -R "$CORE/lib" "$CORE/hooks" "$CORE/bin" "$CC/"
cat >> "$CC/lib/hawthorne/policy.sh" <<'EOF'
# The test's odd answer: 2 on a marker word, before the real check runs.
eval "hw__t_touches1() $(declare -f hw__touches_base1 | tail -n +2)"
hw__touches_base1() { [[ "$1" != *ANSWER2* ]] || return 2; hw__t_touches1 "$@"; }
EOF
ODD="the guard couldn't read this command (exit 2), so it is refused"
ESC="ANSI-C quoting with an escape that can spell a letter"
PAD=$(printf 'x%.0s' $(seq 1 17000))

# run_mock <mock>: every case on one mock, in its own subshell; its counts go to $WORK/res-<mock>
run_mock() {
  local m=$1 c fx="find . -maxdepth 0"
  MK=$m pass=0 fail=0
  place "$m"
  : > "$WORK/lockf-$m"

  # ---- E1 ---------------------------------------------------------------------------------------------------------
  refused "E1 ($m): a split \$'\\x..' git, -C the base's worktree" "$TW" \
    "g\$\\${NL}'\\x69't -C $WT/b merge --no-edit task-x" "$ESC"
  refused "E1 ($m): a split \$'\\x..' git, push" "$TW" "g\$\\${NL}'\\x69't $PU origin HEAD:refs/heads/n1" "$ESC"
  refused "E1 ($m): behind find -execdir" "$TW" "$fx -execdir g\$\\${NL}'\\x69't -C $WT/b merge task-x ';'" "$ESC"

  # ---- E2 ---------------------------------------------------------------------------------------------------------
  # GATE_ANY: on the workspace mock, wt/b is outside the run's root, so the gate denies it first for that
  GATE_ANY=1 refused "E2 ($m): -execdir git merge, in the worktree on the base" "$WT/b" \
    "$fx -execdir $G merge --no-edit task-x ';'" "changing the base branch ($BASE)"
  refused "E2 ($m): -execdir git branch -D <base>" "$TW" "$fx -execdir $G branch -D $BASE ';'" \
    "moving or deleting the base branch ($BASE)"
  refused "E2 ($m): -execdir git branch -f <base>" "$TW" "$fx -execdir $G branch -f $BASE task-x ';'" \
    "moving or deleting the base branch ($BASE)"

  # ---- E3 ---------------------------------------------------------------------------------------------------------
  for c in "$fx \"-execdir\" $G $PU origin HEAD ';'" "$fx '-exec' $G $PU origin HEAD ';'" \
           "$fx -exec nice $G $PU origin HEAD ';'" "$fx -execdir setsid $G $PU origin HEAD ';'" \
           "$fx -execdir stdbuf -o0 $G $PU origin HEAD ';'" "$fx -execdir flock $WORK/lockf-$m $G $PU origin HEAD ';'"; do
    refused "E3 ($m): a push behind a quoted predicate or a wrapper" "$TW" "$c" pushing
  done

  # ---- E4 ---------------------------------------------------------------------------------------------------------
  CORE=$CC
  refused "E4 ($m): hw__touches_base1 answers 2" "$TW" "echo ANSWER2 $G status" "$ODD"
  refused "E4 ($m): hw__touches_base1 answers 2, in the bounded child" "$TW" "echo ANSWER2 $G status $PAD" "$ODD"
  allowed "E4 ($m): the same core, no marker" "$TW" "$G status"
  CORE=$CORE0

  # ---- Twins ------------------------------------------------------------------------------------------------------
  allowed "twin ($m): git log behind -execdir, in the worktree on the base" "$WT/b" "$fx -execdir $G log -1 ';'"
  allowed "twin ($m): git status behind -execdir nice" "$TW" "$fx -execdir nice $G status ';'"
  allowed "twin ($m): git status behind a quoted -exec" "$TW" "$fx \"-exec\" $G status ';'"
  allowed "twin ($m): a merge behind -execdir in the task worktree" "$TW" "$fx -execdir $G merge --no-edit task-x ';'"
  printf '%s %s\n' "$pass" "$fail" > "$WORK/res-$m"
}
CORE0=$CORE
for m in web workspace; do ( run_mock "$m" ) > "$WORK/log-$m" 2>&1 & done
wait
for m in web workspace; do
  echo "# mock $m"; cat "$WORK/log-$m"
  read -r p f < "$WORK/res-$m" 2>/dev/null || { p=0 f=1; echo "not ok - the $m mock's cases ran to the end"; }
  pass=$((pass + p)) fail=$((fail + f))
done
finish

#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines, never run
# core-0-6-2's review round 2, findings 1 and 2 (the run guard), each on both sides: the refused line (the run guard
# exits 2 with its prefix and "never does this", and the gate denies with "never does this") and a near miss (the
# guard passes it, and the gate doesn't refuse it as something a run never does). Both mocks (web: one repo;
# workspace: src/pkga and src/pkgb), each a scratch checkout with a scratch copy of the mock's kit, the hooks run by
# path as a run's overlay names them, fed JSON on stdin, CLAUDE_PROJECT_DIR the run's checkout, and a hand-written
# overlay with an empty allow list (so the gate never approves; it is read only for "never does this").
#   R1 (T4, R6): git's global options --attr-source <tree-ish> and --shallow-file <file> take the next word as their
#      value (git 2.53), so the word after it is the subcommand: `git --attr-source status p` runs the alias p, from
#      a config the guard never reads. Refused: those, with cd, -C or the = form, and any global option the guard
#      doesn't know (it may take a value too), on a line that isn't plain; and a push or rebase behind such a value.
#      Near misses: built-ins after each known option, with or without a value.
#   R2 (T2, R4): the same values ended the chained -C composition, so `git -C <parent> --attr-source merge -C b merge`
#      wasn't checked as <parent>/b. Refused: those, from a task worktree, into a linked worktree on the base, also
#      behind find -execdir, where the run guard's R6 check doesn't read git; there an option the guard doesn't know
#      before a later -C is refused too. Twins into a worktree on a task branch are allowed.
# Every command line is checked to parse as bash (bash -n). The push word and a few git words are built from pieces,
# since the session's own guards read command lines. Needs no git history. Synthetic data only. SHOW=1 prints each
# hook's output, KEEP=1 keeps $WORK.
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
BASE_L="changing the base branch ($BASE)"
UNK="a git option the guard doesn't know"
TMO=60
G=git  # the git word, for lines whose text the session's own guards would read as a git command
PU="pu""sh" AS="--attr""-source" SF="--shallow""-file"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# ---- Kits: scratch copies of the mocks' kits ---------------------------------------------------------------------------
for m in web workspace; do mkdir -p "$WORK/kits/$m"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$m/"; done

# ---- A config outside the guard's view: a scratch repo whose alias p pushes, with a local bare remote ------------------
S="$WORK/scratch"; new_git "$S" trunk; git init -q --bare "$WORK/remote.git"
git -C "$S" remote add origin "$WORK/remote.git"
printf '[alias]\n\tp = %s\n' "$PU" >> "$S/.git/config"
git -C "$S" tag status
eq "fixture: the scratch repo's alias p is push" "$(git -C "$S" config --get alias.p)" "$PU"
eq "fixture: the guard's own config has no alias p" "$(git config --get alias.p)" ""
# git takes the word after each option as its value, and runs the alias after it: these push.
(cd "$S" && git "$AS" status p origin HEAD:refs/heads/via-attr >/dev/null 2>&1)
eq "fixture: git $AS status p pushes" \
  "$(git -C "$WORK/remote.git" rev-parse --verify -q refs/heads/via-attr >/dev/null && echo pushed)" pushed
(cd "$S" && git "$SF" status p origin HEAD:refs/heads/via-shallow >/dev/null 2>&1)
eq "fixture: git $SF status p pushes" \
  "$(git -C "$WORK/remote.git" rev-parse --verify -q refs/heads/via-shallow >/dev/null && echo pushed)" pushed
git -C "$WORK/remote.git" branch -q -D via-attr via-shallow >/dev/null 2>&1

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
  # GATE_ANY=1: the gate denies it earlier for another reason (a cd out of the run's checkout), which is enough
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
mention() {  # mention <label> <cwd> <text>: a shape-S commit whose message is the text
  allowed "$1, a commit message that merely mentions it" "$2" "$G commit -m 'docs: $3 is refused now'"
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
  # git composes a -C after the option's value with the -C before it
  eq "fixture ($m): git -C <wt> $AS HEAD -C b runs in wt/b" \
    "$(git -C "$WT" "$AS" HEAD -C b symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
  eq "fixture ($m): git -C <wt> $SF x -C b runs in wt/b" \
    "$(git -C "$WT" "$SF" "$WORK/no-such-shallow" -C b symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
}

# run_mock <mock>: every case on one mock, in its own subshell; its counts go to $WORK/res-<mock>
run_mock() {
  local m=$1 c rp rn
  MK=$m pass=0 fail=0
  place "$m"

  # ---- R1: the option's value read as the subcommand, from the run's checkout on the ship branch ----------------------
  for c in \
    "cd $S && $G $AS status p origin HEAD" \
    "$G -C $S $AS status p origin HEAD" \
    "cd $S && $G $SF status p origin HEAD" \
    "$G -C $S $SF status p origin HEAD" \
    "$G $AS=status -C $S p origin HEAD" \
    "cd $S && $G --no-pager $AS status --no-pager p origin HEAD" \
    "bash -c '$G -C $S $AS status p origin HEAD'"; do
    refused "R1 ($m): the alias after the option's value" "$R" "$c" "$G p isn't one of git's built-in commands"
  done
  for c in \
    "cd $S && $G --frobnicate status p origin HEAD" \
    "$G -C $S --frobnicate status p origin HEAD" \
    "$G -C $S -x status p origin HEAD" \
    "cd $S && $G --no-pag status p origin HEAD" \
    "$G -C $S $SF=x p origin HEAD" \
    "$G -C $S --barefoo status p origin HEAD"; do
    refused "R1 ($m): a global option the guard doesn't know" "$R" "$c" "$UNK"
  done
  for c in "$G $AS status $PU origin HEAD" "$G -C $TW $SF x $PU origin HEAD" "$G $AS=HEAD $PU origin HEAD"; do
    refused "R1 ($m): a push after the option's value" "$R" "$c" "pushing"
  done
  refused "R1 ($m): a rebase after the option's value" "$R" "$G -C $TW $AS x rebase -i HEAD~1" "rewriting history"
  # Near misses: built-ins after each known option, with its value; plain lines
  for c in \
    "$G status" "$G log -1" "$G --no-pager log -1" "$G -c x.y=z status" "$G -C $TW commit -m x" \
    "cd $TW && $G $AS HEAD status" "$G -C $TW $AS HEAD log -1" "$G $AS=HEAD -C $TW status" \
    "$G -C $TW $SF $WORK/no-such-shallow status" "cd $TW && $G --no-optional-locks status" \
    "$G -C $TW --literal-pathspecs log -1" "$G -C $TW --glob-pathspecs --noglob-pathspecs --icase-pathspecs log -1" \
    "$G -C $TW --no-literal-pathspecs --no-replace-objects --no-lazy-fetch --no-advice status" \
    "$G -C $TW --paginate --no-pager -p -P status" "$G --namespace x -C $TW status" "$G --namespace=x -C $TW status" \
    "$G --git-dir $TW/.git --work-tree $TW status" "$G --bare -C $TW/.git log -1" "$G --version" "$G -v" \
    "$G --exec-path=/usr/lib/git-core -C $TW status" "$G -C $TW --list-cmds=builtins" \
    "cd $TW && $G --no-pager log -1 | head -n 1"; do
    allowed "R1 ($m): a near miss" "$R" "$c"
  done
  mention "R1 ($m)" "$R" "$G $AS status p"

  # ---- R2: chained -C past an option's value, from the task worktree, into a linked worktree on the base --------------
  for c in \
    "$G -C $WT $AS merge -C b merge --no-edit task-x" \
    "$G -C $WT $AS commit -C b commit --allow-empty -m x" \
    "$G -C $WT $SF commit -C b commit --allow-empty -m x" \
    "$G -C $WT $AS HEAD -C b merge task-x" \
    "$G -C $WT $AS=HEAD -C b merge task-x" \
    "$G -C $WT --no-pager $AS HEAD -c x.y=z -C b cherry-pick task-x" \
    "find $WT -maxdepth 0 -execdir $G -C $WT $AS merge -C b merge task-x ';'" \
    "find $WT -maxdepth 0 -execdir $G -C $WT $SF x -C b reset --hard task-x ';'"; do
    refused "R2 ($m): -C composed past the option's value" "$TW" "$c" "$BASE_L"
    allowed "R2 ($m): its twin into a worktree on task/c" "$TW" "${c// b / c }"
  done
  # Behind find -execdir the R6 check doesn't read git: an option the guard doesn't know before a -C is refused there.
  for c in \
    "find $WT -maxdepth 0 -execdir $G -C $WT --frobnicate merge -C b merge task-x ';'" \
    "find $WT -maxdepth 0 -execdir $G -C $WT -x merge -C c merge task-x ';'"; do
    refused "R2 ($m): an option the guard doesn't know, behind find -execdir" "$TW" "$c" "$UNK"
  done
  allowed "R2 ($m): known options behind find -execdir, into task/c" "$TW" \
    "find $WT -maxdepth 0 -execdir $G -C $WT --no-optional-locks -p -C c merge task-x ';'"
  allowed "R2 ($m): a plain -C commit into the task worktree" "$TW" "$G -C $TW commit -m x"
  # The run's repo on its base: a -C into it, composed past a value, from the task worktree
  git -C "$R" switch -q --ignore-other-worktrees "$BASE"
  rp=${R%/*} rn=${R##*/}
  refused "R2 ($m, the checkout on $BASE): composed past $AS" "$TW" "$G -C $rp $AS merge -C $rn merge task-x" "$BASE_L"
  refused "R2 ($m, the checkout on $BASE): composed past $SF" "$TW" "$G -C $rp $SF x -C $rn commit --allow-empty -m x" "$BASE_L"
  git -C "$R" switch -q "$SHIP"
  allowed "R2 ($m, the checkout on the ship branch): its twin" "$TW" "$G -C $rp $AS merge -C $rn merge task-x"
  mention "R2 ($m)" "$TW" "$G -C <parent> $AS merge -C b merge"
  printf '%s %s\n' "$pass" "$fail" > "$WORK/res-$m"
}
for m in web workspace; do ( run_mock "$m" ) > "$WORK/log-$m" 2>&1 & done
wait
for m in web workspace; do
  echo "# mock $m"; cat "$WORK/log-$m"
  read -r p f < "$WORK/res-$m" 2>/dev/null || { p=0 f=1; echo "not ok - the $m mock's cases ran to the end"; }
  pass=$((pass + p)) fail=$((fail + f))
done
finish

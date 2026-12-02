#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines, never run
# core-0-6-2's review round 2, findings 1 and 2, a follow-up found while fixing them: a word the run guard read as one
# piece where the shell joins several. Each on both sides, as tests/test-hawthorne-guard-r2-0-6-2.sh does (the run
# guard exits 2 with its prefix and "never does this", and the gate denies with "never does this"; a near miss passes
# the guard and isn't refused by the gate as never done), on both mocks, with the same scratch checkouts and hooks.
#   G1 (T2, R4): an option's value or a -C or cd path written as glued pieces (--attr-source x"y", -c a.b=c"d",
#      -C "<wt>"/b, -C <wt>/w"t") ended the -C scan, or resolved to the wrong directory. Refused from a task worktree
#      into a linked worktree on the base; twins into a worktree on a task branch are allowed.
#   G2 (T2, R4): an option word with quote marks or a backslash ("--no-pager", \--attr-source), which the shell drops,
#      hid the line's branch change from R4 behind find -execdir, where the R6 check doesn't read git. Refused: the
#      line as a branch change, or the option as one the guard doesn't know before a later -C.
#   G3 (T4, R6): the same spellings in command position: a glued value is read whole, and a quoted option word is a
#      subcommand the guard can't read.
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
BASE_L="changing the base branch ($BASE)"
UNK="a git option the guard doesn't know"
UNREAD="a git subcommand the guard can't read"
TMO=60
G=git  # the git word, for lines whose text the session's own guards would read as a git command
PU="pu""sh" AS="--attr""-source"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# ---- Kits: scratch copies of the mocks' kits ---------------------------------------------------------------------------
for m in web workspace; do mkdir -p "$WORK/kits/$m"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$m/"; done

# ---- A config outside the guard's view: a scratch repo whose alias p pushes --------------------------------------------
S="$WORK/scratch"; new_git "$S" trunk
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
  # the shell joins the pieces, and git composes the -C after the joined value with the one before
  eq "fixture ($m): git -C <wt> $AS x\"y\" -C b runs in wt/b" \
    "$(cd "$TW" && bash -c "$G -C $WT $AS x\"y\" -C b symbolic-ref --short HEAD" 2>/dev/null)" "$BASE"
  eq "fixture ($m): git -C \"<wt>\"/b runs in wt/b" \
    "$(cd "$TW" && bash -c "$G -C \"$WT\"/b symbolic-ref --short HEAD" 2>/dev/null)" "$BASE"
  eq "fixture ($m): find -execdir git \"--no-pager\" -C <wt>/b runs in wt/b" \
    "$(cd "$TW" && bash -c "find $WT -maxdepth 0 -execdir $G \"--no-pager\" -C $WT/b symbolic-ref --short HEAD ';'" 2>/dev/null)" "$BASE"
}

# run_mock <mock>: every case on one mock, in its own subshell; its counts go to $WORK/res-<mock>
run_mock() {
  local m=$1 c t fx="find" w
  MK=$m pass=0 fail=0
  place "$m"
  fx="find $WT -maxdepth 0 -execdir"
  w=${WT%t}'"t"'  # <wt> written as <w>"t"

  # ---- G1: glued pieces, from the task worktree, into a linked worktree on the base ---------------------------------
  for c in \
    "$G -C $WT $AS x\"y\" -C b merge --no-edit task-x" \
    "$G -C $WT $AS 'x'y -C b commit --allow-empty -m x" \
    "$G -C $WT -c a.b=c\"d\" -C b merge task-x" \
    "$G -C $w -C b merge task-x" \
    "$G -C \"$WT\" -C b merge task-x" \
    "$G -C \"$WT\"/b merge task-x" \
    "$G -C '$WT'/b/. reset --hard task-x" \
    "$fx $G -C $WT $AS x\"y\" -C b merge task-x ';'" \
    "$fx $G -C \"$WT\"/b cherry-pick task-x ';'"; do
    refused "G1 ($m): glued pieces" "$TW" "$c" "$BASE_L"
    t=${c// b / c }; t=${t//\/b /\/c }; t=${t//\/b\/. /\/c\/. }
    allowed "G1 ($m): its twin into a worktree on task/c" "$TW" "$t"
  done
  GATE_ANY=1  # the gate may deny a cd out of the run's checkout first
  refused "G1 ($m): a cd into glued pieces" "$TW" "cd \"$WT\"/b && $G merge task-x" "$BASE_L"
  GATE_ANY=0
  allowed "G1 ($m): a cd into glued pieces, into the task worktree" "$TW" "cd \"$TW\"/. && $G commit -m x && $G status"

  # ---- G2: an option word with quote marks or a backslash, behind find -execdir ------------------------------------
  for c in "$fx $G -C $WT/b \"--no-pager\" merge task-x ';'" "$fx $G \\--no-pager -C $WT/b merge task-x ';'" \
           "$fx $G '-p' -C $WT/b merge task-x ';'"; do
    refused "G2 ($m): a quoted option word hid the branch change" "$TW" "$c" "$BASE_L"
  done
  for c in "$fx $G -C $WT \"$AS\" x -C b merge task-x ';'" "$fx $G -C $WT \\$AS x -C b merge task-x ';'" \
           "$fx $G -C $WT '-c' a.b=c -C b merge task-x ';'" "$fx $G -C $WT \"-C\" b merge task-x ';'"; do
    refused "G2 ($m): a quoted option word before a later -C" "$TW" "$c" "$UNK"
  done
  for c in "$fx $G -C $WT/c --no-pager merge task-x ';'" "$fx $G -C $WT -p -C c merge task-x ';'" \
           "$fx $G -C $WT/c merge task-x ';'"; do
    allowed "G2 ($m): a near miss into task/c" "$TW" "$c"
  done

  # ---- G3: the same spellings in command position, from the run's checkout on the ship branch ------------------------
  for c in "cd $S && $G $AS st\"at\"us p origin HEAD" "$G -C $S $AS 'x'y p origin HEAD" \
           "$G -C $S -c a.b=c\"d\" p origin HEAD"; do
    refused "G3 ($m): a glued value, then an alias" "$R" "$c" "$G p isn't one of git's built-in commands"
  done
  for c in "$G -C $S \"$AS\" status p origin HEAD" "$G -C $S \\$AS status p origin HEAD" "$G '--no-pager' -C $S status"; do
    refused "G3 ($m): a quoted option word" "$R" "$c" "$UNREAD"
  done
  for c in "$G -C $TW $AS 'HEAD' status" "$G -C \"$TW\" $AS x\"y\" log -1" "$G -C \"$TW\"/. commit -m 'a b'" \
           "$G -C $TW -c a.b=c\"d\" status" "$G -C '$TW' status"; do
    allowed "G3 ($m): a near miss" "$R" "$c"
  done
  mention "G1 ($m)" "$TW" "$G -C <wt> $AS x\"y\" -C b merge"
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

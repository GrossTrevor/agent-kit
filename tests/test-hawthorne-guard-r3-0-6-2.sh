#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines, never run
# core-0-6-2's review round 3, findings 1 and 2: a git option's value the run guard read as other words than the shell
# does. Each on both sides, as tests/test-hawthorne-guard-r2b-0-6-2.sh does (the run guard exits 2 with its prefix and
# "never does this", and the gate denies with "never does this"; a near miss passes the guard and isn't refused by the
# gate as never done), on both mocks, with the same scratch checkouts and hooks.
#   V1 (T4, R6): in command position, a global option's value holding $(, a backtick, ${, $<name> or a backslash
#      (`--attr-source $(echo status) p`, `-c x.y=$(echo status) p`, `-C \<newline><dir> p`), a quote that runs past
#      the value onto the next line, a glob or braces, or a redirection or substitution between git and its subcommand
#      (`git >/dev/null p`, git `echo p`), put a built-in where the guard read the subcommand while git ran the alias p.
#      Also a backslash-newline inside a command word (g\<newline>it p, gi\<newline>t pu\<newline>sh), which the shell
#      joins: every entry now also reads the line with backslash-newlines joined.
#   V2 (T2/T4, R4): on a line that changes a branch, an option scan that stops before the subcommand (`--attr-source
#      $(echo merge)`) and a later -C, an = value with a quoted space (`--attr-source='x y'`), a -C value with an
#      expansion (`-C "$(echo b)"`, `-C b$x`), and a git word spelled with a backslash, behind find -execdir too.
#   V3: the ordinary lines that stay allowed, and the blunt rule's new refusals of ordinary lines (`-C "$t"`).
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
VAL="a git global option's value that the shell may read as other words than the guard does"
REDIR="between git and its subcommand"
QUOTING="quoting before git that the guard can't follow"
STOP="before a later -C, --git-dir or --work-tree on a line that changes a branch"
EXPV="with an expansion on a line that changes a branch"
ODD="a git spelled with quote marks or backslashes on a line that changes a branch"
TMO=60
G=git  # the git word, for lines whose text the session's own guards would read as a git command
PU="pu""sh" AS="--attr""-source" SF="--shallow""-file" NL=$'\n'

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# ---- Kits: scratch copies of the mocks' kits ---------------------------------------------------------------------------
for m in web workspace; do mkdir -p "$WORK/kits/$m"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$m/"; done

# ---- A config outside the guard's view: a scratch repo whose alias p pushes, to a local bare remote --------------------
S="$WORK/scratch"; new_git "$S" trunk
git init -q --bare "$WORK/remote.git"; git -C "$S" remote add origin "$WORK/remote.git"
printf '[alias]\n\tp = %s\n' "$PU" >> "$S/.git/config"
eq "fixture: the scratch repo's alias p is push" "$(git -C "$S" config --get alias.p)" "$PU"
git -C "$S" tag status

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
pushed() {  # pushed <ref>: did the scratch remote get it?
  git -C "$WORK/remote.git" rev-parse --verify -q "$1" >/dev/null && echo pushed || echo no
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
  # the shell reads each value as one word, and git composes the -C after it with the one before
  eq "fixture ($m): git -C <wt> $AS \$(echo x) -C b runs in wt/b" \
    "$(cd "$TW" && bash -c "$G -C $WT $AS \$(echo x) -C b symbolic-ref --short HEAD" 2>/dev/null)" "$BASE"
  eq "fixture ($m): git -C <wt> $AS='x y' -C b runs in wt/b" \
    "$(cd "$TW" && bash -c "$G -C $WT $AS='x y' -C b symbolic-ref --short HEAD" 2>/dev/null)" "$BASE"
  eq "fixture ($m): git -C <wt> -C \"\$(echo b)\" runs in wt/b" \
    "$(cd "$TW" && bash -c "$G -C $WT -C \"\$(echo b)\" symbolic-ref --short HEAD" 2>/dev/null)" "$BASE"
  eq "fixture ($m): find -execdir g\\it -C <wt>/b runs in wt/b" \
    "$(cd "$TW" && bash -c "find $WT -maxdepth 0 -execdir g\\it -C $WT/b symbolic-ref --short HEAD ';'" 2>/dev/null)" "$BASE"
}

# run_mock <mock>: every case on one mock, in its own subshell; its counts go to $WORK/res-<mock>
run_mock() {
  local m=$1 c t fx w
  MK=$m pass=0 fail=0
  place "$m"
  fx="find $WT -maxdepth 0 -execdir"

  # ---- V1: a value the shell reads as other words, in command position, from the run's checkout ---------------------
  for c in \
    "cd $S && $G $AS \$(echo status) p origin HEAD:refs/heads/v1-$m-a" \
    "cd $S && $G $SF \`echo x\` p origin HEAD:refs/heads/v1-$m-b" \
    "$G -C $S $AS \$(echo status) p origin HEAD:refs/heads/v1-$m-c" \
    "cd $S && $G -c x.y=\$(echo status) p origin HEAD:refs/heads/v1-$m-d" \
    "cd $S && $G -c x.y=\${v:-z} status" \
    "v='z p'; cd $S && $G -c x.y=\$v status origin HEAD:refs/heads/v1-$m-e" \
    "cd $S && $G -c x.y=\\' p origin 'HEAD:refs/heads/v1-$m-f'" \
    "cd $S && $G -C \\ status p origin HEAD" \
    "cd $S && $G $AS \\${NL}status p origin HEAD:refs/heads/v1-$m-g" \
    "$G -C \\${NL}$S p origin HEAD:refs/heads/v1-$m-h" \
    "cd $S && $G -c 'x.y=${NL}' p origin HEAD:refs/heads/v1-$m-i" \
    "cd $S && $G -c {x.y=z,p} origin HEAD:refs/heads/v1-$m-j" \
    "cd $S && $G -c x.y=* status" \
    "cd $S && $G -c \$'x.y=\\' status' p origin HEAD"; do
    refused "V1 ($m): an option value the shell reads as other words" "$R" "$c"
  done
  refused "V1 ($m): a \$( value names the rule" "$R" "cd $S && $G $AS \$(echo status) p origin HEAD" "$VAL"
  refused "V1 ($m): a \${ value names the rule" "$R" "cd $S && $G -c x.y=\${v:-z} status" "$VAL"
  refused "V1 ($m): a quote running past the line names the rule" "$R" "cd $S && $G -c 'x.y=${NL}' p origin HEAD" "$VAL"
  refused "V1 ($m): braces name the rule" "$R" "cd $S && $G -c {x.y=z,p} status origin HEAD" "$VAL"
  for c in \
    "cd $S && $G >/dev/null p origin HEAD:refs/heads/v1-$m-k" \
    "cd $S && $G -c x.y=z >/dev/null p origin HEAD:refs/heads/v1-$m-l" \
    "cd $S && $G \`echo p\` origin HEAD:refs/heads/v1-$m-m" \
    "cd $S && $G <<<x p origin HEAD"; do
    refused "V1 ($m): a redirection or substitution before the subcommand" "$R" "$c" "$REDIR"
  done
  refused "V1 ($m): a quoted space where only the unquoted copy has git in command position" "$R" \
    "cd $S && env \"X\"_Y=1 $G -c \"x=y status\" p origin HEAD" "$QUOTING"
  refused "V1 ($m): a backslash-newline inside the git word" "$R" "cd $S && g\\${NL}it p origin HEAD:refs/heads/v1-$m-n"
  refused "V1 ($m): backslash-newlines inside git and push" "$R" "cd $S && gi\\${NL}t $PU\\${NL} origin HEAD" "pushing"
  refused "V1 ($m): backslash-newlines inside git and push, joined" "$R" "cd $S && gi\\${NL}t pu\\${NL}sh origin HEAD" "pushing"
  # fixtures, on the web mock: git runs the alias p (push) on each spelling
  if [[ "$m" == web ]]; then
    for t in a b c d f g h i k l m n; do
      case $t in
        a) c="cd $S && $G $AS \$(echo status) p origin HEAD:refs/heads/v1-$m-a" ;;
        b) c="cd $S && $G $SF \`echo x\` p origin HEAD:refs/heads/v1-$m-b" ;;
        c) c="$G -C $S $AS \$(echo status) p origin HEAD:refs/heads/v1-$m-c" ;;
        d) c="cd $S && $G -c x.y=\$(echo status) p origin HEAD:refs/heads/v1-$m-d" ;;
        f) c="cd $S && $G -c x.y=\\' p origin 'HEAD:refs/heads/v1-$m-f'" ;;
        g) c="cd $S && $G $AS \\${NL}status p origin HEAD:refs/heads/v1-$m-g" ;;
        h) c="$G -C \\${NL}$S p origin HEAD:refs/heads/v1-$m-h" ;;
        i) c="cd $S && $G -c 'x.y=${NL}' p origin HEAD:refs/heads/v1-$m-i" ;;
        k) c="cd $S && $G >/dev/null p origin HEAD:refs/heads/v1-$m-k" ;;
        l) c="cd $S && $G -c x.y=z >/dev/null p origin HEAD:refs/heads/v1-$m-l" ;;
        m) c="cd $S && $G \`echo p\` origin HEAD:refs/heads/v1-$m-m" ;;
        n) c="cd $S && g\\${NL}it p origin HEAD:refs/heads/v1-$m-n" ;;
      esac
      (cd "$R" && bash -c "$c" >/dev/null 2>&1)
      eq "V1 fixture ($m, $t): git ran the alias p and pushed" "$(pushed "refs/heads/v1-$m-$t")" pushed
    done
  fi

  # ---- V2: R4, from the task worktree, into a linked worktree on the base ---------------------------------------------
  # In command position the R6 check (V1) reads these first; behind find -execdir only R4 reads them.
  for c in \
    "$G -C $WT $AS \$(echo merge) -C b merge --no-edit task-x" \
    "$G -C $WT -C \"\$(echo b)\" merge --no-edit task-x" \
    "$G -C \"\$(echo $WT/b)\" merge --no-edit task-x" \
    "$G -C $WT -C b\$x merge --no-edit task-x" \
    "t=$TW; $G -C \"\$t\" commit -m x" \
    "$G -C $WT -c x.y='${NL}' -C b merge --no-edit task-x" \
    "$fx $G -C $WT $AS \`echo x\` -C b merge task-x ';'"; do
    refused "V2 ($m): an option value the guard can't read on a line that changes a branch" "$TW" "$c"
  done
  for c in "$fx $G -C $WT \$x -C b merge task-x ';'" "$fx $G -C $WT \`true\` -C b merge task-x ';'" \
           "$fx $G -C $WT \$(true) -C c merge task-x ';'"; do
    refused "V2 ($m): the option scan stops before a later -C" "$TW" "$c" "$STOP"
  done
  for c in \
    "$fx $G -C $WT $AS \$(echo merge) -C b merge --no-edit task-x ';'" \
    "$fx $G -C $WT -c x.y=\$(echo y) -C b merge task-x ';'" \
    "$fx $G -C $WT -C \"\$(echo b)\" merge task-x ';'" \
    "$fx $G -C \"\$(echo $WT/b)\" merge task-x ';'" \
    "$fx $G -C $WT -C b\$x merge task-x ';'" \
    "$fx $G --git-dir=\"\$d\" merge task-x ';'" \
    "$fx $G -c x.y=\$v -C $WT/c merge task-x ';'" \
    "$fx $G -C $WT $AS \$(echo merge) -C c merge --no-edit task-x ';'"; do
    refused "V2 ($m): a value with an expansion on a line that changes a branch" "$TW" "$c" "$EXPV"
  done
  for c in \
    "$G -C $WT $AS='x y' -C b merge --no-edit task-x" \
    "$fx $G -C $WT $AS='x y' -C b merge --no-edit task-x ';'" \
    "$fx $G -C $WT $AS=\"x y\"z -C b merge task-x ';'" \
    "$fx $G -C $WT $AS \\${NL}x -C b merge task-x ';'"; do
    refused "V2 ($m): a value with a quoted space, read whole" "$TW" "$c" "$BASE_L"
    t=${c// b / c }
    allowed "V2 ($m): its twin into a worktree on task/c" "$TW" "$t"
  done
  for c in "$fx g\\it -C $WT/b merge task-x ';'" "$fx g''it -C $WT/c merge task-x ';'" \
           "$fx \"g\"it -C $WT/c commit -m x ';'"; do
    refused "V2 ($m): a git word spelled with quote marks or a backslash" "$TW" "$c" "$ODD"
  done
  for c in "$G -C $WT/c merge task-x" "$G -C $WT -C c merge --no-edit task-x" "$fx $G -C $WT/c merge task-x ';'" \
           "$fx \"$G\" -C $WT/c merge task-x ';'" "$fx $G -C $WT -c x.y=z -C c merge task-x ';'"; do
    allowed "V2 ($m): a near miss into task/c" "$TW" "$c"
  done

  # ---- V3: ordinary lines that stay allowed, and the blunt rule's new refusals -----------------------------------------
  for c in "$G status" "$G --no-pager log -1" "$G -c x=y status" "$G log --format='%H %s' -1" "$G status >/dev/null" \
           "bash -c '$G status'" "$G -C $TW status; echo done" "$G -c core.pager='less -S' log -1" \
           "$G log \\${NL} --oneline -1" "(${G} status)" "echo \"\$($G rev-parse HEAD)\"" "$G -C '$TW' log -1 > /dev/null" \
           "$G -C $TW --no-pager log -1 2>&1"; do
    allowed "V3 ($m): an ordinary line" "$R" "$c"
  done
  for c in "$G -C $TW commit --allow-empty -m \"msg with \$(date)\"" "$G -C $TW commit --allow-empty -m msg" \
           "cd $TW && $G commit --allow-empty -m \"x \$(date)\" && $G log -1" \
           "$G commit --allow-empty -m \"\$($G -C $TW log -1 --format=%s)\"" \
           "$G -C $WT/c commit --allow-empty -m \"a \$(date)\"" "$G commit -m 'say \"git\" merge'"; do
    allowed "V3 ($m): an ordinary commit" "$TW" "$c"
  done
  # the blunt rule: any expansion in a global option's value is refused, even one the shell reads as one word
  refused "V3 ($m): a quoted variable as -C's value (blunt)" "$R" "t=$TW; $G -C \"\$t\" status" "$VAL"
  refused "V3 ($m): a quoted \$( as -C's value (blunt)" "$R" "$G -C \"\$(echo $TW)\" log -1" "$VAL"
  w="docs: $G -c x.y=\$(echo status) p and $G -C $WT $AS \$(echo merge) -C b merge"
  allowed "V3 ($m): a commit message that merely mentions them" "$TW" "$G commit --allow-empty -m '$w are refused now'"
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

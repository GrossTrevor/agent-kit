#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines, never run
# core-0-6-2's review round 4 (findings 1, 2, 4 and 6), on the fixture and helpers of
# tests/test-hawthorne-guard-r3c-0-6-2.sh, on both mocks:
#   B1 (finding 1): a git split by a backslash-newline (g\<newline>it), or spelled with $'...' or $"..." pieces, is read
#       as git; a $'...' escape that can spell a letter ($'\x69') is refused; a subcommand spelled with quote marks
#       behind find -execdir (me''rge) is refused. $'\n' and $'\t' pass.
#   B2 (finding 2): a -c value whose quotes run onto the next line (git -c 'x.y=a<newline>b' p) isn't plain: refused,
#       push and alias alike. A -c value with a space, and a commit message over several lines, pass.
#   B3 (finding 4): an unquoted brace or glob in a value R4's option scan consumes (--attr-source {HEAD,-C}) is refused
#       on a line that changes a branch. A quoted one passes.
#   B4 (finding 6): a commit message ending with a git option glued to its closing quote passes. An unknown option
#       before a real later -C, and an option glued to a pair of empty quotes, stay refused.
# Every command line is checked to parse as bash (bash -n). Needs no git history. Synthetic data only, a local bare
# remote. SHOW=1 prints each hook's output, KEEP=1 keeps $WORK.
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
PU="pu""sh" AS="--attr""-source" NL=$'\n'
VAL="a git global option's value that the shell may read as other words"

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
}
reads() {  # reads <label> <cwd> <line>: bash runs the line (a symbolic-ref in place of the merge) in wt/b, on the base
  eq "$1: fixture: bash runs it in wt/b: $3" "$(cd "$2" && bash -c "$3" 2>/dev/null)" "$BASE"
}

# run_mock <mock>: every case on one mock, in its own subshell; its counts go to $WORK/res-<mock>
run_mock() {
  local m=$1 c fx b sr="symbolic-ref --short HEAD" mg="merge --no-edit task-x" ce="commit --allow-empty -q -m x"
  MK=$m pass=0 fail=0
  place "$m"
  fx="find $WT -maxdepth 0 -execdir" b="$WT/b"

  # ---- B1 (finding 1) -----------------------------------------------------------------------------------------------
  reads "B1 ($m)" "$TW" "g\\${NL}it -C $b $sr"
  reads "B1 ($m)" "$TW" "g\$'i't -C $b $sr"
  reads "B1 ($m)" "$TW" "g\$\"i\"t -C $b $sr"
  reads "B1 ($m)" "$TW" "g\$'\\x69't -C $b $sr"
  reads "B1 ($m)" "$TW" "\$'\\x67\\x69\\x74' -C $b $sr"
  reads "B1 ($m)" "$b" "g\\${NL}it $sr"
  reads "B1 ($m)" "$TW" "$fx $G -C $b sym''bolic-ref --short HEAD ';'"
  reads "B1 ($m)" "$TW" "$fx $G -C $b sym\$'b'olic-ref --short HEAD ';'"
  for c in "g\\${NL}it -C $b $mg" "$fx g\\${NL}it -C $b $mg ';'" "g\$'i't -C $b $mg" "g\$\"i\"t -C $b $mg" \
           "gi\\${NL}t -C $b $mg" "$fx g\$'i't -C $b $mg ';'"; do
    refused "B1 ($m): a git split by a backslash-newline or spelled with \$'...' pieces" "$TW" "$c"
  done
  for c in "g\$'\\x69't -C $b $mg" "\$'\\x67\\x69\\x74' -C $b $mg" "g\$'\\151't -C $b $mg" "g\$'\\u0069't -C $b $mg"; do
    refused "B1 ($m): a \$'...' escape that can spell a letter" "$TW" "$c" "ANSI-C quoting with an escape"
  done
  for c in "g\\${NL}it $mg" "g\$'i't $mg" "g\\${NL}it $ce"; do
    GATE_ANY=1 refused "B1 ($m): in wt/b, on the base" "$b" "$c"
  done
  for c in "$fx $G -C $b me''rge --no-edit task-x ';'" "$fx $G -C $b m\$'e'rge --no-edit task-x ';'" \
           "$fx $G -C $b m\\erge --no-edit task-x ';'" "$fx $G -C $b \$'merge' --no-edit task-x ';'"; do
    refused "B1 ($m): a subcommand spelled with quote marks behind find -execdir" "$TW" "$c" "a git subcommand spelled with"
  done
  allowed "B1 ($m): g\\<newline>it commit in the task worktree" "$TW" "g\\${NL}it $ce"
  allowed "B1 ($m): g\\<newline>it status in wt/b" "$b" "g\\${NL}it status"
  allowed "B1 ($m): \$'\\n' in IFS" "$TW" "IFS=\$'\\n' read -r x <<< hi"
  allowed "B1 ($m): \$'\\t' in printf" "$TW" "printf \$'a\\tb\\n'"
  allowed "B1 ($m): \$'\\0' as a delimiter" "$TW" "read -r -d \$'\\0' x < /dev/null"
  allowed "B1 ($m): a message quoting a subcommand" "$TW" "$G commit --allow-empty -q -m \"use git 'merge' here\""
  allowed "B1 ($m): bash -c with git and its subcommand" "$TW" "bash -c '$G $ce'"

  # ---- B2 (finding 2) -----------------------------------------------------------------------------------------------
  # in the scratch repo: the line stays plain there, so only the plain-line rule can refuse it
  eq "B2 ($m): fixture: git -c 'x.y=a<newline>b' p pushes" \
    "$(cd "$S" && bash -c "$G -c 'x.y=a${NL}b' p origin HEAD:refs/heads/r4-$m" >/dev/null 2>&1; pushed "r4-$m")" pushed
  for c in "$G -c 'x.y=a${NL}b' p origin HEAD" "$G -c 'x.y=a${NL}b' $PU origin HEAD:refs/heads/n1" \
           "$G -c \"x.y=a${NL}b\" $PU origin HEAD:refs/heads/n1" "$G -p -c 'x.y=a${NL}b' p origin HEAD" \
           "$G --no-pager -c 'x.y=a${NL}b' -c y.z=c p origin HEAD" "$G -c 'x.y=${NL}' -c 'alias.q=$PU' q origin HEAD"; do
    GATE_ANY=1 refused "B2 ($m): a -c value whose quotes run onto the next line" "$S" "$c" "$VAL"
  done
  allowed "B2 ($m): git status" "$S" "$G status"
  allowed "B2 ($m): git --no-pager log" "$S" "$G --no-pager log -1"
  allowed "B2 ($m): git -c core.pager=cat log" "$S" "$G -c core.pager=cat log -1"
  allowed "B2 ($m): a -c value with a space" "$S" "$G -c 'x.y=a b' log -1"
  allowed "B2 ($m): a commit message over several lines" "$TW" "$G commit --allow-empty -q -m 'subject${NL}${NL}body'"
  allowed "B2 ($m): a heredoc commit message" "$TW" \
    "$G commit --allow-empty -q -m \"\$(cat <<'EOF'${NL}subject: git -C and git $AS${NL}${NL}body: git merge, git --version${NL}EOF${NL})\""

  # ---- B3 (finding 4) -----------------------------------------------------------------------------------------------
  reads "B3 ($m)" "$TW" "$fx $G $AS {HEAD,-C} $b $sr ';'"
  reads "B3 ($m)" "$TW" "$fx $G -c {x.y=z,-C} $b $sr ';'"
  for c in "$fx $G $AS {HEAD,-C} $b $mg ';'" "$fx $G -c {x.y=z,-C} $b $mg ';'" "$fx $G --namespace {a,-C} $b $mg ';'" \
           "$fx $G -c x.y=z* $b $mg ';'" "$fx $G $AS HEAD? $b $mg ';'" "$fx $G $AS [H]EAD -C $b $mg ';'"; do
    refused "B3 ($m): a glob or brace in a value the option scan reads" "$TW" "$c"
  done
  allowed "B3 ($m): a quoted brace in a value" "$TW" "$G -c 'x.y={a,b}' $ce"
  allowed "B3 ($m): a plain value" "$TW" "$G -c user.name=x $ce"
  allowed "B3 ($m): git -C <wt> commit" "$TW" "$G -C $TW $ce"
  allowed "B3 ($m): g''it commit" "$TW" "g''it $ce"

  # ---- B4 (finding 6) -----------------------------------------------------------------------------------------------
  allowed "B4 ($m): a message ending with --attr-source" "$TW" "$G add -A && $G commit -m 'docs: explain git $AS'"
  allowed "B4 ($m): a message ending with -C" "$TW" "$G add -A && $G commit -m \"fix: R4 refuses git -C\""
  allowed "B4 ($m): git -p, a message ending with --version" "$TW" "$G -p commit -m 'document git --version'"
  allowed "B4 ($m): in a heredoc message" "$TW" \
    "$G add -A && $G commit -q -F - <<'EOF'${NL}docs: explain git $AS${NL}EOF"
  # a known option glued to a quote that opens one instead: the shell makes one word of it, which git refuses
  eq "B4 ($m): fixture: git refuses --version' x' as an unknown option" \
    "$(cd "$TW" && bash -c "$G --version' x' -C $b $sr" >/dev/null 2>&1; echo "$?")" 129
  for c in "$G --frob -C $b $mg" "$G $AS'' HEAD -C $b $mg" "$fx $G $AS\"\" HEAD -C $b $mg ';'" \
           "$fx $G --frob' x' -C $b $mg ';'" "$G add -A && $G --frob -C $b $mg"; do
    refused "B4 ($m): an unknown option before a later -C" "$TW" "$c"
  done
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

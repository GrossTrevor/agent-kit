#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines, never run
# core-0-6-2's branch review, findings 2, 3 and 6 (the run guard's part), each on both sides: the refused line (the run
# guard exits 2 with its prefix and "never does this", and the gate denies with "never does this") and a near miss
# main allows (the guard passes it, and the gate doesn't refuse it as something a run never does). Both mocks (web:
# one repo; workspace: src/pkga and src/pkgb), each a scratch checkout with a scratch copy of the mock's kit, the hooks
# run by path as a run's overlay names them, fed JSON on stdin, CLAUDE_PROJECT_DIR the run's checkout, and a
# hand-written overlay with an empty allow list (so the gate never approves; it is read only for "never does this").
#   F2 (T4, R6): a git alias defined anywhere but the guard's own config and the line's plain -c. Refused: git's
#      config through its environment (GIT_CONFIG_COUNT/KEY/VALUE, GIT_CONFIG_PARAMETERS, GIT_CONFIG_GLOBAL, _SYSTEM,
#      also with the names in quoted pieces), --config-env (= and space forms), -c include.path, another repo's config
#      (-C, --git-dir, cd, GIT_DIR, HOME), a -c alias key in quotes on a plain line, xargs supplying the subcommand, a
#      quoted or escaped subcommand (git 'push', git "pu"sh, git pu''sh, git pu\sh), and core.hooksPath in another
#      case or in quoted pieces. Near misses: built-in subcommands on any line, a plain line's harmless inline alias,
#      git --version, command -v git, bash -c 'git status', and shape-S commit messages that merely mention each.
#      The choice, pinned both ways: on a line that isn't a plain `git [-p|-P|--no-pager|-c <w>]... <word> ...`, a
#      subcommand that isn't one of git's built-ins is refused (a user alias after a cd, git lfs after a cd), and the
#      same word on a plain line is read as before (git lfs version, the user's harmless alias).
#   F3 (T2, R4): chained -C, each relative to the one before, and a relative --git-dir or --work-tree after a -C, from
#      a task worktree with the run's checkout on its base, and a linked worktree on the base with the checkout on the
#      ship branch. Twins: the same lines with the checkout on the ship branch, or into a worktree on a task branch.
#   F6 (T4, R8): the user's verify mode script by another spelling of its path: <kit>/./, //, a cd then ./, a quoted
#      piece, ../kit/. Near misses: the plain kit mode's script by the same spellings, reading the user's script, and
#      a commit message naming it.
# Every command line is checked to parse as bash (bash -n). The hook-skip option, the user's tool names and a few
# git words are built from pieces, since the session's own guards read command lines. Needs no git history.
# Synthetic data only. SHOW=1 prints each hook's output, KEEP=1 keeps $WORK.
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
TMO=60
G=git  # the git word, for lines whose text the session's own guards would read as a git command
PU="pu""sh" CEV="--config""-env" GCF="GIT_CONF""IG"
HP="hooks""Path"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# ---- Kits: scratch copies of the mocks' kits; the web copy gets one plain and one user verify mode ---------------------
mkkit() {  # mkkit <mock> [<adapter line>...]
  local m=$1; shift
  mkdir -p "$WORK/kits/$m"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$m/"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$WORK/kits/$m/kit/adapter.conf"
}
mkkit web 'VERIFY_KIT_MODES=tally|@KIT@/kit/mode-tally.sh' 'VERIFY_KIT_MODES=sign-off|@KIT@/kit/mode-sign-off.sh|user'
for s in tally sign-off; do
  printf '#!/usr/bin/env bash\n# synthetic kit mode %s: prints its arguments\necho "%s $*"\n' "$s" "$s" > "$WORK/kits/web/kit/mode-$s.sh"
  chmod +x "$WORK/kits/web/kit/mode-$s.sh"
done
mkkit workspace
eq "fixture: the workspace copy marks approve-config user" \
  "$(grep -cE '^VERIFY_KIT_MODES=approve-config\|.*\|user$' "$WORK/kits/workspace/kit/adapter.conf")" 1

# ---- Configs outside the guard's view: an alias p that pushes ----------------------------------------------------------
printf '[alias]\n\tp = %s\n' "$PU" > "$WORK/cfg-push"
mkdir -p "$WORK/althome"; cp "$WORK/cfg-push" "$WORK/althome/.gitconfig"
S="$WORK/scratch"; new_git "$S" trunk
cat "$WORK/cfg-push" >> "$S/.git/config"
eq "fixture: the scratch repo's alias p is push" "$(git -C "$S" config --get alias.p)" "$PU"
eq "fixture: the guard's own config has no alias p" "$(git config --get alias.p)" ""
# The user's own harmless alias, read by the guard from GIT_CONFIG_GLOBAL in the hook's environment (as in R6's tests)
printf '[alias]\n\tup = log --oneline -1\n' > "$WORK/cfg-user"

# ---- The hooks --------------------------------------------------------------------------------------------------------
HENV=()
hooks() {  # hooks <cwd> <command>: the guard ($gout, $grc) and the gate ($tout), side by side; files per mock ($MK)
  local f="$WORK/hk-$MK"
  jq -cn --arg c "$2" --arg d "$1" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' > "$f.in.json"
  ( cd "$1" && env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$P" ${HENV[@]+"${HENV[@]}"} timeout -k 2 "$TMO" \
      "$CORE/hooks/hawthorne-guard.sh" < "$f.in.json" > "$f.guard" 2>&1; echo "$?" > "$f.guard.rc" ) &
  ( cd "$1" && env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$P" ${HENV[@]+"${HENV[@]}"} timeout -k 2 "$TMO" \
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
  local q="'"
  [[ "$3" != *"'"* ]] || q='"'
  allowed "$1, a commit message that merely mentions it" "$2" "$G commit -m ${q}docs: $3 is refused now${q}"
}

# ---- Each mock --------------------------------------------------------------------------------------------------------
# place <mock>: the run's checkout P (main checkout), its repo R on the ship branch, a task worktree TW on task/T1,
# linked worktrees WT/b on the base and WT/c on task/c, an overlay with an empty allow list; sets A, K (the kit dir),
# UM and PM (the user and plain mode scripts' base names).
place() {
  local m=$1 r
  A="$WORK/kits/$m/kit/adapter.conf" K="$WORK/kits/$m/kit"
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" "$BASE"; mkdir -p "$P/.kit"
    printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    R=$P UM=mode-sign-off.sh PM=mode-tally.sh
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" "$BASE"; printf '.agent/\n.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    R="$P/src/pkga" UM=mode-approve-config.sh PM=mode-baseline.sh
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
  eq "fixture ($m): git -C <wt> -C b runs in wt/b" "$(git -C "$WT" -C b symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
  [[ -x "$K/$UM" && -x "$K/$PM" ]] && ok || { out="$K/$UM $K/$PM"; bad "fixture ($m): the kit copy's mode scripts exist"; }
}

# run_mock <mock>: every case on one mock, in its own subshell; its counts go to $WORK/res-<mock>
run_mock() {
  local m=$1 c t s n v kp rp rn rpp rpn
  MK=$m pass=0 fail=0
  place "$m"

  # ---- F2: aliases from outside the guard's view, from the run's checkout on the ship branch -------------------------
  for c in \
    "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=alias.p GIT_CONFIG_VALUE_0=$PU $G p origin HEAD" \
    "env \"$GCF\"_COUNT=1 \"$GCF\"_KEY_0=alias.p \"$GCF\"_VALUE_0=$PU $G p origin HEAD" \
    "GIT_CONFIG_PARAMETERS=\"'alias.p'='$PU'\" $G p origin HEAD" \
    "GIT_CONFIG_GLOBAL=$WORK/cfg-push $G p origin HEAD" \
    "GIT_CONFIG_SYSTEM=$WORK/cfg-push $G p origin HEAD" \
    "export GIT_CONFIG_GLOBAL=$WORK/cfg-push; $G p origin HEAD" \
    "V=$PU $G $CEV=alias.p=V p origin HEAD" \
    "V=$PU $G $CEV alias.p=V p origin HEAD"; do
    refused "F2 ($m): git config set for the command alone" "$R" "$c" "setting git config for one command"
  done
  for c in \
    "$G -c include.path=$WORK/cfg-push p origin HEAD" \
    "$G -c include.path=$WORK/cfg-push status" \
    "$G -c 'includeIf.gitdir:/.path'=$WORK/cfg-push status"; do
    refused "F2 ($m): a config file included with -c" "$R" "$c" "including a config file"
  done
  for c in \
    "$G -C $S p origin HEAD" \
    "cd $S && $G p origin HEAD" \
    "$G --git-dir $S/.git p origin HEAD" \
    "$G --git-dir=$S/.git --work-tree=$S p origin HEAD" \
    "GIT_DIR=$S/.git $G p origin HEAD" \
    "HOME=$WORK/althome $G p origin HEAD" \
    "XDG_CONFIG_HOME=$WORK/althome $G p origin HEAD" \
    "env $G p origin HEAD" \
    "true && $G p origin HEAD" \
    "bash -c '$G p origin HEAD'"; do
    refused "F2 ($m): an alias from a config the guard doesn't read" "$R" "$c" "$G p isn't one of git's built-in commands"
  done
  refused "F2 ($m): xargs supplies the subcommand" "$R" "cd $S && printf 'p origin HEAD' | xargs $G" "$G behind xargs"
  for c in "$G '$PU' origin HEAD" "$G \"pu\"sh origin HEAD" "$G pu''sh origin HEAD" "$G pu\\sh origin HEAD" \
           "$G -C $TW 'p' origin HEAD" "cd $TW && $G \"\$x\" origin HEAD"; do
    refused "F2 ($m): a quoted, escaped or expanded subcommand" "$R" "$c" "a git subcommand the guard can't read"
  done
  # A plain line: git reads the guard's config and the line's -c, which is read word by word.
  for c in "$G -c 'alias.p'=$PU p origin HEAD" "$G -c al\"\"ias.p=$PU p origin HEAD" "$G -c \"alias.p=$PU\" p origin HEAD" \
           "$G -c ALIAS.P=$PU p origin HEAD"; do
    refused "F2 ($m): a plain line's -c alias, quoted, read word by word" "$R" "$c" "pushing (through a git alias)"
  done
  # core.hooksPath in another case, or in quoted pieces (git's keys ignore case; the shell drops the quotes)
  for c in "$G -c CORE.HOOKSPATH=/dev/null commit -m x" "$G -c core.hooks\"\"Path=/dev/null commit -m x && true" \
           "$G -c 'core.$HP'=/dev/null commit -m x"; do
    refused "F2 ($m): core.hooksPath in another spelling" "$R" "$c" "skipping git hooks"
  done
  # Near misses: built-in subcommands on any line, a plain line's harmless -c alias, git with no subcommand
  for c in "$G status" "$G -c core.pager=cat log -1" "$G -C $TW status" "cd $TW && $G status" "$G --git-dir $S/.git status" \
           "$G -C $S log -1" "true && $G --no-pager log -1" "bash -c '$G status'" "bash -c \"$G -C '$TW' status\"" \
           "$G -c alias.p=log p" "$G -c 'alias.p'='log -1' p" "$G --version" "command -v $G" "env GIT_TRACE=0 $G status" \
           "printf x | xargs $G log -1" "$G -C $TW commit -m x" "$G lfs version" "$G stauts" \
           "$G worktree list && $G branch --list" "(cd $TW && $G status)"; do
    allowed "F2 ($m): a near miss" "$R" "$c"
  done
  for t in "GIT_CONFIG_GLOBAL=x $G p" "$G $CEV alias.p=V p" "$G -C <repo> p" "printf p | xargs $G" "$G 'push'"; do
    mention "F2 ($m): $t" "$R" "$t"
  done
  # The choice, both ways: a non-built-in word is read only on a plain line.
  HENV=("GIT_CONFIG_GLOBAL=$WORK/cfg-user")
  allowed "F2 ($m): the user's harmless alias on a plain line" "$R" "$G up"
  allowed "F2 ($m): the user's harmless alias on a plain line, with -c and --no-pager" "$R" "$G --no-pager -c core.pager=cat up"
  refused "F2 ($m): the same alias after a cd (not a plain line)" "$R" "cd $TW && $G up" "$G up isn't one of git's built-in commands"
  refused "F2 ($m): the same alias with -C" "$R" "$G -C $TW up" "$G up isn't one of git's built-in commands"
  refused "F2 ($m): an external command after a cd" "$R" "cd $TW && $G lfs version" "$G lfs isn't one of git's built-in commands"
  HENV=()

  # ---- F3: chained -C, from the task worktree with the run's repo on its base -------------------------------------------
  git -C "$R" switch -q --ignore-other-worktrees "$BASE"
  eq "fixture ($m): the run's repo is on $BASE" "$(git -C "$R" symbolic-ref --short HEAD)" "$BASE"
  rp=${R%/*} rn=${R##*/} rpp=${rp%/*} rpn=${rp##*/}
  F3=(
    "$G -C $rp -C $rn merge task-x"
    "$G -C $rp -C ./$rn commit --allow-empty -m x"
    "$G -C $rpp -C $rpn -C $rn merge task-x"
    "$G -C $rp -p -C $rn merge task-x"
    "$G -C $rp -c core.pager=cat -C $rn cherry-pick task-x"
    "$G -C $rp --git-dir $rn/.git --work-tree $rn merge task-x"
    "$G -C $rp --git-dir=$rn/.git --work-tree=$rn reset --hard task-x"
    "cd $rpp && $G -C $rpn -C $rn merge task-x"
    "$G -C $TW status && $G -C $rp -C $rn merge task-x"
  )
  for c in "${F3[@]}"; do
    GATE_ANY=0; [[ "$c" != cd* ]] || GATE_ANY=1  # the gate may deny a cd out of the run's checkout first
    refused "F3 ($m, the checkout on $BASE): composed -C" "$TW" "$c" "$BASE_L"
    GATE_ANY=0
  done
  mention "F3 ($m): composed -C" "$TW" "$G -C <parent> -C <name> merge"
  allowed "F3 ($m, the checkout on $BASE): a plain -C commit into the task worktree" "$TW" "$G -C $TW commit -m x"
  git -C "$R" switch -q "$SHIP"
  for c in "${F3[@]}"; do allowed "F3 ($m, the checkout on the ship branch): its twin" "$TW" "$c"; done
  # A linked worktree on the base (the review's repro), from the run's checkout on the ship branch; twins into wt/c.
  for c in "$G -C $WT -C b merge task-x" "$G -C $WT -C b commit --allow-empty -m x" "$G -C ${WT%/*} -C wt -C b merge task-x" \
           "cd $WT && $G -C b merge task-x" "$G -C $WT -C b -C . revert HEAD"; do
    GATE_ANY=0; [[ "$c" != cd* ]] || GATE_ANY=1
    refused "F3 ($m): composed -C into a worktree on $BASE" "$R" "$c" "$BASE_L"
    GATE_ANY=0
    allowed "F3 ($m): its twin into a worktree on task/c" "$R" "${c// b / c }"
  done
  allowed "F3 ($m): a plain -C commit into the task worktree" "$R" "$G -C $TW commit -m x"

  # ---- F6: the user's verify mode script by another spelling of its path -------------------------------------------------
  kp=${K%/kit}
  for s in "$UM:refused" "$PM:allowed"; do
    n=${s%%:*} v=${s#*:}
    for c in "bash $K/./$n" "bash $kp//kit/$n" "cd $K && bash ./$n" "cd $K && ./$n" "cd $kp && sh kit/$n --yes" \
             "bash \"$K\"/$n" "cd $K && bash ./${n%.sh}\".sh\"" "bash $K/../kit/$n" "source $K/./$n" "env -i $K//$n"; do
      if [[ "$v" == refused ]]; then refused "F6 ($m): the user's mode script" "$R" "$c" "the user's own verify mode"
      else allowed "F6 ($m): the plain mode's script, a near miss" "$R" "$c"; fi
    done
  done
  allowed "F6 ($m): reading the user's mode script" "$R" "cat $K/$UM"
  mention "F6 ($m): the user's mode script" "$R" "$UM"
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

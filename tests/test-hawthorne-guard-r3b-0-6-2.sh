#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines, never run
# core-0-6-2's review round 3, a follow-up to tests/test-hawthorne-guard-r3-0-6-2.sh, same fixture and helpers: R4's
# option scan (hw__r4_stops) refuses a stop only at text the shell may turn into more words, so a commit message that
# names git before ordinary text stays allowed, and the rule's edges are pinned on both sides, on both mocks.
#   F1: refused: a redirection, a brace or a substitution where the subcommand goes, before a -C the shell then reads
#       as git's (`git -C <wt> {-C,b} merge`, `2>/dev/null -C b`, a printf that makes -C), behind find -execdir.
#   F2: allowed: a commit message (heredoc or -m with an expansion, so not shape S) that names git before ordinary text
#       (`git (R6)`, `git 2.53`, `git: x`, `git status:`), and a heredoc line starting `git (`, which bash can't run.
#   F3: the blunt rule's documented refusal of a message naming git before an expansion (`-m "use git $(date)"`).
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
STOP="before a later -C, --git-dir or --work-tree on a line that changes a branch"
EXPV="with an expansion on a line that changes a branch"
TMO=60
G=git  # the git word, for lines whose text the session's own guards would read as a git command
PU="pu""sh" AS="--attr""-source" NL=$'\n'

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
  local m=$1 c fx
  MK=$m pass=0 fail=0
  place "$m"
  fx="find $WT -maxdepth 0 -execdir"
  eq "fixture ($m): git -C <wt> {-C,b} runs in wt/b" \
    "$(cd "$TW" && bash -c "$G -C $WT {-C,b} symbolic-ref --short HEAD" 2>/dev/null)" "$BASE"
  eq "fixture ($m): git -C <wt> 2>/dev/null -C b runs in wt/b" \
    "$(cd "$TW" && bash -c "$G -C $WT 2>/dev/null -C b symbolic-ref --short HEAD" 2>/dev/null)" "$BASE"
  eq "fixture ($m): git -C <wt> \$(printf -- '-%s b' C) runs in wt/b" \
    "$(cd "$TW" && bash -c "$G -C $WT \$(printf -- '-%s b' C) symbolic-ref --short HEAD" 2>/dev/null)" "$BASE"

  # ---- F1 ---------------------------------------------------------------------------------------------------------
  for c in "$fx $G -C $WT {-C,b} merge task-x ';'" "$fx $G -C $WT 2>/dev/null -C b merge task-x ';'" \
           "$fx $G -C $WT >/dev/null -C b merge task-x ';'" "$fx $G -C $WT &>/dev/null -C b merge task-x ';'"; do
    refused "F1 ($m): text the shell turns into words, before a later -C" "$TW" "$c" "$STOP"
  done
  for c in "$fx $G -C $WT \$(printf -- '-%s b' C) merge task-x ';'" \
           "$fx $G -C $WT -c x.y=\`printf 'y -%s b' C\` merge task-x ';'"; do
    refused "F1 ($m): an expansion that makes a -C" "$TW" "$c" "$EXPV"
  done
  refused "F1 ($m): in command position" "$TW" "$G -C $WT 2>/dev/null -C b merge task-x"

  # ---- F2 ---------------------------------------------------------------------------------------------------------
  for c in \
    "$G commit --allow-empty -m \"\$(cat <<'EOF'${NL}fix: the git (R6) check, as git 2.53 reads it, and git: x${NL}EOF${NL})\"" \
    "$G commit --allow-empty -m \"fix: git status: works \$(date)\"" \
    "$G commit --allow-empty -m \"\$(cat <<'EOF'${NL}fix: the run guard${NL}${NL}git (R6) reads a value whole${NL}EOF${NL})\"" \
    "$G commit --allow-empty -m \"docs: '$G' and \\\"$G\\\" merge \$(date)\""; do
    allowed "F2 ($m): a message that names git before ordinary text" "$TW" "$c"
  done
  allowed "F2 ($m): an ordinary chain" "$TW" "for f in a b; do $G add \"\$f\"; done; $G commit --allow-empty -m x"
  allowed "F2 ($m): an ordinary pipe" "$TW" "$G -C $TW merge --no-edit task-x 2>&1 | tail -3"

  # ---- F3 ---------------------------------------------------------------------------------------------------------
  refused "F3 ($m): a message naming git before an expansion (blunt)" "$TW" \
    "$G commit --allow-empty -m \"use $G \$(date)\"" "$EXPV"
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

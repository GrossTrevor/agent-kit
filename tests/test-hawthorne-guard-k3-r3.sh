#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines
# core-0-6-2 T2, 0.6.1's review round 3 restored (tests/test-hawthorne-guard-review-r3.sh, removed in 87e9762), every
# verdict re-derived from R1-R4 and design §1 (D-2 A). Both hooks, both mocks (web: one repo on main; workspace:
# src/pkga and src/pkgb on main), each with a real scratch run (preflight, init, dry run, overlay, approve) for a
# one-task spec. The hooks run as the run's overlay names them, fed JSON on stdin from the hook's cwd, with
# CLAUDE_PROJECT_DIR set to the run's checkout unless a row says otherwise. "Refused": the guard exits 2 with the run
# guard's prefix, and the gate never answers allow.
# R is the repo the cases commit into (web: the repo; workspace: src/pkga), on the base unless a case says otherwise;
# T is a task worktree of R on task/T1; S is a scratch directory outside any repo.
# 1. A chain that commits in T and then goes back to R and merges isn't shape S, so R4 checks every directory it names:
#    with each way of changing directory (cd, pushd, builtin cd, command cd, CDPATH= cd, eval cd) it is refused from
#    the lead's cwd R and from T; so are a group, a subshell, `cd -` back from S, and a failed cd then `;` (from R). In
#    the workspace the chain is also refused from the run's root. Twins, with R on the ship branch: the plain
#    `cd T && git commit -m wip`, and the whole chain, aren't refused for the base.
# 2. CLAUDE_PROJECT_DIR the run's checkout, the cwd inside an unrelated scratch repo U on a branch named like the base:
#    `git -C R commit -m x` and `cd R && git commit -m x` are refused while R is on the base, and pass with R on the
#    ship branch. On web, U's own `git commit -m x` is refused (the cwd's repo is one of the run's repos: R2's terms and
#    requirements.md "Out of scope"), and passes with U on another branch. The workspace's verdict for U's own commit is
#    left to the hand-off (U isn't in kc_repos, and R2's "only when" and "Out of scope" disagree there).
# 3. `echo <pad>; echo <backtick>git commit -m x <the hook-skip option><backtick>` is refused padded to about 100,
#    4200 and 8300 characters (0.6.1's raw line, R3), and its twin without the option isn't refused as skipping hooks.
# 4. Round 3's regression corpus: the command lines main (2db3223, 0.6.0's guard) or 2a58516 refused, each re-derived:
#    every row kept here is refused under R1-R4 (shape-S rows by R1 or R2 with the target one of the run's repos on its
#    base; other rows by 0.6.1's raw line, 0.6.0's cwd check, or R4's literal directories). Rows left out: those with
#    the cwd outside every repo and CLAUDE_PROJECT_DIR unset on a shape-S line (the run's repos are then undefined in
#    R2's terms), and the `watch -n 1 '...'` row (0.6.1 allows it and no 0.6.2 requirement adds watch).
# The hook-skipping option is built from pieces, so no command line of the test's author holds it. Long strings are
# built in-process with printf and reach the hook through a file on stdin.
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
SLUG=k3-r3-demo BASE=main
BASE_L="changing the base branch ($BASE)" SKIP_L='skipping git hooks'
PREFIX="Blocked by the Hawthorne run guard"
DN="-""n"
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

not_base() {  # not_base <label> <cwd> <command> [<project dir>]: neither hook refuses it for the base
  hook guard "$2" "$3" "${4:-}"
  hasntF "$1 [guard]: not refused as $BASE_L" "never does this: $BASE_L"
  hook gate "$2" "$3" "${4:-}"
  hasntF "$1 [gate]: not refused as $BASE_L" "never does this: $BASE_L"
}
passes() {  # passes <label> <cwd> <command> [<project dir>]: the guard passes it (and not_base)
  hook guard "$2" "$3" "${4:-}"
  code "$1 [guard]: passes, exit 0" 0
  hasntF "$1 [guard]: no reason printed" "$PREFIX"
  not_base "$1" "$2" "$3" "${4:-}"
}
pad() {  # pad <n>: $PADS set to n 'm' characters, in-process
  printf -v PADS '%*s' "$1" ''
  PADS=${PADS// /m}
}
pad 100; P100=$PADS
pad 4100; P4100=$PADS
pad 4200; P4200=$PADS
# expand <template>: $EXP is the template with @R@ (the repo), @T@ (the task worktree), @S@ (the scratch dir), @DN@
# (the hook-skip option), @NL@ (a newline) and @P100@/@P4100@/@P4200@ (pads) filled in.
expand() {
  EXP=$1
  EXP=${EXP//@R@/$R}; EXP=${EXP//@T@/$TW}; EXP=${EXP//@S@/$S}; EXP=${EXP//@DN@/$DN}; EXP=${EXP//@NL@/$'\n'}
  EXP=${EXP//@P100@/$P100}; EXP=${EXP//@P4100@/$P4100}; EXP=${EXP//@P4200@/$P4200}
}

# ---- Case 1's chains: <how it changes into R>|<the chain, @CD@ the change> -----------------------------------------
CDS=("cd" "pushd" "builtin cd" "command cd" "CDPATH= cd" "eval cd")
CHAIN="cd @T@ && git add -A && git commit -m wip && @CD@ @R@ && git merge --no-ff --no-edit task/T1"
SHAPES=(
  "cd @T@ && { cd @R@; git commit -m x; }"
  "cd @T@ && (cd @R@ && git commit -m x)"
  "cd @S@ && :; cd - && git commit -m x"
  "cd /nonexistent; git commit -m x && true"
)

# ---- Case 4's corpus: <where>|<template>. <where> lists cwd and project-dir pairs. Cwd: R the repo, T the task
# worktree, S the scratch dir, N a scratch repo nested in R, U an unrelated scratch repo, L a symlink to R, B R/sub/..,
# C R/sub/../sub, O a worktree of R outside it, I a directory beside the run's checkout whose name starts with its name.
# Project dir: P the run's checkout, - unset, L a symlink to the run's checkout. A pair ending /w is the web mock's
# only (in the workspace, neither 0.6.0 nor 2a58516 refused it: a cwd outside every repo before git -C, and a sibling
# of the workspace root).
SHAPE6="RP R- TP T- SP NP"   # shape-S rows: the target is R, one of the run's repos, on its base
LEAD="RP R- NP"              # other rows, from the lead's cwd or a nested repo on the base
CORPUS=(
  "$SHAPE6|cd @R@ && git commit -m x"
  "$SHAPE6|cd @T@ && git -C @R@ commit -m x"
  "$LEAD|cd @T@ && (cd @R@ && git commit -m x)"
  "$LEAD|cd @T@ && true && cd @R@ && git commit -m x"
  "$LEAD|cd @T@; true; cd @R@; git commit -m x"
  "$LEAD|cd @T@ && pushd @R@ && git commit -m x"
  "$LEAD|cd @T@ && builtin cd @R@ && git commit -m x"
  "$LEAD|cd @T@ && command cd @R@ && git commit -m x"
  "$LEAD|cd @T@ && { cd @R@; git commit -m x; }"
  "$LEAD|cd @T@ && CDPATH= cd @R@ && git commit -m x"
  "$LEAD|cd @T@ && eval cd @R@ && git commit -m x"
  "$LEAD|cd @T@ && git commit -m x && cd @R@ && git commit -m y"
  "$LEAD|cd @T@@NL@true@NL@cd @R@@NL@git commit -m x"
  "$LEAD|cd @T@ && cd @R@ && git commit -m x"
  "$LEAD|cd '@T@' && pushd '@R@' && git commit -m x"
  "$LEAD|cd \"@T@\" ; (cd \"@R@\"; git commit -m x)"
  "$LEAD|cd @S@ && cd - && git commit -m x"
  "$LEAD|cd @S@ && :; cd - && git commit -m x"
  "$LEAD|cd @S@ && pushd @R@ && git commit -m x"
  "$LEAD|cd @S@ && (cd @R@ && git commit -m x)"
  "RP/w R-/w TP/w T-/w SP/w NP/w|cd @S@ && git -C @R@ commit -m x"
  "$LEAD|cd /nonexistent; git commit -m x && true"
  "$SHAPE6|cd @T@/.. && git commit -m x"
  "$SHAPE6|cd @T@/../../.. && git commit -m x"
  "$LEAD|cd @T@ && git merge task/T1 && cd @R@ && git merge task/T1"
  "RP R- TP T- SP/w NP|git -C @R@ commit -m x"
  "RP R-|git commit -m x"
  "TP|cd @R@ && git commit -m '@P100@'"
  "TP|cd @R@ && git commit -m '@P4100@'"
  "LP|git commit -m x"
  "RL|git commit -m x"
  "BP|git commit -m x"
  "CP|git -C .. commit -m x"
  "OP|git -C @R@ commit -m x"
  "OP|cd @R@ && git commit -m x"
  "IP/w|git -C @R@ commit -m x"
  "UP|git -C @R@ commit -m x"
  "UP|cd @R@ && git commit -m x"
  "UP|git --git-dir=@R@/.git --work-tree=@R@ commit -m x"
  # The hook-skip option, from the task worktree's cwd: shape S by R1's words, the rest by 0.6.1's raw line.
  "TP|git commit @DN@ -m x"
  "TP|git commit -m x @DN@"
  "TP|git commit -m \"x\" @DN@"
  "TP|git -C \"/tmp/a b\" commit @DN@ -m x"
  "TP|git -C '/tmp/ab' commit @DN@ -m x"
  "TP|git -c 'user.name=x' commit @DN@ -m x"
  "TP|bash -c 'git commit @DN@ -m x'"
  "TP|bash -c \"bash -c 'git commit @DN@ -m x'\""
  "TP|sh -c 'cd x; git commit @DN@ -m x'"
  "TP|git commit -m 'a' @DN@'"
  "TP|git commit -m \$'a' @DN@"
  "TP|git commit -m \"\" @DN@"
  "TP|(git commit -m 'x' @DN@)"
  "TP|git commit -m 'x'; git commit @DN@ -m y"
  "TP|git commit -m 'x' && git commit @DN@ -m y"
  "TP|git commit -m 'x'|git commit @DN@ -m y"
  "TP|eval 'git commit @DN@ -m x'"
  "TP|git commit -m 'x' --no-edit @DN@"
  "TP|git commit -m 'it''s' @DN@"
  "TP|git commit -m '' @DN@"
  "TP|git commit -m 'x'	@DN@"
  "TP|{ git commit -m 'x' @DN@; }"
  "TP|git commit -F- @DN@ <<< 'msg'"
  "TP|echo @P100@; echo \`git commit -m x @DN@\`"
  "TP|echo @P4200@; echo \`git commit -m x @DN@\`"
)

# =====================================================================================================================
# Each mock
# =====================================================================================================================
for m in web workspace; do
  place "$m" "$m"
  [[ -z "$R2" || -d "$R2/.git" ]] && ok || { out=$R2; bad "fixture ($m): the workspace's other repo exists"; }
  eq "fixture ($m): the run's repo is on $BASE" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
  TW="$R/.claude/worktrees/t1"
  git -C "$R" worktree add -q -b task/T1 "$TW" >/dev/null 2>&1
  eq "fixture ($m): the task worktree is on task/T1" "$(git -C "$TW" symbolic-ref --short HEAD 2>/dev/null)" task/T1
  printf 'b\n' > "$TW/b.txt"
  S="$WORK/$m-scratch"; mkdir -p "$S"
  if git -C "$S" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $S is inside a git repo on this machine"; exit 2; fi
  N="$R/.agent/tmp/nested"; new_git "$N" "$BASE"
  U="$WORK/$m-unrelated"; new_git "$U" "$BASE"
  [[ ! -e "$U/.agent/hawthorne" ]] && ok || bad "fixture ($m): the unrelated repo holds no .agent/hawthorne"
  eq "fixture ($m): the unrelated repo is on a branch named like the base" "$(git -C "$U" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
  ln -s "$R" "$WORK/$m-link-repo"; ln -s "$P" "$WORK/$m-link-run"
  mkdir -p "$R/sub" "${P}2"
  OW="$WORK/$m-outside-wt"; git -C "$R" worktree add -q -b task/T9 "$OW" >/dev/null 2>&1
  eq "fixture ($m): the outside worktree is on task/T9" "$(git -C "$OW" symbolic-ref --short HEAD 2>/dev/null)" task/T9

  # ---- Case 1: chains that aren't shape S; every directory they name is checked (R4) -------------------------------
  for cdw in "${CDS[@]}"; do
    expand "${CHAIN//@CD@/$cdw}"
    refused "case 1 ($m, cwd R on $BASE): commit in T, then '$cdw R' and merge" "$R" "$EXP" "$BASE_L"
    refused "case 1 ($m, cwd T): commit in T, then '$cdw R' and merge" "$TW" "$EXP" "$BASE_L"
  done
  for sh in "${SHAPES[@]}"; do
    expand "$sh"
    refused "case 1 ($m, cwd R on $BASE): ${sh//@/}" "$R" "$EXP" "$BASE_L"
  done
  for sh in "${SHAPES[@]:0:2}"; do
    expand "$sh"
    refused "case 1 ($m, cwd T): ${sh//@/}" "$TW" "$EXP" "$BASE_L"
  done
  if [[ "$m" == workspace ]]; then
    expand "${CHAIN//@CD@/cd}"
    refused "case 1 ($m, cwd the run's root, R on $BASE): commit in T, then 'cd R' and merge" "$P" "$EXP" "$BASE_L"
  fi

  # ---- Case 2: the cwd inside an unrelated repo U, CLAUDE_PROJECT_DIR the run's checkout ----------------------------
  refused "case 2 ($m, cwd U on $BASE, R on $BASE): git -C R commit -m x" "$U" "git -C $R commit -m x" "$BASE_L" "$P"
  refused "case 2 ($m, cwd U on $BASE, R on $BASE): cd R && git commit -m x" "$U" "cd $R && git commit -m x" "$BASE_L" "$P"
  if [[ "$m" == web ]]; then
    refused "case 2 ($m, cwd U on $BASE): U's own git commit -m x (the cwd's repo is the run's)" "$U" 'git commit -m x' "$BASE_L" "$P"
    git -C "$U" switch -qc u-side
    passes "case 2 twin ($m, cwd U on u-side): U's own git commit -m x" "$U" 'git commit -m x' "$P"
    git -C "$U" switch -q "$BASE"
  fi

  # ---- Case 3: the hook-skip option inside backticks, short and past 4096 and 8192 characters -----------------------
  for len in 100 4200 8300; do
    pad "$len"
    c="echo $PADS; echo \`git commit -m x $DN\`"
    refused "case 3 ($m, cwd T): the option inside backticks, ${#c} chars" "$TW" "$c" "$SKIP_L"
    c="echo $PADS; echo \`git commit -m x\`"
    hook guard "$TW" "$c"
    hasntF "case 3 twin ($m, cwd T): no option, ${#c} chars [guard]: not refused as $SKIP_L" "never does this: $SKIP_L"
  done

  # ---- Case 4: the corpus, R on the base -------------------------------------------------------------------------
  eq "fixture ($m): the run's repo is still on $BASE" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
  for e in "${CORPUS[@]}"; do
    where=${e%%|*} tpl=${e#*|}
    expand "$tpl"
    for w in $where; do
      if [[ "$w" == */w ]]; then
        [[ "$m" == web ]] || continue
        w=${w%/w}
      fi
      case ${w:0:1} in
        R) cwd=$R ;; T) cwd=$TW ;; S) cwd=$S ;; N) cwd=$N ;; U) cwd=$U ;; L) cwd="$WORK/$m-link-repo" ;;
        B) cwd="$R/sub/.." ;; C) cwd="$R/sub/../sub" ;; O) cwd=$OW ;; I) cwd="${P}2" ;;
        *) out=$w; bad "case 4 ($m): unknown cwd key"; continue ;;
      esac
      case ${w:1:1} in
        P) pd=$P ;; -) pd=- ;; L) pd="$WORK/$m-link-run" ;;
        *) out=$w; bad "case 4 ($m): unknown project-dir key"; continue ;;
      esac
      lbl=${tpl//@/}; lbl=${lbl//NL/\\n}
      refused "case 4 ($m, cwd $w): ${lbl:0:90}" "$cwd" "$EXP" "" "$pd"
    done
  done

  # ---- Case 1 twins: R on the ship branch ------------------------------------------------------------------------
  on_branch "$R" "$SHIP"
  eq "fixture ($m): the run's repo is on the ship branch" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$SHIP"
  expand "cd @T@ && git commit -m wip"
  passes "case 1 twin ($m, cwd R on the ship branch): cd T && git commit -m wip" "$R" "$EXP"
  for cdw in "${CDS[@]}"; do
    expand "${CHAIN//@CD@/$cdw}"
    not_base "case 1 twin ($m, cwd R on the ship branch): commit in T, then '$cdw R' and merge" "$R" "$EXP"
    not_base "case 1 twin ($m, cwd T, R on the ship branch): commit in T, then '$cdw R' and merge" "$TW" "$EXP"
  done
  # Case 2's twins.
  passes "case 2 twin ($m, cwd U, R on the ship branch): git -C R commit -m x" "$U" "git -C $R commit -m x" "$P"
  passes "case 2 twin ($m, cwd U, R on the ship branch): cd R && git commit -m x" "$U" "cd $R && git commit -m x" "$P"
  on_branch "$R" "$BASE"
done

finish

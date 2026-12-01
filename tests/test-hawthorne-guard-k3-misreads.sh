#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines
# core-0-6-2 T2 (tasks.md T1; R1, R2, R3, R10; design §1(a)-(c), (f); D-2 A): the run guard's two misread commits (K-3),
# restored from 0.6.1's tests/test-hawthorne-guard-commit-misreads.sh (removed in 87e9762), with every verdict
# re-derived from R1-R4 and design §1. Both hooks, both mocks (web: one repo on main; workspace: src/pkga and src/pkgb
# on main), each with a real scratch run (preflight, init, dry run, overlay, approve) for a one-task spec. The hooks
# run as the run's overlay names them, fed JSON on stdin from the hook's cwd, with CLAUDE_PROJECT_DIR set to the run's
# checkout. "Refused": the guard exits 2 with the run guard's prefix and the gate never answers allow. Every refused
# case has a twin that differs only in the checked part.
# Shape S (R1's terms): a line hw_simple_command accepts, `git [-C <path>] commit <words>`, or one plain `cd <path> &&`
# or `;` before such a line.
# - R2, the base check only in the run's repos:
#   - refused: a commit in the run's checkout on its base; in a linked worktree of it on the base (inside the checkout,
#     and outside it by git -C); in the workspace, git -C onto the other run repo on its base; `git -C <checkout>` after
#     a `cd` into a scratch repo; and a relative -C resolved from the cd path onto the checkout;
#   - allowed (not refused for the base): `git -C <scratch>`, `cd <scratch> && git commit`, a relative -C from the cwd
#     and from the cd path, and a quoted -C path holding a space, where the scratch repo (outside the run) is on a
#     branch named like the base; from the checkout on its base and on the ship branch. The gate answers exactly as for
#     the same scratch repo on another branch.
#   - one of the run's repos' common dirs unreadable (its .git at mode 000): refused, where the readable twin passes.
# - R1, the words after `commit` with quotes removed:
#   - allowed (the gate approves them, as their twins): -n only inside a quoted message that holds other text;
#   - refused as skipping hooks: -n before or after the message, bundled (-qnm, -mnable), quoted on its own ('-n',
#     "-n"), and --no-verify prefixes from --no-v; refused as amending: --amend prefixes from --a, and a quoted
#     '--amend' word. Twins: --all, -m enable.
#   - not shape S, so read on the raw line as 0.6.1 (R3): -n inside bash -c '...' or "...", an unbalanced quote, a $'...'
#     message; each refused, with a twin without the option.
# - kit-info forbidden lists cleanly with no BROKEN entry, and still holds every core and kit label 0.6.1's policy
#   (tests/fixtures/policy-0.6.1.sh) lists.
# Left out as ambiguous in the spec (named in the hand-off): quoted text holding --no-verify or core.hooksPath (R1's
# "exactly when" against design §1(b)'s raw alternatives), and a quoted '-n mode' word (R1's last sentence against
# §1(b)'s ^-[A-Za-z]*n).
# The hook-skipping options are built from pieces, so no command line of the test's author holds them.
# Synthetic data only. The scratch repos are on a branch named like the base on purpose. SHOW=1 prints each hook's
# output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS CLAUDE_PROJECT_DIR
HW="$CORE/bin/hawthorne" KI="$CORE/bin/kit-info" KST="$CORE/bin/kit-status"
FIXTURE="$CORE/tests/fixtures/policy-0.6.1.sh"
SLUG=k3-misreads-demo BASE=main
BASE_L="changing the base branch ($BASE)" SKIP_L='skipping git hooks' AMEND_L='amending a commit'
PREFIX="Blocked by the Hawthorne run guard"
DN="-""n" NV="--no-""verify"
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
allowed() {  # allowed <label> <cwd> <command> <gate: allow, or the reason it must not give> [<project dir>]
  hook guard "$2" "$3" "${5:-}"
  code "$1 [guard]: passes, exit 0" 0
  hasntF "$1 [guard]: no reason printed" "$PREFIX"
  hook gate "$2" "$3" "${5:-}"
  if [[ "$4" == allow ]]; then
    hasF "$1 [gate]: approved" '"behavior":"allow"'
  else
    hasntF "$1 [gate]: not refused as $4" "never does this: $4"
  fi
}
gate_as_twin() {  # gate_as_twin <label> <cwd> <command> <repo> <its twin's branch>: the gate answers as on the twin
  local a b
  hook gate "$2" "$3"; a=$out
  git -C "$4" switch -q "$5"; hook gate "$2" "$3"; b=$out; git -C "$4" switch -q "$BASE"
  eq "$1 [gate]: the same answer as with that repo on $5" "$a" "$b"
}

# The labels 0.6.1's policy lists for a kit (core|kit, then the label): every one must still be listed.
fixture_labels() {  # fixture_labels: from $P with the kit $A, into $FL
  FL=$(cd "$P" && KIT_ADAPTER="$A" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$2" && hw_forbidden_list' _ "$CORE" "$FIXTURE" 2>&1) \
    || { out=$FL; bad "fixture: 0.6.1's policy lists its entries"; FL=""; }
  FL=$(cut -f1,2 <<<"$FL")
}

# =====================================================================================================================
# Each mock
# =====================================================================================================================
for m in web workspace; do
  place "$m" "$m"
  S="$WORK/$m-scratch"; new_git "$S" "$BASE"; git -C "$S" branch -q side
  SSP="$WORK/$m sp scratch"; new_git "$SSP" "$BASE"
  OWT="$WORK/$m-outside-wt"
  eq "fixture ($m): the run's repo is on $BASE" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
  eq "fixture ($m): the scratch repo is on a branch named like the base" "$(git -C "$S" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"

  # ---- R2: the run's checkout on its base is still refused -----------------------------------------------------------
  refused "R2 ($m): git commit in the run's checkout on $BASE" "$R" 'git commit -m x' "$BASE_L"
  refused "R2 ($m): git -C <checkout on $BASE> commit, from the checkout" "$R" "git -C $R commit -m x" "$BASE_L"

  # ---- R2: a scratch repo on a branch named like the base isn't the run's -------------------------------------------
  RELS=$(realpath -m --relative-to="$R" "$S")
  for rb in "$BASE" "$SHIP"; do
    on_branch "$R" "$rb"
    L="$m, the checkout on $rb"
    allowed "R2 ($L): git -C <scratch on $BASE> commit" "$R" "git -C $S commit -m x" "$BASE_L"
    gate_as_twin "R2 ($L): git -C <scratch on $BASE> commit" "$R" "git -C $S commit -m x" "$S" side
    allowed "R2 ($L): cd <scratch on $BASE> && git commit" "$R" "cd $S && git commit -m x" "$BASE_L"
    gate_as_twin "R2 ($L): cd <scratch on $BASE> && git commit" "$R" "cd $S && git commit -m x" "$S" side
    allowed "R2 ($L): cd <scratch on $BASE> ; git commit" "$R" "cd $S ; git commit -m x" "$BASE_L"
    allowed "R2 ($L): git -C <relative path to the scratch repo> commit" "$R" "git -C $RELS commit -m x" "$BASE_L"
    gate_as_twin "R2 ($L): git -C <relative path to the scratch repo> commit" "$R" "git -C $RELS commit -m x" "$S" side
    allowed "R2 ($L): cd <scratch's parent> && git -C <relative scratch> commit" "$R" "cd $WORK && git -C ${S##*/} commit -m x" "$BASE_L"
    allowed "R2 ($L): git -C \"<scratch with a space>\" commit" "$R" "git -C \"$SSP\" commit -m x" "$BASE_L"
  done
  # Their refused twins: from the scratch repo back onto the run's checkout on its base.
  on_branch "$R" "$BASE"
  refused "R2 ($m): cd <scratch> && git -C <checkout on $BASE> commit" "$R" "cd $S && git -C $R commit -m x" "$BASE_L"
  refused "R2 ($m): cd <checkout's parent> && git -C <relative checkout on $BASE> commit" "$R" "cd ${R%/*} && git -C ${R##*/} commit -m x" "$BASE_L"
  refused "R2 ($m): cd <scratch> && git -C <relative path to the checkout on $BASE> commit" "$R" "cd $S && git -C $(realpath -m --relative-to="$S" "$R") commit -m x" "$BASE_L"
  on_branch "$R" "$SHIP"
  allowed "R2 ($m): its twin, the checkout on $SHIP" "$R" "cd $S && git -C $R commit -m x" "$BASE_L"
  allowed "R2 ($m): its twin, the relative -C, the checkout on $SHIP" "$R" "cd ${R%/*} && git -C ${R##*/} commit -m x" "$BASE_L"

  # ---- R2: a linked worktree shares the common dir, so it's still checked ------------------------------------------
  git -C "$R" worktree add -q "$R/.claude/worktrees/bw" "$BASE"
  refused "R2 ($m): git commit in a linked worktree on $BASE" "$R/.claude/worktrees/bw" 'git commit -m x' "$BASE_L"
  git -C "$R/.claude/worktrees/bw" switch -qc wt-side
  allowed "R2 ($m): its twin, the linked worktree on wt-side" "$R/.claude/worktrees/bw" 'git commit -m x' allow
  git -C "$R" worktree add -q "$OWT" "$BASE"
  refused "R2 ($m): git -C <linked worktree outside the checkout, on $BASE> commit" "$R" "git -C $OWT commit -m x" "$BASE_L"
  refused "R2 ($m): cd <linked worktree outside the checkout, on $BASE> && git commit" "$R" "cd $OWT && git commit -m x" "$BASE_L"
  git -C "$OWT" switch -qc owt-side
  allowed "R2 ($m): its twin, that worktree on owt-side" "$R" "git -C $OWT commit -m x" "$BASE_L"
  allowed "R2 ($m): its twin, cd to that worktree on owt-side" "$R" "cd $OWT && git commit -m x" "$BASE_L"

  # ---- R2: in a workspace, every repo of the run is checked --------------------------------------------------------
  if [[ -n "$R2" ]]; then
    refused "R2 ($m): git -C <the other run repo on $BASE> commit" "$R" "git -C $R2 commit -m x" "$BASE_L"
    refused "R2 ($m): cd <the other run repo on $BASE> && git commit" "$R" "cd $R2 && git commit -m x" "$BASE_L"
    git -C "$R2" switch -qc ws-side
    allowed "R2 ($m): its twin, that repo on ws-side" "$R" "git -C $R2 commit -m x" "$BASE_L"
    allowed "R2 ($m): its twin, cd to that repo on ws-side" "$R" "cd $R2 && git commit -m x" "$BASE_L"
    git -C "$R2" switch -q "$BASE"
  fi

  # ---- R1: -n only inside quoted text that holds other text is a message, not an option ----------------------------
  for c in "git commit -m 'turn on $DN mode'" "git commit -m \"turn on $DN mode\"" "git commit -q -m 'turn on $DN mode'" \
    "git commit -m 'fix: pass $DN to head'" "git commit -m 'a' -m 'pass ${DN}q to it'"; do
    allowed "R1 ($m): $c" "$R" "$c" allow
  done
  for c in 'git commit -m x' 'git commit -q -m x' "git commit -m 'turn on mode'" 'git commit -m "turn on mode"' \
    'git commit -m enable' "git commit -m 'a' -m 'pass q to it'"; do
    allowed "R1 ($m): the twin $c" "$R" "$c" allow
  done
  # The options themselves, on shape S: each refused, with a twin without it.
  RF=( "git commit $DN -m x" "git commit -m x $DN" "git commit -q${DN#-}m x" "git commit -m 'turn on' $DN"
    "git commit -m \"turn on\" $DN" "git commit '$DN' -m x" "git commit -m x \"$DN\"" "git commit -m${DN#-}able"
    "git commit $NV -m x" "git commit ${NV:0:6} -m x" "git commit ${NV:0:8} -m x" "git -C $S commit $DN -m x" )
  RT=( 'git commit -m x' 'git commit -m x' 'git commit -qm x' "git commit -m 'turn on'"
    'git commit -m "turn on"' "git commit 'q' -m x" 'git commit -m x "q"' 'git commit -mable'
    'git commit -m x' 'git commit -m x' 'git commit -m x' "git -C $S commit -m x" )
  eq "fixture: every refused hook-skip form has a twin" "${#RT[@]}" "${#RF[@]}"
  for i in "${!RF[@]}"; do
    refused "R1 ($m): ${RF[$i]}" "$R" "${RF[$i]}" "$SKIP_L"
    allowed "R1 ($m): its twin ${RT[$i]}" "$R" "${RT[$i]}" "$SKIP_L"
  done
  RA=( 'git commit -m x --amend' 'git commit --am -m x' 'git commit --a -m x' "git commit -m '--amend'" )
  RAT=( 'git commit -m x --all' 'git commit --all -m x' 'git commit -a -m x' "git commit -m 'amend'" )
  eq "fixture: every refused amend form has a twin" "${#RAT[@]}" "${#RA[@]}"
  for i in "${!RA[@]}"; do
    refused "R1 ($m): ${RA[$i]}" "$R" "${RA[$i]}" "$AMEND_L"
    allowed "R1 ($m): its twin ${RAT[$i]}" "$R" "${RAT[$i]}" "$AMEND_L"
  done
  # Not shape S: read on the raw line as 0.6.1 (R3), so these stay refused.
  RF=( "bash -c 'git commit $DN -m x'" "bash -c \"git commit $DN -m x\"" "git commit -m 'turn on $DN mode"
    "git commit -m \"turn on $DN mode" "git commit -m \$'turn on $DN mode'" )
  RT=( "bash -c 'git commit -m x'" 'bash -c "git commit -m x"' "git commit -m 'turn on mode"
    'git commit -m "turn on mode' "git commit -m \$'turn on mode'" )
  eq "fixture: every raw-line form has a twin" "${#RT[@]}" "${#RF[@]}"
  for i in "${!RF[@]}"; do
    refused "R3 ($m): ${RF[$i]}" "$R" "${RF[$i]}" "$SKIP_L"
    allowed "R3 ($m): its twin ${RT[$i]}" "$R" "${RT[$i]}" "$SKIP_L"
  done

  # ---- R2: one of the run's repos' common dirs unreadable refuses ---------------------------------------------------
  git -C "$S" switch -q side
  if [[ -n "$R2" ]]; then git -C "$R2" switch -qc ws-unread; CW=$R2; else CW=$R; fi
  allowed "R2 ($m): git -C <scratch on side> commit, the run's common dir readable" "$CW" "git -C $S commit -m x" "$BASE_L"
  allowed "R2 ($m): cd <scratch on side> && git commit, the run's common dir readable" "$CW" "cd $S && git commit -m x" "$BASE_L"
  chmod 000 "$R/.git"
  if [[ -r "$R/.git" ]]; then
    printf '# SKIP R2 (%s): an unreadable common dir (this user can read a mode 000 directory)\n' "$m"
  else
    refused "R2 ($m): git -C <scratch on side> commit, the run's common dir unreadable" "$CW" "git -C $S commit -m x"
    refused "R2 ($m): cd <scratch on side> && git commit, the run's common dir unreadable" "$CW" "cd $S && git commit -m x"
  fi
  chmod 755 "$R/.git"
  [[ -z "$R2" ]] || git -C "$R2" switch -q "$BASE"
  git -C "$S" switch -q "$BASE"
  on_branch "$R" "$BASE"

  # ---- kit-info forbidden: lists cleanly, and keeps every label 0.6.1 lists -----------------------------------------
  out=$(cd "$P" && KIT_ADAPTER="$A" "$KI" forbidden 2>&1); rc=$?
  code "kit-info ($m): forbidden lists cleanly" 0
  hasnt "kit-info ($m): no BROKEN entry" '^BROKEN	'
  FB=$(cut -f1,2 <<<"$out")
  fixture_labels
  [[ -n "$FL" ]] && ok || bad "fixture ($m): 0.6.1's policy lists labels"
  while IFS= read -r l; do
    [[ -n "$l" ]] || continue
    if grep -qxF -- "$l" <<<"$FB"; then ok; else out=$FB; bad "kit-info ($m): still lists 0.6.1's entry '${l//	/ }'"; fi
  done <<<"$FL"
done

finish

#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines
# core-0-6-1 T2 (tasks.md T1; R6, R7, R8; design §3): the run guard's two misread commits (K-3), on both hooks.
# On scratch copies of both mocks (the web mock, one repo on main; the workspace mock, repos src/pkga and src/pkgb on
# main), each with a scratch run (preflight, init, dry run, overlay, approve) for a one-task spec. Both hooks are fed
# as tests/stub-claude.sh feeds the guard: JSON on stdin, from the command's cwd. The guard refuses with exit 2 and
# "a run never does this: <label>"; the gate answers {"behavior": "allow"} or "deny" with the same words.
# Every refused case has an allowed twin that differs only in the checked part (R8: both sides, both hooks).
# - R6, the base check only in the run's repos (same git common dir):
#   - refused: a commit in the run's checkout on its base; in a linked worktree of it on the base, inside the checkout
#     and outside it (git -C); in the workspace, git -C onto the other run repo on its base; and `git -C <checkout>`
#     after a `cd` into a scratch repo;
#   - allowed: `git -C <scratch> commit` and `cd <scratch> && git commit` where the scratch repo (under TMPDIR, outside
#     the run) is on a branch named like the base, from the checkout on its base and on the ship branch. The guard
#     passes it; the gate doesn't refuse it for the base and answers exactly as for the same scratch repo on another
#     branch (the gate's own allow list and checkout rules still apply to these forms).
#   - the run's own common dir unreadable (its .git at mode 000): refused, where the readable twin passes.
# - R7, the hook-skipping -n read outside quoted text:
#   - allowed (the gate approves them, as their twins without -n): -n only inside a single- or double-quoted message;
#   - refused: -n as an option before or after the message, bundled (-qnm), after a quoted message, inside bash -c
#     '...' or "...", and on a line the quote scanner can't parse (an unbalanced quote, a $'...' message).
# - kit-info forbidden lists cleanly, the hook-skipping entry's line is 0.6.0's byte for byte, and one note line says
#   the entry is read quote-aware (a line that starts with none of core, kit or BROKEN and holds no label field).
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
GUARD="$CORE/hooks/hawthorne-guard.sh" GATE="$CORE/hooks/hawthorne-gate.sh"
SLUG=misreads-demo BASE=main
BASE_L="changing the base branch ($BASE)" SKIP_L='skipping git hooks'
DN="-""n" NV="--no-""verify" HP="core\\.hooks""Path"
Q="'"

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
# place <mock>: a scratch checkout of that mock with an approved spec and an approved overlay; sets P, A, R, R2, SHIP.
# R is the repo the cases run in (the web repo itself, or the workspace's src/pkga); R2 the workspace's other repo.
place() {
  local m=$1 r s
  A="$CORE/tests/mocks/$m/kit/adapter.conf"
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" "$BASE"; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast'; approve_spec
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    R=$P R2=""
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" "$BASE"; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec
    R="$P/src/pkga" R2="$P/src/pkgb"
  fi
  for s in "preflight $SLUG" "init $SLUG --budget 1h --delegation-file $WORK/deleg.md" dry-run overlay approve; do
    # shellcheck disable=SC2086  # the step's words
    hw $s
    code "fixture ($m): hawthorne $s" 0
  done
  SHIP=$(jq -r '.specs[0].ship' "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json" 2>/dev/null)
  [[ -n "$SHIP" && "$SHIP" != null && "$SHIP" != "$BASE" ]] && ok || { out=$SHIP; bad "fixture ($m): the run names a ship branch"; }
}

# ---- The hooks, fed as tests/stub-claude.sh's guard() feeds the guard -----------------------------------------------
hook() {  # hook <hook> <cwd> <command>: its stdout and stderr in $out, its exit in $rc
  out=$(cd "$2" && jq -cn --arg c "$3" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | env KIT_ADAPTER="$A" "$1" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s: %s  (in %s)\n%s\nexit %s\n' "${1##*/}" "$3" "$2" "$out" "$rc"; fi
  return 0
}
refused() {  # refused <label> <cwd> <command> <guard's label> <gate's label, or "" for any deny>
  hook "$GUARD" "$2" "$3"
  code "$1 [guard]: refused, exit 2" 2
  [[ -z "$4" ]] || hasF "$1 [guard]: the reason" "a run never does this: $4"
  hook "$GATE" "$2" "$3"
  hasF "$1 [gate]: denied" '"behavior":"deny"'
  hasntF "$1 [gate]: not allowed" '"behavior":"allow"'
  [[ -z "$5" ]] || hasF "$1 [gate]: the reason" "never does this: $5"
}
allowed() {  # allowed <label> <cwd> <command> <gate: allow, or the label it must not give>
  hook "$GUARD" "$2" "$3"
  code "$1 [guard]: passes, exit 0" 0
  hasntF "$1 [guard]: no reason printed" "Blocked by the Hawthorne run guard"
  hook "$GATE" "$2" "$3"
  if [[ "$4" == allow ]]; then
    hasF "$1 [gate]: approved" '"behavior":"allow"'
  else
    hasntF "$1 [gate]: not refused as $4" "never does this: $4"
  fi
}
gate_as_twin() {  # gate_as_twin <label> <cwd> <command> <repo> <its twin's branch>: the gate answers as on the twin
  local a b
  hook "$GATE" "$2" "$3"; a=$out
  git -C "$4" switch -q "$5"; hook "$GATE" "$2" "$3"; b=$out; git -C "$4" switch -q "$BASE"
  eq "$1 [gate]: the same answer as with that repo on $5" "$a" "$b"
}

# The hook-skipping entry's line in kit-info forbidden, as 0.6.0 prints it (NV and HP are filled in below).
read -r -d '' WANT_ENTRY <<'EOF'
core	skipping git hooks	(^|[[:space:]])@NV@([[:space:];&|)"'`]|$)|@HP@|(^[[:space:]]*|[;&|(`{][[:space:]]*|(^|[[:space:]])(sudo|env|command|exec|eval|xargs|time|nohup|timeout[[:space:]]+[0-9a-z.]+|npx|bunx|pnpm[[:space:]]+(dlx|exec)|yarn[[:space:]]+dlx)[[:space:]]+["']?|(^|[[:space:]])-[a-z]*c[[:space:]]+["']?|(^|[[:space:]])[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)git([[:space:]]+(-[cC][[:space:]]+[^[:space:]]+|--[a-z-]+(=[^[:space:]]+)?))*[[:space:]]+commit([[:space:]]+[^;&|]*)?[[:space:]]-[a-zA-Z]*n[a-zA-Z]*([[:space:];&|)"'`]|$)
EOF
WANT_ENTRY=${WANT_ENTRY//@NV@/$NV}; WANT_ENTRY=${WANT_ENTRY//@HP@/$HP}

# =====================================================================================================================
# Each mock
# =====================================================================================================================
for m in web workspace; do
  place "$m"
  S="$WORK/$m-scratch"; new_git "$S" "$BASE"; git -C "$S" branch -q side
  OWT="$WORK/$m-outside-wt"

  # ---- R6: the run's checkout on its base is still refused ---------------------------------------------------------
  refused "R6 ($m): git commit in the run's checkout on $BASE" "$R" 'git commit -m x' "$BASE_L" "$BASE_L"

  # ---- R6: a scratch repo on a branch named like the base isn't the run's -------------------------------------------
  for rb in "$BASE" "$SHIP"; do
    [[ "$rb" == "$BASE" ]] || git -C "$R" switch -qc "$rb"
    L="$m, the checkout on $rb"
    allowed "R6 ($L): git -C <scratch on $BASE> commit" "$R" "git -C $S commit -m x" "$BASE_L"
    gate_as_twin "R6 ($L): git -C <scratch on $BASE> commit" "$R" "git -C $S commit -m x" "$S" side
    allowed "R6 ($L): cd <scratch on $BASE> && git commit" "$R" "cd $S && git commit -m x" "$BASE_L"
    gate_as_twin "R6 ($L): cd <scratch on $BASE> && git commit" "$R" "cd $S && git commit -m x" "$S" side
  done
  # Its refused twin: from the scratch repo back onto the run's checkout on its base.
  git -C "$R" switch -q "$BASE"
  refused "R6 ($m): cd <scratch> && git -C <checkout on $BASE> commit" "$R" "cd $S && git -C $R commit -m x" "$BASE_L" ""
  git -C "$R" switch -q "$SHIP"
  allowed "R6 ($m): its twin, the checkout on $SHIP" "$R" "cd $S && git -C $R commit -m x" "$BASE_L"

  # ---- R6: a linked worktree shares the common dir, so it's still checked ------------------------------------------
  git -C "$R" worktree add -q "$R/.claude/worktrees/bw" "$BASE"
  refused "R6 ($m): git commit in a linked worktree on $BASE" "$R/.claude/worktrees/bw" 'git commit -m x' "$BASE_L" "$BASE_L"
  git -C "$R/.claude/worktrees/bw" switch -qc wt-side
  allowed "R6 ($m): its twin, the linked worktree on wt-side" "$R/.claude/worktrees/bw" 'git commit -m x' allow
  git -C "$R" worktree add -q "$OWT" "$BASE"
  refused "R6 ($m): git -C <linked worktree outside the checkout, on $BASE> commit" "$R" "git -C $OWT commit -m x" "$BASE_L" "$BASE_L"
  git -C "$OWT" switch -qc owt-side
  allowed "R6 ($m): its twin, that worktree on owt-side" "$R" "git -C $OWT commit -m x" "$BASE_L"

  # ---- R6: in a workspace, every repo of the run is checked --------------------------------------------------------
  if [[ -n "$R2" ]]; then
    refused "R6 ($m): git -C <the other run repo on $BASE> commit" "$R" "git -C $R2 commit -m x" "$BASE_L" "$BASE_L"
    git -C "$R2" switch -qc ws-side
    allowed "R6 ($m): its twin, that repo on ws-side" "$R" "git -C $R2 commit -m x" "$BASE_L"
    git -C "$R2" switch -q "$BASE"
  fi

  # ---- R7: -n only inside quoted text is a message, not an option --------------------------------------------------
  for c in "git commit -m 'turn on $DN mode'" "git commit -m \"turn on $DN mode\"" "git commit -q -m 'turn on $DN mode'" \
    "git commit -m 'fix: pass $DN to head'"; do
    allowed "R7 ($m): $c" "$R" "$c" allow
  done
  for c in 'git commit -m x' 'git commit -q -m x' "git commit -m 'turn on mode'" 'git commit -m "turn on mode"'; do
    allowed "R7 ($m): the twin $c" "$R" "$c" allow
  done
  # -n as an option, and every form the scanner reads fail-closed; each with a twin without it.
  RF=( "git commit $DN -m x" "git commit -m x $DN" "git commit -q${DN#-}m x" "git commit -m 'turn on' $DN"
    "git commit -m \"turn on\" $DN" "bash -c 'git commit $DN -m x'" "bash -c \"git commit $DN -m x\""
    "git commit -m 'turn on $DN mode" "git commit -m \"turn on $DN mode" "git commit -m \$'turn on $DN mode'" )
  RT=( 'git commit -m x' 'git commit -m x' 'git commit -qm x' "git commit -m 'turn on'"
    'git commit -m "turn on"' "bash -c 'git commit -m x'" 'bash -c "git commit -m x"'
    "git commit -m 'turn on mode" 'git commit -m "turn on mode' "git commit -m \$'turn on mode'" )
  eq "fixture: every refused -n form has a twin" "${#RT[@]}" "${#RF[@]}"
  for i in "${!RF[@]}"; do
    refused "R7 ($m): ${RF[$i]}" "$R" "${RF[$i]}" "$SKIP_L" "$SKIP_L"
    allowed "R7 ($m): its twin ${RT[$i]}" "$R" "${RT[$i]}" "$SKIP_L"
  done
  # The unbalanced lines and the $'...' line are the ones the scanner can't parse: they fail closed on the raw line.
  [[ "${RF[7]}" == *"$Q"* && "${RF[9]}" == *"\$$Q"* ]] && ok || { out="${RF[7]} / ${RF[9]}"; bad "fixture: the unbalanced and \$' forms"; }

  # ---- R6: the run's own common dir unreadable refuses -------------------------------------------------------------
  git -C "$S" switch -q side
  if [[ -n "$R2" ]]; then git -C "$R2" switch -qc ws-unread; CW=$R2; else CW=$R; fi
  allowed "R6 ($m): git -C <scratch on side> commit, the run's common dir readable" "$CW" "git -C $S commit -m x" "$BASE_L"
  chmod 000 "$R/.git"
  if [[ -r "$R/.git" ]]; then
    printf '# SKIP R6 (%s): an unreadable common dir (this user can read a mode 000 directory)\n' "$m"
  else
    refused "R6 ($m): git -C <scratch on side> commit, the run's common dir unreadable" "$CW" "git -C $S commit -m x" "" ""
    refused "R6 ($m): cd <scratch on side> && git commit, the run's common dir unreadable" "$CW" "cd $S && git commit -m x" "" ""
  fi
  chmod 755 "$R/.git"
  [[ -z "$R2" ]] || git -C "$R2" switch -q "$BASE"
  git -C "$S" switch -q "$BASE"

  # ---- kit-info forbidden: the entry unchanged, and the note -------------------------------------------------------
  out=$(cd "$P" && KIT_ADAPTER="$A" "$KI" forbidden 2>&1); rc=$?
  code "kit-info ($m): forbidden lists cleanly" 0
  hasnt "kit-info ($m): no BROKEN entry" '^BROKEN	'
  FB=$out
  e=$(grep -c "^core	$SKIP_L	" <<<"$FB")
  eq "kit-info ($m): one hook-skipping entry" "$e" 1
  out=$(grep "^core	$SKIP_L	" <<<"$FB")
  eq "kit-info ($m): its label and ERE are 0.6.0's, byte for byte" "$out" "$WANT_ENTRY"
  note=$(grep -Ev '^(core|kit|BROKEN)	' <<<"$FB" | grep -Ei 'quot')
  [[ -n "$note" ]] && ok || { out=$FB; bad "kit-info ($m): a note line says the hook-skipping entry is read quote-aware"; }
  n=$(awk -F'\t' 'NF >= 3' <<<"$note" | wc -l)
  eq "kit-info ($m): the note holds no label field" "$n" 0
done

finish

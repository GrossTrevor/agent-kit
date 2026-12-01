#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines
# core-0-6-1 T2, review round 1 (design §3; R6, R7, R8): the run guard's findings 1 and 2, on both hooks and both mocks.
# On scratch copies of both mocks (web: one repo on main; workspace: src/pkga and src/pkgb on main), each with a scratch
# run (preflight, init, dry run, overlay, approve) for a one-task spec. The hooks are run as the run's overlay names
# them (its settings.json), fed JSON on stdin from the hook's cwd, with CLAUDE_PROJECT_DIR set to the run's checkout as
# Claude Code sets it for a session started there. The guard refuses with exit 2; the gate answers allow or deny.
# - Finding 1 (R6): the hook's cwd is a scratch repo nested INSIDE the run's checkout (<repo>/.agent/tmp/scratch, and in
#   the workspace also <root>/.agent/tmp/scratch), on a branch named like the base. From there:
#   - refused by both hooks, the checkout on its base: `git -C <checkout> commit -m x`, `cd <checkout> && git commit -m x`;
#   - their twins, the checkout on the ship branch: the guard passes, the gate doesn't refuse them for the base;
#   - the nested scratch repo's own commit, and a scratch repo outside the run (under TMPDIR) on main, from the nested
#     cwd and from the checkout: not refused for the base (T2's semantics: not one of the run's repos).
# - Finding 2 (a guard's cost stays bounded; a guard that times out lets the call through): a command line holding one
#   quoted argument of about 200k characters gets the guard's answer (refuse or allow) within 10 s, and the same size
#   of line holding the hook-skipping option outside quotes is refused, within the same 10 s.
# The hook-skipping option is built from pieces, so no command line of the test's author holds it. The long lines are
# built in-process and reach the hook through a file on stdin, never through a slow tool's argv.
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
SLUG=review-r1-demo BASE=main
BASE_L="changing the base branch ($BASE)" SKIP_L='skipping git hooks'
DN="-""n"
LIMIT=10 LONG=200000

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
# place <mock>: a scratch checkout of that mock with an approved spec and an approved overlay; sets P, A, R, SHIP and
# GUARD_CMD/GATE_CMD (the hook commands the overlay names). R is the repo the cases commit into (web: the repo itself;
# workspace: src/pkga).
place() {
  local m=$1 r s ov
  A="$CORE/tests/mocks/$m/kit/adapter.conf"
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" "$BASE"; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast'; approve_spec
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    R=$P
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" "$BASE"; printf '.agent/\n.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec
    R="$P/src/pkga"
  fi
  for s in "preflight $SLUG" "init $SLUG --budget 1h --delegation-file $WORK/deleg.md" dry-run overlay approve; do
    # shellcheck disable=SC2086  # the step's words
    hw $s
    code "fixture ($m): hawthorne $s" 0
  done
  SHIP=$(jq -r '.specs[0].ship' "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json" 2>/dev/null)
  [[ -n "$SHIP" && "$SHIP" != null && "$SHIP" != "$BASE" ]] && ok || { out=$SHIP; bad "fixture ($m): the run names a ship branch"; }
  ov="$P/.agent/hawthorne/settings.json"
  GUARD_CMD=$(jq -r '[.hooks.PreToolUse[]?.hooks[]?.command | select(test("hawthorne-guard"))][0] // empty' "$ov" 2>/dev/null)
  GATE_CMD=$(jq -r '[.hooks.PermissionRequest[]?.hooks[]?.command | select(test("hawthorne-gate"))][0] // empty' "$ov" 2>/dev/null)
  [[ "$GUARD_CMD" == *"/hooks/hawthorne-guard.sh"* ]] && ok || { out="overlay $ov: '$GUARD_CMD'"; bad "fixture ($m): the overlay names the run guard"; }
  [[ "$GATE_CMD" == *"/hooks/hawthorne-gate.sh"* ]] && ok || { out="overlay $ov: '$GATE_CMD'"; bad "fixture ($m): the overlay names the gate"; }
}

# ---- The hooks, run as the overlay names them, fed as Claude Code feeds them ----------------------------------------
hook() {  # hook <guard|gate> <cwd> <command>: its stdout and stderr in $out, its exit in $rc
  local hc=$GUARD_CMD
  [[ "$1" == gate ]] && hc=$GATE_CMD
  out=$(cd "$2" && jq -cn --arg c "$3" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$P" bash -c "$hc" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s: %s  (in %s)\n%s\nexit %s\n' "$1" "$3" "$2" "$out" "$rc"; fi
  return 0
}
refused() {  # refused <label> <cwd> <command> <guard's label>: exit 2 from the guard, a deny (any reason) from the gate
  hook guard "$2" "$3"
  code "$1 [guard]: refused, exit 2" 2
  hasF "$1 [guard]: the reason" "a run never does this: $4"
  hook gate "$2" "$3"
  hasF "$1 [gate]: denied" '"behavior":"deny"'
  hasntF "$1 [gate]: not allowed" '"behavior":"allow"'
}
not_base() {  # not_base <label> <cwd> <command>: the guard passes, and the gate doesn't refuse it for the base
  hook guard "$2" "$3"
  code "$1 [guard]: passes, exit 0" 0
  hasntF "$1 [guard]: no reason printed" "Blocked by the Hawthorne run guard"
  hook gate "$2" "$3"
  hasntF "$1 [gate]: not refused as $BASE_L" "never does this: $BASE_L"
}

# long_json <file> <cwd> <command>: the hook's input for <command>, written in-process (printf is a builtin, so no argv
# limit applies). <command> must hold no backslash, double quote or control character, so it needs no JSON escaping.
long_json() {
  printf '{"tool_name":"Bash","tool_input":{"command":"%s"},"cwd":"%s"}' "$3" "$2" > "$1"
}
timed_guard() {  # timed_guard <cwd> <input file>: the guard under a $LIMIT s timeout; $out, $rc, and $took (ms)
  local t0 t1
  t0=${EPOCHREALTIME/./}
  out=$(cd "$1" && env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$P" timeout -k 2 "$LIMIT" bash -c "$GUARD_CMD" < "$2" 2>&1); rc=$?
  t1=${EPOCHREALTIME/./}
  took=$(( (t1 - t0) / 1000 ))
  if (( SHOW )); then printf '\n$ guard: <%s-byte input>  (in %s)\n%s\nexit %s, %s ms\n' "$(wc -c < "$2")" "$1" "${out:0:300}" "$rc" "$took"; fi
  return 0
}
answered() {  # answered <label>: the guard answered (0 or 2) inside the limit, not by timing out
  [[ "$rc" == 0 || "$rc" == 2 ]] && ok || bad "$1: the guard answered, exit 0 or 2 (exit $rc; 124 or 137 is the $LIMIT s timeout)"
  (( took < LIMIT * 1000 )) && ok || { out="took $took ms"; bad "$1: within $LIMIT s"; }
}

printf -v PAD '%*s' "$LONG" ''
PAD=${PAD// /a}
eq "fixture: the long argument is $LONG characters" "${#PAD}" "$LONG"

# =====================================================================================================================
# Each mock
# =====================================================================================================================
for m in web workspace; do
  place "$m"
  SO="$WORK/$m-outside-scratch"; new_git "$SO" "$BASE"
  NS=( "$R/.agent/tmp/scratch" )
  [[ "$m" == workspace ]] && NS+=( "$P/.agent/tmp/scratch" )
  for S in "${NS[@]}"; do new_git "$S" "$BASE"; done

  # ---- Finding 1: the hook's cwd in a scratch repo nested inside the run's checkout -------------------------------
  for S in "${NS[@]}"; do
    L="$m, cwd ${S#"$WORK"/} on $BASE"
    eq "fixture ($L): the nested scratch repo is on $BASE" "$(git -C "$S" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
    eq "fixture ($L): the run's repo is on $BASE" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
    refused "R6 ($L): git -C <checkout on $BASE> commit" "$S" "git -C $R commit -m x" "$BASE_L"
    refused "R6 ($L): cd <checkout on $BASE> && git commit" "$S" "cd $R && git commit -m x" "$BASE_L"
    # Twins: the run's checkout on the ship branch.
    git -C "$R" switch -q "$SHIP" 2>/dev/null || git -C "$R" switch -qc "$SHIP"
    not_base "R6 ($L): its twin, git -C <checkout on the ship branch> commit" "$S" "git -C $R commit -m x"
    not_base "R6 ($L): its twin, cd <checkout on the ship branch> && git commit" "$S" "cd $R && git commit -m x"
    git -C "$R" switch -q "$BASE"
    # The nested scratch repo isn't one of the run's repos, and neither is a scratch repo outside the run (T2).
    not_base "R6 ($L): the nested scratch repo's own git commit" "$S" 'git commit -m x'
    not_base "R6 ($L): git -C <outside scratch on $BASE> commit" "$S" "git -C $SO commit -m x"
  done
  for rb in "$BASE" "$SHIP"; do
    [[ "$rb" == "$BASE" ]] || git -C "$R" switch -q "$SHIP"
    not_base "R6 ($m, the checkout on $rb): git -C <outside scratch on $BASE> commit, from the checkout" "$R" "git -C $SO commit -m x"
    not_base "R6 ($m, the checkout on $rb): cd <outside scratch on $BASE> && git commit, from the checkout" "$R" "cd $SO && git commit -m x"
  done
  git -C "$R" switch -q "$BASE"

  # ---- Finding 2: a long line gets an answer in bounded time, and still fails closed on the hook-skip option -------
  git -C "$R" switch -q "$SHIP"  # so the base check can't be what refuses the commit below
  long_json "$WORK/long-quoted.json" "$R" "echo '$PAD' && git rebase $BASE"
  timed_guard "$R" "$WORK/long-quoted.json"
  answered "guard ($m): one quoted argument of $LONG characters"
  long_json "$WORK/long-skip.json" "$R" "git commit $DN -m '$PAD'"
  timed_guard "$R" "$WORK/long-skip.json"
  code "guard ($m): a $LONG-character line with $SKIP_L outside quotes: refused, exit 2" 2
  hasF "guard ($m): a $LONG-character line with $SKIP_L outside quotes: blocked by the run guard" "Blocked by the Hawthorne run guard"
  (( took < LIMIT * 1000 )) && ok || { out="took $took ms"; bad "guard ($m): that refusal within $LIMIT s"; }
  git -C "$R" switch -q "$BASE"
done

finish

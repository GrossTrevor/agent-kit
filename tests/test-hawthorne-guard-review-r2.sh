#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines
# core-0-6-1 T2, review round 2 (design §3; R6, R7, R8): the run guard's round-2 findings, on both hooks and both mocks.
# The fixture is round 1's (tests/test-hawthorne-guard-review-r1.sh): scratch copies of both mocks (web: one repo on
# main; workspace: src/pkga and src/pkgb on main), each with a real scratch run (preflight, init, dry run, overlay,
# approve) for a one-task spec. The hooks run as the run's overlay names them, fed JSON on stdin from the hook's cwd,
# with CLAUDE_PROJECT_DIR set to the run's checkout unless a case says otherwise. The guard refuses with exit 2 and the
# run guard's prefix; the gate answers allow or deny.
# 1. (medium) A subagent's cwd is a task worktree on its task branch, the run's checkout on the base:
#    `cd <checkout> && git commit -m '<msg>'` is refused for message lengths 100, 4100 and 30000, and so is
#    `cd <checkout> && git commit -m x && true`. Twins, the checkout on the ship branch: not refused for the base.
# 2. (low) Many lines under the character cap: 16384 short lines (32767 chars), and 32765 empty lines between two
#    words (32767 chars), each get an answer (exit 0 or 2) from the guard and from the gate within 10 s; a heredoc of
#    4000 lines followed by a push is refused by the guard, and denied by the gate, within 10 s.
# 3. (low) The raw read past the scan bound: every hook-skip spelling the short line refuses is still refused with
#    the quoted message padded past 4096 and past 8192 characters.
# 4. (nit) CLAUDE_PROJECT_DIR naming another directory that holds its own .agent/hawthorne (a second scratch run),
#    with the cwd in the real run's checkout on the base: `git commit -m x` (and the -C and cd forms) is refused,
#    because the cwd isn't inside CLAUDE_PROJECT_DIR. Round 1's semantics stay: CLAUDE_PROJECT_DIR the real checkout
#    and the cwd a scratch repo nested in it, the nested repo's own commit is not refused for the base.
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
SLUG=review-r2-demo BASE=main
BASE_L="changing the base branch ($BASE)"
PREFIX="Blocked by the Hawthorne run guard"
DN="-""n" DNV="--no-""verify"
LIMIT=10 TMO=120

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
# sets P, A, R, SHIP and GUARD_CMD/GATE_CMD (the hook commands the overlay names). R is the repo the cases commit into
# (web: the repo itself; workspace: src/pkga).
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
    R=$P
  else
    P="$WORK/$d/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=%s\n' "$BASE" > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" "$BASE"; printf '.agent/\n.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec
    R="$P/src/pkga"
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

# ---- The hooks, run as the overlay names them, fed as Claude Code feeds them ----------------------------------------
# hook <guard|gate> <cwd> <command> [<CLAUDE_PROJECT_DIR>]: its stdout and stderr in $out, its exit in $rc, its time in
# $took (ms). The input is written to a file first (jq gets the command as one argument, well under the argv limit),
# and the hook runs under a $TMO s timeout (Claude Code's own is 600 s, after which the call goes through).
hook() {
  local hc=$GUARD_CMD pd=${4:-$P} t0 t1
  [[ "$1" == gate ]] && hc=$GATE_CMD
  jq -cn --arg c "$3" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' > "$WORK/in.json"
  t0=${EPOCHREALTIME/./}
  out=$(cd "$2" && env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$pd" timeout -k 2 "$TMO" bash -c "$hc" < "$WORK/in.json" 2>&1); rc=$?
  t1=${EPOCHREALTIME/./}
  took=$(( (t1 - t0) / 1000 ))
  if (( SHOW )); then printf '\n$ %s: %s  (%s chars, in %s, project dir %s)\n%s\nexit %s, %s ms\n' "$1" "${3:0:160}" "${#3}" "$2" "$pd" "${out:0:400}" "$rc" "$took"; fi
  return 0
}
refused() {  # refused <label> <cwd> <command> [<project dir>]: exit 2 and the prefix from the guard, a deny from the gate
  hook guard "$2" "$3" "${4:-}"
  code "$1 [guard]: refused, exit 2" 2
  hasF "$1 [guard]: the run guard's prefix" "$PREFIX"
  hook gate "$2" "$3" "${4:-}"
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
answered() {  # answered <label> <guard|gate>: that hook answered (exit 0 or 2) inside $LIMIT s, not by timing out
  [[ "$rc" == 0 || "$rc" == 2 ]] && ok || bad "$1 [$2]: answered, exit 0 or 2 (exit $rc; 124 or 137 is the timeout)"
  (( took < LIMIT * 1000 )) && ok || { out="took $took ms"; bad "$1 [$2]: within $LIMIT s"; }
}
pad() {  # pad <n>: $PADS set to n 'a' characters, in-process
  printf -v PADS '%*s' "$1" ''
  PADS=${PADS// /a}
}

# ---- The long commands of case 2, built in-process -------------------------------------------------------------------
printf -v SP '%*s' 16383 ''
C_SHORT="${SP// /x$'\n'}x"          # 16384 lines of "x"
printf -v SP '%*s' 32765 ''
C_EMPTY="x${SP// /$'\n'}x"          # "x", 32764 empty lines, "x": 32765 newlines
HD=""
for (( i = 0; i < 4000; i++ )); do printf -v HL '%s\n' "$i"; HD+=$HL; done
C_HEREDOC="cat > .agent/tmp/data.txt <<'EOF'"$'\n'"${HD}EOF"$'\n'"git push"
eq "fixture: 16384 short lines, 32767 characters" "${#C_SHORT}" 32767
eq "fixture: 32765 newlines between two words, 32767 characters" "${#C_EMPTY}" 32767
L_HD=${C_HEREDOC//[!$'\n']/}
eq "fixture: the heredoc command has 4003 lines" "$(( ${#L_HD} + 1 ))" 4003

# ---- The hook-skip spellings of case 3: <name>|<command with @PAD@ inside its quoted message> ---------------------
SPELL=(
  "plain|git commit $DN -m 'x@PAD@'"
  "joined|git commit ${DN}m 'x@PAD@'"
  "long option|git commit $DNV -m 'x@PAD@'"
  "option last|git commit -m 'x@PAD@' $DN"
  "watch|watch -n 1 'git commit $DN -m x@PAD@'"
  "watch, option last|watch -n 1 'git commit -m x@PAD@ $DN'"
  "bash -c|bash -c 'git commit $DN -m x@PAD@'"
  "bash -c, double quotes|bash -c \"git commit $DN -m x@PAD@\""
  "sh -c|sh -c 'git commit $DN -m x@PAD@'"
  "env|env git commit $DN -m 'x@PAD@'"
  "git -C|git -C . commit $DN -m 'x@PAD@'"
  "eval|eval 'git commit $DN -m x@PAD@'"
  "script -qc|script -qc 'git commit $DN -m x@PAD@'"
  "parallel|parallel ::: 'git commit $DN -m x@PAD@'"
  "tmux new|tmux new 'git commit $DN -m x@PAD@'"
  "echo into sh|echo 'git commit $DN -m x@PAD@' | sh"
  "ssh|ssh h 'git commit $DN -m x@PAD@'"
)

# =====================================================================================================================
# Each mock
# =====================================================================================================================
for m in web workspace; do
  # A second scratch run, for case 4: its checkout holds its own .agent/hawthorne.
  place "$m" "$m-other"
  P2=$P
  place "$m" "$m"
  [[ -d "$P2/.agent/hawthorne" && "$P2" != "$P" ]] && ok || { out="$P2"; bad "fixture ($m): the second run holds .agent/hawthorne"; }
  eq "fixture ($m): the run's repo is on $BASE" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"

  # ---- Case 1 (medium): cd <checkout> && git commit, from a task worktree ------------------------------------------
  TW="$R/.claude/worktrees/t1"
  git -C "$R" worktree add -q -b task/T1 "$TW" >/dev/null 2>&1
  eq "fixture ($m): the task worktree is on task/T1" "$(git -C "$TW" symbolic-ref --short HEAD 2>/dev/null)" task/T1
  for len in 100 4100 30000; do
    pad "$len"
    refused "case 1 ($m, cwd a task worktree, checkout on $BASE): cd <checkout> && git commit, a $len-char message" \
      "$TW" "cd $R && git commit -m '$PADS'"
  done
  refused "case 1 ($m, cwd a task worktree, checkout on $BASE): cd <checkout> && git commit -m x && true" \
    "$TW" "cd $R && git commit -m x && true"
  git -C "$R" switch -q "$SHIP" 2>/dev/null || git -C "$R" switch -qc "$SHIP"
  eq "fixture ($m): the run's repo is on the ship branch" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$SHIP"
  pad 100
  passes "case 1 twin ($m, checkout on the ship branch): cd <checkout> && git commit, a 100-char message" \
    "$TW" "cd $R && git commit -m '$PADS'"
  for len in 4100 30000; do
    pad "$len"
    not_base "case 1 twin ($m, checkout on the ship branch): cd <checkout> && git commit, a $len-char message" \
      "$TW" "cd $R && git commit -m '$PADS'"
  done
  not_base "case 1 twin ($m, checkout on the ship branch): cd <checkout> && git commit -m x && true" \
    "$TW" "cd $R && git commit -m x && true"

  # ---- Case 2 (low): many lines under the cap get an answer in bounded time ----------------------------------------
  # The checkout stays on the ship branch, so the base check can't be what answers.
  TMO=$LIMIT
  for v in C_SHORT C_EMPTY; do
    for h in guard gate; do
      hook "$h" "$R" "${!v}"
      answered "case 2 ($m): $v, many lines under the cap" "$h"
    done
  done
  hook guard "$R" "$C_HEREDOC"
  answered "case 2 ($m): a 4000-line heredoc, then git push" guard
  code "case 2 ($m): a 4000-line heredoc, then git push [guard]: refused, exit 2" 2
  hasF "case 2 ($m): a 4000-line heredoc, then git push [guard]: the run guard's prefix" "$PREFIX"
  hook gate "$R" "$C_HEREDOC"
  answered "case 2 ($m): a 4000-line heredoc, then git push" gate
  hasF "case 2 ($m): a 4000-line heredoc, then git push [gate]: denied" '"behavior":"deny"'
  TMO=120

  # ---- Case 3 (low): the hook-skip option, short and padded past 4096 and 8192 characters ---------------------------
  for e in "${SPELL[@]}"; do
    name=${e%%|*} tpl=${e#*|}
    for len in 1 4200 8300; do
      pad "$len"
      c=${tpl//@PAD@/$PADS}
      refused "case 3 ($m): $name, ${#c} chars" "$R" "$c"
    done
  done
  git -C "$R" switch -q "$BASE"

  # ---- Case 4 (nit): CLAUDE_PROJECT_DIR names another run; the cwd is in this run's checkout, on the base ----------
  eq "fixture ($m): the run's repo is back on $BASE" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
  refused "case 4 ($m, project dir another run, cwd the checkout on $BASE): git commit -m x" "$R" 'git commit -m x' "$P2"
  refused "case 4 ($m, project dir another run, cwd the checkout on $BASE): git -C <checkout> commit -m x" "$R" "git -C $R commit -m x" "$P2"
  refused "case 4 ($m, project dir another run, cwd the checkout on $BASE): cd <checkout> && git commit -m x" "$R" "cd $R && git commit -m x" "$P2"
  # Round 1's semantics: the project dir the real checkout, the cwd a scratch repo nested in it, its own commit.
  S="$R/.agent/tmp/scratch"; new_git "$S" "$BASE"
  passes "case 4 ($m, project dir the run, cwd a nested scratch repo on $BASE): its own git commit -m x" "$S" 'git commit -m x' "$P"
  refused "case 4 ($m, project dir the run, cwd a nested scratch repo): cd <checkout on $BASE> && git commit -m x" "$S" "cd $R && git commit -m x" "$P"
done

finish

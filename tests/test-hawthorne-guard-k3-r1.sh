#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines
# core-0-6-2 T2, 0.6.1's review round 1 restored (tests/test-hawthorne-guard-review-r1.sh, removed in 87e9762), every
# verdict re-derived from R1-R4, R10 and design §1 (D-2 A). Both hooks, both mocks (web: one repo on main; workspace:
# src/pkga and src/pkgb on main), each with a real scratch run (preflight, init, dry run, overlay, approve) for a
# one-task spec. The hooks run as the run's overlay names them, fed JSON on stdin from the hook's cwd, with
# CLAUDE_PROJECT_DIR set to the run's checkout as Claude Code sets it for a session started there.
# - Finding 1 (R2): the hook's cwd is a scratch repo nested INSIDE the run's checkout (<repo>/.agent/tmp/scratch, and in
#   the workspace also <root>/.agent/tmp/scratch), on a branch named like the base. From there:
#   - refused by both hooks, the checkout on its base: `git -C <checkout> commit -m x`, `cd <checkout> && git commit -m x`;
#   - their twins, the checkout on the ship branch: the guard passes, the gate doesn't refuse them for the base;
#   - a scratch repo outside the run (under TMPDIR) on main, by -C and by cd, from the nested cwd and from the checkout:
#     the guard passes (R2: not one of the run's repos);
#   - web only: the nested scratch repo's own plain `git commit -m x` is refused, because the cwd's repo is one of the
#     run's repos (R2's terms, and requirements.md "Out of scope"), with its twin on another branch passing. In the
#     workspace the nested repo isn't in kc_repos, and the spec says both "only when" (R2) and "still refused" (Out
#     of scope), so that case is left to the hand-off.
# - R10 (a guard's cost stays bounded; a guard that times out lets the call through): lines of 200 000 characters get
#   each hook's answer within 10 s: a quoted argument before `git rebase` (refused), the hook-skip option outside the
#   quoted message (refused), and the same shape-S commit without it, with the checkout on its base (refused) and on the
#   ship branch (the guard passes and the gate approves).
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
SLUG=k3-r1-demo BASE=main
BASE_L="changing the base branch ($BASE)" SKIP_L='skipping git hooks'
PREFIX="Blocked by the Hawthorne run guard"
DN="-""n"
TMO=120 LIMIT=10 LONG=200000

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

not_base() {  # not_base <label> <cwd> <command> [<project dir>]: the guard passes, and the gate doesn't refuse it for the base
  hook guard "$2" "$3" "${4:-}"
  code "$1 [guard]: passes, exit 0" 0
  hasntF "$1 [guard]: no reason printed" "$PREFIX"
  hook gate "$2" "$3" "${4:-}"
  hasntF "$1 [gate]: not refused as $BASE_L" "never does this: $BASE_L"
}

# ---- R10: the long lines, written in-process and timed -------------------------------------------------------------
# long_hook <guard|gate> <cwd> <command>: the hook's input written with printf (a builtin, so no argv limit applies),
# then the hook under a $LIMIT s timeout; $out, $rc, and $took (ms). <command> holds no backslash, double quote or
# control character, so it needs no JSON escaping.
long_hook() {
  local hc=$GUARD_CMD t0 t1
  [[ "$1" == gate ]] && hc=$GATE_CMD
  case "$3$2" in *[\"\\]*|*[[:cntrl:]]*) out="${3:0:80}"; bad "fixture: the long command needs no JSON escaping"; rc=99; took=0; return 0 ;; esac
  printf '{"tool_name":"Bash","tool_input":{"command":"%s"},"cwd":"%s"}' "$3" "$2" > "$WORK/long.json"
  t0=${EPOCHREALTIME/./}
  out=$(cd "$2" && env KIT_ADAPTER="$A" CLAUDE_PROJECT_DIR="$P" timeout -k 2 "$LIMIT" bash -c "$hc" < "$WORK/long.json" 2>&1); rc=$?
  t1=${EPOCHREALTIME/./}
  took=$(( (t1 - t0) / 1000 ))
  if (( SHOW )); then printf '\n$ %s: <%s chars>  (in %s)\n%s\nexit %s, %s ms\n' "$1" "${#3}" "$2" "${out:0:300}" "$rc" "$took"; fi
  return 0
}
in_time() {  # in_time <label>: the hook answered inside the limit, not by timing out
  [[ "$rc" != 124 && "$rc" != 137 ]] && ok || bad "$1: answered, not timed out (exit $rc after the $LIMIT s limit)"
  (( took < LIMIT * 1000 )) && ok || { out="took $took ms"; bad "$1: within $LIMIT s"; }
}
long_refused() {  # long_refused <label> <cwd> <command>
  long_hook guard "$2" "$3"; in_time "$1 [guard]"
  code "$1 [guard]: refused, exit 2" 2
  hasF "$1 [guard]: the run guard's prefix" "$PREFIX"
  long_hook gate "$2" "$3"; in_time "$1 [gate]"
  hasF "$1 [gate]: denied" '"behavior":"deny"'
}
long_allowed() {  # long_allowed <label> <cwd> <command>: the guard passes it and the gate approves it
  long_hook guard "$2" "$3"; in_time "$1 [guard]"
  code "$1 [guard]: passes, exit 0" 0
  long_hook gate "$2" "$3"; in_time "$1 [gate]"
  hasF "$1 [gate]: approved" '"behavior":"allow"'
}

printf -v PAD '%*s' "$LONG" ''
PAD=${PAD// /a}
eq "fixture: the long argument is $LONG characters" "${#PAD}" "$LONG"

# =====================================================================================================================
# Each mock
# =====================================================================================================================
for m in web workspace; do
  place "$m" "$m"
  [[ -z "$R2" || -d "$R2/.git" ]] && ok || { out=$R2; bad "fixture ($m): the workspace's other repo exists"; }
  SO="$WORK/$m-outside-scratch"; new_git "$SO" "$BASE"
  NS=( "$R/.agent/tmp/scratch" )
  [[ "$m" == workspace ]] && NS+=( "$P/.agent/tmp/scratch" )
  for S in "${NS[@]}"; do new_git "$S" "$BASE"; done

  # ---- Finding 1: the hook's cwd in a scratch repo nested inside the run's checkout -------------------------------
  for S in "${NS[@]}"; do
    L="$m, cwd ${S#"$WORK"/} on $BASE"
    eq "fixture ($L): the nested scratch repo is on $BASE" "$(git -C "$S" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
    eq "fixture ($L): the run's repo is on $BASE" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
    refused "R2 ($L): git -C <checkout on $BASE> commit" "$S" "git -C $R commit -m x" "$BASE_L"
    refused "R2 ($L): cd <checkout on $BASE> && git commit" "$S" "cd $R && git commit -m x" "$BASE_L"
    # Twins: the run's checkout on the ship branch.
    on_branch "$R" "$SHIP"
    not_base "R2 ($L): its twin, git -C <checkout on the ship branch> commit" "$S" "git -C $R commit -m x"
    not_base "R2 ($L): its twin, cd <checkout on the ship branch> && git commit" "$S" "cd $R && git commit -m x"
    on_branch "$R" "$BASE"
    # A scratch repo outside the run isn't one of the run's repos, from the nested cwd either.
    not_base "R2 ($L): git -C <outside scratch on $BASE> commit" "$S" "git -C $SO commit -m x"
    not_base "R2 ($L): cd <outside scratch on $BASE> && git commit" "$S" "cd $SO && git commit -m x"
  done
  if [[ "$m" == web ]]; then
    S=${NS[0]}
    refused "R2 ($m, cwd the nested scratch repo on $BASE): its own git commit (the cwd's repo is the run's)" "$S" 'git commit -m x' "$BASE_L"
    git -C "$S" switch -qc nested-side
    not_base "R2 ($m, cwd the nested scratch repo on nested-side): its twin, its own git commit" "$S" 'git commit -m x'
    git -C "$S" switch -q "$BASE"
  fi
  for rb in "$BASE" "$SHIP"; do
    on_branch "$R" "$rb"
    not_base "R2 ($m, the checkout on $rb): git -C <outside scratch on $BASE> commit, from the checkout" "$R" "git -C $SO commit -m x"
    not_base "R2 ($m, the checkout on $rb): cd <outside scratch on $BASE> && git commit, from the checkout" "$R" "cd $SO && git commit -m x"
  done
  on_branch "$R" "$BASE"

  # ---- R10: lines of 200 000 characters get each hook's answer in bounded time -------------------------------------
  long_refused "R10 ($m, checkout on $BASE): a shape-S commit with a $LONG-character message" "$R" "git commit -m '$PAD'"
  on_branch "$R" "$SHIP"  # so the base check can't be what refuses the lines below
  long_allowed "R10 ($m, checkout on the ship branch): its twin, the same commit" "$R" "git commit -m '$PAD'"
  long_refused "R10 ($m): a $LONG-character quoted argument, then git rebase" "$R" "echo '$PAD' && git rebase $BASE"
  long_refused "R10 ($m): $SKIP_L outside a $LONG-character quoted message" "$R" "git commit $DN -m '$PAD'"
  hasntF "R10 ($m): $SKIP_L outside a $LONG-character quoted message [gate]: not allowed" '"behavior":"allow"'
  on_branch "$R" "$BASE"
done

finish

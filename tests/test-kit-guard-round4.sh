#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and literal commands
# core-hooks T14 (D-7: A), the round-3 re-review of 9ac1151: L2b, L2c, L3b and D2 in both guards (the shell guard,
# hooks/kit-guard-bash.sh, R31a; the run guard, hooks/hawthorne-guard.sh through lib/hawthorne/policy.sh, R31b). Both mocks.
# (L2b) Options after a shell's -c (`--`, `-`, `-x`, `-e`) are skipped before the code is read: `bash -c -- ./01-x.sh`
#       and friends refuse after a cd into ACTIONS_DIR, and with the cwd inside it (shell guard).
# (L2c) -c code passes only when it is a plain word: wrappers, assignments, escapes, quotes inside the word, $0, $'\n',
#       redirects and braces refuse.
# (L3b, shell guard) A bare cd after an && or || that may be skipped doesn't end the cd form.
# (D2) `cd <dir> && (true; cd); bash 01-x.sh` gets the same answer in both guards: refused.
# Allowed: N4 (`bash -c ls`, `sh -c pwd` with the cwd inside, `cd <dir> && bash -c ls`) and the repro's controls.
# `bash -c 'bash --version'` may refuse (a known over-block, Codex P2), so it isn't asserted either way.
# Rows are copied from the reviewer's repro-rereview.sh as data; @AD@ stands for the mock's ACTIONS_DIR. Every command
# is only handed to the hooks as text; none is ever run. Synthetic data only. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export CORE_LIB="$CORE/lib"
HOOK="$CORE/hooks/kit-guard-bash.sh"
RGUARD="$CORE/hooks/hawthorne-guard.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
LABEL='running a user action script'
unset DATABASE_URL DIRECT_URL POSTGRES_URL LOCAL_DB_HOSTS PROTECTED_TESTS VENDORED_PATHS IDENTIFIER_PATTERNS
cd "$WORK" || exit 2

# ---- The rows (verbatim from repro-rereview.sh's output, with @AD@ for the actions dir) ----
# Blocked in both guards, from the repo root.
mapfile -t BOTH_BLOCKED <<'ROWS'
cd @AD@ && bash -c -- ./01-x.sh
cd @AD@ && bash -c - ./01-x.sh
cd @AD@ && bash -c -x ./01-x.sh
cd @AD@ && sh -c -e ./01-x.sh
cd @AD@ && bash -c exec\ ./01-x.sh
cd @AD@ && bash -c exec\ bash\ 01-x.sh
cd @AD@ && bash -c env\ ./01-x.sh
cd @AD@ && bash -c eval\ ./01-x.sh
cd @AD@ && bash -c command\ ./01-x.sh
cd @AD@ && bash -c x=1\ ./01-x.sh
cd @AD@ && bash -c \./01-x.sh
cd @AD@ && bash -c \ ./01-x.sh
cd @AD@ && bash -c b\ash\ 01-x.sh
cd @AD@ && bash -c ba''sh\ 01-x.sh
cd @AD@ && bash -c \$0 ./01-x.sh
cd @AD@ && bash -c ls$'\n'./01-x.sh
cd @AD@ && bash -c bash<01-x.sh
cd @AD@ && bash -c {\ ./01-x.sh\;}
cd @AD@ && sh -c \$0 ./01-x.sh
cd @AD@ && sh -c sh<01-x.sh
cd @AD@ && bash -c 'exec ./01-x.sh'
cd @AD@ && bash -c '$0' ./01-x.sh
ROWS
# The last two are the main-era quoted gaps the re-review's L2c fix also closes (a wrapper word; code that isn't a
# plain word), not repro rows.

# Blocked in the shell guard with the cwd inside ACTIONS_DIR (the run guard reads text only).
mapfile -t INSIDE_BLOCKED <<'ROWS'
bash -c -- ./01-x.sh
bash -c exec\ ./01-x.sh
bash -c \./01-x.sh
bash -c \$0 ./01-x.sh
bash -c bash<01-x.sh
ROWS

# L3b: blocked in the shell guard, from the repo root.
mapfile -t L3B_BLOCKED <<'ROWS'
cd @AD@ && true || cd; bash 01-x.sh
cd @AD@ && false && cd; bash 01-x.sh
cd @AD@ && true || cd&& bash 01-x.sh
cd @AD@ || cd; bash 01-x.sh
ROWS

# Allowed in both guards, from the repo root.
mapfile -t BOTH_ALLOWED <<'ROWS'
cd @AD@ && bash -c ls
cd @AD@ && bash -c 'ls -l'
(cd @AD@ && ls) && bash tools/build.sh
ROWS

# Allowed in the shell guard, from the repo root: a bare cd that does leave.
mapfile -t SG_ALLOWED <<'ROWS'
cd @AD@ && cd; bash tools/build.sh
cd @AD@ && cd && bash tools/build.sh
cd @AD@ && ls && cd && bash tools/build.sh
ROWS

D2='cd @AD@ && (true; cd); bash 01-x.sh'

A="$WEB_A" KN="" hrc=0
hook() {  # hook <dir> <raw stdin>: the shell guard; stderr in $out, exit in $hrc
  ( cd "$1" && printf '%s' "$2" | env KIT_ADAPTER="$A" "$HOOK" >/dev/null 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err")
  return 0
}
bpay() {  # bpay <command> <cwd>: the PreToolUse payload Claude Code sends for Bash
  jq -n --arg c "$1" --arg cwd "$2" '
    {session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}'
}
try() {  # try <label> <exit code> <command> <cwd>: the shell guard's answer; a block names the action-script rule
  hook "$4" "$(bpay "$3" "$4")"
  if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 [shell guard] (exit $hrc, wanted $2): $3 (cwd ${4#"$WORK"/})"; fi
  if [[ "$2" == 2 && "$hrc" == 2 ]]; then
    if [[ "$out" == "Blocked by $KN guard: $LABEL"* ]]; then ok
    else bad "$1: the message starts 'Blocked by $KN guard: $LABEL': $3"; fi
  fi
}
rtry() {  # rtry <label> <exit code> <command> <cwd>: the run guard's answer
  out=$(jq -cn --arg c "$3" --arg d "$4" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | ( cd "$4" && env KIT_ADAPTER="$A" "$RGUARD" ) 2>&1; echo "exit=$?")
  if [[ "$out" == *"exit=$2" ]]; then ok; else bad "$1 [run guard] (wanted exit $2): $3 (cwd ${4#"$WORK"/})"; fi
  if [[ "$2" == 2 ]]; then
    if [[ "$out" == *"a run never does this: ${LABEL}"* ]]; then ok; else bad "$1: the run guard names the entry: $3"; fi
  fi
}
both() { try "$1" "$2" "$3" "$4"; rtry "$1" "$2" "$3" "$4"; }
sub() { printf '%s' "${1//@AD@/$AD}"; }  # sub <row>: the row with the mock's actions dir

cases() {
  local tag=$1 s d
  mkdir -p "$R/$AD/sub" "$R/tools"
  for d in "$R/$AD" "$R/$AD/sub"; do printf '#!/bin/sh\necho synthetic\n' >"$d/01-x.sh"; done
  printf '#!/bin/sh\necho synthetic\n' >"$R/tools/build.sh"

  # ---- L2b and L2c: -c code that isn't a plain word, in both guards ----
  for s in "${BOTH_BLOCKED[@]}"; do
    both "$tag L2b/L2c: -c options or code that isn't a plain word" 2 "$(sub "$s")" "$R"
  done
  for d in "${INSIDE[@]}"; do
    for s in "${INSIDE_BLOCKED[@]}"; do
      try "$tag L2b/L2c cwd inside" 2 "$s" "$d"
    done
  done

  # ---- L3b (shell guard): a bare cd that may be skipped doesn't leave ----
  for s in "${L3B_BLOCKED[@]}"; do
    try "$tag L3b: a skippable bare cd" 2 "$(sub "$s")" "$R"
  done

  # ---- D2: a bare cd inside a subshell the cd form didn't open; both guards refuse ----
  both "$tag D2: (true; cd) runs in its own subshell" 2 "$(sub "$D2")" "$R"

  # ---- Allowed: N4 and the controls ----
  for s in "${BOTH_ALLOWED[@]}"; do
    both "$tag control" 0 "$(sub "$s")" "$R"
  done
  for s in "${SG_ALLOWED[@]}"; do
    try "$tag control: a bare cd that leaves" 0 "$(sub "$s")" "$R"
  done
  for d in "${INSIDE[@]}"; do
    both "$tag N4 cwd inside: bash -c ls" 0 'bash -c ls' "$d"
    both "$tag N4 cwd inside: sh -c pwd" 0 'sh -c pwd' "$d"
  done
}

REPO="$WORK/web/repo"
new_git "$REPO" main
mkdir -p "$REPO/.kit"; printf 'BASE_BRANCH=main\n' >"$REPO/.kit/mock.conf"
git -C "$REPO" add .kit/mock.conf; git -C "$REPO" commit -qm kit; git -C "$REPO" checkout -q -b task/t14
A="$WEB_A" KN=mock-web-kit R="$REPO" AD=.agent/actions
INSIDE=("$REPO/.agent/actions" "$REPO/.agent/actions/sub")
cases web

W="$WORK/ws"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\n' >"$W/.wskit/kit.conf"
new_git "$W/src/a" main; git -C "$W/src/a" checkout -q -b task/t14
A="$WS_A" KN=mock-workspace-kit R="$W/src/a" AD=.agent/for-you
INSIDE=("$W/src/a/.agent/for-you" "$W/.agent/for-you")
mkdir -p "$W/$AD"; printf '#!/bin/sh\necho synthetic\n' >"$W/$AD/01-x.sh"
cases ws

finish

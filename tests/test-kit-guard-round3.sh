#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and literal commands
# core-hooks T13, round-3 review: L1-L3 and D1 in both guards (the shell guard, hooks/kit-guard-bash.sh, R31a; the run
# guard, hooks/hawthorne-guard.sh, R31b). Both mocks.
# (L1; cwd-inside rows in the shell guard alone, the run guard reads text only) A lone `-` is an option (bash and sh read it as `--`): `bash - 01-x.sh`, `sh - 01-x.sh` refuse after a cd into
#      ACTIONS_DIR, and with the cwd inside it.
# (L2) After a shell's -c the word is code, and code that runs a script refuses: `bash -c ./01-x.sh`, `bash -xc ./01-x.sh`,
#      `sh -c ./sub/01-x.sh`, `bash -c bash\ 01-x.sh`, `bash -c .\ 01-x.sh`, `bash -c source\ 01-x.sh`; with the cwd inside
#      too. `bash -c ls` and `sh -c pwd` still pass.
# (L3) A bare cd counts as leaving only before ; && || a newline ) or the end: `cd <dir> && cd& bash 01-x.sh` and
#      `cd <dir> && true|cd; bash 01-x.sh` refuse (shell guard).
# (D1) `cd ..foo` (a subdirectory named ..foo) and `cd ...` stay inside, so the script after them refuses, in both guards.
# Controls: the G3 forms and `cd <dir> && ls` stay allowed. Every command is only handed to the hooks as text; none is
# ever run. Synthetic data only. Needs no git history of this repo.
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

A="$WEB_A" KN="" hrc=0 sout=""
hook() {  # hook <dir> <raw stdin>: the shell guard; stderr in $out, stdout in $sout, exit in $hrc
  ( cd "$1" && printf '%s' "$2" | env KIT_ADAPTER="$A" "$HOOK" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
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

cases() {
  local tag=$1 s d
  mkdir -p "$R/$AD/sub" "$R/tools"
  for d in "$R/$AD" "$R/$AD/sub"; do printf '#!/bin/sh\necho synthetic\n' >"$d/01-x.sh"; done
  printf '#!/bin/sh\necho synthetic\n' >"$R/tools/build.sh"

  # ---- L1: a lone - is an option ----
  for s in "cd $AD && bash - 01-x.sh" "cd $AD && sh - 01-x.sh"; do
    both "$tag L1: a lone '-' is an option" 2 "$s" "$R"
  done
  for d in "${INSIDE[@]}"; do
    try "$tag L1 cwd inside: bash -" 2 'bash - 01-x.sh' "$d"
    try "$tag L1 cwd inside: sh -" 2 'sh - 01-x.sh' "$d"
  done

  # ---- L2: -c code that runs a script ----
  for s in "cd $AD && bash -c ./01-x.sh" \
           "cd $AD && bash -xc ./01-x.sh" \
           "cd $AD && sh -c ./sub/01-x.sh" \
           "cd $AD && bash -c bash\\ 01-x.sh" \
           "cd $AD && bash -c .\\ 01-x.sh" \
           "cd $AD && bash -c source\\ 01-x.sh"; do
    both "$tag L2: -c code that runs a script" 2 "$s" "$R"
  done
  for d in "${INSIDE[@]}"; do
    try "$tag L2 cwd inside: bash -c ./01-x.sh" 2 'bash -c ./01-x.sh' "$d"
  done
  both "$tag L2 control: cd, then bash -c ls" 0 "cd $AD && bash -c ls" "$R"
  for d in "${INSIDE[@]}"; do
    both "$tag L2 control cwd inside: bash -c ls" 0 'bash -c ls' "$d"
    both "$tag L2 control cwd inside: sh -c pwd" 0 'sh -c pwd' "$d"
  done

  # ---- L3 (shell guard): a bare cd right before a single & or after a single | doesn't leave ----
  try "$tag L3: cd& in the background" 2 "cd $AD && cd& bash 01-x.sh" "$R"
  try "$tag L3: cd in a pipeline" 2 "cd $AD && true|cd; bash 01-x.sh" "$R"
  try "$tag L3 control: a bare cd before ; leaves" 0 "cd $AD && cd; bash tools/build.sh" "$R"
  try "$tag L3 control: a bare cd before && leaves" 0 "cd $AD && cd && bash tools/build.sh" "$R"

  # ---- D1: ..foo and ... are names inside, not .. ----
  both "$tag D1: cd ..foo stays inside" 2 "cd $AD && cd ..foo && bash 01-x.sh" "$R"
  both "$tag D1: cd ... stays inside" 2 "cd $AD && cd ... && bash 01-x.sh" "$R"
  both "$tag D1 control: cd .. leaves" 0 "cd $AD && cd .. && bash tools/build.sh" "$R"

  # ---- Controls ----
  both "$tag control G3: the cd's own subshell has ended" 0 "(cd $AD && ls) && bash tools/build.sh" "$R"
  both "$tag control G3: a later cd ../.. leaves" 0 "cd $AD && ls && cd ../.. && bash tools/build.sh" "$R"
  both "$tag control: the cd form with a read only" 0 "cd $AD && ls" "$R"
  both "$tag control: a script run by name still refuses" 2 "cd $AD && bash 01-x.sh" "$R"
}

REPO="$WORK/web/repo"
new_git "$REPO" main
mkdir -p "$REPO/.kit"; printf 'BASE_BRANCH=main\n' >"$REPO/.kit/mock.conf"
git -C "$REPO" add .kit/mock.conf; git -C "$REPO" commit -qm kit; git -C "$REPO" checkout -q -b task/t13
A="$WEB_A" KN=mock-web-kit R="$REPO" AD=.agent/actions
INSIDE=("$REPO/.agent/actions" "$REPO/.agent/actions/sub")
cases web

W="$WORK/ws"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\n' >"$W/.wskit/kit.conf"
new_git "$W/src/a" main; git -C "$W/src/a" checkout -q -b task/t13
A="$WS_A" KN=mock-workspace-kit R="$W/src/a" AD=.agent/for-you
INSIDE=("$W/src/a/.agent/for-you" "$W/.agent/for-you")
mkdir -p "$W/$AD"; printf '#!/bin/sh\necho synthetic\n' >"$W/$AD/01-x.sh"
cases ws

finish

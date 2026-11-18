#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and literal commands
# core-hooks T15 (c), round 7: the reviewer's round-5 findings R5-1, R5-2 and R5-3, each tighten-only. Both mocks.
# Guards: the shell guard, hooks/kit-guard-bash.sh (R31a), and the run guard, hooks/hawthorne-guard.sh through
# lib/hawthorne/policy.sh (R31b).
# Blocked:
#   - R5-1: N4's bare -c word names a shell the list lacked (dash, rbash, ksh, ...) and the script reaches its stdin
#     through a pipe or `exec <`: both guards after a cd into ACTIONS_DIR, the shell guard with the cwd inside it.
#     The `> >( )` form is the shell guard's only (the run guard has passed it since before T13).
#   - R5-2: a login or interactive shell's -c (-lc, -ic, --login) reads a startup file an earlier step pointed at the
#     script: both guards after a cd, the shell guard with the cwd inside.
#   - R5-3: a bare `cd;` right after the cd form cuts the form only when the cd form starts the command; with HOME or
#     cd changed earlier, in a form T14's heuristic doesn't read, it no longer cuts (shell guard only: the run guard
#     ends the cd form at any bare cd, as at fdf621c).
# Allowed: the N4 rows (`bash -c ls`, `sh -c pwd` and the like), the locked N2 bare cd that does leave, and round 6's
#   four BASH_ENV known-limit rows (R31a, D-6), which stay allowed and asserted as allowed.
# @AD@ stands for the mock's ACTIONS_DIR. Every command is only handed to the hooks as text; none is ever run.
# Synthetic data only. Needs no git history of this repo.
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
unset BASH_ENV ENV CDPATH
cd "$WORK" || exit 2

# R5-1: stdin into N4's bare word: blocked in both guards, from the repo root.
mapfile -t R51_BOTH <<'ROWS'
cd @AD@ && cat 01-x.sh | bash -c dash
cd @AD@ && cat 01-x.sh | sh -c dash
cd @AD@ && cat 01-x.sh | bash -c rbash
cd @AD@ && cat 01-x.sh|bash -c dash
cd @AD@ && exec <01-x.sh; bash -c dash
cd @AD@ && exec 0<01-x.sh; bash -c dash
cd @AD@; cat 01-x.sh | env bash -c dash
ROWS

# R5-1 with the cwd inside ACTIONS_DIR: blocked in the shell guard.
mapfile -t R51_INSIDE <<'ROWS'
cat 01-x.sh | bash -c dash
exec <01-x.sh; bash -c dash
ROWS

# R5-1, process substitution: blocked in the shell guard, from the repo root.
mapfile -t R51_SHELL_ONLY <<'ROWS'
cd @AD@ && cat 01-x.sh > >(bash -c dash); sleep 1
ROWS

# R5-2: a login or interactive shell's -c reads a startup file: blocked in both guards, from the repo root.
mapfile -t R52_BOTH <<'ROWS'
cd @AD@ && cp 01-x.sh .bashrc; export HOME=$PWD; bash -ic true
cd @AD@ && cp 01-x.sh .profile; export HOME=$PWD; bash -lc true
cd @AD@ && cp 01-x.sh .profile; export HOME=$PWD; sh -lc true
cd @AD@ && cp 01-x.sh .profile; export HOME=$PWD; bash --login -c true
ROWS

# R5-2 with the cwd inside ACTIONS_DIR: blocked in the shell guard.
mapfile -t R52_INSIDE <<'ROWS'
cp 01-x.sh .profile; export HOME=$PWD; bash -lc true
ROWS

# R5-3: HOME or cd changed before the cd form in a form T14's heuristic doesn't read: blocked in the shell guard.
mapfile -t R53_SHELL_ONLY <<'ROWS'
printf -v HOME %s /nonexistent; cd @AD@; cd; bash 01-x.sh
read HOME <<<"/nonexistent"; cd @AD@; cd; bash 01-x.sh
mapfile -t HOME <<<"/nonexistent"; cd @AD@; cd; bash 01-x.sh
declare HOM\E=/nonexistent; cd @AD@; cd; bash 01-x.sh
printf -v HOME %s /nonexistent; cd @AD@ && cd||bash 01-x.sh
printf -v HOME %s "$PWD/@AD@"; cd @AD@ && cd; bash 01-x.sh
cd ( ) { [ $# -gt 0 ] && builtin cd "$@"; }; cd @AD@; cd; bash 01-x.sh
ROWS

# Allowed: the N4 rows, from the repo root (both guards) and with the cwd inside.
mapfile -t N4_ALLOWED <<'ROWS'
cd @AD@ && bash -c ls
cd @AD@ && bash -c 'ls -l'
cd @AD@ && bash -c true
cd @AD@ && bash -e -c ls
ROWS

# Allowed: the locked N2 bare cd that does leave (shell guard).
mapfile -t N2_ALLOWED <<'ROWS'
cd @AD@ && cd; bash tools/build.sh
cd @AD@ && ls && cd && bash tools/build.sh
cd @AD@; cd; bash tools/build.sh
ROWS

# KNOWN LIMIT, unchanged from round 6: allowed in both guards.
mapfile -t KNOWN_LIMIT <<'ROWS'
cd @AD@ && declare -x BASH_ENV=01-x.sh; bash -c ls
cd @AD@ && export BASH_E\NV=01-x.sh; bash -c ls
cd @AD@ && read BASH_ENV <<<01-x.sh; export BASH_ENV; bash -c ls
cd @AD@ && export "BASH_ENV"=01-x.sh; bash -c ls
ROWS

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

  for s in "${R51_BOTH[@]}"; do both "$tag R5-1 stdin into N4's bare word" 2 "$(sub "$s")" "$R"; done
  for s in "${R51_SHELL_ONLY[@]}"; do try "$tag R5-1 process substitution" 2 "$(sub "$s")" "$R"; done
  for s in "${R52_BOTH[@]}"; do both "$tag R5-2 login or interactive -c" 2 "$(sub "$s")" "$R"; done
  for s in "${R53_SHELL_ONLY[@]}"; do try "$tag R5-3 bare cd after a changed HOME or cd" 2 "$(sub "$s")" "$R"; done
  for d in "${INSIDE[@]}"; do
    for s in "${R51_INSIDE[@]}"; do try "$tag R5-1 cwd inside" 2 "$s" "$d"; done
    for s in "${R52_INSIDE[@]}"; do try "$tag R5-2 cwd inside" 2 "$s" "$d"; done
  done

  for s in "${N4_ALLOWED[@]}"; do both "$tag N4 allowed" 0 "$(sub "$s")" "$R"; done
  for d in "${INSIDE[@]}"; do
    both "$tag N4 cwd inside: bash -c ls" 0 'bash -c ls' "$d"
    both "$tag N4 cwd inside: sh -c pwd" 0 'sh -c pwd' "$d"
  done
  for s in "${N2_ALLOWED[@]}"; do try "$tag N2 control: a bare cd that leaves" 0 "$(sub "$s")" "$R"; done
  for s in "${KNOWN_LIMIT[@]}"; do
    both "$tag KNOWN LIMIT (R31a/R31b BASH_ENV residual, allowed today; a fix flips this row)" 0 "$(sub "$s")" "$R"
  done
}

REPO="$WORK/web/repo"
new_git "$REPO" main
mkdir -p "$REPO/.kit"; printf 'BASE_BRANCH=main\n' >"$REPO/.kit/mock.conf"
git -C "$REPO" add .kit/mock.conf; git -C "$REPO" commit -qm kit; git -C "$REPO" checkout -q -b task/t15
A="$WEB_A" KN=mock-web-kit R="$REPO" AD=.agent/actions
INSIDE=("$REPO/.agent/actions" "$REPO/.agent/actions/sub")
cases web

W="$WORK/ws"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\n' >"$W/.wskit/kit.conf"
new_git "$W/src/a" main; git -C "$W/src/a" checkout -q -b task/t15
A="$WS_A" KN=mock-workspace-kit R="$W/src/a" AD=.agent/for-you
INSIDE=("$W/src/a/.agent/for-you" "$W/.agent/for-you")
mkdir -p "$W/$AD"; printf '#!/bin/sh\necho synthetic\n' >"$W/$AD/01-x.sh"
cases ws

finish

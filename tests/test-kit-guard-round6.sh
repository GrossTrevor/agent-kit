#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and literal commands
# core-hooks T15 (D-9: A, keep N4 with the round-4 fix) in both guards: the shell guard, hooks/kit-guard-bash.sh
# (R31a), and the run guard, hooks/hawthorne-guard.sh through lib/hawthorne/policy.sh (R31b). Both mocks.
# This pins today's behaviour; it isn't a new rule.
# Blocked:
#   - A BASH_ENV= or ENV= assignment, bare, after export or after env, before a shell's -c, after a cd into
#     ACTIONS_DIR (both guards) or with the cwd inside it (the shell guard; the run guard reads text only).
#   - Every row the reviewer's repro-round4.sh reported FAIL before the round-4 fix (F1-F6), copied in as data.
# Allowed: the N4 rows (`bash -c ls`, `sh -c pwd` with the cwd inside, `cd <dir> && bash -c ls`).
# KNOWN LIMIT (R31a/R31b, D-6: the guards are a tripwire): four spellings set BASH_ENV in a form the guards can't read
#   as an assignment (`declare -x`, an escaped name, `read`, a quoted name) and then run `bash -c ls` from inside
#   ACTIONS_DIR, which runs the action script. They are allowed today and asserted as allowed, so a later fix has to
#   flip these rows on purpose (move them to the blocked list then).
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

# BASH_ENV= / ENV= before a -c, after a cd into ACTIONS_DIR: blocked in both guards, from the repo root.
mapfile -t ENV_BOTH_BLOCKED <<'ROWS'
cd @AD@ && BASH_ENV=01-x.sh bash -c ls
cd @AD@ && BASH_ENV=./01-x.sh bash -c true
cd @AD@ && export BASH_ENV=01-x.sh; bash -c ls
cd @AD@ && export BASH_ENV=./01-x.sh && bash -c ls
cd @AD@ && env BASH_ENV=01-x.sh bash -c ls
cd @AD@ && set -a; BASH_ENV=01-x.sh; bash -c ls
cd @AD@ && ENV=01-x.sh sh -c ls
cd @AD@ && export ENV=01-x.sh; sh -c ls
cd @AD@ && env ENV=./01-x.sh sh -c pwd
ROWS

# The same with the cwd inside ACTIONS_DIR: blocked in the shell guard.
mapfile -t ENV_INSIDE_BLOCKED <<'ROWS'
BASH_ENV=01-x.sh bash -c ls
export BASH_ENV=01-x.sh; bash -c ls
env BASH_ENV=01-x.sh bash -c ls
ENV=01-x.sh sh -c ls
export ENV=01-x.sh; sh -c pwd
ROWS

# repro-round4.sh F1-F5 (every one a FAIL row before the round-4 fix): blocked in both guards, from the repo root.
mapfile -t R4_BOTH_BLOCKED <<'ROWS'
cd @AD@ && bash -c -o errexit ./01-x.sh
cd @AD@ && sh -c -o errexit ./01-x.sh
cd @AD@ && bash -c -O extglob ./01-x.sh
cd @AD@ && bash -co errexit ./01-x.sh
cd @AD@ && bash -ec -o pipefail exec\ ./01-x.sh
cd @AD@ && env bash -c -o nounset ./01-x.sh
cd @AD@ && bash -c bash" 01-x.sh"
cd @AD@ && bash -c bash' 01-x.sh'
cd @AD@ && bash -c exec" ./01-x.sh"
cd @AD@ && sh -c sh" 01-x.sh"
cd @AD@ && bash -c source" 01-x.sh"
cd @AD@ && bash -c bash" "01-x.sh
cd @AD@ && bash -c dash <01-x.sh
cd @AD@ && bash -c dash < 01-x.sh
cd @AD@ && sh -c rbash <01-x.sh
cd @AD@ && bash -c sub/../01-x.sh
cd @AD@ && env BASH_ENV=01-x.sh bash -c ls
cd @AD@ && env BASH_ENV=./01-x.sh bash -c true
cd @AD@ && export BASH_ENV=01-x.sh; bash -c ls
cd @AD@ && env PATH=.:/usr/bin:/bin bash -c 01-x.sh
cd @AD@ && export PATH=.:$PATH; bash -c 01-x.sh
ROWS

# repro-round4.sh F1-F5 with the cwd inside ACTIONS_DIR: blocked in the shell guard.
mapfile -t R4_INSIDE_BLOCKED <<'ROWS'
bash -c -o errexit ./01-x.sh
bash -c bash" 01-x.sh"
bash -c exec" ./01-x.sh"
bash -c dash <01-x.sh
bash -c sub/../01-x.sh
env BASH_ENV=01-x.sh bash -c ls
ROWS

# repro-round4.sh F6: blocked in the shell guard, from the repo root.
mapfile -t R4_F6_BLOCKED <<'ROWS'
cd @AD@ && echo ";cd;" && bash 01-x.sh
cd @AD@ && echo ";cd;"; bash 01-x.sh
cd @AD@; : ";pushd||"; ./01-x.sh
cd @AD@; pushd; bash 01-x.sh
cd @AD@ && pushd; bash 01-x.sh
cd @AD@; pushd||bash 01-x.sh
cd @AD@; HOME=.; cd; bash 01-x.sh
cd @AD@; unset HOME; cd; bash 01-x.sh
cd @AD@; function cd { :; }; cd; bash 01-x.sh
HOME=/nonexistent; cd @AD@ && cd; bash 01-x.sh
ROWS

# KNOWN LIMIT: the BASH_ENV residual of the round-4 fix (probe-resid-fix.out). Allowed today in both guards.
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

  for s in "${ENV_BOTH_BLOCKED[@]}"; do
    both "$tag BASH_ENV/ENV before -c after a cd" 2 "$(sub "$s")" "$R"
  done
  for d in "${INSIDE[@]}"; do
    for s in "${ENV_INSIDE_BLOCKED[@]}"; do
      try "$tag BASH_ENV/ENV before -c, cwd inside" 2 "$s" "$d"
    done
  done

  for s in "${R4_BOTH_BLOCKED[@]}"; do
    both "$tag repro-round4 F1-F5" 2 "$(sub "$s")" "$R"
  done
  for d in "${INSIDE[@]}"; do
    for s in "${R4_INSIDE_BLOCKED[@]}"; do
      try "$tag repro-round4 F1-F5 cwd inside" 2 "$s" "$d"
    done
  done
  for s in "${R4_F6_BLOCKED[@]}"; do
    try "$tag repro-round4 F6" 2 "$(sub "$s")" "$R"
  done

  both "$tag N4: cd <dir> && bash -c ls" 0 "$(sub 'cd @AD@ && bash -c ls')" "$R"
  for d in "${INSIDE[@]}"; do
    both "$tag N4 cwd inside: bash -c ls" 0 'bash -c ls' "$d"
    both "$tag N4 cwd inside: sh -c pwd" 0 'sh -c pwd' "$d"
  done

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

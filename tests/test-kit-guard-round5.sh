#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and literal commands
# core-hooks round 4 of the wrap-up review (findings F1-F6) in both guards (the shell guard, hooks/kit-guard-bash.sh,
# R31a; the run guard, hooks/hawthorne-guard.sh through lib/hawthorne/policy.sh, R31b). Both mocks.
# (F1) An option that takes an argument after -c (`bash -c -o errexit ./01-x.sh`): unquoted -c code passes only as one
#      bare word that ends the command.
# (F2) A plain word, then a quote whose text starts with a blank (`bash -c bash" 01-x.sh"`).
# (F3) A plain word naming a shell the list lacks, stdin redirected (`bash -c dash <01-x.sh`).
# (F4) A plain word with a / (`bash -c sub/../01-x.sh`).
# (F5) A BASH_ENV= or ENV= assignment (with or without export) refuses; env PATH=.:... and export PATH=.:... too, since
#      the word after them can't be told from a script.
# (F6, shell guard only) A bare cd or pushd with no blank after it doesn't leave ACTIONS_DIR: `cd <dir> && echo ";cd;"
#      && bash 01-x.sh`, a bare pushd, or a cd after HOME=, unset or a function named cd.
# Allowed: N4 (`bash -c ls`, `bash -c 'ls -l'`, with the cwd inside too) and the N2 bare cd that does leave.
# The BASH_ENV residual rows from the review aren't asserted either way.
# Rows are copied from the reviewer's repro-round4.sh as data; @AD@ stands for the mock's ACTIONS_DIR. Every command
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

# Blocked in both guards, from the repo root (F1-F5).
mapfile -t BOTH_BLOCKED <<'ROWS'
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

# Blocked in the shell guard with the cwd inside ACTIONS_DIR (the run guard reads text only).
mapfile -t INSIDE_BLOCKED <<'ROWS'
bash -c -o errexit ./01-x.sh
bash -c bash" 01-x.sh"
bash -c exec" ./01-x.sh"
bash -c dash <01-x.sh
bash -c sub/../01-x.sh
env BASH_ENV=01-x.sh bash -c ls
ROWS

# F6: blocked in the shell guard only, from the repo root.
mapfile -t F6_BLOCKED <<'ROWS'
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

# Allowed in both guards, from the repo root.
mapfile -t BOTH_ALLOWED <<'ROWS'
cd @AD@ && bash -c ls
cd @AD@ && bash -c 'ls -l'
ROWS

# Allowed in the shell guard, from the repo root: a bare cd that does leave.
mapfile -t SG_ALLOWED <<'ROWS'
cd @AD@ && cd; bash tools/build.sh
cd @AD@ && ls && cd && bash tools/build.sh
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

  for s in "${BOTH_BLOCKED[@]}"; do
    both "$tag F1-F5: -c code or an assignment that runs the script" 2 "$(sub "$s")" "$R"
  done
  for d in "${INSIDE[@]}"; do
    for s in "${INSIDE_BLOCKED[@]}"; do
      try "$tag F1-F5 cwd inside" 2 "$s" "$d"
    done
  done
  for s in "${F6_BLOCKED[@]}"; do
    try "$tag F6: a bare cd or pushd that doesn't leave" 2 "$(sub "$s")" "$R"
  done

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

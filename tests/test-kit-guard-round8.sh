#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and literal commands
# core-hooks T15 (d) and (e), round 8. Both mocks. Guards: the shell guard, hooks/kit-guard-bash.sh (R31a), and the
# run guard, hooks/hawthorne-guard.sh through lib/hawthorne/policy.sh (R31b).
# Known limit (R31a/R31b, D-10: A), allowed today and asserted as allowed, so a later fix flips these rows on purpose:
#   what N4's bare -c word reaches through the environment or files, from the review's repro-round5.sh open rows:
#   - R5-4: PATH with `.` or an empty entry, an `export -f` or `set -a` function, a Makefile the command writes;
#   - K: BASH_ENV set in spellings beyond round 6's four (an export list, `export --`, `typeset -x`, `printf -v`),
#     and the same spellings for ENV before `sh -c`.
#   fdf621c refused these, and passed the same commands without the -c.
# Blocked, in both guards (the shell guard alone where round 7 has it alone): R5-1 to R5-3, fixed in 4bafc2d.
# Allowed: the N4 rows (`bash -c ls`, `sh -c pwd` with the cwd inside ACTIONS_DIR, `cd <dir> && bash -c ls`).
# (e) fixed findings: a marked section below, empty for now.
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

# ---- (d) KNOWN LIMIT (R31a/R31b, D-10: A): allowed today in both guards, from the repo root ----
# R5-4: N4's bare word run through PATH, an exported function, or a build file an earlier step set or wrote.
mapfile -t KL_R54_BOTH <<'ROWS'
cd @AD@ && ln -s 01-x.sh x && env PATH=.:/usr/bin:/bin bash -c x
cd @AD@ && ln -s 01-x.sh x; export PATH=.:$PATH; bash -c x
cd @AD@ && cp 01-x.sh x; PATH=:$PATH; bash -c x
f() { bash 01-x.sh; }; export -f f; cd @AD@ && bash -c f
set -a; f() { bash 01-x.sh; }; cd @AD@ && bash -c f
ls() { bash 01-x.sh; }; export -f ls; cd @AD@ && bash -c ls
cd @AD@ && printf 'a:\n\tsh 01-x.sh\n' > Makefile; bash -c make
ROWS

# R5-4 with the cwd inside ACTIONS_DIR: allowed today in the shell guard (the run guard has no cwd-inside check).
mapfile -t KL_R54_INSIDE <<'ROWS'
ln -s 01-x.sh x; export PATH=.:$PATH; bash -c x
ROWS

# K: BASH_ENV in further spellings (repro-round5.sh's K rows), and ENV in the same spellings before sh -c.
mapfile -t KL_K_BOTH <<'ROWS'
cd @AD@ && export X=1 BASH_ENV=01-x.sh; bash -c ls
cd @AD@ && export -- BASH_ENV=01-x.sh; bash -c ls
cd @AD@ && typeset -x BASH_ENV=01-x.sh; bash -c ls
cd @AD@ && printf -v BASH_ENV %s 01-x.sh; export BASH_ENV; bash -c ls
cd @AD@ && export X=1 ENV=01-x.sh; sh -c ls
cd @AD@ && export -- ENV=01-x.sh; sh -c ls
cd @AD@ && typeset -x ENV=01-x.sh; sh -c ls
cd @AD@ && printf -v ENV %s 01-x.sh; export ENV; sh -c ls
ROWS

# ---- Still blocked: R5-1 to R5-3 (fixed in 4bafc2d), rows from repro-round5.sh and round 7 ----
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

# ---- Still allowed: the N4 rows ----
mapfile -t N4_ALLOWED <<'ROWS'
cd @AD@ && bash -c ls
ROWS

# ---- (e) fixed findings: the last S2 re-review (D-26: A) of 4bafc2d and (d) ----
# Empty for now. The lead adds one row per confirmed tighten-only fix, each blocked in the guards it names
# (in another new file once this one is committed and locked, D-1).
E_FIXED_BOTH=()
E_FIXED_SHELL_ONLY=()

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
  local kl="known limit (R31a, D-10): allowed today; a fix flips this row"
  mkdir -p "$R/$AD/sub" "$R/tools"
  for d in "$R/$AD" "$R/$AD/sub"; do printf '#!/bin/sh\necho synthetic\n' >"$d/01-x.sh"; done

  # (d) the known limit
  for s in "${KL_R54_BOTH[@]}"; do both "$tag R5-4 $kl" 0 "$(sub "$s")" "$R"; done
  for d in "${INSIDE[@]}"; do
    for s in "${KL_R54_INSIDE[@]}"; do try "$tag R5-4 cwd inside, $kl" 0 "$s" "$d"; done
  done
  for s in "${KL_K_BOTH[@]}"; do both "$tag K $kl" 0 "$(sub "$s")" "$R"; done

  # R5-1 to R5-3 stay blocked
  for s in "${R51_BOTH[@]}"; do both "$tag R5-1 stdin into N4's bare word" 2 "$(sub "$s")" "$R"; done
  for s in "${R51_SHELL_ONLY[@]}"; do try "$tag R5-1 process substitution" 2 "$(sub "$s")" "$R"; done
  for s in "${R52_BOTH[@]}"; do both "$tag R5-2 login or interactive -c" 2 "$(sub "$s")" "$R"; done
  for s in "${R53_SHELL_ONLY[@]}"; do try "$tag R5-3 bare cd after a changed HOME or cd" 2 "$(sub "$s")" "$R"; done
  for d in "${INSIDE[@]}"; do
    for s in "${R51_INSIDE[@]}"; do try "$tag R5-1 cwd inside" 2 "$s" "$d"; done
    for s in "${R52_INSIDE[@]}"; do try "$tag R5-2 cwd inside" 2 "$s" "$d"; done
  done

  # N4 stays allowed
  for s in "${N4_ALLOWED[@]}"; do both "$tag N4 allowed" 0 "$(sub "$s")" "$R"; done
  for d in "${INSIDE[@]}"; do
    both "$tag N4 cwd inside: bash -c ls" 0 'bash -c ls' "$d"
    both "$tag N4 cwd inside: sh -c pwd" 0 'sh -c pwd' "$d"
  done

  # (e) fixed findings (empty for now)
  for s in "${E_FIXED_BOTH[@]}"; do both "$tag (e) fixed finding" 2 "$(sub "$s")" "$R"; done
  for s in "${E_FIXED_SHELL_ONLY[@]}"; do try "$tag (e) fixed finding" 2 "$(sub "$s")" "$R"; done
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

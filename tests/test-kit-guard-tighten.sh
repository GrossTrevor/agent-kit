#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and literal commands
# core-hooks T12 (core-workflow D-19): the shell guard (hooks/kit-guard-bash.sh) tightened past web-kit parity, and the
# run guard's action-script entry (hooks/hawthorne-guard.sh, kit-info forbidden) taking the cd form. Both mock kits.
# (a) R31a, R31b: a file under ACTIONS_DIR run after `cd` into the directory in the same command (relative, absolute,
#     quoted, with a trailing slash); a script named relative to the payload's cwd when that cwd is inside ACTIONS_DIR
#     (the repo's, the workspace root's, a subdirectory of it, and outside any repo); and a script's bare path behind
#     env, exec, nohup or timeout <n>. No allow-commands line exempts any of these. Reading stays allowed: cat, less, ls
#     from inside, `cd <dir> && ls`, `cd <dir> && cat <file>`, a wrapper in front of a read, and a commit message that
#     names the cd form. Controls: the parent directory, a sibling with a longer name and the other mock's directory
#     aren't ACTIONS_DIR. The run guard and the entry kit-info forbidden lists refuse the cd forms (the run guard has no
#     cwd form, R31b) and allow the reads and the commit message.
# (b) R3a, R27: every database URL on every line is checked: a non-local one refuses wherever it sits among local ones
#     (same line, separate lines, either order, in the middle). Two or three local ones pass, and so does the non-local
#     form when an allow-commands line exempts it. The message names the non-local host.
# (c) R3a, R29: `cp <template> <env file>` exempts only its own two operands, so a real env file read elsewhere in the
#     same command refuses. The parity answers hold: `cp .env.example .env` and `[ -f .env ] || cp .env.example .env`
#     pass, `cp .env .env.backup` refuses.
# Every command lives in this file (written with the file tools, R46) and is only handed to the hooks as text; none is
# ever run. Synthetic data only: hosts on example.invalid, URLs with a user and no password, scripts that echo a word.
# Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
HOOK="$CORE/hooks/kit-guard-bash.sh"
RGUARD="$CORE/hooks/hawthorne-guard.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
LABEL='running a user action script'
# The guard reads these from the environment (DATABASE_URL) or lets them win in cfg_get: keep the caller's out of it.
unset DATABASE_URL DIRECT_URL POSTGRES_URL LOCAL_DB_HOSTS
cd "$WORK" || exit 2

# ---- Driving the hooks (the harness of test-kit-guard-bash.sh and test-kit-actions-forbidden.sh) --------------------
A="$WEB_A" PCWD="$WORK" hrc=0 sout="" KN=""
hook() {  # hook <dir> <raw stdin>: the shell guard; stderr in $out, stdout in $sout, exit in $hrc
  ( cd "$1" && printf '%s' "$2" | env KIT_ADAPTER="$A" "$HOOK" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ hook <<< %s\nexit %s\n%s\n%s\n' "$2" "$hrc" "$out" "$sout"; fi
  return 0
}
bpay() {  # bpay <command> <cwd>: the PreToolUse payload Claude Code sends for Bash
  jq -n --arg c "$1" --arg cwd "$2" '
    {session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}'
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else out="$out${sout:+$'\n'stdout: $sout}"; bad "$1 (exit $hrc, wanted $2)"; fi; }
try() {  # try <label> <exit code> <command> [cwd]: the shell guard's answer; a block starts 'Blocked by <kit> guard: '
  local d=${4:-$PCWD}
  hook "$d" "$(bpay "$3" "$d")"; hcode "$1: $3 (cwd ${d#"$WORK"/})" "$2"
  if [[ "$2" == 2 && "$hrc" == 2 ]]; then
    if [[ "$out" == "Blocked by $KN guard: "* ]]; then ok; else bad "$1: the message starts 'Blocked by $KN guard: ': $3"; fi
  fi
}
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasi() { if grep -qiF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text, any case: $2)"; fi; }
nothas() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not name: $2)"; else ok; fi; }

rguard() {  # rguard <command> <cwd>: the run guard on a Bash payload; its stderr and exit=<code> in $out
  out=$(jq -cn --arg c "$1" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | ( cd "$2" && env KIT_ADAPTER="$A" "$RGUARD" ) 2>&1; echo "exit=$?")
  if (( SHOW )); then printf '\n$ run guard <<< %s\n%s\n' "$1" "$out"; fi
  return 0
}
rtry() {  # rtry <label> <exit code> <command> <cwd>
  rguard "$3" "$4"
  if [[ "$out" == *"exit=$2" ]]; then ok; else bad "$1 (run guard, wanted exit $2): $3"; fi
  if [[ "$2" == 2 ]]; then hasf "$1: the run guard names the entry: $3" "a run never does this: ${LABEL}"
  else nothas "$1: the run guard doesn't name the entry: $3" "$LABEL"; fi
}
ENTRIES=""
listed() {  # listed <command>: does the entry kit-info forbidden lists under LABEL match some line of <command>?
  local l ere line
  while IFS= read -r l; do
    [[ "$l" == *"	${LABEL}	"* ]] || continue
    ere=${l#*	"${LABEL}"	}
    while IFS= read -r line || [[ -n "$line" ]]; do [[ "$line" =~ $ere ]] && return 0; done <<<"$1"
  done <<<"$ENTRIES"
  return 1
}
ftry() {  # ftry <label> <1 listed | 0 not> <command>
  local got=0
  listed "$3" && got=1
  if [[ "$got" == "$2" ]]; then ok
  elif [[ "$2" == 1 ]]; then out="$3"; bad "$1: kit-info forbidden's entry matches: $3"
  else out="$3"; bad "$1: kit-info forbidden's entry must not match: $3"; fi
}

# ==== The cases both mocks share =====================================================================================
# cases <tag>: needs A, KN, R (a kit-enabled repo on a task branch), CR (where config and policy files live: the repo,
# or the workspace root), C (the config dir under it), AD (this mock's ACTIONS_DIR), OAD (the other mock's), and
# INSIDE (dirs inside this mock's ACTIONS_DIR to use as the payload's cwd).
cases() {
  local tag=$1 al="$CR/$C/allow-commands" s d
  PCWD=$R
  mkdir -p "$R/$AD/sub" "$R/$OAD" "$R/${AD}-old" "$CR/$C" "$WORK/nowhere/$AD"
  for d in "$R/$AD" "$R/$AD/sub" "$R/$OAD" "$R/${AD}-old" "$R/${AD%/*}" "$WORK/nowhere/$AD"; do
    printf '#!/bin/sh\necho synthetic\n' >"$d/01-x.sh"
  done

  # ---- (a) the shell guard: cd into ACTIONS_DIR, then run a script ----
  for s in "cd $AD && bash 01-x.sh" "cd $AD; ./01-x.sh" "cd $R/$AD && sh -x 01-x.sh" \
           "cd $AD/ && ./01-x.sh" "cd \"$R/$AD\" && bash 01-x.sh" "cd $AD && source 01-x.sh" \
           "cd $AD; . 01-x.sh" "echo start && cd $AD && bash 01-x.sh"; do
    try "$tag R31a cd" 2 "$s"
  done
  hook "$R" "$(bpay "cd $AD && bash 01-x.sh" "$R")"
  hasi "$tag R31a cd: the message says it is an action script" "action script"
  try "$tag R31a cd: everywhere, outside any repo too" 2 "cd $AD && bash 01-x.sh" "$WORK/nowhere"
  for s in "cd $AD && ls" "cd $AD && cat 01-x.sh" "cd $R/$AD && ls -l" "cd $AD; less 01-x.sh" \
           "cd $AD && head -n 5 01-x.sh" "git commit -m \"docs: the user runs cd $AD && bash 01-x.sh\""; do
    try "$tag R31a cd: reading is allowed" 0 "$s"
  done
  try "$tag R31a cd: the parent directory isn't ACTIONS_DIR" 0 "cd ${AD%/*} && bash 01-x.sh"
  try "$tag R31a cd: nor a sibling with a longer name" 0 "cd ${AD}-old && bash 01-x.sh"
  try "$tag R31a cd: nor the other mock's directory" 0 "cd $OAD && bash 01-x.sh"

  # ---- (a) the shell guard: the payload's cwd is inside ACTIONS_DIR ----
  for d in "${INSIDE[@]}" "$WORK/nowhere/$AD"; do
    for s in 'bash 01-x.sh' './01-x.sh' 'source 01-x.sh' 'sh 01-x.sh' '. 01-x.sh' 'sh -x 01-x.sh'; do
      try "$tag R31a cwd" 2 "$s" "$d"
    done
    for s in 'cat 01-x.sh' 'ls' 'less 01-x.sh' 'ls -la' 'head -n 5 01-x.sh' 'git status'; do
      try "$tag R31a cwd: reading is allowed" 0 "$s" "$d"
    done
  done
  hook "${INSIDE[0]}" "$(bpay 'bash 01-x.sh' "${INSIDE[0]}")"
  hasi "$tag R31a cwd: the message says it is an action script" "action script"
  try "$tag R31a cwd: a cwd outside ACTIONS_DIR runs its own script" 0 'bash 01-x.sh' "$R"
  try "$tag R31a cwd: and its bare path" 0 './01-x.sh' "$R"
  try "$tag R31a cwd: the parent directory isn't ACTIONS_DIR" 0 'bash 01-x.sh' "$R/${AD%/*}"
  try "$tag R31a cwd: nor a sibling with a longer name" 0 'bash 01-x.sh' "$R/${AD}-old"
  try "$tag R31a cwd: nor the other mock's directory" 0 './01-x.sh' "$R/$OAD"

  # ---- (a) the shell guard: a wrapper in front of the script's bare path ----
  for s in "env FOO=1 $AD/01-x.sh" "exec $AD/01-x.sh" "nohup $AD/01-x.sh" "timeout 5 $AD/01-x.sh" \
           "env FOO=1 $R/$AD/01-x.sh" "nohup ./$AD/01-x.sh" "timeout 5 $R/$AD/01-x.sh" "echo go; exec $AD/01-x.sh"; do
    try "$tag R31a wrapper" 2 "$s"
  done
  hook "$R" "$(bpay "nohup $AD/01-x.sh" "$R")"
  hasi "$tag R31a wrapper: the message says it is an action script" "action script"
  for s in "env FOO=1 cat $AD/01-x.sh" "timeout 5 ls $AD" "nohup cat $AD/01-x.sh" "env FOO=1 $OAD/01-x.sh"; do
    try "$tag R31a wrapper: reading, or another directory, is allowed" 0 "$s"
  done

  # ---- (a) no allow-commands line exempts the new forms ----
  printf '.*\n' >"$al"
  try "$tag R31a: an allow-everything line doesn't exempt the cd form" 2 "cd $AD && bash 01-x.sh"
  try "$tag R31a: nor the cwd form" 2 'bash 01-x.sh' "${INSIDE[0]}"
  try "$tag R31a: nor a wrapper" 2 "nohup $AD/01-x.sh"
  rm -f "$al"

  # ---- (a) the run guard and kit-info forbidden: the cd forms ----
  ENTRIES=$(cd "$R" && env KIT_ADAPTER="$A" kit-info forbidden 2>&1); rc=$?
  out=$ENTRIES; code "$tag R31b: kit-info forbidden lists cleanly" 0
  has "$tag R31b: the action-script entry is listed as core" "^core	${LABEL}	"
  for s in "cd $AD && bash 01-x.sh" "cd $AD; ./01-x.sh" "cd $R/$AD && sh -x 01-x.sh"; do
    rtry "$tag R31b cd" 2 "$s" "$R"
    ftry "$tag R31b cd" 1 "$s"
  done
  for s in "cd $AD && ls" "cd $AD && cat 01-x.sh" "git commit -m \"docs: the user runs cd $AD && bash 01-x.sh\""; do
    rtry "$tag R31b cd: allowed" 0 "$s" "$R"
    ftry "$tag R31b cd: allowed" 0 "$s"
  done
  rtry "$tag R31b cd: the other mock's directory isn't this kit's" 0 "cd $OAD && bash 01-x.sh" "$R"
  ftry "$tag R31b cd: the other mock's directory isn't this kit's" 0 "cd $OAD && bash 01-x.sh"

  # ---- (b) R3a: every database URL on every line ----
  # A user only in front of example.invalid itself, a subdomain only with no user: test-clean.sh reads anything else
  # with a user as an email address.
  local N='postgres://app@example.invalid/app' L1='postgres://app@localhost/app' L2='postgresql://app@127.0.0.1/app'
  try "$tag R3a db: a non-local URL then a local one, same line" 2 "psql $N; psql $L1"
  hook "$R" "$(bpay "psql $N; psql $L1" "$R")"
  hasf "$tag R3a db: the message names the non-local host" "(example.invalid)"
  try "$tag R3a db: and joined with &&" 2 "psql $N && pg_dump $L2"
  try "$tag R3a db: a local one then a non-local one, same line" 2 "psql $L1; psql $N"
  try "$tag R3a db: a non-local URL then a local one, separate lines" 2 "psql $N"$'\n'"psql $L1"
  try "$tag R3a db: a local one then a non-local one, separate lines" 2 "psql $L1"$'\n'"psql $N"
  hook "$R" "$(bpay "psql $L1"$'\n'"psql $N" "$R")"
  hasf "$tag R3a db: the message names the non-local host on the second line" "(example.invalid)"
  try "$tag R3a db: a non-local one between two local ones" 2 "psql $L1; mysql mysql://mysql.example.invalid/app; psql $L2"
  hook "$R" "$(bpay "psql $L1; mysql mysql://mysql.example.invalid/app; psql $L2" "$R")"
  hasf "$tag R3a db: the message names the one in the middle" "(mysql.example.invalid)"
  try "$tag R3a db: two local URLs, same line" 0 "psql $L1; pg_dump $L2"
  try "$tag R3a db: two local URLs, separate lines" 0 "psql $L1"$'\n'"pg_dump $L2"
  try "$tag R3a db: three local ones, built-in names" 0 "psql $L1 && psql postgres://app@db/app && redis-cli -u redis://127.0.0.1:6379"
  printf 'example\\.invalid/app\n' >"$al"
  try "$tag R3a db: an allow-commands line exempts the non-local form, same line" 0 "psql $N; psql $L1"
  try "$tag R3a db: and on separate lines" 0 "psql $L1"$'\n'"psql $N"
  rm -f "$al"

  # ---- (c) R3a: a template copy exempts only its own two operands ----
  for s in 'cp .env.example .env && cat .env' 'cp .env.sample .env.local; source .env' \
           'cp .env.example .env && cat .env.production' 'cat .env; cp .env.example .env' \
           'cp .env.template .env && grep KEY .env' 'cp .env.example .env'$'\n''cat .env' 'cp .env .env.backup'; do
    try "$tag R3a env: a real env file read beside a template copy" 2 "$s"
  done
  for s in 'cp .env.example .env' '[ -f .env ] || cp .env.example .env' 'cp .env.example .env && cat .env.example' \
           'cp .env.sample .env.local' 'cp .env.template .env' 'test -f .env || cp .env.example .env' \
           'cp apps/web/.env.example apps/web/.env' 'cp .env.example .env && diff .env.example .env.sample'; do
    try "$tag R3a env: a template copy alone, or with template reads, is allowed" 0 "$s"
  done
  printf '^cp \\.env\\.example \\.env && cat \\.env$\n' >"$al"
  try "$tag R29 env: an allow-commands line still exempts it" 0 'cp .env.example .env && cat .env'
  rm -f "$al"
}

# ==== The web mock: one repo ========================================================================================
mkdir -p "$WORK/nowhere"
REPO="$WORK/web/repo"
new_git "$REPO" main
mkdir -p "$REPO/.kit"; printf 'BASE_BRANCH=main\n' >"$REPO/.kit/mock.conf"
git -C "$REPO" add .kit/mock.conf; git -C "$REPO" commit -qm kit; git -C "$REPO" checkout -q -b task/t12
A="$WEB_A" KN=mock-web-kit R="$REPO" CR="$REPO" C=.kit AD=.agent/actions OAD=.agent/for-you
INSIDE=("$REPO/.agent/actions" "$REPO/.agent/actions/sub")
cases web

# ==== The workspace mock: several repos under src/, config at the workspace root ===================================
W="$WORK/ws"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\n' >"$W/.wskit/kit.conf"
new_git "$W/src/a" main; git -C "$W/src/a" checkout -q -b task/t12
new_git "$W/src/b" main
A="$WS_A" KN=mock-workspace-kit R="$W/src/a" CR="$W" C=.wskit AD=.agent/for-you OAD=.agent/actions
mkdir -p "$W/$AD"; printf '#!/bin/sh\necho synthetic\n' >"$W/$AD/02-y.sh"
INSIDE=("$W/src/a/.agent/for-you" "$W/.agent/for-you")
cases ws
# The workspace root's ACTIONS_DIR, from a repo below it and from the root itself.
try "ws R31a cd: into the workspace root's directory, absolute, from a repo" 2 "cd $W/$AD && bash 02-y.sh" "$W/src/a"
try "ws R31a cd: relative, from the workspace root" 2 "cd $AD; ./02-y.sh" "$W"
try "ws R31a cd: reading it is allowed" 0 "cd $W/$AD && cat 02-y.sh" "$W/src/a"
try "ws R31a cwd: the workspace root's directory, from another repo's session" 2 'bash 02-y.sh' "$W/$AD"
try "ws R31a wrapper: the workspace root's script" 2 "timeout 5 $W/$AD/02-y.sh" "$W/src/b"
rtry "ws R31b cd: the workspace root's directory, absolute, from a repo" 2 "cd $W/$AD && bash 02-y.sh" "$W/src/a"
rtry "ws R31b cd: relative, from the workspace root" 2 "cd $AD && bash 02-y.sh" "$W"
rtry "ws R31b cd: reading it is allowed" 0 "cd $AD && cat 02-y.sh" "$W"

finish

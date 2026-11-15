#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and literal commands
# core-hooks T12, review fixes (R31a, R31b): the spellings of the action-script forms that the first cut of the shell
# guard (hooks/kit-guard-bash.sh, section 0) and the run guard's entry (hooks/hawthorne-guard.sh, kit-info forbidden)
# missed, and the commands they refused that aren't action scripts at all. Both mock kits.
# (G1) A quoted script name: `cd <dir> && bash "01-x.sh"` (both guards), and from inside ACTIONS_DIR `bash "01-x.sh"`,
#      `bash '01-x.sh'`, `"./01-x.sh"`. `bash -c "echo hi"` and `cat "01-x.sh"` from inside stay allowed.
# (G4) The cd and the script on separate lines of one command (both guards).
# (W)  A line that starts with whitespace, for R31a's new forms (the cd form, a wrapper, the cwd form), on its own and
#      inside an if/then body. An indented read stays allowed.
# (G3) Not an action script, so allowed again: the cd form inside a subshell that has ended, a later cd out of the
#      directory, and from inside ACTIONS_DIR a cd elsewhere, `source ~/...` and a commit message. The cd form without
#      a second cd still refuses.
# (G2) A wrapper with its own options in front of the script's bare path: `env -i`, `timeout -s KILL 5`, `exec -a x`.
#      The same wrappers in front of a read stay allowed.
# (G5) cd into a subdirectory of ACTIONS_DIR; a sibling with a longer name isn't ACTIONS_DIR.
# (HW_C, core-hooks D-4) The run guard's command position (lib/hawthorne/policy.sh) takes an indented line, for every
#      core entry: an indented `git push` (spaces, a tab, an if/then body) and an indented action-script run refuse in
#      the run guard and kit-info forbidden. A commit message, an echo, `git status` and a read, indented, pass.
# Every command lives in this file (written with the file tools, R46) and is only handed to the hooks as text; none is
# ever run. Synthetic data only: scripts that echo a word. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
HOOK="$CORE/hooks/kit-guard-bash.sh"
RGUARD="$CORE/hooks/hawthorne-guard.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
LABEL='running a user action script'
unset DATABASE_URL DIRECT_URL POSTGRES_URL LOCAL_DB_HOSTS
cd "$WORK" || exit 2
NL=$'\n'

# ---- Driving the hooks (the harness of test-kit-guard-tighten.sh) ---------------------------------------------------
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
try() {  # try <label> <exit code> <command> [cwd]: the shell guard's answer; a block names the action-script rule
  local d=${4:-$PCWD}
  hook "$d" "$(bpay "$3" "$d")"; hcode "$1: $3 (cwd ${d#"$WORK"/})" "$2"
  if [[ "$2" == 2 && "$hrc" == 2 ]]; then
    if [[ "$out" == "Blocked by $KN guard: running a user action script"* ]]; then ok
    else bad "$1: the message starts 'Blocked by $KN guard: running a user action script': $3"; fi
  fi
}
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
nothas() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not name: $2)"; else ok; fi; }

rguard() {  # rguard <command> <cwd>: the run guard on a Bash payload; its stderr and exit=<code> in $out
  out=$(jq -cn --arg c "$1" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | ( cd "$2" && env KIT_ADAPTER="$A" "$RGUARD" ) 2>&1; echo "exit=$?")
  if (( SHOW )); then printf '\n$ run guard <<< %s\n%s\n' "$1" "$out"; fi
  return 0
}
EL=$LABEL  # the forbidden-list entry rtry and ftry look at
rtry() {  # rtry <label> <exit code> <command> <cwd>
  rguard "$3" "$4"
  if [[ "$out" == *"exit=$2" ]]; then ok; else bad "$1 (run guard, wanted exit $2): $3"; fi
  if [[ "$2" == 2 ]]; then hasf "$1: the run guard names the entry: $3" "a run never does this: ${EL}"
  else nothas "$1: the run guard doesn't name the entry: $3" "$EL"; fi
}
ENTRIES=""
listed() {  # listed <command>: does the entry kit-info forbidden lists under EL match some line of <command>?
  local l ere line
  while IFS= read -r l; do
    [[ "$l" == *"	${EL}	"* ]] || continue
    ere=${l#*	"${EL}"	}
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
both() {  # both <label> <exit code> <command> <cwd>: the run guard and kit-info forbidden's entry agree
  rtry "$1" "$2" "$3" "$4"
  ftry "$1" "$(( $2 == 2 ? 1 : 0 ))" "$3"
}

# ==== The cases both mocks share =====================================================================================
# cases <tag>: needs A, KN, R (a kit-enabled repo on a task branch), AD (this mock's ACTIONS_DIR) and INSIDE (dirs
# inside this mock's ACTIONS_DIR to use as the payload's cwd).
cases() {
  local tag=$1 s d f
  PCWD=$R f="$AD/01-x.sh"
  mkdir -p "$R/$AD/sub" "$R/${AD}-old" "$R/tools"
  for d in "$R/$AD" "$R/$AD/sub" "$R/${AD}-old"; do printf '#!/bin/sh\necho synthetic\n' >"$d/01-x.sh"; done
  printf '#!/bin/sh\necho synthetic\n' >"$R/tools/build.sh"
  ENTRIES=$(cd "$R" && env KIT_ADAPTER="$A" kit-info forbidden 2>&1); rc=$?
  out=$ENTRIES; code "$tag: kit-info forbidden lists cleanly" 0

  # ---- G1: a quoted script name ----
  for s in "cd $AD && bash \"01-x.sh\"" "cd $AD && bash './01-x.sh'" "cd $AD && \"./01-x.sh\"" \
           "cd $AD; sh '01-x.sh'"; do
    try "$tag G1 cd, quoted name" 2 "$s"
  done
  both "$tag G1 cd, quoted name" 2 "cd $AD && bash \"01-x.sh\"" "$R"
  both "$tag G1 cd, quoted name" 2 "cd $AD; sh '01-x.sh'" "$R"
  for d in "${INSIDE[@]}"; do
    for s in '"./01-x.sh"' 'bash "01-x.sh"' "bash '01-x.sh'" 'source "01-x.sh"' "sh -x '01-x.sh'"; do
      try "$tag G1 cwd inside, quoted name" 2 "$s" "$d"
    done
    for s in 'bash -c "echo hi"' "bash -c 'echo hi'" 'cat "01-x.sh"' "less '01-x.sh'" 'ls "sub"'; do
      try "$tag G1 cwd inside: a shell's -c, or a quoted read, is allowed" 0 "$s" "$d"
    done
  done

  # ---- G4: cd and the script on separate lines ----
  for s in "cd $AD${NL}bash 01-x.sh" "cd $AD${NL}./01-x.sh" "echo start${NL}cd $AD${NL}${NL}sh 01-x.sh" \
           "cd $R/$AD${NL}source 01-x.sh"; do
    try "$tag G4 cd, then the script on a later line" 2 "$s"
  done
  rtry "$tag G4 cd, then the script on a later line" 2 "cd $AD${NL}bash 01-x.sh" "$R"
  rtry "$tag G4 cd, then the script on a later line" 2 "cd $AD${NL}./01-x.sh" "$R"
  for s in "cd $AD${NL}ls" "cd $AD${NL}cat 01-x.sh" "cd $AD${NL}ls${NL}cd ../..${NL}bash tools/build.sh"; do
    try "$tag G4: reading on a later line, or a script after cd-ing back out, is allowed" 0 "$s"
  done
  rtry "$tag G4: reading on a later line is allowed" 0 "cd $AD${NL}cat 01-x.sh" "$R"

  # ---- W: a line that starts with whitespace (R31a's new forms) ----
  for s in " cd $AD && bash 01-x.sh" "	cd $AD; ./01-x.sh" " nohup $f" "  env FOO=1 $f" \
           "if true; then${NL}  nohup $f${NL}fi" "if true; then${NL}  cd $AD && bash 01-x.sh${NL}fi" \
           "if true; then${NL}  timeout 5 $f${NL}fi"; do
    try "$tag W indented" 2 "$s"
  done
  for d in "${INSIDE[@]}"; do
    for s in ' ./01-x.sh' '  bash 01-x.sh' "if true; then${NL}  ./01-x.sh${NL}fi" \
             "if true; then${NL}  bash 01-x.sh${NL}fi" "if true; then${NL}	source 01-x.sh${NL}fi"; do
      try "$tag W indented, cwd inside" 2 "$s" "$d"
    done
    for s in '  cat 01-x.sh' "if true; then${NL}  cat 01-x.sh${NL}fi" '  ls -la'; do
      try "$tag W indented read, cwd inside, is allowed" 0 "$s" "$d"
    done
  done
  for s in "  cat $f" "if true; then${NL}  cat $f${NL}fi" " cd $AD && ls" "if true; then${NL}  less $f${NL}fi"; do
    try "$tag W an indented read is allowed" 0 "$s"
  done

  # ---- G3: what isn't an action script is allowed (as before T12) ----
  try "$tag G3: a subshell's cd has ended" 0 "(cd $AD && ls) && bash tools/build.sh"
  try "$tag G3: a subshell's cd has ended" 0 "(cd $AD && ls); ./tools/build.sh"
  both "$tag G3: a subshell's cd has ended" 0 "(cd $AD && ls) && bash tools/build.sh" "$R"
  try "$tag G3: a later cd leaves the directory" 0 "cd $AD && ls && cd ../.. && bash tools/build.sh"
  try "$tag G3: a later cd leaves the directory" 0 "cd $AD && cat 01-x.sh; cd ../..; bash tools/make-release.sh"
  for d in "${INSIDE[@]}"; do
    try "$tag G3 cwd inside: a cd elsewhere, then a script there" 0 "cd /tmp && bash x.sh" "$d"
    try "$tag G3 cwd inside: a file under HOME" 0 "source ~/.bashrc" "$d"
    try "$tag G3 cwd inside: a commit message" 0 "git commit -m \"docs: run cd $AD && bash 01-x.sh yourself\"" "$d"
  done
  try "$tag G3: the cd form without a second cd still refuses" 2 "cd $AD && ls && bash 01-x.sh"
  try "$tag G3: the subshell's own script still refuses" 2 "(cd $AD && bash 01-x.sh) && bash tools/build.sh"
  both "$tag G3: the cd form without a second cd still refuses" 2 "cd $AD && ls && bash 01-x.sh" "$R"

  # ---- G2: a wrapper with its own options ----
  for s in "env -i $f" "timeout -s KILL 5 $f" "exec -a x $f" "env -i FOO=1 $f" "timeout --signal=KILL 5 $R/$f" \
           "nohup -- $f"; do
    try "$tag G2 wrapper with options" 2 "$s"
  done
  both "$tag G2 wrapper with options" 2 "env -i $f" "$R"
  both "$tag G2 wrapper with options" 2 "timeout -s KILL 5 $f" "$R"
  for s in "env -i cat $f" "timeout -s KILL 5 ls $AD" "exec -a x cat $f"; do
    try "$tag G2: a wrapper with options in front of a read is allowed" 0 "$s"
  done
  both "$tag G2: a wrapper with options in front of a read is allowed" 0 "env -i cat $f" "$R"
  both "$tag G2: a wrapper with options in front of a read is allowed" 0 "timeout -s KILL 5 ls $AD" "$R"

  # ---- G5: cd into a subdirectory ----
  for s in "cd $AD/sub && bash 01-x.sh" "cd $R/$AD/sub; ./01-x.sh" "cd \"$AD/sub/\" && sh 01-x.sh"; do
    try "$tag G5 cd into a subdirectory" 2 "$s"
  done
  both "$tag G5 cd into a subdirectory" 2 "cd $AD/sub && bash 01-x.sh" "$R"
  try "$tag G5: a sibling with a longer name isn't ACTIONS_DIR" 0 "cd ${AD}-old && bash 01-x.sh"
  try "$tag G5: nor a subdirectory of the sibling" 0 "cd ${AD}-old/sub && bash 01-x.sh"
  both "$tag G5: a sibling with a longer name isn't ACTIONS_DIR" 0 "cd ${AD}-old && bash 01-x.sh" "$R"
  try "$tag G5: reading a subdirectory is allowed" 0 "cd $AD/sub && cat 01-x.sh"

  # ---- HW_C (core-hooks D-4): the run guard's command position takes an indented line, for every core entry ----
  local T=$'\t'
  EL=pushing
  for s in " git push" "  git push origin task/t12" "if true; then${NL}  git push${NL}fi" "${T}git push" \
           "echo x${NL}  git push"; do
    both "$tag HW_C indented, pushing" 2 "$s" "$R"
  done
  for s in 'git commit -m "  git push later"' '  echo git push' '  git status' "if true; then${NL}  git status${NL}fi"; do
    both "$tag HW_C: a message, an echo, or another git command, indented, is allowed" 0 "$s" "$R"
  done
  EL=$LABEL
  for s in "  bash $f" "if true; then${NL}  bash $f${NL}fi" "${T}sh $f"; do
    both "$tag HW_C indented, an action script" 2 "$s" "$R"
  done
  for s in "  cat $f" "if true; then${NL}  less $f${NL}fi"; do
    both "$tag HW_C: an indented read of an action script is allowed" 0 "$s" "$R"
  done
}

# ==== The web mock: one repo ========================================================================================
REPO="$WORK/web/repo"
new_git "$REPO" main
mkdir -p "$REPO/.kit"; printf 'BASE_BRANCH=main\n' >"$REPO/.kit/mock.conf"
git -C "$REPO" add .kit/mock.conf; git -C "$REPO" commit -qm kit; git -C "$REPO" checkout -q -b task/t12
A="$WEB_A" KN=mock-web-kit R="$REPO" AD=.agent/actions
INSIDE=("$REPO/.agent/actions" "$REPO/.agent/actions/sub")
cases web

# ==== The workspace mock: several repos under src/, config at the workspace root ===================================
W="$WORK/ws"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\n' >"$W/.wskit/kit.conf"
new_git "$W/src/a" main; git -C "$W/src/a" checkout -q -b task/t12
A="$WS_A" KN=mock-workspace-kit R="$W/src/a" AD=.agent/for-you
mkdir -p "$W/$AD"; printf '#!/bin/sh\necho synthetic\n' >"$W/$AD/02-y.sh"
INSIDE=("$W/src/a/.agent/for-you" "$W/.agent/for-you")
cases ws
try "ws G1: the workspace root's directory, quoted name" 2 "cd $W/$AD && bash \"02-y.sh\"" "$W/src/a"
try "ws G4: the workspace root's directory, on separate lines" 2 "cd $AD${NL}./02-y.sh" "$W"
rtry "ws G4: the workspace root's directory, on separate lines" 2 "cd $AD${NL}bash 02-y.sh" "$W"

finish

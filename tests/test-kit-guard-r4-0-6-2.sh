#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command text handed to the guard, never run
# core-0-6-2 review round 4 (findings 3 and 5), hooks/kit-guard-bash.sh. Driven by path ($CORE/hooks/...) as Claude Code
# drives a PreToolUse Bash hook, from a scratch repo, with tests/lib.sh's HOME. Every case is on both sides: the bypass
# refused, and a near-miss allowed.
#
#   3 (T14, R14/G-8): after `function NAME` a ( or { opens the function's body, so it starts a command again:
#     `function worker { env -i <verb>; }; worker`, the "$@" and `at now` bodies, a tab before {, a ( body, and the
#     NAME () {, NAME() ( and next-line { spellings are refused. A fixture shows the body runs with CLAUDECODE cleared.
#     Allowed: round 3's commit messages ('docs (v1,v2): ...', "(main, ship)", {a,b}), f() { echo hi; } and a function
#     whose body runs nothing of the user's.
#   5 (T14, R13/G-5): a backslash-newline is dropped by the shell and joins the lines, so the user mode's script or
#     agent-verify and the mode split by one (mode-approve-con\<newline>fig.sh, agent-veri\<newline>fy approve-config)
#     are refused. A fixture shows the split script runs. Allowed: reading it, another mode, a continued agent-verify
#     fast. Cost: 1 MB commands of continued lines are answered in bounded time; one that joins into a line naming
#     agent-verify over the cap is refused for its length.
# The user's verbs are built from pieces (MBN, HWN): the session's own guards read command lines. Every command is
# checked to parse as bash (bash -n). Synthetic data only; needs no git history of this repo. Scratch branches: trunk.
# SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export HOME="$WORK/home"
umask 022
export CORE TZ=UTC GIT_CEILING_DIRECTORIES="$WORK"
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE
unset AGENT_SKIP_VERIFY_GATE AGENT_VERIFY_SKIP SKIP CORE_HOME KIT_ADAPTER PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER
unset CI FORCE_COLOR NO_COLOR ENV_FALLBACK_FROM VERIFY_KIT_MODES DATABASE_URL DIRECT_URL POSTGRES_URL LOCAL_DB_HOSTS
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
cd "$WORK" || exit 2
BGUARD="$CORE/hooks/kit-guard-bash.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf" WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
if [[ -f "$BGUARD" && -x "$BGUARD" ]]; then ok; else out=$BGUARD; bad "hooks/kit-guard-bash.sh exists and is executable"; fi
HWN="haw""thorne" MBN="mo""ab" CC="CLAUDE""CODE"
MS="$MBN start c1" HS="$HWN start"
W_G8="$CC cleared or set"                              # G-8's message
W_G5="the user's own verify mode approve-config"       # G-5's message, for the workspace mock's user mode
W_CAP="the limit for such a line is 16384 bytes"       # G-5's line cap
KD="$CORE/tests/mocks/workspace/kit"
BN=$'\\\n'                                             # a backslash-newline

# ---- Trees ------------------------------------------------------------------------------------------------------------
R="$WORK/repo"
new_git "$R" trunk; mkdir -p "$R/.kit" "$R/docs"
printf 'BASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"
printf '%s\n' .agent/ .claude/worktrees/ > "$R/.git/info/exclude"
if [[ -x "$KD/mode-approve-config.sh" && -x "$KD/mode-baseline.sh" ]]; then ok
else out=$KD; bad "fixture: the workspace mock's mode scripts exist"; fi

# ---- Helpers ----------------------------------------------------------------------------------------------------------
hrc=0 sout="" secs=0
guard() {  # guard <adapter> <command>: the bash guard from the repo under timeout 300; stderr in out, seconds in secs
  local a=$1 s
  printf '%s' "$2" > "$WORK/cmd.txt"
  jq -cn --rawfile c "$WORK/cmd.txt" --arg cwd "$R" '
    {session_id: "r4-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}' > "$WORK/pay.json" || exit 2
  s=$EPOCHSECONDS
  ( cd "$R" && timeout 300 env KIT_ADAPTER="$a" "$BGUARD" <"$WORK/pay.json" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  secs=$(( EPOCHSECONDS - s ))
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ guard (%d chars, %d s) <<< %s\nexit %s\n%s\n' "${#2}" "$secs" "${2:0:300}" "$hrc" "$out"; fi
  return 0
}
shown() { local s=${1:0:240}; s=${s//$'\n'/⏎}; printf '%s' "${s//$'\t'/→}"; }
refuses() {  # refuses <label> <adapter> <message> <command>: exit 2 with <message>
  guard "$2" "$4"
  if [[ "$hrc" == 2 && "$out" == *"$3"* ]]; then ok
  else out="exit $hrc"$'\n'"$out${sout:+$'\n'stdout: $sout}"; bad "$1: refused ($3): $(shown "$4")"; fi
}
allows() {  # allows <label> <adapter> <command>
  guard "$2" "$3"
  if [[ "$hrc" == 0 ]]; then ok
  else out="exit $hrc"$'\n'"$out${sout:+$'\n'stdout: $sout}"; bad "$1: allowed: $(shown "$3")"; fi
}
timed() {  # timed <label> <want exit> <limit s> <adapter> <file holding the command> [<message wanted>]
  local c; c=$(<"$5")
  guard "$4" "$c"
  printf '# %s: exit %s in %s s\n' "$1" "$hrc" "$secs"
  if [[ "$hrc" == "$2" ]] && (( secs <= $3 )) && [[ -z "${6:-}" || "$out" == *"$6"* ]]; then ok
  else out="exit $hrc after $secs s (wanted exit $2 within $3 s${6:+, saying: $6})"$'\n'"${out:0:400}"; bad "$1"; fi
}
parses() { if out=$(bash -n -c "$2" 2>&1); then ok; else bad "fixture ($1): bash parses: $(shown "$2")"; fi; }
L() { local IFS=$'\n'; printf '%s' "$*"; }  # L <line>...: the lines joined by newlines
rep() { head -c "$2" /dev/zero | tr '\0' "$1"; }  # rep <char> <n>: the character n times

# =====================================================================================================================
# 3. G-8: after function NAME, a ( or { opens the body
# =====================================================================================================================
R3=(
  "function worker { env -i $MS; }; worker" "function worker { env -i \"\$@\"; }; worker $MS"
  "function worker { at now <<< '$MS'; }; worker" "function worker"$'\t'"{ env -i $MS; }; worker"
  "function worker ( env -i $MS ); worker" "function worker(env -i $MS); worker"
  "function worker () { env -i $MS; }; worker" "worker () { env -i $MS; }; worker" "worker() (env -i $MS); worker"
  "$(L 'function worker' "{ env -i $MS; }" 'worker')" "$(L 'worker ()' "{ at now <<< '$MS'; }" 'worker')"
  "echo x; function worker { env -i $HS; }; worker" "function my-worker.x { env -i $MS; }; my-worker.x"
  "function worker { batch <<< '$MS'; }; worker" "x=1 && function   worker	 { \$b <<< '$MS'; }; worker"
  "function worker { unset $CC; $MS; }; worker" "if true; then function w { env -i $MS; }; w; fi"
)
A3=(
  "git commit -m 'docs (v1,v2): explain $MS'" "git commit -m \"feat(T4): $MS reads its plan (main, ship)\""
  "git commit -m \"fix: $MS retries (\\\$n times)\"" "git commit -m 'docs {a,b}: $MS'"
  "f() { echo hi; }" "f() { echo hi; }; f; echo 'the user runs $MS'" "echo {a,b}" "echo {a,b} '$MS'"
  "function worker { echo hi; }; worker; echo 'the user runs $MS'" "function worker () { ls; }; worker"
  "git commit -m 'docs: the function worker (in R14) explains $MS'"
)
for c in "${R3[@]}" "${A3[@]}"; do parses "G-8 function" "$c"; done
for c in "${R3[@]}"; do refuses "web, G-8: a function body running a scheduler or env -i beside a user verb" "$WEB_A" "$W_G8" "$c"; done
for c in "${A3[@]}"; do allows "web, G-8: round 3's messages, a brace word, a function running nothing of the user's" "$WEB_A" "$c"; done
out=$(env "$CC=1" bash -c 'function worker { env -i bash -c "echo [\${'"$CC"'-unset}]"; }; worker')
eq "fixture: function worker { env -i ...; } runs the body with $CC cleared" "$out" "[unset]"
out=$(env "$CC=1" bash -c 'function worker(env -i bash -c "echo [\${'"$CC"'-unset}]"); worker')
eq "fixture: function worker(env -i ...) runs the body too" "$out" "[unset]"

# =====================================================================================================================
# 5. G-5: the user mode split by a backslash-newline
# =====================================================================================================================
R5S=(
  "bash $KD/mode-approve-con${BN}fig.sh" "bash $KD/mode-${BN}approve-${BN}config.sh"
  "bash $KD/mode-appr${BN}ove-con''fig.sh" "env X=1 ${BN}bash $KD/mode-approve-config${BN}.sh"
  "$(L 'echo start' "sh $KD/mode-approve-co${BN}nfig.sh --yes")"
)
R5A=(
  "agent-veri${BN}fy approve-config" "agent-verify ${BN}approve-config" "agent-verify approve-${BN}config"
  "ag'e'nt-veri${BN}fy approve-config" "echo x; agent-${BN}verify approve-con${BN}fig --yes"
)
A5=(
  "cat $KD/mode-approve-con${BN}fig.sh" "bash $KD/mode-base${BN}line.sh" "agent-verify fast ${BN}&& echo done"
  "agent-veri${BN}fy fast" "echo agent-verify ${BN}lint" "bash $KD/xmode-approve-con${BN}fig.sh"
  "$(L "echo 'a\\" 'b' "agent-verify fast'")"
)
for c in "${R5S[@]}" "${R5A[@]}" "${A5[@]}"; do parses "G-5 backslash-newline" "$c"; done
for c in "${R5S[@]}" "${R5A[@]}"; do refuses "workspace, G-5: the user mode split by a backslash-newline" "$WS_A" "$W_G5" "$c"; done
for c in "${A5[@]}"; do allows "workspace, G-5: reading the script, another mode, a continued line" "$WS_A" "$c"; done
n=0
for c in "${R5S[@]:0:4}"; do
  rm -f "$WORK/mark"; MOCK_MODE_MARK="$WORK/mark" bash -c "$c" >/dev/null 2>&1; [[ -e "$WORK/mark" ]] && n=$((n + 1))
done
eq "fixture: each backslash-newline spelling of the script runs it" "$n" 4
for c in "${R5S[@]:0:2}" "${R5A[@]:0:2}"; do allows "web, G-5: no user mode, the same lines pass" "$WEB_A" "$c"; done

# ---- Cost: 1 MB commands ------------------------------------------------------------------------------------------------
F="$WORK/big.txt"
A1K=$(rep a 998)
{ for (( i = 0; i < 1000; i++ )); do printf '%s\\\n' "$A1K"; done; printf 'x\nagent-verify fast'; } > "$F"
timed "G-5 cost: 1000 continued lines of 1 KB, then agent-verify fast, are allowed in 30 s" 0 30 "$WS_A" "$F"
{ for (( i = 0; i < 1000; i++ )); do printf '%s\\\n' "$A1K"; done; printf 'agent-verify fast'; } > "$F"
timed "G-5 cap: 1000 continued lines of 1 KB joined into one naming agent-verify are refused for its length" 2 30 "$WS_A" "$F" "$W_CAP"
{ for (( i = 0; i < 2000; i++ )); do printf '%s \\\n' "$(rep b 498)"; done; printf 'x\nagent-verify approve-config'; } > "$F"
timed "G-5: 1 MB of continued lines, then agent-verify approve-config, is refused in 30 s" 2 30 "$WS_A" "$F" "$W_G5"
{ printf 'echo "'; for (( i = 0; i < 80000; i++ )); do printf 'function a { '; done; printf '" %s' "$MS"; } > "$F"
timed "G-8 cost: 1 MB of quoted 'function a {' naming a verb is allowed in 30 s" 0 30 "$WEB_A" "$F"
{ printf 'echo "function %s {" %s' "$(rep a 1000000)" "$MS"; } > "$F"
timed "G-8 cost: function, a 1 MB name, then { naming a verb is allowed in 30 s" 0 30 "$WEB_A" "$F"
{ printf 'echo "'; for (( i = 0; i < 125000; i++ )); do printf 'function '; done; printf 'a (" %s' "$MS"; } > "$F"
timed "G-8 cost: 1 MB of quoted 'function ' then a ( naming a verb is allowed in 30 s" 0 30 "$WEB_A" "$F"

finish

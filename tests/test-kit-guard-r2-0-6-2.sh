#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command text handed to the guard, never run
# core-0-6-2 review round 2 (findings 3, 4 and 6), hooks/kit-guard-bash.sh and lib/kit-rules.sh. Driven by path
# ($CORE/hooks/...) as Claude Code drives a PreToolUse Bash hook, from a scratch repo, with tests/lib.sh's HOME. Every
# case is on both sides: the bypass refused, and a near-miss allowed.
#
#   3 (T14, R13/G-5): the user mode's script is matched by its path as configured as well as by its file name, and the
#     path before the file name may hold a space inside quotes or escaped. The workspace mock's kit is copied under a
#     directory whose name holds a space: "<dir>/x.sh", bare, "<dir>"/x.sh, '<dir>'/'x.sh', <d>\ <ir>/x.sh,
#     $'<dir>/x.sh', "<dir>/./x.sh", behind env -u, and a cd into it then ./x.sh are refused, as is agent-verify by a
#     quoted path holding a space. Allowed: reading the script, the plain mode's script, another script, a longer name.
#   4 (T6/T14, G-5 cost): with a user mode set (the workspace mock), a line naming neither agent-verify nor the script
#     never reaches the pattern: 200 000 `{`, 1 MB of `{`, 1 MB of quotes and a 1 MB ordinary line are answered in
#     10 s each. A line naming one of them is refused over 16384 bytes (multibyte text counted in bytes) before the
#     pattern runs, and one under it (16 000 `{` then agent-verify) is answered in 30 s. The web mock (no user mode)
#     doesn't cap such a line.
#   6 (T14, R14/G-8): a command word holding an expansion, a glob or a comma counts as a possible scheduler or env -i on
#     a line naming a user verb (e=env; $e -i, $(echo env) -i, $(echo at) now <<<, b=batch; $b <<<, a glob, a brace
#     list), and on a line holding << before a later line naming one. A fixture shows $e -i clearing CLAUDECODE.
#     Allowed: $EDITOR on a line not naming a verb (also above one that does), an expansion as an argument, an
#     assignment from $( ), and a commit message in $(cat <<'EOF' ...) naming a user verb.
# The user's verbs are built from pieces (HWN, MBN): the session's own guards read command lines. Every command is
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

# ---- Trees ------------------------------------------------------------------------------------------------------------
R="$WORK/repo"
new_git "$R" trunk; mkdir -p "$R/.kit" "$R/docs"
printf 'BASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"
printf '%s\n' .agent/ .claude/worktrees/ > "$R/.git/info/exclude"
# The workspace mock's kit under a directory whose name holds a space (its @KIT@ resolves there).
SK="$WORK/my kits/ws"; mkdir -p "$SK"; cp -R "$CORE/tests/mocks/workspace/kit" "$SK/"
SP_A="$SK/kit/adapter.conf" K="$SK/kit"
if [[ -x "$K/mode-approve-config.sh" && -x "$K/mode-baseline.sh" && -f "$SP_A" ]]; then ok
else out=$K; bad "fixture: the spaced kit's mode scripts and adapter exist"; fi

# ---- Helpers ----------------------------------------------------------------------------------------------------------
hrc=0 sout="" secs=0
guard() {  # guard <adapter> <command>: the bash guard from the repo under timeout 300; stderr in out, seconds in secs
  local a=$1 s
  printf '%s' "$2" > "$WORK/cmd.txt"
  jq -cn --rawfile c "$WORK/cmd.txt" --arg cwd "$R" '
    {session_id: "r2-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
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
timed() {  # timed <label> <want exit> <limit s> <adapter> <file holding the command>
  local c; c=$(<"$5")
  guard "$4" "$c"
  printf '# %s: exit %s in %s s\n' "$1" "$hrc" "$secs"
  if [[ "$hrc" == "$2" ]] && (( secs <= $3 )); then ok
  else out="exit $hrc after $secs s (wanted exit $2 within $3 s)"$'\n'"${out:0:400}"; bad "$1"; fi
}
parses() { if out=$(bash -n -c "$2" 2>&1); then ok; else bad "fixture ($1): bash parses: $(shown "$2")"; fi; }
L() { local IFS=$'\n'; printf '%s' "$*"; }  # L <line>...: the lines joined by newlines
rep() { head -c "$2" /dev/zero | tr '\0' "$1"; }  # rep <char> <n>: the character n times

# =====================================================================================================================
# 3. G-5: the user mode's script under a kit directory holding a space
# =====================================================================================================================
KE=${K// /\\ }
R3=(
  "bash \"$K/mode-approve-config.sh\"" "\"$K/mode-approve-config.sh\"" "\"$K/mode-approve-config.sh\" --yes"
  "bash '$K/mode-approve-config.sh'" "sh \"$K\"/mode-approve-config.sh" "bash '$K'/'mode-approve-config.sh'"
  "bash $KE/mode-approve-config.sh" "bash \$'$K/mode-approve-config.sh'" "bash \"$K/./mode-approve-config.sh\""
  "bash \"$K/\"mode-approve-config.sh" "bash \"${K%/kit}\"/kit/mode-approve-config.sh"
  "env -u $CC \"$K/mode-approve-config.sh\"" "cd \"$K\" && bash ./mode-approve-config.sh"
  "echo x; \"$K/mode-approve-config.sh\"" "X=1 bash \"$K/mode-approve-config.sh\""
  "\"$WORK/my kits/bin/agent-verify\" approve-config"
)
A3=(
  "cat \"$K/mode-approve-config.sh\"" "grep -n approve \"$K/mode-approve-config.sh\"" "ls \"$K\""
  "bash \"$K/mode-baseline.sh\"" "bash ./other-script.sh" "bash \"$K/mode-approve-config.sh.bak\""
  "bash \"$K/xmode-approve-config.sh\"" "\"$WORK/my kits/bin/agent-verify\" fast"
)
for c in "${R3[@]}" "${A3[@]}"; do parses "G-5 spaced kit" "$c"; done
for c in "${R3[@]}"; do refuses "spaced kit, G-5: the user mode's script by a quoted or escaped path" "$SP_A" "$W_G5" "$c"; done
for c in "${A3[@]}"; do allows "spaced kit, G-5: reading the script, another script or mode" "$SP_A" "$c"; done
# The mock's own kit (no space) is still refused by its path, and by its file name after a cd.
refuses "workspace, G-5: the script by its configured path" "$WS_A" "$W_G5" "bash $CORE/tests/mocks/workspace/kit/mode-approve-config.sh"
refuses "workspace, G-5: the script quoted" "$WS_A" "$W_G5" "\"$CORE/tests/mocks/workspace/kit/mode-approve-config.sh\""
refuses "workspace, G-5: agent-verify approve-config" "$WS_A" "$W_G5" "agent-verify approve-config"
allows "workspace, G-5: agent-verify fast" "$WS_A" "agent-verify fast"

# =====================================================================================================================
# 4. G-5's cost: a line naming neither agent-verify nor the script never reaches the pattern; one naming them is capped
# =====================================================================================================================
F="$WORK/big.txt"
{ printf 'echo '; rep '{' 200000; } > "$F"
timed "G-5 cost: 200 000 { with a user mode is answered in 10 s and allowed" 0 10 "$WS_A" "$F"
{ printf 'echo '; rep '{' 1000000; } > "$F"
timed "G-5 cost: 1 MB of { with a user mode is answered in 10 s and allowed" 0 10 "$WS_A" "$F"
{ printf 'echo '; rep '"' 1000000; } > "$F"
timed "G-5 cost: 1 MB of quotes with a user mode is answered in 10 s and allowed" 0 10 "$WS_A" "$F"
awk 'BEGIN { printf "echo"; for (i = 0; i < 125000; i++) printf " word%03d", i % 1000 }' > "$F"
timed "G-5 cost: a 1 MB ordinary line with a user mode is answered in 10 s and allowed" 0 10 "$WS_A" "$F"
{ printf 'echo '; rep '{' 20000; printf ' mode-baseline.sh'; } > "$F"
timed "G-5 cost: a 20 KB line naming only the plain mode's script is allowed in 10 s" 0 10 "$WS_A" "$F"
{ printf 'echo '; rep '{' 16000; printf ' agent-verify fast'; } > "$F"
timed "G-5 cost: 16 000 { then agent-verify, under the cap, is answered in 30 s and allowed" 0 30 "$WS_A" "$F"
{ printf 'echo '; rep '{' 16000; printf ' agent-verify approve-config'; } > "$F"
timed "G-5 cost: 16 000 { then agent-verify approve-config is refused in 30 s" 2 30 "$WS_A" "$F"
{ printf 'echo '; rep '{' 20000; printf ' agent-verify fast'; } > "$F"
timed "G-5 cap: a 20 KB line naming agent-verify is refused in 10 s" 2 10 "$WS_A" "$F"
if [[ "$out" == *"$W_CAP"* ]]; then ok; else bad "G-5 cap: the refusal names the line limit"; fi
{ printf 'echo '; rep '{' 300000; printf ' mode-approve-config.sh'; } > "$F"
timed "G-5 cap: 300 000 { then the script's file name is refused in 10 s" 2 10 "$WS_A" "$F"
if [[ "$out" == *"$W_CAP"* ]]; then ok; else bad "G-5 cap: the refusal names the line limit"; fi
# multibyte: 6000 characters of 3 bytes each and agent-verify: 18000 bytes, over the limit in any locale
{ printf 'echo '; for (( i = 0; i < 6000; i++ )); do printf '\342\202\254'; done; printf ' agent-verify fast'; } > "$F"
timed "G-5 cap: 6000 three-byte characters then agent-verify is refused (bytes)" 2 10 "$WS_A" "$F"
{ printf 'echo '; rep '{' 20000; printf ' agent-verify fast'; } > "$F"
timed "G-5 cap: the web mock (no user mode) doesn't cap a 20 KB line naming agent-verify" 0 10 "$WEB_A" "$F"
L4=$(L "echo $(rep a 20000)" "agent-verify fast")
printf '%s' "$L4" > "$F"
timed "G-5 cap: a 20 KB line beside a short one naming agent-verify is allowed" 0 10 "$WS_A" "$F"

# =====================================================================================================================
# 6. G-8: a command word holding an expansion as a possible scheduler or env -i
# =====================================================================================================================
R6=(
  "e=env; \$e -i $MS" "\$(echo env) -i $MS" "\$(echo at) now <<< '$MS'" "b=batch; \$b <<< '$MS'"
  "e=env; \"\$e\" -i $HS" "\${e:-env} -i $MS" "/usr/bin/a? now <<< '$MS'" "{at,now} <<< '$MS'"
  "nohup \$e -i $MS"
  "$(L "\$(echo at) now <<X" "$MS" 'X')" "$(L 'b=batch' "\"\$b\" <<'X'" "$HS" 'X')"
)
A6=(
  "\$EDITOR notes.md" "\"\$EDITOR\" notes.md; echo done" "$(L '"$EDITOR" notes.md' "echo 'the user runs $MS'")"
  "x=\$(pwd); echo 'the user runs $MS'" "echo \"\$HOME\"; echo 'the user runs $MS'"
  "git commit -m \"\$(cat <<'EOF'"$'\n'"docs: the user runs $MS"$'\n'"EOF"$'\n'")\""
  "printf '%s\n' \"\$x\" 'the user runs $MS'" "git commit -m 'docs: the user runs $MS from a shell of their own'"
)
for c in "${R6[@]}" "${A6[@]}"; do parses "G-8 expansion" "$c"; done
for c in "${R6[@]}"; do refuses "web, G-8: an expansion as the scheduler or env -i beside a user verb" "$WEB_A" "$W_G8" "$c"; done
for c in "${A6[@]}"; do allows "web, G-8: an expansion not beside a user verb, or not in command position" "$WEB_A" "$c"; done
for c in "${R6[@]:0:4}"; do refuses "workspace, G-8: an expansion as the scheduler or env -i" "$WS_A" "$W_G8" "$c"; done
# fixture: the child of $e -i has no CLAUDECODE
out=$(env "$CC=1" bash -c 'e=env; $e -i bash -c "echo [\${'"$CC"'-unset}]"')
eq "fixture: \$e -i clears $CC for the child" "$out" "[unset]"

finish

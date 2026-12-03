#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command text handed to the guard, never run
# core-0-6-2 review round 3 (findings 3, 4, 5 and 6), hooks/kit-guard-bash.sh. Driven by path ($CORE/hooks/...) as
# Claude Code drives a PreToolUse Bash hook, from a scratch repo, with tests/lib.sh's HOME. Every case is on both sides:
# the bypass refused, and a near-miss allowed.
#
#   3 (T14, R13/G-5 cost): what reaches a user mode's pattern is capped for the whole command, not per line: 48 lines
#     of 16 000 `{` then agent-verify, then a refused line, are answered in 30 s; four distinct such lines and 3000
#     distinct short lines naming agent-verify are refused for the total (32768 bytes) at once. A line repeated is
#     tried once: 200 copies of a 16 KB line and 5000 copies of agent-verify fast are allowed. A 16 KB quoted line
#     (tried twice, as written and without its quotes) and two distinct 16 KB lines are allowed. Lines naming neither
#     never reach it: 1 MB of `{`, of quotes and of `(` over many lines.
#   4 (T14, R13/G-5 quoting): the user mode's script, or agent-verify and the mode, split by quotes or backslashes
#     (x''.sh, x\.sh, a"-"b.sh, agent-verify 'mode', ag'e'nt-verify) are refused, as the run guard refuses them. A
#     fixture shows each of the script's spellings runs it. Allowed: reading it, the plain mode, a longer name.
#   5 (T14, R14/G-8): a command word that is or begins with a backtick substitution counts as a scheduler or env -i on
#     a line naming a user verb, as $( does, inside double quotes too. Allowed: backticks around a verb in a message.
#   6 (T14, R14/G-8): a ( or { after a word (other than if, then, elif, else, do, while, until, time, coproc) starts no
#     command, so the quoted text after it in a message isn't read as one: 'docs (v1,v2): <verb>', "(main, ship)",
#     "(\$n times)", '{a,b}', and the same in a heredoc message. Still refused: a subshell, a group, a case arm, if,
#     time and coproc before ( or {, bash -c '(...)', $( and a backtick in double quotes.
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
W_TOT="the limit for them is 32768 bytes in all"       # G-5's cap for the whole command
KD="$CORE/tests/mocks/workspace/kit"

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
    {session_id: "r3-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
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
# 3. G-5's cost over many lines: one cap for the whole command, a repeated line tried once
# =====================================================================================================================
F="$WORK/big.txt"
B16=$(rep '{' 16000)
{ for (( i = 0; i < 48; i++ )); do printf '%s agent-verify\n' "$B16"; done; printf 'agent-verify approve-config'; } > "$F"
timed "G-5 lines: 48 lines of 16 000 { then agent-verify, then agent-verify approve-config, refused in 30 s" 2 30 "$WS_A" "$F"
{ for (( i = 0; i < 48; i++ )); do printf '%s agent-verify\n' "$B16"; done; printf 'agent-verify fast'; } > "$F"
timed "G-5 lines: 48 copies of a 16 KB line naming agent-verify are tried once, allowed in 30 s" 0 30 "$WS_A" "$F"
{ for (( i = 0; i < 200; i++ )); do printf 'echo %s agent-verify fast\n' "$B16"; done; } > "$F"
timed "G-5 lines: 200 copies of a 16 KB line naming agent-verify, allowed in 30 s" 0 30 "$WS_A" "$F"
{ for (( i = 0; i < 4; i++ )); do printf 'echo %s agent-verify fast %d\n' "$B16" "$i"; done; } > "$F"
timed "G-5 total: four distinct 16 KB lines naming agent-verify are refused for the total in 10 s" 2 10 "$WS_A" "$F" "$W_TOT"
{ for (( i = 0; i < 195; i++ )); do printf 'echo %s agent-verify fast %d\n' "$B16" "$i"; done; } > "$F"
timed "G-5 total: 195 distinct 16 KB lines naming agent-verify are refused in 10 s" 2 10 "$WS_A" "$F" "$W_TOT"
{ for (( i = 0; i < 4; i++ )); do printf 'echo %s mode-approve-config.sh %d\n' "$B16" "$i"; done; } > "$F"
timed "G-5 total: four distinct 16 KB lines naming the script are refused in 10 s" 2 10 "$WS_A" "$F" "$W_TOT"
{ for (( i = 0; i < 3000; i++ )); do printf 'agent-verify fast # %d\n' "$i"; done; } > "$F"
timed "G-5 total: 3000 distinct short lines naming agent-verify are refused in 10 s" 2 10 "$WS_A" "$F" "$W_TOT"
{ for (( i = 0; i < 5000; i++ )); do printf 'agent-verify fast\n'; done; } > "$F"
timed "G-5 lines: 5000 copies of agent-verify fast are allowed in 30 s" 0 30 "$WS_A" "$F"
{ printf 'echo %s agent-verify fast\n' "$(rep '{' 15000)"; printf 'echo %s agent-verify lint\n' "$(rep '{' 15000)"; } > "$F"
timed "G-5 total: two distinct 15 KB lines naming agent-verify (30 KB in all) are allowed in 30 s" 0 30 "$WS_A" "$F"
{ printf 'echo "%s" agent-verify fast' "$(rep a 16000)"; } > "$F"
timed "G-5 total: a 16 KB quoted line naming agent-verify, tried as written and without quotes, is allowed" 0 30 "$WS_A" "$F"
{ printf 'echo "%s" agent-verify approve-config' "$(rep a 16000)"; } > "$F"
timed "G-5: a 16 KB quoted line running agent-verify approve-config is refused" 2 30 "$WS_A" "$F" "$W_G5"
{ printf 'echo %s agent-ver""ify fast' "$(rep a 20000)"; } > "$F"
timed "G-5 cap: a 20 KB line naming agent-verify only without its quotes is refused for its length" 2 10 "$WS_A" "$F" "$W_CAP"
{ printf 'echo '; rep "'" 1000000; printf ' agent-verify fast'; } > "$F"
timed "G-5 cap: 1 MB of quotes then agent-verify is refused in 10 s" 2 10 "$WS_A" "$F" "$W_CAP"
{ for (( i = 0; i < 1000; i++ )); do printf 'echo %s\n' "$(rep '{' 1000)"; done; } > "$F"
timed "G-5 cost: 1 MB of { over 1000 lines, naming neither, is allowed in 10 s" 0 10 "$WS_A" "$F"
{ for (( i = 0; i < 1000; i++ )); do printf 'echo %s\n' "$(rep '"' 1000)"; done; printf 'agent-verify fast'; } > "$F"
timed "G-5 cost: 1 MB of quotes over 1000 lines, then agent-verify fast, is allowed in 10 s" 0 10 "$WS_A" "$F"
{ for (( i = 0; i < 1000; i++ )); do printf 'echo "%s"\n' "$(rep '(' 1000)"; done; printf 'agent-verify fast'; } > "$F"
timed "G-5 cost: 1 MB of quoted ( over 1000 lines, then agent-verify fast, is allowed in 30 s" 0 30 "$WS_A" "$F"
{ for (( i = 0; i < 2000; i++ )); do printf 'echo "a %s" # %d\n' "$MBN" "$i"; done; printf 'agent-verify fast'; } > "$F"
timed "G-5 cost: 2000 quoted lines naming no key, then agent-verify fast, are allowed in 30 s" 0 30 "$WS_A" "$F"
{ printf 'echo '; rep '{' 20000; printf ' agent-verify fast'; } > "$F"
timed "G-5: the web mock (no user mode) still doesn't cap a 20 KB line naming agent-verify" 0 10 "$WEB_A" "$F"

# =====================================================================================================================
# 4. G-5: the script's file name, or agent-verify and the mode, split by quotes or backslashes
# =====================================================================================================================
R4S=(
  "bash $KD/mode-approve-config''.sh" "bash $KD/mode-approve-config\\.sh" "bash $KD/mode-approve\"-\"config.sh"
  "bash $KD/mode-appr\\ove-config.sh --yes" "bash \"$KD\"/mode-approve'-'config.sh" "$KD/mode-approve-config\"\".sh"
  "echo x; sh $KD/'mode'-approve-config.sh" "$(L 'echo start' "env X=1 bash $KD/mode-approve-con''fig.sh")"
)
R4A=(
  "agent-verify 'approve-config'" "agent-verify approve\"\"-config" "ag'e'nt-verify approve-config"
  "\"agent\"-verify approve-config --yes" "agent-verify approve\\-config"
)
A4=(
  "cat $KD/mode-approve-config''.sh" "bash $KD/mode-baseline''.sh" "bash $KD/mode-approve-config''.sh.bak"
  "agent-verify 'fast'" "echo \"agent-verify\" fast" "git commit -m 'docs: the user runs mode-approve-config.sh'"
  "grep -n 'approve-config' $KD/adapter.conf" "bash $KD/xmode-approve''-config.sh"
)
for c in "${R4S[@]}" "${R4A[@]}" "${A4[@]}"; do parses "G-5 quoting" "$c"; done
for c in "${R4S[@]}" "${R4A[@]}"; do refuses "workspace, G-5: the user mode split by quotes or backslashes" "$WS_A" "$W_G5" "$c"; done
for c in "${A4[@]}"; do allows "workspace, G-5: reading the script, another mode or script" "$WS_A" "$c"; done
n=0
for c in "${R4S[@]:0:6}"; do
  rm -f "$WORK/mark"; MOCK_MODE_MARK="$WORK/mark" bash -c "$c" >/dev/null 2>&1; [[ -e "$WORK/mark" ]] && n=$((n + 1))
done
eq "fixture: each split spelling of the script runs it" "$n" 6
for c in "${R4S[@]:0:3}"; do allows "web, G-5: no user mode, the same lines pass" "$WEB_A" "$c"; done

# =====================================================================================================================
# 5. G-8: a backtick substitution as the command word
# =====================================================================================================================
R5=(
  "\`echo env\` -i $MS" "\`echo at\` now <<< '$MS'" "\`printf batch\` <<< '$MS'" "\"\`echo at\`\" now <<< '$MS'"
  "e\`echo nv\` -i $MS" "nohup \`echo at\` now <<< '$MS'" "echo x; \`echo env\` -i $HS" "\`echo env\` - $MS"
  "$(L "\`echo at\` now <<X" "$MS" 'X')" "x=1 \`echo env\` -i $MS"
)
A5=(
  "git commit -m 'docs: \`$MS\` is the user command'" "git commit -m \"docs: see \\\`$MS\\\`\""
  "echo \"built \`date\`\" && echo 'the user runs $MS'" "x=\`date\`; echo 'the user runs $MS'"
  "git commit -m \"\$(cat <<'EOF'"$'\n'"docs: \`$MS\` reads its plan"$'\n'"- \`at\` is not involved"$'\n'"EOF"$'\n'")\""
  "\`echo env\` -i ls"
)
for c in "${R5[@]}" "${A5[@]}"; do parses "G-8 backtick" "$c"; done
for c in "${R5[@]}"; do refuses "web, G-8: a backtick substitution as the scheduler or env -i beside a user verb" "$WEB_A" "$W_G8" "$c"; done
for c in "${A5[@]}"; do allows "web, G-8: a backtick not in command position, or not beside a user verb" "$WEB_A" "$c"; done
out=$(env "$CC=1" bash -c 'e`echo nv` -i bash -c "echo [\${'"$CC"'-unset}]"')
eq "fixture: e\`echo nv\` -i clears $CC for the child" "$out" "[unset]"

# =====================================================================================================================
# 6. G-8: a ( or { after a word starts no command
# =====================================================================================================================
A6=(
  "git commit -m 'docs (v1,v2): explain $MS'" "git commit -m \"feat(T4): $MS reads its plan (main, ship)\""
  "git commit -m \"fix: $MS retries (\\\$n times)\"" "git commit -m 'docs {a,b}: $MS'"
  "git commit -m \"T4 (R6, R13): $MS\"" "git commit -m 'docs: x(\$n, *) $MS'"
  "git commit -m \"\$(cat <<'EOF'"$'\n'"docs (v1,v2): explain $MS"$'\n'"retries (\$n times), see {a,b} and (main, ship)"$'\n'"EOF"$'\n'")\""
  "echo 'the user runs $MS (in a shell of their own, \$HOME/x)'"
  "case x in (a) echo '$MS (a,b)';; esac"
)
R6=(
  "(at now <<< '$MS')" "{ at now <<< '$MS'; }" "if (at now <<< '$MS'); then :; fi" "time (at now <<< '$MS')"
  "bash -c '(at now <<< \"$MS\")'" "sh -c '(env -i $MS)'" "case x in a) at now <<< '$MS';; esac"
  "case x in (a) at now <<< '$MS';; esac" "coproc X (at now <<< '$MS')" "echo \"\$(at now <<< '$MS')\""
  "\"\$(echo env)\" -i $MS" "echo 'a' \"(b)\"; (at now <<< '$MS')" "f() (at now <<< '$MS'); f"
  "while (\$b <<< '$MS'); do break; done" "echo x && { \$e -i $MS; }" "x=1; (b=batch; \$b <<< '$MS')"
  "echo x (y) z; (at now <<< '$MS')" "then=1; then (at now <<< '$MS')"
)
for c in "${A6[@]}" "${R6[@]:0:16}"; do parses "G-8 paren" "$c"; done
for c in "${A6[@]}"; do allows "web, G-8: quoted text after a ( or { isn't a command" "$WEB_A" "$c"; done
for c in "${R6[@]}"; do refuses "web, G-8: a subshell, group or case arm running a scheduler beside a user verb" "$WEB_A" "$W_G8" "$c"; done
# with CLAUDECODE named, the message's verb is still a mention, not a run
allows "web, G-8: a message naming $CC beside (a,b) and a verb" "$WEB_A" "git commit -m 'docs (a,b): $MS keeps $CC'"
refuses "web, G-8: env -i inside a quoted subshell" "$WEB_A" "$W_G8" "bash -c 'x; (env -i $MS)'"

# ---- G-8 cost after the change: one awk pass over 1 MB inputs ----------------------------------------------------------
{ printf 'git commit -m "'; for (( i = 0; i < 100000; i++ )); do printf 'a (b, '; done; printf '%s"' "$MS"; } > "$F"
timed "G-8 cost: a 600 KB quoted message of 'a (b,' naming a verb is allowed in 30 s" 0 30 "$WEB_A" "$F"
{ printf 'echo '; for (( i = 0; i < 200000; i++ )); do printf '`a` '; done; printf '%s' "$MS"; } > "$F"
timed "G-8 cost: 800 KB of \`a\` pairs naming a verb is answered in 30 s" 0 30 "$WEB_A" "$F"
{ printf 'echo '; rep '`' 16000; printf ' %s' "$MS"; } > "$F"
timed "G-8 cost: 16 000 backticks naming a verb are answered in 30 s" 0 30 "$WEB_A" "$F"
{ printf 'echo "'; rep '{' 1000000; printf '" %s' "$MS"; } > "$F"
timed "G-8 cost: 1 MB of quoted { naming a verb is allowed in 30 s" 0 30 "$WEB_A" "$F"

finish

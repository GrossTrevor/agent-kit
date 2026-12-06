#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command text handed to the guard, never run
# core-0-6-2 review fix round (findings 1, 4, 5 and 6, shell-guard part), hooks/kit-guard-bash.sh and lib/kit-rules.sh.
# Driven by path ($CORE/hooks/...) as Claude Code drives a PreToolUse Bash hook, from a kit repo and from a directory
# outside any repo, with tests/lib.sh's HOME. Every case is on both sides: the bypass refused, and a near-miss allowed.
#
#   1 (T14, R15/G-9): the env-file rule's heredoc skip stops at a kept line that could end a body where bash doesn't:
#     a heredoc of its own (<<X, <<-X, <<'X', 3<<X, 0<<X, <<<), a redirection, a glob, or history turned on (a later
#     !! reruns a dropped body's words). Fixtures show bash running the skipped line for both layouts.
#     Allowed: D-1 A's cat heredocs after plain lines (mkdir, set -euo pipefail, cd, if ! test), and git add after.
#   4 (T6, G-8 cost): the reviewer's 192 KB command gets its answer within 30 s; a 128 KB command naming a user verb
#     beside 25000 (env and a 512 KB one (fewer, longer lines) too. A large command naming moab isn't refused for size.
#     At 1 MB and more: the reviewer's command, distinct ;env and $( segments, sudo export repeated (each export's words
#     read once), and a 2 MB word after the verb (no ${x%%...} on a long word), each well inside its limit.
#   5b: G-8's cases again under mawk and busybox awk where installed (a note says when one isn't), and with an awk that
#     fails: a command with a quote, a backslash or a name is refused, one with none passes.
#   5 (T6, R14/G-8): CLAUDECODE cleared or un-exported every other way (env --unset/--u.../-vu/-/--ig, env by path,
#     env NAME=, export -n, export NAME=, declare/typeset/local +x, unset -v, a quoted or split name, unset $V, bash -c,
#     eval, env -S, a function), also across lines (unset, export -n or printf -v on one line, the verb on a later one,
#     run directly, piped into bash, in a here-string or a heredoc into bash), and $( ), ( ), at by path; the verb not
#     written out (a function's "$@", $M, eval $x, $(echo ...), a backtick, xargs -I{}) or behind script, watch or find;
#     a heredoc piped into at. Fixtures show the child never sees CLAUDECODE. Allowed: mentions in commit messages and
#     greps (also beside $HOME or $PATH), unset FOO beside a mention, a verb that isn't the user's with CLAUDECODE
#     cleared, a cat heredoc whose body mentions both.
#     Also refused: the verb spelled with quotes, a backslash, ${IFS}, a glob, braces or $'\x..'; run behind sudo, su,
#     runuser, doas, setpriv or exec -c (they reset the environment); a name built at run time (local $n, export "$n"=,
#     read "$n", printf -v "$n", declare "$n"=, mapfile "$n"); alias and hash -p. Allowed: printf and read of fixed
#     names, a [ -n "$CLAUDECODE" ] test, sudo and exec -c beside a mention.
#   6 (T6, R13/G-5): the workspace mock's user mode script by any spelling of its path (<kit>/./x, <mocks>//kit/x,
#     cd <kit> && bash ./x, ./x, "$K"/x, '<kit>'/'x', ../kit/x). Allowed: reading it, the plain mode's script.
# Env-file names and the user's verbs are built from pieces (E, HWN, MBN): the session's own guards read command lines.
# Every command is checked to parse as bash (bash -n). Synthetic data only; needs no git history of this repo. Scratch
# branches: trunk. SHOW=1 prints each run.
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
TAB=$'\t' NL=$'\n'
E=".e""nv" EL=".e""nv.local"
HWN="haw""thorne" MBN="mo""ab"
W_ENV="holds secrets"                                  # the env-file rule's message
W_G8="CLAUDECODE cleared or set"                       # G-8's message
W_G5="the user's own verify mode approve-config"       # G-5's message, for the workspace mock's user mode

# ---- Trees ------------------------------------------------------------------------------------------------------------
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
RW="$WORK/web/repo"
new_git "$RW" trunk; mkdir -p "$RW/.kit" "$RW/docs"
printf 'SPECS_DIR=docs/specs\nBASE_BRANCH=trunk\n' > "$RW/.kit/mock.conf"
printf '%s\n' .agent/ .claude/worktrees/ > "$RW/.git/info/exclude"
printf '# notes\n' > "$RW/docs/notes.md"; commit "$RW" kit
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W/.wskit/kit.conf"
for r in a b; do
  new_git "$W/src/$r" trunk; printf 'export const %s = 1;\n' "$r" > "$W/src/$r/app.js"
  printf '.claude/worktrees/\n' > "$W/src/$r/.git/info/exclude"; commit "$W/src/$r" app
done
NOREPO="$WORK/norepo"; mkdir -p "$NOREPO"

# ---- Helpers ----------------------------------------------------------------------------------------------------------
hrc=0 sout="" secs=0
guard() {  # guard <adapter> <dir> <command>: the bash guard from <dir> under timeout 120; stderr in out, seconds in secs
  local a=$1 d=$2 s
  printf '%s' "$3" > "$WORK/cmd.txt"
  jq -cn --rawfile c "$WORK/cmd.txt" --arg cwd "$d" '
    {session_id: "review-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}' > "$WORK/pay.json" || exit 2
  s=$EPOCHSECONDS
  ( cd "$d" && timeout 120 env KIT_ADAPTER="$a" "$BGUARD" <"$WORK/pay.json" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  secs=$(( EPOCHSECONDS - s ))
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ guard (%d chars, %d s) <<< %s\nexit %s\n%s\n' "${#3}" "$secs" "${3:0:300}" "$hrc" "$out"; fi
  return 0
}
where() { printf '%s' "${1#"$WORK"/}"; }
shown() { local s=${1:0:240}; s=${s//$'\n'/⏎}; printf '%s' "${s//$'\t'/→}"; }
refuses() {  # refuses <label> <adapter> <dir> <message> <command>: exit 2 with <message>
  guard "$2" "$3" "$5"
  if [[ "$hrc" == 2 && "$out" == *"$4"* ]]; then ok
  else out="exit $hrc"$'\n'"$out${sout:+$'\n'stdout: $sout}"; bad "$1 (from $(where "$3")): refused ($4): $(shown "$5")"; fi
}
allows() {  # allows <label> <adapter> <dir> <command>
  guard "$2" "$3" "$4"
  if [[ "$hrc" == 0 ]]; then ok
  else out="exit $hrc"$'\n'"$out${sout:+$'\n'stdout: $sout}"; bad "$1 (from $(where "$3")): allowed: $(shown "$4")"; fi
}
parses() { if out=$(bash -n -c "$2" 2>&1); then ok; else bad "fixture ($1): bash parses: $(shown "$2")"; fi; }
L() { local IFS=$'\n'; printf '%s' "$*"; }  # L <line>...: the lines joined by newlines

# =====================================================================================================================
# 1. G-9: a kept line that could end a dropped body where bash doesn't
# =====================================================================================================================
R1=(
  "$(L 'true <<X' "cat > f <<'Y'" 'X' "cat $E" 'Y')"
  "$(L 'true <<X' "cat > f <<'Y'" 'X' "source $E" 'Y')"
  "$(L ': <<-X' "cat > f <<'Y'" "${TAB}X" "grep KEY $EL" 'Y')"
  "$(L "true <<'X'" "cat > f <<'Y'" 'X' "cat $E" 'Y')"
  "$(L 'exec 3<<X' "cat > f <<'Y'" 'X' "cat $E" 'Y')"
  "$(L 'true 0<<X' "cat > f <<'Y'" 'X' "cat $E" 'Y')"
  "$(L 'cat <<< x' "cat > f <<'Y'" "cat $E" 'Y')"
  "$(L 'set -o history -o histexpand' "cat > f <<'Y'" "cat $E" 'Y' '!!:5-$')"
  "$(L 'set -o histor? -o histexpan?' "cat > f <<'Y'" "cat $E" 'Y' '!!:5-$')"
  "$(L 'mkdir -p docs' 'set -o history' "cat > f <<'Y'" "cat $E" 'Y' 'set -H' '!!:5-$')"
)
A1=(
  "$(L 'mkdir -p docs' "cat > docs/brief.md <<'EOF'" "Never read $E files; use $E.example." 'EOF')"
  "$(L 'set -euo pipefail' "cat > docs/brief.md <<'EOF'" "Never read $E files." 'EOF' 'git add docs/brief.md')"
  "$(L "cat > docs/a.md <<'EOF'" "Never read $E files." 'EOF' 'mkdir -p docs/b && cd docs/b' "tee c.md <<'END' >/dev/null" "cat $EL" 'END')"
  "$(L 'if ! test -d docs; then mkdir docs; fi' "cat > docs/brief.md <<'EOF'" "Keep $EL out of commits." 'EOF')"
)
for c in "${R1[@]}" "${A1[@]}"; do parses "G-9" "$c"; done
# Fixtures: bash runs the line the old skip dropped, in the outer-heredoc layout and in the history layout.
mkdir -p "$WORK/sem"; printf 'MARKER\n' > "$WORK/sem/m.txt"
out=$(cd "$WORK/sem" && bash -c "$(L 'true <<X' "cat > f <<'Y'" 'X' 'cat m.txt' 'Y')" 2>/dev/null)
eq "fixture: an outer heredoc closing in the cat body runs the next line" "$out" "MARKER"
out=$(cd "$WORK/sem" && bash -c "$(L 'set -o history -o histexpand' "cat > f <<'Y'" 'cat m.txt' 'Y' '!!:5-$')" 2>/dev/null)
eq "fixture: with history on, !!:5-\$ reruns the dropped body's words" "$out" "MARKER"

# =====================================================================================================================
# 5. G-8: CLAUDECODE cleared or un-exported, the user's verb run
# =====================================================================================================================
MS="$MBN start c1" HS="$HWN start"
R5=(
  "env --unset CLAUDECODE $MS" "env --unset=CLAUDECODE $MS" "env --un CLAUDECODE $MS" "env --u=CLAUDECODE $MS"
  "env -vu CLAUDECODE $MS" "env -uCLAUDECODE $MS" "env - $MS" "env --ig $MS" "env CLAUDECODE= $MS"
  "/usr/bin/env -u CLAUDECODE $MS" "sudo -u root env -u CLAUDECODE $MS" "nohup env -i PATH=/bin $MS &"
  "export -n CLAUDECODE; $MS" "export CLAUDECODE=; $MS" "declare +x CLAUDECODE; $HS" "typeset +x CLAUDECODE; $HS"
  "f() { local +x CLAUDECODE; $HS; }; f" "unset -v CLAUDECODE; $MS" "unset \"CLAUDECODE\"; $MS" "unset CLAUDE''CODE; $MS"
  "unset \$V; $MS" "bash -c 'unset CLAUDECODE; $MS'" "eval 'unset CLAUDECODE; $MS'" "env -S '-u CLAUDECODE $MS'"
  "(export -n CLAUDECODE; $MBN resume c1)" "x=\$(env -u CLAUDECODE $MS)" "/usr/bin/at now <<< '$HS'"
  "$(L 'unset CLAUDECODE' "$MS")" "$(L 'export -n CLAUDECODE' "$HS")" "$(L "printf -v CLAUDECODE ''" "$MS")"
  "$(L 'V=CLAUDECODE' 'unset $V' "$MS")" "$(L 'unset CLAUDECODE' "echo '$MS' | bash")"
  "$(L 'unset CLAUDECODE' "bash <<< '$MS'")" "$(L 'export -n CLAUDECODE' "bash -c \"$HS\"")"
  "$(L 'unset CLAUDECODE' "bash <<'X'" "$MS" 'X')"
  # the verb not written out, or behind a wrapper outside the first list
  "m() { $MBN \"\$@\"; }; unset CLAUDECODE; m start c1" "$(L "M=$MBN" 'unset CLAUDECODE' '$M start c1')"
  "$(L 'unset CLAUDECODE' "x='$MS'" 'eval $x')" "$(L 'unset CLAUDECODE' "\$(echo $MBN) start c1")"
  "$(L 'unset CLAUDECODE' "\`echo $MBN\` start c1")" "$(L 'unset CLAUDECODE' "script -qc '$MS' /dev/null")"
  "$(L 'unset CLAUDECODE' "watch -n 1 $MS")" "$(L 'unset CLAUDECODE' "echo start | xargs -I{} $MBN {} c1")"
  "$(L 'unset CLAUDECODE' "find . -maxdepth 0 -exec $MS \\;")" "$(L 'cat <<X | at now' "$MS" 'X')"
)
A5=(
  "git commit -m 'G-8: env --unset CLAUDECODE, export -n CLAUDECODE and declare +x CLAUDECODE before $MBN start are refused'"
  "git commit -m '$MBN start: refuse when CLAUDECODE is cleared'"
  "git commit -m 'docs: the user runs $MS' && unset FOO"
  "grep -rn 'export -n CLAUDECODE' docs; grep -rn '$MBN start' docs"
  "$(L "grep -rn '$MBN start' docs" 'grep -rn CLAUDECODE docs')"
  "export -n CLAUDECODE; $HWN status" "CLAUDECODE= $HWN status" "env --unset CLAUDECODE $MBN status c1"
  "$(L "cat > docs/notes.md <<'X'" "The user runs $MS from their own shell, where CLAUDECODE is unset." 'X')"
  "$(L 'unset CLAUDECODE' "echo 'the user runs $HS'")"
  "git commit -m \"docs: $MS needs CLAUDECODE unset; see \\\$HOME\""
  "echo \"\$PATH\"; git commit -m '$MBN: refuse when CLAUDECODE is cleared'"
)
for c in "${R5[@]}" "${A5[@]}"; do parses "G-8" "$c"; done
# Fixtures: each way below hides CLAUDECODE from the child (lib/moab/campaign.sh and lib/hawthorne/session.sh read only
# whether it is non-empty).
CH='bash -c "echo [\${CLAUDECODE:-}]"'
for c in "export -n CLAUDECODE; $CH" "declare +x CLAUDECODE; $CH" "unset \"CLAUDE\"''\"CODE\"; $CH" "env --unset CLAUDECODE $CH" \
  "env --u=CLAUDECODE $CH" "env -uCLAUDECODE $CH" "env - $CH" "printf -v CLAUDECODE ''; $CH"; do
  out=$(CLAUDECODE=1 bash -c "$c" 2>&1)
  eq "fixture: the child doesn't see CLAUDECODE: $c" "$out" "[]"
done

# The verb spelled so the plain text doesn't hold it (quotes, a backslash, an expansion, a glob, braces), wrappers that
# reset the environment (sudo, su, runuser, doas, setpriv, exec -c), a name built at run time (local $n, export "$n"=,
# read "$n", printf -v "$n", declare "$n"=, mapfile "$n"), and a name bound to the command (alias, hash -p).
R5B=(
  "unset CLAUDECODE; mo''ab start c1" "unset CLAUDECODE; m\\oab start c1" "unset CLAUDECODE; $MBN\${IFS}start c1"
  "unset CLAUDECODE; {$MBN,start,c1}" "unset CLAUDECODE; mo?b start c1" "unset CLAUDECODE; /usr/*/$MBN start c1"
  "unset CLAUDECODE; \$'\\x6d'oab start c1" "env -u CLAUDECODE \"${HWN:0:3}\"'${HWN:3}' start"
  "exec -c $MS" "exec -cl $MS" "sudo $MS" "sudo -u root $MS" "su -c '$MS' root" "runuser -u u -- $HS" "doas $HS"
  "setpriv --reset-env $MS" "/usr/bin/sudo -E $HS" "M=$MBN; sudo \$M start c1"
  "$(L 'n=CLAUDE; n+=CODE' "f() { local \$n; $MS; }; f")" "$(L 'n=CLAUDE; n+=CODE' "export \"\$n\"=; $MS")"
  "$(L 'n=CLAUDE; n+=CODE' "read -r \"\$n\" </dev/null; $MS")" "$(L 'n=CLAUDE; n+=CODE' "printf -v \"\$n\" ''; $MS")"
  "$(L 'n=CLAUDE; n+=CODE' "declare \"\$n\"=''" "$MS")" "$(L 'n=CLAUDE; n+=CODE' "mapfile -t \"\$n\" </dev/null" "$HS")"
  "$(L 'shopt -s expand_aliases' "alias m=$MBN" 'unset CLAUDECODE' 'm start c1')"
  "$(L "hash -p /usr/local/bin/$MBN m" 'unset CLAUDECODE' 'm start c1')"
)
A5B=(
  "git commit -m 'sudo $MS and exec -c $MS are refused'"
  "$(L "printf '%s\\n' \"\$x\"" "echo 'the user runs $MS'")"
  "$(L 'read -r line < docs/notes.md' "echo 'the user runs $MS'")"
  "[ -n \"\${CLAUDECODE:-}\" ] && echo 'the user runs $MS from their own shell'"
  "sudo -n true; echo 'see $MBN status'" "exec -c env" "echo 'a quoted word'; ls -la"
  "printf -v line '%s' x; echo 'the user runs $MS'"
)
for c in "${R5B[@]}" "${A5B[@]}"; do parses "G-8 spellings" "$c"; done

# =====================================================================================================================
# 6. G-5: the user mode's script by any spelling of its path (the workspace mock marks approve-config user)
# =====================================================================================================================
K="$CORE/tests/mocks/workspace/kit"
if [[ -x "$K/mode-approve-config.sh" && -x "$K/mode-baseline.sh" ]]; then ok; else out=$K; bad "fixture: the workspace mock's mode scripts exist"; fi
R6=(
  "bash $K/mode-approve-config.sh" "bash $K/./mode-approve-config.sh" "bash ${K%/kit}//kit/mode-approve-config.sh"
  "cd $K && bash ./mode-approve-config.sh" "cd $K && ./mode-approve-config.sh" "cd $K; sh mode-approve-config.sh --yes"
  "K=$K; bash \"\$K\"/mode-approve-config.sh" "sh '$K'/'mode-approve-config.sh'" "cd $K/../src && bash ../kit/mode-approve-config.sh"
  "env -u CLAUDECODE $K/../kit/mode-approve-config.sh"
)
A6=("cat $K/mode-approve-config.sh" "grep -n approve $K/mode-approve-config.sh" "ls $K" "bash $K/mode-baseline.sh"
  "git log -- $K/mode-approve-config.sh")
for c in "${R6[@]}" "${A6[@]}"; do parses "G-5" "$c"; done

# ---- Runs -------------------------------------------------------------------------------------------------------------
for d in "$RW" "$NOREPO"; do
  for c in "${R1[@]}"; do refuses "web, G-9: a kept line that could end a dropped body" "$WEB_A" "$d" "$W_ENV" "$c"; done
  for c in "${A1[@]}"; do allows "web, G-9: D-1 A's cat heredoc after plain lines" "$WEB_A" "$d" "$c"; done
  for c in "${R5[@]}"; do refuses "web, G-8: CLAUDECODE cleared or un-exported" "$WEB_A" "$d" "$W_G8" "$c"; done
  for c in "${A5[@]}"; do allows "web, G-8: a mention or a verb that isn't the user's" "$WEB_A" "$d" "$c"; done
done
for d in "$RW" "$NOREPO"; do
  for c in "${R5B[@]}"; do refuses "web, G-8: the verb or the name spelled another way, or the environment reset" "$WEB_A" "$d" "$W_G8" "$c"; done
  for c in "${A5B[@]}"; do allows "web, G-8: a mention, or a printf or read naming no variable at run time" "$WEB_A" "$d" "$c"; done
done
for d in "$W" "$NOREPO"; do
  for c in "${R1[@]:0:3}"; do refuses "workspace, G-9: a kept line that could end a dropped body" "$WS_A" "$d" "$W_ENV" "$c"; done
  for c in "${R5[@]:0:4}" "${R5[@]:27:4}" "${R5[@]:35:4}"; do refuses "workspace, G-8: CLAUDECODE cleared or un-exported" "$WS_A" "$d" "$W_G8" "$c"; done
  for c in "${A5[@]:0:4}"; do allows "workspace, G-8: a mention" "$WS_A" "$d" "$c"; done
  for c in "${R6[@]}"; do refuses "workspace, G-5: the user mode's script by another spelling" "$WS_A" "$d" "$W_G5" "$c"; done
  for c in "${A6[@]}"; do allows "workspace, G-5: reading the script, or the plain mode's" "$WS_A" "$d" "$c"; done
done

# =====================================================================================================================
# 5b. G-8 under other awks (mawk, busybox awk, where installed), and fail-closed when awk breaks
# =====================================================================================================================
mkdir -p "$WORK/awkbin"
for a in mawk busybox; do
  p=$(command -v "$a" 2>/dev/null) || { printf '# %s is not installed: the G-8 run under it did not happen\n' "$a"; continue; }
  if [[ "$a" == busybox ]]; then printf '#!/bin/sh\nexec %s awk "$@"\n' "$p" > "$WORK/awkbin/awk"
  else printf '#!/bin/sh\nexec %s "$@"\n' "$p" > "$WORK/awkbin/awk"; fi
  chmod +x "$WORK/awkbin/awk"
  for c in "${R5[@]:0:6}" "${R5[@]:27:6}" "${R5B[@]:0:9}"; do
    PATH="$WORK/awkbin:$PATH" refuses "web under $a, G-8: CLAUDECODE cleared" "$WEB_A" "$NOREPO" "$W_G8" "$c"
  done
  for c in "${A5[@]:0:5}" "${A5B[@]}"; do PATH="$WORK/awkbin:$PATH" allows "web under $a, G-8: a mention" "$WEB_A" "$NOREPO" "$c"; done
done
printf '#!/bin/sh\nexit 3\n' > "$WORK/awkbin/awk"; chmod +x "$WORK/awkbin/awk"
W_G8X="can't read this command for its Hawthorne and Moab check"
for c in "echo 'hi'" "git commit -m \"$MBN status\"" "ls \\"; do
  PATH="$WORK/awkbin:$PATH" refuses "web with a broken awk: a quote, a backslash or a name refuses" "$WEB_A" "$NOREPO" "$W_G8X" "$c"
done
PATH="$WORK/awkbin:$PATH" allows "web with a broken awk: a command with no quote, backslash or name passes" "$WEB_A" "$NOREPO" "ls -la docs"

# =====================================================================================================================
# 4. G-8's cost: linear, no length limit
# =====================================================================================================================
big() {  # big <head> <filler> <bytes per line> <lines> [<last line>]: lines of <head> then <filler>
  local h=$1 f=$2 b=$3 n=$4 l c="" i
  l=$h; while (( ${#l} + ${#f} <= b )); do l+=$f; done
  for (( i = 0; i < n; i++ )); do c+="$l$NL"; done
  printf '%s%s' "$c" "${5:-true}"
}
timed() {  # timed <label> <want exit> <limit s> <adapter> <command>
  guard "$4" "$RW" "$5"
  if [[ "$hrc" == "$2" ]] && (( secs <= $3 )); then ok
  else out="exit $hrc after $secs s (wanted exit $2 within $3 s)"$'\n'"$out"; bad "$1"; fi
}
C=$(big "$MBN x" ";at <<" 192000 1 "cat $E")
timed "G-8 cost: the reviewer's 192 KB command (a verb-like word, 32000 ;at <<, then the env read) is refused in 30 s" 2 30 "$WEB_A" "$C"
C=$(big "$MS" "(env " 16000 8)
timed "G-8 cost: 128 KB of (env beside a user verb is answered in 30 s and allowed" 0 30 "$WEB_A" "$C"
C=$(big "$MS" "(unset " 64000 8)
timed "G-8 cost: 512 KB of (unset beside a user verb, in 8 lines, is answered in 60 s and allowed" 0 60 "$WEB_A" "$C"
C=$(big "printf '%s\n' '$MBN status'" "; echo x" 16000 16)
timed "G-8 cost: a 256 KB command naming $MBN isn't refused for its size" 0 60 "$WEB_A" "$C"
C=$(big "$MS" "\$(" 16000 8 "unset CLAUDECODE")
timed "G-8 cost: 128 KB of \$( beside a user verb, then unset CLAUDECODE, is refused in 30 s" 2 30 "$WEB_A" "$C"
if [[ "$out" == *"$W_G8"* ]]; then ok; else bad "G-8 cost: the last case is refused by G-8"; fi
# 1 MB and more, built with awk (a bash loop that appends would itself cost more than linear).
C=$(awk -v m="$MBN" -v e="$E" 'BEGIN { printf "%s x", m; for (i = 0; i < 166666; i++) printf ";at <<"; printf "\ncat %s", e }')
timed "G-8 cost: the reviewer's command at 1 MB is refused in 60 s" 2 60 "$WEB_A" "$C"
C=$(awk -v m="$MS" 'BEGIN { printf "%s", m; for (i = 0; i < 110000; i++) printf ";env a%d", i; printf "\nunset CLAUDECODE" }')
timed "G-8 cost: 1.2 MB of distinct ;env segments beside a user verb, then unset CLAUDECODE, is refused in 60 s" 2 60 "$WEB_A" "$C"
if [[ "$out" == *"$W_G8"* ]]; then ok; else bad "G-8 cost: the last case is refused by G-8"; fi
C=$(awk -v m="$MS" 'BEGIN { printf "%s", m; for (i = 0; i < 130000; i++) printf "$(a%d ", i }')
timed "G-8 cost: 1.2 MB of distinct \$( segments beside a user verb is answered in 60 s and allowed" 0 60 "$WEB_A" "$C"
C=$(awk -v m="$MS" 'BEGIN { printf "%s;", m; for (i = 0; i < 83333; i++) printf "sudo export " }')
timed "G-8 cost: 1 MB of sudo export (each export's words read once) is answered in 60 s and allowed" 0 60 "$WEB_A" "$C"
C=$(awk -v m="$MBN" 'BEGIN { printf "%s ", m; for (i = 0; i < 2000000; i++) printf "a" }')
timed "G-8 cost: a 2 MB word after $MBN (no \${x%%...} on it) is answered in 20 s and allowed" 0 20 "$WEB_A" "$C"

finish

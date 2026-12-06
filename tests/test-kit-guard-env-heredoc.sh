#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command text handed to the guard, never run
# core-0-6-2 T14 (tasks.md T13; R15, design.md §2 G-9, decisions.md D-1 A): the shell guard's env-file rule
# (hooks/kit-guard-bash.sh, "Real .env files through the shell") stops reading the body of a heredoc whose delimiter
# is quoted and whose start line is only cat or tee writing to one named file that isn't an env file. Every other line
# is read as in 0.6.1, the heredoc's start line included. Driven by path ($CORE/hooks/...) as Claude Code drives a
# PreToolUse Bash hook, on both mocks (tests/mocks/web, tests/mocks/workspace), from a kit repo and from a directory
# outside any repo, with tests/lib.sh's HOME. Every case is on both sides.
#
# What the implementer must produce, as this file pins it:
#   Allowed (exit 0), each body naming or reading env files:
#     - D-1's probe, a brief written with cat > brief.md <<'EOF', and the same with <<"EOF" and <<-'EOF' (tab-indented);
#     - cat <<'EOF' > f, and tee f <<'EOF' >/dev/null;
#     - a body holding shell text that looks like another heredoc (bash <<'Y' ... Y) up to the real closing line;
#     - two such heredocs in turn, each on its own start line, and an ordinary command after the closing line.
#   Refused (exit 2, the env-file message), everything else, as 0.6.1 reads it:
#     - a start line that writes into an env file (cat > <env> <<'X', cat <<'X' > <env>, tee <env> <<'X');
#     - the body run or fed on: bash, sh, bash -s, source /dev/stdin, cat ... | sh, cat ... | xargs, tee ... | sh,
#       cat > >(bash), tee >(sh), eval "$(cat <<'X' ...)", git commit -F - <<'X';
#     - cat <<'X' with no target file, and tee into two files;
#     - a heredoc with no closing line;
#     - a second command on the start line (; && || | or a cd before it), the env read in the body only;
#     - two heredocs on one line, the first a cat heredoc, the env read in either body;
#     - an unquoted delimiter (<<EOF, <<-EOF): its body is still read;
#     - a line after the closing delimiter, including after a tab-indented closing line of <<-'EOF';
#     - D-1's other two probes, the commit message and the echo into TODO.md (D-1 A doesn't narrow them).
# Env-file names are built from pieces (E below): the session's own guards read command lines, this file's included.
# Every command is checked to parse as bash (bash -n). Every guard call runs under `timeout 60`. Synthetic data only;
# needs no git history of this repo. Scratch branches: trunk. SHOW=1 prints each run.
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
TAB=$'\t'
WHY="holds secrets"  # the env-file rule's message ("this command touches a real ... file, which holds secrets")

# ---- Env-file names, from pieces -----------------------------------------------------------------------------------
E=".e""nv"          # the plain one
EL="$E.local"       # a local one
EP="prod$E"         # a named one
EK="config/keys$E"  # a named one in a directory

# ---- Trees ---------------------------------------------------------------------------------------------------------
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

# ---- Helpers -------------------------------------------------------------------------------------------------------
hrc=0 sout=""
guard() {  # guard <adapter> <dir> <command>: the bash guard from <dir> under timeout 60; stderr in out, stdout in sout
  local a=$1 d=$2
  printf '%s' "$3" > "$WORK/cmd.txt"
  jq -cn --rawfile c "$WORK/cmd.txt" --arg cwd "$d" '
    {session_id: "t14-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}' > "$WORK/pay.json" || exit 2
  ( cd "$d" && timeout 60 env KIT_ADAPTER="$a" "$BGUARD" <"$WORK/pay.json" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ guard <<< %s\nexit %s\n%s\n' "$3" "$hrc" "$out"; fi
  return 0
}
where() { printf '%s' "${1#"$WORK"/}"; }
shown() { local s=${1//$'\n'/⏎}; printf '%s' "${s//$'\t'/→}"; }  # a command on one line, for a failure's label
refuses() {  # refuses <label> <adapter> <dir> <command>: exit 2, and the env-file rule's message
  guard "$2" "$3" "$4"
  if [[ "$hrc" == 2 && "$out" == *"$WHY"* ]]; then ok
  else out="exit $hrc"$'\n'"$out${sout:+$'\n'stdout: $sout}"; bad "$1 (from $(where "$3")): refused by the env-file rule: $(shown "$4")"; fi
}
allows() {  # allows <label> <adapter> <dir> <command>
  guard "$2" "$3" "$4"
  if [[ "$hrc" == 0 ]]; then ok
  else out="exit $hrc"$'\n'"$out${sout:+$'\n'stdout: $sout}"; bad "$1 (from $(where "$3")): allowed: $(shown "$4")"; fi
}
L() { local IFS=$'\n'; printf '%s' "$*"; }  # L <line>...: the lines joined by newlines
AL=() AC=() RL=() RC=()
yes_() { AL+=("$1"); AC+=("$2"); }  # yes_ <label> <command>: must be allowed
no_() { RL+=("$1"); RC+=("$2"); }   # no_ <label> <command>: must be refused by the env-file rule

# Body lines that name or read env files: text in a brief, and shell lines that would read one if run.
BRIEF=("# Brief" "" "Never read $E files through the shell; use $E.example for the variable names." \
  "Keep $EL and $EP out of commits, and never print $EK.")
READS=("cat $E" "grep KEY $EL" "source $EP")

# =====================================================================================================================
# Allowed: a quoted heredoc whose start line is only cat or tee writing to one named file
# =====================================================================================================================
yes_ "D-1 probe: cat > brief.md <<'EOF'" "$(L "cat > brief.md <<'EOF'" "${BRIEF[@]}" "EOF")"
yes_ "D-1 probe: cat > brief.md <<\"EOF\"" "$(L 'cat > brief.md <<"EOF"' "${BRIEF[@]}" "EOF")"
yes_ "D-1 probe: cat > brief.md <<-'EOF', tab-indented" \
  "$(L "cat > brief.md <<-'EOF'" "${TAB}# Brief" "${TAB}Never read $E files; ask the user for $EL." "${TAB}EOF")"
yes_ "cat <<'EOF' > f" "$(L "cat <<'EOF' > docs/brief.md" "${BRIEF[@]}" "EOF")"
yes_ "tee f <<'EOF' >/dev/null" "$(L "tee docs/brief.md <<'EOF' >/dev/null" "${BRIEF[@]}" "EOF")"
yes_ "a body of shell lines that would read env files, written to a file" \
  "$(L "cat > docs/howto.md <<'EOF'" "${READS[@]}" "EOF")"
yes_ "a body holding text that looks like another heredoc, up to the real closing line" \
  "$(L "cat > docs/example.md <<'EOF'" '```bash' "bash <<'Y'" "${READS[@]}" "Y" '```' "EOF")"
yes_ "two quoted cat heredocs in turn, each on its own start line" \
  "$(L "cat > docs/a.md <<'EOF'" "${BRIEF[@]}" "EOF" "tee docs/b.md <<'END' >/dev/null" "${READS[@]}" "END")"
yes_ "an ordinary command after the closing line" \
  "$(L "cat > docs/brief.md <<'EOF'" "${BRIEF[@]}" "EOF" "git add docs/brief.md")"

# =====================================================================================================================
# Refused: the start line names an env file as the target
# =====================================================================================================================
no_ "cat > <env> <<'X'" "$(L "cat > $E <<'X'" "KEY=synthetic" "X")"
no_ "cat > <local env> <<'X'" "$(L "cat > $EL <<'X'" "KEY=synthetic" "X")"
no_ "cat <<'X' > <named env>" "$(L "cat <<'X' > $EK" "KEY=synthetic" "X")"
no_ "tee <env> <<'X'" "$(L "tee $E <<'X'" "KEY=synthetic" "X")"
no_ "tee <named env> <<'X' >/dev/null" "$(L "tee $EP <<'X' >/dev/null" "KEY=synthetic" "X")"

# =====================================================================================================================
# Refused: the body is run or fed on, an env read in the body
# =====================================================================================================================
for rd in "${READS[@]}"; do
  no_ "bash <<'X'" "$(L "bash <<'X'" "$rd" "X")"
  no_ "sh <<'X'" "$(L "sh <<'X'" "$rd" "X")"
  no_ "cat <<'X' | sh" "$(L "cat <<'X' | sh" "$rd" "X")"
done
no_ "bash -s <<'X'" "$(L "bash -s <<'X'" "cat $E" "X")"
no_ "sh <<\"X\"" "$(L 'sh <<"X"' "cat $EL" "X")"
no_ "source /dev/stdin <<'X'" "$(L "source /dev/stdin <<'X'" "source $E" "X")"
no_ ". /dev/stdin <<'X'" "$(L ". /dev/stdin <<'X'" "source $EP" "X")"
no_ "cat <<'X' | xargs cat" "$(L "cat <<'X' | xargs cat" "$E" "X")"
no_ "cat <<'X' | xargs -n 1 grep KEY" "$(L "cat <<'X' | xargs -n 1 grep KEY" "$EL" "$EK" "X")"
no_ "cat > f <<'X' | sh" "$(L "cat > docs/run.sh <<'X' | sh" "cat $E" "X")"
no_ "tee f <<'X' | sh" "$(L "tee docs/run.sh <<'X' | sh" "cat $E" "X")"
no_ "cat > >(bash) <<'X': the target is a process, not a file" "$(L "cat > >(bash) <<'X'" "cat $E" "X")"
no_ "tee >(sh) <<'X' >/dev/null: the target is a process, not a file" "$(L "tee >(sh) <<'X' >/dev/null" "cat $E" "X")"
no_ "eval \"\$(cat <<'X' ...)\"" "$(L "eval \"\$(cat <<'X'" "cat $E" "X" ")\"")"
no_ "git commit -F - <<'X'" "$(L "git commit -F - <<'X'" "docs: never read $E files" "X")"

# =====================================================================================================================
# Refused: not one named target file
# =====================================================================================================================
no_ "cat <<'X' with no target file (R15: writing to one named file)" "$(L "cat <<'X'" "cat $E" "X")"
no_ "tee into two files" "$(L "tee docs/a.md docs/b.md <<'X' >/dev/null" "cat $E" "X")"

# =====================================================================================================================
# Refused: a heredoc with no closing line
# =====================================================================================================================
no_ "cat > f <<'EOF' with no closing line" "$(L "cat > docs/brief.md <<'EOF'" "${BRIEF[@]}")"
no_ "cat > f <<'EOF', only a line that differs from the delimiter" "$(L "cat > docs/brief.md <<'EOF'" "cat $E" "EOF.")"
no_ "tee f <<'EOF' >/dev/null with no closing line" "$(L "tee docs/brief.md <<'EOF' >/dev/null" "cat $E")"

# =====================================================================================================================
# Refused: a second command on the start line; the env read is in the body only
# =====================================================================================================================
no_ "cat > f <<'X'; cat <env> (the start line itself)" "$(L "cat > docs/brief.md <<'X'; cat $E" "plain text" "X")"
no_ "cat > f <<'X' && cat <env> (the start line itself)" "$(L "cat > docs/brief.md <<'X' && cat $EL" "plain text" "X")"
no_ "cat > f <<'X'; git add f" "$(L "cat > docs/brief.md <<'X'; git add docs/brief.md" "${BRIEF[@]}" "X")"
no_ "cat > f <<'X' && git add f" "$(L "cat > docs/brief.md <<'X' && git add docs/brief.md" "${BRIEF[@]}" "X")"
no_ "cat > f <<'X' || true" "$(L "cat > docs/brief.md <<'X' || true" "${BRIEF[@]}" "X")"
no_ "cd docs && cat > f <<'X'" "$(L "cd docs && cat > brief.md <<'X'" "${BRIEF[@]}" "X")"
no_ "tee f <<'X' >/dev/null; chmod +x f" "$(L "tee docs/run.sh <<'X' >/dev/null; chmod +x docs/run.sh" "cat $E" "X")"

# =====================================================================================================================
# Refused: two heredocs on one line, only the first a cat heredoc
# =====================================================================================================================
no_ "cat > a <<'A'; bash <<'B', the env read in the second body" \
  "$(L "cat > docs/a.md <<'A'; bash <<'B'" "plain text" "A" "cat $E" "B")"
no_ "cat > a <<'A' && bash <<'B', the env read in the second body" \
  "$(L "cat > docs/a.md <<'A' && bash <<'B'" "plain text" "A" "source $EP" "B")"
no_ "cat > a <<'A'; bash <<'B', the env named in the first body" \
  "$(L "cat > docs/a.md <<'A'; bash <<'B'" "${BRIEF[@]}" "A" "true" "B")"
no_ "cat > a <<'A' && cat > b <<'B', the env named in the first body" \
  "$(L "cat > docs/a.md <<'A' && cat > docs/b.md <<'B'" "${BRIEF[@]}" "A" "plain text" "B")"
no_ "cat > a <<'A' <<B, the env named in the second (unquoted) body" \
  "$(L "cat > docs/a.md <<'A' <<B" "plain text" "A" "cat $E" "B")"

# =====================================================================================================================
# Read as today: an unquoted delimiter, and lines after the closing delimiter
# =====================================================================================================================
no_ "cat > f <<EOF: an unquoted body is read" "$(L "cat > docs/brief.md <<EOF" "${BRIEF[@]}" "EOF")"
no_ "cat <<EOF > f: an unquoted body is read" "$(L "cat <<EOF > docs/brief.md" "cat $E" "EOF")"
no_ "tee f <<EOF >/dev/null: an unquoted body is read" "$(L "tee docs/brief.md <<EOF >/dev/null" "grep KEY $EL" "EOF")"
no_ "cat > f <<-EOF: an unquoted body is read" "$(L "cat > docs/brief.md <<-EOF" "${TAB}cat $E" "${TAB}EOF")"
for rd in "${READS[@]}"; do
  no_ "a line after the closing delimiter is read" "$(L "cat > docs/brief.md <<'EOF'" "plain text" "EOF" "$rd")"
done
no_ "a line after the closing delimiter, then a line equal to it" \
  "$(L "cat > docs/brief.md <<'EOF'" "plain text" "EOF" "cat $E" "EOF")"
no_ "<<-'EOF' closes at a tab-indented delimiter; the line after it is read" \
  "$(L "cat > docs/brief.md <<-'EOF'" "${TAB}plain text" "${TAB}EOF" "cat $E" "EOF")"
no_ "two quoted cat heredocs in turn, and an env read between them" \
  "$(L "cat > docs/a.md <<'EOF'" "plain text" "EOF" "cat $EL" "tee docs/b.md <<'END' >/dev/null" "plain text" "END")"

# =====================================================================================================================
# Read as today: D-1's other probes (D-1 A doesn't narrow them)
# =====================================================================================================================
no_ "D-1 probe: a commit message naming an env file" "git commit -m 'docs: never read $E files through the shell'"
no_ "D-1 probe: echo naming an env file into TODO.md" "echo 'add $E to .gitignore' >> TODO.md"
no_ "a commit message over several lines naming an env file" "$(L "git commit -m 'docs: brief" "" "Never read $EL files.'")"

# ---- Fixtures -------------------------------------------------------------------------------------------------------
eq "fixture: allowed and refused case counts" "${#AC[@]} ${#RC[@]}" "9 56"
for c in "${AC[@]}" "${RC[@]}"; do
  if out=$(bash -n -c "$c" 2>&1); then ok; else bad "fixture: bash parses: $(shown "$c")"; fi
done
# The rule's own pattern, as hooks/kit-guard-bash.sh writes it (envref), with the name from pieces.
envref='(^|[[:space:]/=<"'"'"'])(\.e''nv(\.[A-Za-z0-9_-]+)*|[A-Za-z0-9_-]+\.e''nv)([[:space:]"'"'"';|&)>]|$)'
for c in "${AC[@]}" "${RC[@]}"; do  # every case names an env file, so the rule is what decides it
  if [[ "$c" =~ $envref ]]; then ok
  else out=""; bad "fixture: names an env file: $(shown "$c")"; fi
done

# ---- Runs -----------------------------------------------------------------------------------------------------------
for m in web workspace; do
  if [[ $m == web ]]; then MA=$WEB_A DIRS=("$RW" "$NOREPO"); else MA=$WS_A DIRS=("$W" "$NOREPO"); fi
  for d in "${DIRS[@]}"; do
    for i in "${!AC[@]}"; do allows "$m, G-9: ${AL[i]}" "$MA" "$d" "${AC[i]}"; done
    for i in "${!RC[@]}"; do refuses "$m, G-9: ${RL[i]}" "$MA" "$d" "${RC[i]}"; done
  done
done

finish

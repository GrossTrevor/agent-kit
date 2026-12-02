#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# PreToolUse hook, in a Hawthorne run's overlay only. Exit 2 = block, before any permission rule is read.
# It blocks what the user would have refused even at the keyboard: permission rules match command text, so
# `git -C dir push` doesn't match an ask rule on `git push *`, and a sandboxed command that matches no rule runs with no prompt.
# The kit's own guards still run alongside this one.
set -uo pipefail
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)
# shellcheck source=../lib/adapter.sh
. "$CORE_HOME/lib/adapter.sh"
# shellcheck source=../lib/common.sh
. "$CORE_HOME/lib/common.sh"
# shellcheck source=../lib/hawthorne/policy.sh
. "$CORE_HOME/lib/hawthorne/policy.sh"
# A hook that times out lets the call through: a big command gets what's left of 7 s, then is refused (R10).
HW_DEADLINE=$((EPOCHSECONDS + 7))

input=$(cat)
tool=$(jq -r '.tool_name // empty' <<<"$input" 2>/dev/null)
cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null); cwd=${cwd:-$PWD}
agent=$(jq -r '.agent_type // "lead"' <<<"$input" 2>/dev/null)
# The base branch of the repo the command runs in: in a workspace each repo has its own.
if kc_multi; then
  root=$(kc_find_root "$cwd" || true); main=${root:-$cwd}; base=$(r=$(repo_root "$cwd") && base_branch "$r" "$main")
else
  root=$(repo_root "$cwd" || true); main=$(main_root "${root:-$cwd}"); base=$(base_branch "$main")
fi
dir="$main/.agent/hawthorne"

block() {  # block <what was tried> <why>
  local line
  line=$(printf '%s' "$1" | tr '\n\t' '  ' | cut -c1-300)
  printf '%s\tblock\t%s\t%s\t%s\n' "$(date -u +%FT%TZ)" "$agent" "$line" "$2" >> "$dir/gate.log" 2>/dev/null
  {
    echo "Blocked by the Hawthorne run guard: $2."
    echo "Don't look for a way around it. Park the task: hawthorne task <slug> <id> park --kind blocked, with this exact command in --command-file, and move on. The user gets it in the morning report."
  } >&2
  exit 2
}

case "$tool" in
  Bash)
    cmd=$(jq -r '.tool_input.command // empty' <<<"$input" 2>/dev/null); [[ -n "$cmd" ]] || exit 0
    [[ "$(jq -r '.tool_input.dangerouslyDisableSandbox // false' <<<"$input" 2>/dev/null)" != true ]] || block "$cmd" "this run never leaves the sandbox"
    if why=$(hw_forbidden "$cmd"); then block "$cmd" "a run never does this: $why"; fi
    # The whole line: hw_touches_base reads `cd <dir> && git commit ...` as a commit in <dir> itself, and checks the
    # base only in the run's repos (from the main checkout and CLAUDE_PROJECT_DIR).
    if why=$(hw_touches_base "$cmd" "$cwd" "$base" "$main"); then block "$cmd" "a run never does this: $why"; fi
    ;;
  Edit|Write|MultiEdit|NotebookEdit)
    file=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$input" 2>/dev/null); [[ -n "$file" ]] || exit 0
    [[ "$file" = /* ]] || file="$cwd/$file"
    # Relative to the file's repo, and in a workspace to the workspace root too, which holds the run's state.
    for top in "$(hook_root "$file" "$cwd")" "$main"; do
      [[ -n "$top" ]] || continue
      rel=$(realpath -m --relative-to="$top" "$file" 2>/dev/null); rel=${rel:-$file}
      [[ "$rel" == ../* ]] && continue
      hw_protected_path "$rel" && block "$tool $rel" "this file controls the run, the kit or the guards"
    done
    ;;
esac
exit 0

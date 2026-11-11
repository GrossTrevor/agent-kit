#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# PreToolUse hook, in a Hawthorne run's overlay only. Exit 2 = block, before any permission rule is read.
# It blocks what the user would have refused even at the keyboard: permission rules match command text, so
# `git -C dir push` doesn't match an ask rule on `git push *`, and a sandboxed command that matches no rule runs with no prompt.
# The kit's own guards (guard-bash.sh, guard-tests.sh) still run alongside this one.
set -uo pipefail
HOOK_DIR=$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")
# shellcheck source=lib-common.sh
. "$HOOK_DIR/lib-common.sh"
# shellcheck source=../hlib/policy.sh
. "$HOOK_DIR/../hlib/policy.sh"

input=$(cat)
tool=$(jq -r '.tool_name // empty' <<<"$input" 2>/dev/null)
cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null); cwd=${cwd:-$PWD}
agent=$(jq -r '.agent_type // "lead"' <<<"$input" 2>/dev/null)
root=$(repo_root "$cwd" || true); main=$(main_root "${root:-$cwd}")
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
    if why=$(hw_touches_base "$cmd" "$cwd" "$(base_branch "$main")"); then block "$cmd" "a run never does this: $why"; fi
    ;;
  Edit|Write|MultiEdit|NotebookEdit)
    file=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$input" 2>/dev/null); [[ -n "$file" ]] || exit 0
    [[ "$file" = /* ]] || file="$cwd/$file"
    rel=$(realpath -m --relative-to="$(hook_root "$file" "$cwd")" "$file" 2>/dev/null); rel=${rel:-$file}
    case "$rel" in
      .agent/hawthorne/*|.agent/allow-*|.agent/deny-*|.agent/verify.local.env|.kit/*|.githooks/*|.claude/settings*)
        block "$tool $rel" "this file controls the run, the kit or the guards" ;;
    esac
    ;;
esac
exit 0

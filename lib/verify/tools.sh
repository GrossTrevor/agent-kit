# shellcheck shell=bash
# Tool probes and install hints (core-verify R5). Sourced; defines functions only. Never called from a hook: the kit's
# kit_tool_hint runs only when a tool is missing, from agent-verify.
#   reinstall_hint <tool>   the kit's line (ka_call kit_tool_hint <tool>) when it prints one, else a generic line
#   probe_tool <tool>       prints "not installed" and returns 1 when the tool isn't on PATH
#   need <tool> [<why>]     returns 0 when the tool is there; else prints "<tool>: <why>" and "fix: <hint>", returns 1

reinstall_hint() {
  local h
  if h=$(ka_call kit_tool_hint "$1" 2>/dev/null) && [[ -n "$h" ]]; then printf '%s\n' "$h"; return 0; fi
  printf 'install %s with your package manager, then run agent-verify again\n' "$1"
}
probe_tool() {
  command -v "$1" >/dev/null 2>&1 && return 0
  echo "not installed"; return 1
}
need() {
  local tool=$1 why=${2:-}
  probe_tool "$tool" >/dev/null && return 0
  [[ -n "$why" ]] || why="not installed"
  printf '%s: %s\nfix: %s\n' "$tool" "$why" "$(reinstall_hint "$tool")"
  return 1
}

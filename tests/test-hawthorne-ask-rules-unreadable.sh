#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-9-0-overlay T3 (R15), the part tests/test-hawthorne-ask-rules.sh doesn't pin: under OVERLAY_ASK_RULES=refuse the
# gate denies when it can't read a settings file's ask rules, whatever the cause. hw_settings_files silently skips a
# file it has no permission to read, and hw_load_settings hides a jq failure, so the gate checks both itself.
# - a settings file with mode 000 (skipped as root, saying so) is an explicit deny; its readable neighbour is approved
# - a settings file that is one JSON object whose ask rules have the wrong shape ("ask": "Bash(x)") is an explicit deny;
#   the same file with the right shape is approved, and an ask rule in another file still denies its command
# - under allow the gate reads no settings, so both files still get an approval
# Runs on scratch checkouts of both mocks, with a hand-written overlay. Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED KIT_ADAPTER CORE_HOME OVERLAY_ASK_RULES GUARD_HOOK CLAUDE_PROJECT_DIR GIT_DIR GIT_WORK_TREE
GATE="$CORE/hooks/hawthorne-gate.sh"
mkdir -p "$HOME/.claude"

adapter() {  # adapter <name> <mock> <OVERLAY_ASK_RULES value>: a scratch copy of the mock's kit with that value
  local d="$WORK/kits/$1"
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$2/kit" "$d/" || { echo "Bail out! can't copy the $2 mock" >&2; exit 2; }
  sed -i -E '/^OVERLAY_ASK_RULES=/d' "$d/kit/adapter.conf"
  printf 'OVERLAY_ASK_RULES=%s\n' "$3" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
gate() {  # gate <adapter> <command>: the decision in $G (allow, deny or none)
  local o
  o=$(jq -cn --arg c "$2" --arg d "$R" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | (cd "$R" && env KIT_ADAPTER="$1" "$GATE") 2>"$WORK/gate.err")
  G=$(jq -r '.hookSpecificOutput.decision.behavior // "none"' <<<"$o" 2>/dev/null); G=${G:-none}
  out="gate on '$2': $o"$'\n'"[stderr] $(cat "$WORK/gate.err")"
}
is() { gate "$2" "$3"; [[ "$G" == "$4" ]] && ok || bad "$1: the gate answers $4 to '$3' (got $G)"; }

for m in web workspace; do
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; R=$P
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    new_git "$P/src/pkga" trunk; R="$P/src/pkga"
  fi
  mkdir -p "$P/.claude" "$P/.agent/hawthorne"
  printf '%s\n' '{"permissions": {"allow": ["Bash(mock-plain run)", "Bash(mock-ship now)"]}}' > "$P/.agent/hawthorne/settings.json"
  KR=$(adapter "$m-refuse" "$m" refuse); KA=$(adapter "$m-allow" "$m" allow)
  LOCAL="$P/.claude/settings.local.json" PROJ="$P/.claude/settings.json" USR="$HOME/.claude/settings.json"
  rm -f "$LOCAL" "$PROJ"
  printf '%s\n' '{"permissions": {"ask": ["Bash(mock-ship *)"]}}' > "$USR"

  # The wrong shape: valid JSON, one object, ask is a string.
  printf '%s\n' '{"permissions": {"ask": "Bash(mock-plain run)"}}' > "$PROJ"
  is "R15 ($m, refuse): ask rules of the wrong shape" "$KR" 'mock-plain run' deny
  is "R15 ($m, allow): the gate reads no settings" "$KA" 'mock-plain run' allow
  printf '%s\n' '{"permissions": {"ask": ["Bash(mock-other *)"]}}' > "$PROJ"
  is "R15 ($m, refuse): the same file with the right shape" "$KR" 'mock-plain run' allow
  is "R15 ($m, refuse): another file's ask rule still denies" "$KR" 'mock-ship now' deny

  # The unreadable file, beside a readable neighbour (the project file above).
  if [[ "$(id -u)" == 0 ]]; then
    echo "# skipped ($m): R15's unreadable file, because root can read any file"
  else
    printf '%s\n' '{"permissions": {"ask": ["Bash(mock-fmt)"]}}' > "$LOCAL"; chmod 000 "$LOCAL"
    is "R15 ($m, refuse): a settings file it can't read" "$KR" 'mock-plain run' deny
    is "R15 ($m, allow): the gate reads no settings" "$KA" 'mock-plain run' allow
    chmod 644 "$LOCAL"
    is "R15 ($m, refuse): the same file, readable" "$KR" 'mock-plain run' allow
  fi
done

finish

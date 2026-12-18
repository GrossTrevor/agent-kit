#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-9-0-overlay, review r2's findings 1, 3 and 5, all at the gate, on scratch checkouts and kits of both mocks. Each
# refusal under OVERLAY_ASK_RULES=refuse stands beside its nearest neighbour that passes; under allow nothing changes.
# - finding 1 (R13, R15): with HOME unset, a command the checkout's ask rule covers gets an explicit deny. What a command
#   no ask rule covers gets then isn't pinned: the requirements don't say whether the user's settings count as unreadable.
# - finding 3 (R13): an ask rule holding a literal tab denies the command it names. A rule holding a backslash, and one
#   holding a backslash and a t (two characters, not a tab), still deny theirs.
# - finding 5 (R15, R26): a managed-settings.d the user can't search (mode 600) or can't list (mode 300) denies; skipped
#   as root, saying so. Readable again, or not there at all, it doesn't.
# Synthetic data only; no git history needed; no timing. KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED CORE_HOME KIT_ADAPTER AGENT_ISOLATION CHECK_WORKSPACE_REPOS
unset OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES GUARD_HOOK CLAUDE_PROJECT_DIR GIT_DIR GIT_WORK_TREE
GATE="$CORE/hooks/hawthorne-gate.sh"
X="$WORK/managed" DROP="$WORK/managed/managed-settings.d"
# finish can't empty $DROP while a case has taken its permissions away
trap '[[ ! -d "$DROP" ]] || chmod 755 "$DROP" 2>/dev/null; [[ -n "${KEEP:-}" ]] || rm -rf "$WORK"' EXIT
T=$'\t'

mkdir -p "$HOME/.claude"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"

kit() {  # kit <mock> <allow|refuse>: a scratch copy of a mock's kit with that OVERLAY_ASK_RULES
  local d="$WORK/kits/$1-$2"
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$1/kit" "$d/" || { echo "Bail out! can't copy the $1 mock" >&2; exit 2; }
  sed -i -E '/^OVERLAY_ASK_RULES=/d' "$d/kit/adapter.conf"
  printf 'OVERLAY_ASK_RULES=%s\n' "$2" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
gate() {  # gate <adapter> <command> [<env argument>...]: the decision in $G (allow, deny or none), its message in $MSG
  local a=$1 c=$2 o; shift 2
  o=$(jq -cn --arg c "$c" --arg d "$R" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | (cd "$R" && env "$@" KIT_ADAPTER="$a" "$GATE") 2>"$WORK/gate.err")
  G=$(jq -r '.hookSpecificOutput.decision.behavior // "none"' <<<"$o" 2>/dev/null); G=${G:-none}
  MSG=$(jq -r '.hookSpecificOutput.decision.message // empty' <<<"$o" 2>/dev/null)
  out="gate on '$c': $o"$'\n'"[stderr] $(cat "$WORK/gate.err")"
}
approved() { local L=$1; shift; gate "$@"; [[ "$G" == allow ]] && ok || bad "$L: the gate approves '$2' (got $G)"; }
denied() {  # denied <label> <adapter> <command> [<env argument>...]: an explicit deny that tells the agent to park
  local L=$1; shift
  gate "$@"
  [[ "$G" == deny && "$MSG" == *"park the task"* ]] && ok || bad "$L: the gate denies '$2' with its park message (got $G)"
}

for m in web workspace; do
  if [[ "$m" == web ]]; then
    P="$WORK/gate-$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; R=$P
  else
    P="$WORK/gate-$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    new_git "$P/src/pkga" trunk; R="$P/src/pkga"
  fi
  mkdir -p "$P/.claude" "$P/.agent/hawthorne"
  printf '%s\n' '{"permissions": {"allow": ["Bash(mock-plain run)", "Bash(mock-ship *)"]}}' \
    > "$P/.agent/hawthorne/settings.json"
  KR=$(kit "$m" refuse) || exit 2; KA=$(kit "$m" allow) || exit 2
  PROJ="$P/.claude/settings.json"

  # Finding 1. The ask rule is in the checkout's own settings, which need no HOME to be read.
  printf '%s\n' '{"permissions": {"ask": ["Bash(mock-ship now *)"]}}' > "$PROJ"
  denied "finding 1 ($m, refuse): HOME is unset, and an ask rule covers it" "$KR" 'mock-ship now' -u HOME
  denied "finding 1 ($m, refuse): HOME is set, and an ask rule covers it" "$KR" 'mock-ship now'
  [[ "$MSG" == *'Bash(mock-ship now *)'* ]] && ok || bad "finding 1 ($m, refuse): HOME is set, and the deny names the ask rule"
  approved "finding 1 ($m, refuse): HOME is set, and no ask rule covers it" "$KR" 'mock-plain run'
  approved "finding 1 ($m, allow): HOME is unset, and an ask rule covers it" "$KA" 'mock-ship now' -u HOME
  approved "finding 1 ($m, allow): HOME is unset, and no ask rule covers it" "$KA" 'mock-plain run' -u HOME
  denied "finding 1 ($m, allow): HOME is unset, and it isn't on the allow list" "$KA" 'mock-other run' -u HOME

  # Finding 3. In these JSON texts \t is a tab, and \\ is one backslash.
  for a in 'mock-ship --only\tunit' 'mock-ship --only\tunit *'; do
    printf '%s\n' "{\"permissions\": {\"ask\": [\"Bash($a)\"]}}" > "$PROJ"
    denied "finding 3 ($m, refuse): the ask rule Bash($a), its \\t a tab" "$KR" "mock-ship --only${T}unit"
    approved "finding 3 ($m, refuse): the ask rule Bash($a), a tab before another word" "$KR" "mock-ship --only${T}other"
    approved "finding 3 ($m, refuse): the ask rule Bash($a), a space for the tab" "$KR" 'mock-ship --only unit'
    approved "finding 3 ($m, allow): the ask rule Bash($a), its \\t a tab" "$KA" "mock-ship --only${T}unit"
  done
  # Quoted in the command, because the gate refuses any command with an unquoted backslash.
  for w in 'a\b' 'a\tb'; do
    jq -n --arg r "Bash(mock-ship '$w')" '{permissions: {ask: [$r]}}' > "$PROJ"
    denied "finding 3 ($m, refuse): the ask rule Bash(mock-ship '$w'), a backslash in it" "$KR" "mock-ship '$w'"
    approved "finding 3 ($m, refuse): the ask rule Bash(mock-ship '$w'), another word" "$KR" "mock-ship 'c\\d'"
    approved "finding 3 ($m, allow): the ask rule Bash(mock-ship '$w')" "$KA" "mock-ship '$w'"
  done

  # Finding 5. The drop-in's ask rule doesn't cover mock-plain, so only the failure to read it can deny that.
  rm -f "$PROJ"
  mkdir -p "$DROP"; printf '%s\n' '{"permissions": {"ask": ["Bash(mock-ship *)"]}}' > "$DROP/10-ask.json"
  if [[ "$(id -u)" == 0 ]]; then
    echo "# skipped ($m): finding 5's modes, because root can search and list any directory"
  else
    for mode in 600 300; do
      L="finding 5 ($m, managed-settings.d has mode $mode"
      chmod "$mode" "$DROP"
      denied "$L, refuse), and its ask rule covers it" "$KR" 'mock-ship now' HW_EXTRA_MANAGED_DIR="$X"
      denied "$L, refuse), and its ask rule doesn't cover it" "$KR" 'mock-plain run' HW_EXTRA_MANAGED_DIR="$X"
      approved "$L, allow)" "$KA" 'mock-plain run' HW_EXTRA_MANAGED_DIR="$X"
      chmod 755 "$DROP"
      approved "$L before, and is readable again, refuse)" "$KR" 'mock-plain run' HW_EXTRA_MANAGED_DIR="$X"
    done
  fi
  L="finding 5 ($m, managed-settings.d is readable"
  denied "$L, refuse), and its ask rule covers it" "$KR" 'mock-ship now' HW_EXTRA_MANAGED_DIR="$X"
  approved "$L, allow), and its ask rule covers it" "$KA" 'mock-ship now' HW_EXTRA_MANAGED_DIR="$X"
  rm -rf "$DROP"
  approved "finding 5 ($m, refuse): there is no managed-settings.d" "$KR" 'mock-plain run' HW_EXTRA_MANAGED_DIR="$X"
done

finish

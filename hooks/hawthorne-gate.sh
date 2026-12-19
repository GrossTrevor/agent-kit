#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# PermissionRequest hook, in a Hawthorne run's overlay only. It answers the prompts the user would have answered:
# an allow rule can't beat an ask rule ("deny, then ask, then allow"), and asking nobody all night is the stall
# Hawthorne exists to remove. It approves only one plain command that matches the overlay's allow list; it
# denies everything else, with a reason the agent can act on. Deny rules and PreToolUse guards ran before this.
# Any failure means no answer, and in a run with --permission-prompts none that means denied.
set -uo pipefail
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)
# shellcheck source=../lib/adapter.sh
. "$CORE_HOME/lib/adapter.sh"
# shellcheck source=../lib/common.sh
. "$CORE_HOME/lib/common.sh"
# shellcheck source=../lib/hawthorne/policy.sh
. "$CORE_HOME/lib/hawthorne/policy.sh"
# A big command gets what's left of 7 s to be read, then is denied (R10).
HW_DEADLINE=$((EPOCHSECONDS + 7))

input=$(cat)
tool=$(jq -r '.tool_name // empty' <<<"$input" 2>/dev/null)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input" 2>/dev/null)
cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null); cwd=${cwd:-$PWD}
agent=$(jq -r '.agent_type // "lead"' <<<"$input" 2>/dev/null)
nosb=$(jq -r '.tool_input.dangerouslyDisableSandbox // false' <<<"$input" 2>/dev/null)
# The base branch of the repo the command runs in: in a workspace each repo has its own.
if kc_multi; then
  root=$(kc_find_root "$cwd" || true); main=${root:-$cwd}; base=$(r=$(repo_root "$cwd") && base_branch "$r" "$main")
else
  root=$(repo_root "$cwd" || true); main=$(main_root "${root:-$cwd}"); base=$(base_branch "$main")
fi
dir="$main/.agent/hawthorne"; overlay="$dir/settings.json"

full=$cmd  # what the agent ran, as the log and the report show it; $cmd may become the part after a cd
record() {  # one line per answer; the morning report reads this
  local what=$1 why=$2 line
  line=$(printf '%s' "${full:-$tool}" | tr '\n\t' '  ' | cut -c1-300)
  printf '%s\t%s\t%s\t%s\t%s\n' "$(date -u +%FT%TZ)" "$what" "$agent" "$line" "$why" >> "$dir/gate.log" 2>/dev/null
}
answer() {  # answer allow | answer deny <why>
  if [[ "$1" == allow ]]; then
    record allow ""
    echo '{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}'
  else
    record deny "$2"
    jq -cn --arg m "$2" '{hookSpecificOutput: {hookEventName: "PermissionRequest", decision: {behavior: "deny", message: $m}}}'
  fi
  exit 0
}
PARK="Nobody can approve this tonight. Don't look for a way around it: park the task with hawthorne task <slug> <id> park --kind blocked, put this exact command in --command-file, and move on."

# A run launched under its approved copy (C-32) answers from that file, never the live overlay the lead's sandbox may
# have rewritten. "Set" means set even when empty, and an unusable copy denies everything.
if [[ -n "${HAWTHORNE_APPROVED+x}" ]]; then
  if [[ "$HAWTHORNE_APPROVED" == /* && -f "$HAWTHORNE_APPROVED" && -r "$HAWTHORNE_APPROVED" ]] \
    && jq -se 'length == 1 and (.[0] | type) == "object"' "$HAWTHORNE_APPROVED" >/dev/null 2>&1; then
    overlay=$HAWTHORNE_APPROVED
  else
    answer deny "HAWTHORNE_APPROVED doesn't name a readable approved copy holding one JSON object, so nothing can be checked against the approval. $PARK"
  fi
fi

[[ "$tool" == Bash ]] || answer deny "$tool needs approval. $PARK"
[[ "$nosb" != true ]] || answer deny "This run never leaves the sandbox. $PARK"
[[ -f "$overlay" ]] || answer deny "This run has no overlay at $overlay. $PARK"
if why=$(hw_forbidden "$cmd"); then answer deny "A Hawthorne run never does this: $why. $PARK"; fi
# `cd <dir> && <one command>`, with <dir> inside the run's checkout (a task's worktree, say): judged as that command, there.
if ! hw_simple_command "$cmd" && hw_split_cd "$cmd"; then
  d=$HW_CD_DIR; [[ "$d" == /* ]] || d="$cwd/$d"
  d=$(cd "$d" 2>/dev/null && pwd -P) || answer deny "cd $HW_CD_DIR: no such directory. Run the command from your own working directory instead. $PARK"
  m=$(cd "$main" 2>/dev/null && pwd -P)
  [[ -n "$m" && ( "$d" == "$m" || "$d" == "$m/"* ) ]] || answer deny "cd $HW_CD_DIR leaves the run's checkout ($main). $PARK"
  cmd=$HW_CD_REST
fi
# The whole line, from the hook's own cwd: hw_touches_base reads the cd form itself, as the run guard does.
if why=$(hw_touches_base "$full" "$cwd" "$base" "$main"); then answer deny "A Hawthorne run never does this: $why. $PARK"; fi
hw_simple_command "$cmd" || answer deny "Only one plain command at a time can be approved: no &&, ;, pipes, redirects, \$(...), globs or heredocs. Run each step on its own. For a commit message use git commit -m 'single line', or write it to .agent/tmp/ and use git commit -F <file>."
# Under refuse (anything but allow, R14) an ask rule of the user's beats the overlay's allow rule. Read only then, so
# the default gate does no more work. Any failure to read the ask rules is a deny (R15): hw_settings_files skips a
# file it can't read and hw_load_settings hides a jq failure, so both are checked here, and a file that isn't valid
# JSON stays skipped, as Claude Code ignores it.
ka_val ask_mode OVERLAY_ASK_RULES 2>/dev/null || ask_mode=refuse
if [[ "$ask_mode" != allow ]]; then
  MAIN=$main
  # shellcheck source=../lib/hawthorne/overlay.sh
  . "$CORE_HOME/lib/hawthorne/overlay.sh"
  # Matching uses the rules this very extraction printed: a second read through hw_load_settings printed deny first,
  # so a malformed deny list hid the ask rules beside it. $cmd may be the part after a cd; the line as typed is
  # matched too, so an ask rule on `cd *` still counts.
  asked=$(
    # A settings directory that exists but can't be searched (or, for managed-settings.d, listed) hides its files from -f.
    for d in "$HOME/.claude" "$main/.claude" /etc/claude-code ${HW_EXTRA_MANAGED_DIR:+"$HW_EXTRA_MANAGED_DIR"}; do
      [[ ! -d "$d" || -x "$d" ]] || exit 2
      [[ ! -d "$d/managed-settings.d" || ( -x "$d/managed-settings.d" && -r "$d/managed-settings.d" ) ]] || exit 2
    done
    set_cands=$(hw_settings_candidates) || exit 2
    # Each here-string below needs a temp file: if bash can't write one, the loop must deny, not silently run zero times.
    while IFS= read -r f; do
      if [[ -s "$f" && ! -r "$f" ]]; then exit 2; fi
    done <<<"$set_cands" || exit 2
    set_files=$(hw_settings_files) || exit 2
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      rules=$(jq -r --arg f "${f/#"$HOME"/\~}" '(.permissions.ask // [])[] | [$f, .] | @tsv' "$f" 2>/dev/null) || exit 2
      while IFS=$'\t' read -r src rule; do
        [[ -n "$rule" ]] || continue
        # @tsv wrote a tab in the rule as \t; match the printed form (a rule holding a backslash) and the decoded one (a tab).
        printf -v dec '%b' "$rule"
        if hw_rule_matches "$rule" "$cmd" || hw_rule_matches "$rule" "$full" || hw_rule_matches "$dec" "$cmd" || hw_rule_matches "$dec" "$full"; then printf '%s [%s]\n' "$rule" "$src"; exit 0; fi
      done <<<"$rules" || exit 2
    done <<<"$set_files" || exit 2
    exit 3
  ); rc=$?
  # 3 alone means "no match": bash exits 1 itself on a fatal error such as an unset HOME, and that must deny.
  case $rc in
    0) answer deny "An ask rule of the user's covers this: $asked. OVERLAY_ASK_RULES is refuse, so nobody can approve it tonight. $PARK" ;;
    3) ;;
    *) answer deny "The settings files' ask rules couldn't be read, so this can't be checked against them. $PARK" ;;
  esac
fi
while IFS= read -r rule; do
  [[ -n "$rule" ]] && hw_rule_matches "$rule" "$cmd" && answer allow
done < <(jq -r '.permissions.allow[]? // empty' "$overlay" 2>/dev/null)
answer deny "This command isn't on the run's allow list, which the user approved before they left. $PARK"

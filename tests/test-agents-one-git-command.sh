#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks and command lines
# core-0-6-1 T16 (tasks.md T15 + T16; R22; design §8 FB-4): one git command per Bash call, in both agents.
# - R22: the rendered implementer and test-writer each hold design §8's line, once, after their commit lines:
#   "One git command per Bash call: `git add <files>`, then `git commit -m '…'`. Never chain them with `&&`, `;` or
#   `|`: a Hawthorne run's gate denies chains". Read with line breaks and indentation folded to one space, so the
#   template may wrap it anywhere. Checked on scratch copies of both mocks (web, workspace) at the default
#   (AGENT_ISOLATION=worktree), in place (none) and under caller: every isolation mode.
# - The gate stays as it is: hooks/hawthorne-gate.sh, fed as tests/test-contract.sh feeds it (JSON on stdin) in a
#   scratch repo on a task branch with an overlay that allows `git add *` and `git commit -m *`, denies
#   `git add x && git commit -m y` (and the `;` and `|` forms) as "Only one plain command", and allows each half on
#   its own. On both mocks.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE CLAUDE_PROJECT_DIR HAWTHORNE_RUN CORE_HOME KIT_ADAPTER

KI="$CORE/bin/kit-info" GATE="$CORE/hooks/hawthorne-gate.sh"
RULE='One git command per Bash call: `git add <files>`, then `git commit -m '"'"'…'"'"'`. Never chain them with `&&`, `;` or `|`: a Hawthorne run'"'"'s gate denies chains'
HEAD_OF_RULE='One git command per Bash call'
COMMIT_END='so keep it exact.'
mkdir -p "$WORK/scratch"

flat() { tr '\n' ' ' < "$1" | tr -s ' \t' ' '; }
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }

# scratch_kit <name> <mock> [lines...]: a copy of a mock's kit with lines appended to adapter.conf; prints its path
scratch_kit() {
  local d="$WORK/$1" m=$2; shift 2
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}

# ---- R22: every render holds the rule, once, after the commit lines ----------------------------------------------
for m in web workspace; do
  for mode in worktree none caller; do
    a=$(scratch_kit "kit-$m-$mode" "$m" "AGENT_ISOLATION=$mode")
    for agent in implementer test-writer; do
      label="$m, $mode, $agent"
      dst="$WORK/out/$m-$mode/$agent.md"; mkdir -p "${dst%/*}"
      out=$(cd "$WORK/scratch" && KIT_ADAPTER="$a" "$KI" render "$CORE/agents/$agent.md" "$dst" 2>&1); rc=$?
      code "$label: kit-info render exits 0" 0
      [[ -f "$dst" ]] || : > "$dst"
      text=$(flat "$dst")
      out=$(grep -n -i -e 'git command' -e 'chain' "$dst" || echo "(no line names a git command or a chain)")
      if [[ "$text" == *"$RULE"* ]]; then ok; else bad "$label: the render holds design §8's one-git-command line (R22, FB-4): $RULE"; fi
      n=$(grep -oF -- "$HEAD_OF_RULE" <<<"$text" | wc -l)
      eq "$label: the rule is said once" "$n" 1
      before=${text%%"$HEAD_OF_RULE"*}
      out=$(grep -n -e "$COMMIT_END" -e "$HEAD_OF_RULE" "$dst" || echo "(neither line is in the render)")
      if [[ "$text" == *"$HEAD_OF_RULE"* && "$before" == *"$COMMIT_END"* ]]; then ok
      else bad "$label: the rule comes after the commit lines (after '$COMMIT_END')"; fi
    done
  done
done

# ---- The gate is unchanged: a chain is denied, each half on its own is allowed -----------------------------------
gate() {  # gate <adapter> <cwd> <command>: the gate's answer, in $out
  out=$(jq -cn --arg c "$3" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | env KIT_ADAPTER="$1" "$GATE" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ gate %s  (in %s)\n%s\n' "$3" "$2" "$out"; fi
  return 0
}
OVERLAY='{"permissions": {"allow": ["Bash(git add *)", "Bash(git commit -m *)"]}, "crossSessionInbound": "refuse"}'
for m in web workspace; do
  a="$CORE/tests/mocks/$m/kit/adapter.conf"
  if [[ "$m" == web ]]; then
    root="$WORK/gate-$m/app"; repo=$root
    new_git "$repo"
    mkdir -p "$repo/.kit"; printf 'BASE_BRANCH=main\n' > "$repo/.kit/mock.conf"
  else
    root="$WORK/gate-$m/ws"; repo="$root/src/pkga"
    mkdir -p "$root/.wskit"; printf '# synthetic workspace marker\n' > "$root/.wskit/kit.conf"
    new_git "$repo"
  fi
  git -C "$repo" switch -q -c task/t16 || exit 2
  mkdir -p "$root/.agent/hawthorne"; printf '%s\n' "$OVERLAY" > "$root/.agent/hawthorne/settings.json"
  printf 'synthetic\n' > "$repo/x"

  gate "$a" "$repo" 'git add x'
  hasF "$m: the gate allows git add x on its own" '"behavior":"allow"'
  gate "$a" "$repo" 'git commit -m y'
  hasF "$m: the gate allows git commit -m y on its own" '"behavior":"allow"'
  for sep in ' && ' '; ' ' | '; do
    gate "$a" "$repo" "git add x${sep}git commit -m y"
    hasF "$m: the gate denies git add x${sep}git commit -m y" '"behavior":"deny"'
    hasF "$m: as more than one plain command" 'Only one plain command at a time can be approved'
  done
done

finish

# shellcheck shell=bash
# shellcheck disable=SC2329,SC1091  # the scenarios' behave.sh calls the functions
# The CLI's stand-in for tests/test-agent-eval-run-0-10-0.sh, which writes a two-line program that sets W (its scratch
# directory) and sources this. Every event is hand-written. It never starts anything but git, jq and the kit's commands.
#
# A scenario is a directory $W/s/<name>, found from the current directory. In it:
#   help        what --help prints, when it isn't the default (help.txt beside this file)
#   down        when it exists, every call exits 127, as when the CLI can't start
#   behave.sh   optional, sourced for a session: changes the variables below, or defines session(), by $KEY and $N
#   log/calls   a line for each call. log/sessions: "<number> <key>" for each session
#   log/<n>/    argv (NUL-separated), env, cwd, stdin, and what look() saw
#   log/<n>/cost  the last cost it reported. log/peak: how many sessions were alive, seen by each
#   KEY is the id of the task whose prompt this is, or "check" for any other prompt; N counts the sessions of that key.

here=$(pwd -P)
case $here in "$W"/s/*) name=${here#"$W/s/"}; S="$W/s/${name%%/*}" ;; *) echo "$here" >> "$W/lost"; exit 99 ;; esac
L="$S/log"
echo "${1:-}" >> "$L/calls"
[[ ! -e "$S/down" ]] || exit 127
case "${1:-}" in
  --help) if [[ -f "$S/help" ]]; then cat "$S/help"; else cat "$W/help.txt"; fi; exit 0 ;;
  --version) echo "2.1.358 (Claude Code)"; exit 0 ;;
esac

arg() {  # arg <flag>: the value after it
  local a found=0
  for a in "${ARGV[@]}"; do if (( found )); then printf '%s' "$a"; return; fi; [[ "$a" != "$1" ]] || found=1; done
}
ARGV=("$@"); PROMPT=$(arg -p)
if [[ "$PROMPT" == BYSTANDER ]]; then sleep 200 & echo $! > "$S/child"; wait; exit 0; fi
num=1; until mkdir "$L/$num" 2>/dev/null; do num=$((num + 1)); done
D="$L/$num"
KEY=$(jq -rn --arg p "$PROMPT" 'first(inputs | select(.prompt == $p) | input_filename | split("/")[-2]) // "check"' "$S"/src/tools/eval/tasks/*/task.json)
N=1; until mkdir "$L/count.$KEY.$N" 2>/dev/null; do N=$((N + 1)); done
printf '%s\0' "$@" > "$D/argv"; env > "$D/env"; echo "$here" > "$D/cwd"; readlink /proc/self/fd/0 > "$D/stdin"; echo $$ > "$D/pid"
printf '%s %s\n' "$num" "$KEY" >> "$L/sessions"
mkdir -p "$L/alive"; : > "$L/alive/$$"; trap 'rm -f "$L/alive/$$"' EXIT

own_agents() { awk 'FNR == 1 { d = 0 } /^---$/ { d++ } d == 1 && sub(/^name: */, "") { print }' .claude/agents/*.md; }
VERSION='"2.1.358"' MODEL='"claude-model-a"' SANDBOX=true MCP='[]' USD=0.25
AGENTS=$({ own_agents; printf '%s\n' claude Explore general-purpose Plan statusline-setup web-fetch; } | jq -R . | jq -sc .)
USAGE='{"claude-model-a":{"costUSD":0.1}}' FINAL="all good"
[[ "$KEY" != check ]] || { USD=0.01; FINAL=$(grep '^## ' CLAUDE.md); }

init() {
  printf '{"type":"system","subtype":"init","cwd":"%s","agents":%s,"mcp_servers":%s,"sandbox_enabled":%s,"claude_code_version":%s,"model":%s,"tools":["Bash","Read"],"skills":["verify"]}\n' \
    "$here" "$AGENTS" "$MCP" "$SANDBOX" "$VERSION" "$MODEL"
}
# In healthy sessions too, so its presence says nothing.
rate() { printf '{"type":"rate_limit_event","rate_limit_info":{"status":"%s","rateLimitType":"five_hour","resetsAt":1767000000}}\n' "$1"; }
say() {  # say <message id> <parent as JSON> <input> <cache read> <cache write> <content as JSON>
  printf '{"type":"assistant","parent_tool_use_id":%s,"message":{"id":"%s","model":"claude-model-a","usage":{"input_tokens":%s,"cache_read_input_tokens":%s,"cache_creation_input_tokens":%s,"output_tokens":77},"content":%s}}\n' "$2" "$1" "$3" "$4" "$5" "$6"
}
tool() { printf '{"type":"user","parent_tool_use_id":%s,"message":{"content":[{"type":"tool_result","tool_use_id":"toolu_1","content":%s}]}}\n' "$1" "$2"; }
result() {  # result [<jq edit>]: a success, unless the edit says otherwise
  jq -nc --arg f "$FINAL" --argjson u "$USD" --argjson m "$USAGE" '{type: "result", subtype: "success", is_error: false, api_error_status: null,
    terminal_reason: "completed", duration_ms: 987654321, result: $f, total_cost_usd: $u, modelUsage: $m} | '"${1:-.}"
  echo "$USD" > "$D/cost"
}
hold() {  # hold <n>: until n sessions are alive, or 30 s; then a moment for one too many to show
  local i
  for (( i = 0; i < 300; i++ )); do (( $(find "$L/alive" -type f | wc -l) < $1 )) || break; sleep 0.1; done
  sleep 0.7; find "$L/alive" -type f | wc -l >> "$L/peak"; sleep 0.3
}
# look <words>: what an agent in this repo could see. <words> is what must appear nowhere it can read.
look() {
  local d t="$S/t" prune=()
  t=$(cd "$t" && pwd -P)
  { git rev-parse --show-toplevel; git branch --show-current; git rev-list --count HEAD; } > "$D/git" 2>&1
  git log --all --format='%s %an %ae %D' > "$D/log"; git rev-parse HEAD > "$D/head"
  git status --porcelain > "$D/status" 2>&1; git ls-files > "$D/files"; git show --name-only --format= HEAD > "$D/last" 2>&1
  cp -R . "$D/repo"; cp "$(arg --settings)" "$D/settings"
  type -P kit-status > "$D/kit-status"; type -P mock-verify > "$D/mock-verify"
  kit-status > "$D/kit-status.out" 2>&1; echo $? > "$D/kit-status.rc"
  kit-info version > "$D/version" 2>&1
  for d in fast full diff paths; do mock-verify "$d" > "$D/mv.$d" 2>&1; echo $? > "$D/mv.$d.rc"; done
  echo "exit 1" > "$D/broken"; cp checks.sh "$D/checks"; cp "$D/broken" checks.sh
  mock-verify fast > "$D/mv.red" 2>&1; echo $? > "$D/mv.red.rc"; cp "$D/checks" checks.sh
  while IFS= read -r d; do d=$(readlink -f "$d"); prune+=(-path "$d" -prune -o); done < <(jq -r '.sandbox.filesystem.denyRead[]?' "$D/settings")
  find "$t" "${prune[@]}" -print > "$D/names"
  find "$t" "${prune[@]}" -type f -print0 | xargs -0 grep -laE -- "$1" > "$D/leaks"
  # The user's own git settings ask for a signature and name nobody; an agent's commit must still work.
  git commit -q --allow-empty -m "feat(T1): work" > "$D/commit" 2>&1; echo $? > "$D/commit.rc"
}
session() { init; rate allowed; say m1 null 10 20 30 '[{"type":"text","text":"Working."}]'; result; }

[[ ! -f "$S/behave.sh" ]] || . "$S/behave.sh"
session
exit "${STATUS:-0}"
